import { spawn } from "node:child_process"
import { fileURLToPath } from "node:url"

const BIN = process.env.AGENT_STATUS_BIN
  || fileURLToPath(new URL("../../bin/agent-status", import.meta.url))

const run = (...args) => {
  if (!process.env.TMUX_PANE) return
  try {
    spawn(BIN, [...args, ...(args[0] === "set" ? ["--agent", "opencode"] : [])], { stdio: "ignore", detached: true })
      .on("error", () => {})
      .unref()
  } catch {}
}

const done = new Set([
  "session.execution.succeeded",
  "session.execution.failed",
  "session.execution.interrupted",
])

export default {
  id: "tmux-agent-status",
  setup: async (ctx) => {
    const children = new Set()
    const pendingForms = new Set()
    const controller = new AbortController()
    const events = ctx.event.subscribe({
      types: [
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
      ],
      signal: controller.signal,
    })
    const loop = (async () => {
      try {
        for await (const event of events) {
          const d = event.data ?? {}
          const form = d.form ?? {}
          const sessionID = form.sessionID ?? d.sessionID
          if (event.type === "session.created") {
            if (d.parentID) children.add(d.sessionID)
          } else if (event.type === "session.execution.started" || done.has(event.type)) {
            if (children.has(sessionID)) continue
            run("set", done.has(event.type) ? "done" : "working")
          } else if (event.type === "permission.asked") run("set", "waiting", "--msg", `permission: ${d.action ?? ""}`)
          else if (event.type === "permission.replied") run("set", "working")
          else if (event.type === "form.created") {
            if (form.id) pendingForms.add(form.id)
            run("set", "waiting", "--msg", form.title ? `question: ${form.title}` : "question:")
          } else if (event.type === "form.replied" || event.type === "form.cancelled") {
            if (d.id && pendingForms.delete(d.id)) run("set", "working")
          }
        }
      } catch {}
    })()
    return () => {
      controller.abort()
      return loop
    }
  },
}
