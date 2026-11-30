import assert from "node:assert/strict"
import { EventEmitter } from "node:events"
import test from "node:test"
import plugin from "../../config/opencode/plugins/rex-status/tui.js"

test("Rex gets only the pane's unseen turn results and clears them on return or retry", (t) => {
  t.mock.property(process, "env", { ...process.env, REX_SESSION: "session:test", REX_BLOCK: "block:test" })
  const events = new EventEmitter()
  const renderer = new EventEmitter()
  const reports = []
  renderer.setProgramStatus = (report) => {
    reports.push(report)
    return true
  }
  const stop = plugin.setup({
    data: {
      on(type, listener) {
        events.on(type, listener)
        return () => events.off(type, listener)
      },
      session: { root: () => "root" },
    },
    renderer,
    ui: { router: { current: () => ({ type: "session", sessionID: "root" }) } },
  })
  const emit = (type, sessionID) => events.emit(`session.execution.${type}`, { data: { sessionID } })

  emit("succeeded", "subagent")
  emit("succeeded", "other-pane")
  renderer.emit("focus")
  emit("succeeded", "root")
  renderer.emit("blur")
  emit("succeeded", "root")
  renderer.emit("focus")
  renderer.emit("blur")
  emit("failed", "root")
  emit("started", "root")
  emit("interrupted", "root")
  stop()
  emit("succeeded", "root")

  assert.deepEqual(reports, [
    { id: "opencode-result", state: "done", app: "opencode", message: "OpenCode finished" },
    { id: "opencode-result", state: "clear" },
    { id: "opencode-result", state: "error", app: "opencode", message: "OpenCode failed" },
    { id: "opencode-result", state: "clear" },
  ])
})
