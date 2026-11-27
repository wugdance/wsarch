import { spawn } from "node:child_process"

const BIN = process.env.AGENT_STATUS_BIN || "agent-status"

const run = (...args) => {
  if (!process.env.TMUX_PANE) return
  try {
    spawn(BIN, [...args, ...(args[0] === "set" ? ["--agent", "opencode"] : [])], { stdio: "ignore", detached: true })
      .on("error", () => {})
      .unref()
  } catch {}
}

export default {
  id: "tmux-agent-status",
  setup: async (ctx) => {
    const children = new Set()
    const controller = new AbortController()
    const events = ctx.event.subscribe({
      types: ["session.created", "session.status", "session.idle", "permission.asked", "permission.replied"],
      signal: controller.signal,
    })
    const loop = (async () => {
      try {
        for await (const event of events) {
          const d = event.data ?? {}
          if (event.type === "session.created") {
            if (d.parentID) children.add(d.sessionID)
          } else if (event.type === "session.status") {
            if (children.has(d.sessionID)) continue
            if (d.status?.type === "busy") run("set", "working")
            else if (d.status?.type === "idle") run("set", "done")
          } else if (event.type === "session.idle") {
            if (!children.has(d.sessionID)) run("set", "done")
          } else if (event.type === "permission.asked") {
            if (!children.has(d.sessionID)) run("set", "waiting", "--msg", `permission: ${d.action ?? ""}`)
          } else if (event.type === "permission.replied") {
            if (!children.has(d.sessionID)) run("set", "working")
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
