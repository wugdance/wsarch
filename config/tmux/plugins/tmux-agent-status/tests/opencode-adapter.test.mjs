import { test } from "node:test"
import assert from "node:assert/strict"
import { mkdirSync, mkdtempSync, writeFileSync, readFileSync, symlinkSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"

const dir = mkdtempSync(join(tmpdir(), "tas-adapter-"))
const stub = join(dir, "agent-status-stub")
writeFileSync(stub, '#!/bin/sh\nprintf \'%s\\n\' "$*" >> "$RECORD"\n', { mode: 0o755 })

let record = join(dir, "invocations")
const useRecord = () => {
  record = join(dir, `invocations-${++useRecord.n}`)
  process.env.RECORD = record
}
useRecord.n = 0

process.env.AGENT_STATUS_BIN = stub
process.env.RECORD = record
process.env.TMUX_PANE = "%0"

const adapter = (await import(new URL("../adapters/opencode/tmux-agent-status.js", import.meta.url))).default

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

const readRecord = () => {
  try {
    return readFileSync(record, "utf8").split("\n").filter(Boolean)
  } catch {
    return []
  }
}

async function waitForInvocation(count, timeoutMs = 2000) {
  const start = Date.now()
  for (;;) {
    const lines = readRecord()
    if (lines.length >= count) return lines
    if (Date.now() - start > timeoutMs)
      throw new Error(`timed out waiting for invocation ${count}; recorded:\n${lines.join("\n") || "(none)"}`)
    await sleep(5)
  }
}

async function expectNoInvocation(count) {
  await sleep(100)
  assert.deepEqual(readRecord().slice(count), [], "expected no further invocations")
}

const EXPECTED_TYPES = [
  "session.created",
  "session.execution.started",
  "session.execution.succeeded",
  "session.execution.failed",
  "session.execution.interrupted",
  "permission.asked",
  "permission.replied",
  "form.created",
  "form.replied",
  "form.cancelled",
]

function fakeEventDomain() {
  let signal = null
  let notify = null
  const queue = []
  const stream = {
    [Symbol.asyncIterator]() {
      return {
        next() {
          if (queue.length) return Promise.resolve({ value: queue.shift(), done: false })
          if (signal?.aborted) return Promise.resolve({ done: true })
          return new Promise((resolve) => {
            notify = () => {
              notify = null
              resolve(queue.length ? { value: queue.shift(), done: false } : { done: true })
            }
          })
        },
      }
    },
  }
  const fake = {
    types: null,
    ctx: {
      event: {
        subscribe(options) {
          signal = options.signal
          fake.types = options.types
          signal.addEventListener("abort", () => notify?.(), { once: true })
          return stream
        },
      },
    },
    push(event) {
      queue.push(event)
      notify?.()
    },
  }
  return fake
}

async function startAdapter() {
  useRecord()
  const fake = fakeEventDomain()
  const cleanup = await adapter.setup(fake.ctx)
  return { fake, cleanup }
}

test("default export is { id, setup }", () => {
  assert.deepEqual(Object.keys(adapter).sort(), ["id", "setup"])
  assert.equal(typeof adapter.id, "string")
  assert.ok(adapter.id.length > 0)
  assert.equal(typeof adapter.setup, "function")
})

test("v2 events map to pane-state commands", async () => {
  const { fake, cleanup } = await startAdapter()
  assert.deepEqual(fake.types, EXPECTED_TYPES)
  let expected = 0

  fake.push({ type: "session.created", data: { sessionID: "root" } })
  await expectNoInvocation(expected)

  fake.push({ type: "session.created", data: { sessionID: "kid", parentID: "root" } })
  await expectNoInvocation(expected)

  fake.push({ type: "session.execution.started", data: { sessionID: "kid" } })
  await expectNoInvocation(expected)

  fake.push({ type: "session.execution.started", data: { sessionID: "root" } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  fake.push({ type: "session.execution.succeeded", data: { sessionID: "kid" } })
  await expectNoInvocation(expected)

  fake.push({ type: "permission.asked", data: { sessionID: "root", action: "bash" } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set waiting --msg permission: bash --agent opencode")

  fake.push({ type: "permission.asked", data: { sessionID: "kid", action: "bash" } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set waiting --msg permission: bash --agent opencode")

  fake.push({ type: "permission.replied", data: { sessionID: "kid", requestID: "req2", reply: "once" } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  fake.push({ type: "permission.replied", data: { sessionID: "root", requestID: "req", reply: "once" } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  fake.push({ type: "form.created", data: { form: { id: "form1", sessionID: "root", title: "Pick a color" } } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set waiting --msg question: Pick a color --agent opencode")

  fake.push({ type: "form.created", data: { form: { id: "form2", sessionID: "kid", title: "Nested ask" } } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set waiting --msg question: Nested ask --agent opencode")

  fake.push({ type: "form.created", data: { form: { id: "form3", sessionID: "root" } } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set waiting --msg question: --agent opencode")

  fake.push({ type: "form.replied", data: { id: "form-unknown", sessionID: "root", answer: {} } })
  await expectNoInvocation(expected)

  fake.push({ type: "form.cancelled", data: { id: "form2", sessionID: "kid" } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  fake.push({ type: "form.replied", data: { id: "form1", sessionID: "root", answer: {} } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  fake.push({ type: "session.execution.succeeded", data: { sessionID: "root" } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set done --agent opencode")

  fake.push({ type: "session.execution.failed", data: { sessionID: "root" } })
  fake.push({ type: "session.execution.interrupted", data: { sessionID: "root" } })
  expected += 2
  assert.deepEqual((await waitForInvocation(expected)).slice(-2),
    ["set done --agent opencode", "set done --agent opencode"])

  fake.push({ type: "session.retry.scheduled", data: { sessionID: "root" } })
  fake.push({ type: "session.idle", data: { sessionID: "root" } })
  await expectNoInvocation(expected)

  await cleanup()
})

test("a settle for an id never created is ignored", async () => {
  const { fake, cleanup } = await startAdapter()
  let expected = 0

  fake.push({ type: "session.created", data: { sessionID: "root" } })
  fake.push({ type: "session.created", data: { sessionID: "kid", parentID: "root" } })
  await expectNoInvocation(expected)

  fake.push({ type: "form.created", data: { form: { id: "frm_kid", sessionID: "kid", title: "Nested ask" } } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set waiting --msg question: Nested ask --agent opencode")

  fake.push({ type: "form.replied", data: { id: "frm_kid", sessionID: "kid", answer: {} } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  fake.push({ type: "form.cancelled", data: { id: "frm_never", sessionID: "root" } })
  await expectNoInvocation(expected)

  await cleanup()
})

test("a question raised and settled in sequence tracks waiting and working", async () => {
  const { fake, cleanup } = await startAdapter()
  let expected = 0

  fake.push({ type: "form.created", data: { form: { id: "frm_a", sessionID: "root", title: "First" } } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set waiting --msg question: First --agent opencode")

  fake.push({ type: "form.replied", data: { id: "frm_a", sessionID: "root", answer: {} } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  fake.push({ type: "form.created", data: { form: { id: "frm_b", sessionID: "root", title: "Second" } } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set waiting --msg question: Second --agent opencode")

  fake.push({ type: "form.cancelled", data: { id: "frm_b", sessionID: "root" } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  await cleanup()
})

test("the first settle flips to working even while another question is pending", async () => {
  const { fake, cleanup } = await startAdapter()
  let expected = 0

  fake.push({ type: "form.created", data: { form: { id: "frm_a", sessionID: "root", title: "A" } } })
  fake.push({ type: "form.created", data: { form: { id: "frm_b", sessionID: "root", title: "B" } } })
  expected += 2
  assert.deepEqual((await waitForInvocation(expected)).slice(-2), [
    "set waiting --msg question: A --agent opencode",
    "set waiting --msg question: B --agent opencode",
  ])

  fake.push({ type: "form.replied", data: { id: "frm_a", sessionID: "root", answer: {} } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  fake.push({ type: "form.cancelled", data: { id: "frm_b", sessionID: "root" } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  await cleanup()
})

test("a settle for an already-settled form is ignored", async () => {
  const { fake, cleanup } = await startAdapter()
  let expected = 0

  fake.push({ type: "form.created", data: { form: { id: "frm_a", sessionID: "root", title: "A" } } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set waiting --msg question: A --agent opencode")

  fake.push({ type: "form.replied", data: { id: "frm_a", sessionID: "root", answer: {} } })
  assert.deepEqual((await waitForInvocation(++expected))[expected - 1], "set working --agent opencode")

  fake.push({ type: "form.cancelled", data: { id: "frm_a", sessionID: "root" } })
  await expectNoInvocation(expected)

  await cleanup()
})

test("cleanup aborts the subscription and the loop settles", async () => {
  const { cleanup } = await startAdapter()
  const settled = cleanup()
  assert.ok(settled instanceof Promise)
  await settled
  assert.deepEqual(readRecord(), [])
})

const ADAPTER_SRC = readFileSync(new URL("../adapters/opencode/tmux-agent-status.js", import.meta.url), "utf8")

async function withBinUnset(record, run) {
  const prevBin = process.env.AGENT_STATUS_BIN
  delete process.env.AGENT_STATUS_BIN
  try {
    return await run(record)
  } finally {
    if (prevBin === undefined) delete process.env.AGENT_STATUS_BIN
    else process.env.AGENT_STATUS_BIN = prevBin
  }
}

function bareTree(prefix, { bin = true } = {}) {
  const tree = mkdtempSync(join(tmpdir(), prefix))
  const root = join(tree, "tmux-agent-status")
  mkdirSync(join(root, "adapters", "opencode"), { recursive: true })
  writeFileSync(join(root, "adapters", "opencode", "tmux-agent-status.js"), ADAPTER_SRC)
  if (bin) {
    mkdirSync(join(root, "bin"))
    writeFileSync(
      join(root, "bin", "agent-status"),
      `#!/bin/sh\nprintf '%s\\n' "$*" >> "${join(tree, "invocations")}"\n`,
      { mode: 0o755 },
    )
  }
  return { tree, entry: join(root, "adapters", "opencode", "tmux-agent-status.js") }
}

async function spawnViaBareTree(link) {
  const { tree, entry } = bareTree("tas-locate-")
  const record = join(tree, "invocations")
  if (link) {
    const plugins = join(tree, "plugins")
    mkdirSync(plugins)
    symlinkSync(entry, join(plugins, "tmux-agent-status.js"))
  }
  await withBinUnset(record, async () => {
    const lines = () => {
      try {
        return readFileSync(record, "utf8")
      } catch {
        return ""
      }
    }
    const bare = (await import(link ? join(tree, "plugins", "tmux-agent-status.js") : entry)).default
    const fake = fakeEventDomain()
    const cleanup = await bare.setup(fake.ctx)
    fake.push({ type: "session.execution.started", data: { sessionID: "root" } })
    const start = Date.now()
    for (;;) {
      if (lines().includes("set working --agent opencode")) break
      if (Date.now() - start > 2000) throw new Error(`bin never invoked; got ${lines() || "(none)"}`)
      await sleep(5)
    }
    await cleanup()
  })
}

test("with no override, the adapter spawns bin/agent-status next to its module", async () => {
  await spawnViaBareTree(false)
})

test("through an install symlink, the adapter still finds the repo's bin", async () => {
  await spawnViaBareTree(true)
})

test("a missing sibling bin never breaks the adapter", async () => {
  const { tree, entry } = bareTree("tas-nobin-", { bin: false })
  await withBinUnset(null, async () => {
    const bare = (await import(entry)).default
    const fake = fakeEventDomain()
    const cleanup = await bare.setup(fake.ctx)
    fake.push({ type: "session.execution.started", data: { sessionID: "root" } })
    await expectNoInvocation(0)
    await cleanup()
  })
})
