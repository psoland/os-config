-- Shared plugins, actions, and keybindings, loaded before machine overrides.
local paths = require("dotfiles-paths")

require("plannotator.annotate").setup {}
require("rex-typst").setup {
  bin = paths.typst,
}
rex.bind("ctrl+space>t", "typst_toggle")

rex.action {
  name = "use_ghostty_theme",
  title = "Use Ghostty Theme",
  description = "Import Catppuccin Mocha from Ghostty on this Mac.",
  category = "View",
  run = function()
    rex.client.queue("client.setting.interface.appearance.scheme", { value = "dark" })
    rex.client.queue("client.theme.import", {
      path = "/Applications/Ghostty.app/Contents/Resources/ghostty/themes/Catppuccin Mocha",
    })
  end,
}

rex.bind("shift+cmd+n", "session.new")
rex.bind("cmd+n", "client.window.new")
rex.bind("shift+cmd+r", "session.rename")
rex.bind("shift+cmd+t", "client.tab.rename")

-- Shift+Cmd focuses a pane; Option+Cmd splits in the arrow's direction.
local pane_directions = { h = "left", j = "down", k = "up", l = "right" }
for key, direction in pairs(pane_directions) do
  rex.bind("shift+cmd+" .. key, "pane.focus", { direction = direction })
  rex.bind("shift+cmd+" .. direction, "pane.focus", { direction = direction })
  rex.bind("alt+cmd+" .. direction, "pane.split", { direction = direction })
end
