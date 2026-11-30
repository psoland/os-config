const id = "opencode-result"

export default {
  id: "rex-status",
  setup({ data, renderer, ui }) {
    if (!process.env.REX_SESSION || !process.env.REX_BLOCK || typeof renderer.setProgramStatus !== "function") return

    let focused = false
    let reportedSession

    function clear() {
      if (!reportedSession) return
      renderer.setProgramStatus({ state: "clear", id })
      reportedSession = undefined
    }

    function report(sessionID, state) {
      const route = ui.router.current()
      // The server broadcasts every session's events to every TUI. Only
      // report the root conversation this Rex pane is displaying.
      if (focused || route.type !== "session" || data.session.root(route.sessionID) !== sessionID) return

      // Use our own record so OpenCode can maintain working and blocked
      // reports independently. No conversation text goes into Rex.
      const message = state === "done" ? "OpenCode finished" : "OpenCode failed"
      if (renderer.setProgramStatus({ state, id, app: "opencode", message })) {
        reportedSession = sessionID
      }
    }

    function onFocus() {
      focused = true
      clear()
    }

    function onBlur() {
      focused = false
    }

    renderer.on("focus", onFocus)
    renderer.on("blur", onBlur)
    const unsubscribe = [
      data.on("session.execution.started", ({ data }) => {
        if (data.sessionID === reportedSession) clear()
      }),
      data.on("session.execution.succeeded", ({ data }) => report(data.sessionID, "done")),
      data.on("session.execution.failed", ({ data }) => report(data.sessionID, "error")),
      data.on("session.deleted", ({ data }) => {
        if (data.sessionID === reportedSession) clear()
      }),
    ]

    return () => {
      for (const stop of unsubscribe) stop()
      renderer.off("focus", onFocus)
      renderer.off("blur", onBlur)
      clear()
    }
  },
}
