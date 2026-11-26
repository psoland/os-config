-- Shared plugin setup. Each machine's init.lua loads this before its overrides.
local paths = require("dotfiles-paths")

require("plannotator.annotate").setup {}
require("rex-typst").setup {
  bin = paths.typst,
}
rex.bind("ctrl+space>t", "typst_toggle")
