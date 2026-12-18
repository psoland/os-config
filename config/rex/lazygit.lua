-- Open or toggle Lazygit in a floating Rex layer over the focused pane.
--
-- In init.lua / shared.lua:
--
--   require("lazygit").setup { bin = paths.lazygit }
--   rex.bind("ctrl+cmd+g", "lazygit_toggle")

local M = {}

M.options = {
  bin = "lazygit",
  bounds = { 0.05, 0.05, 0.90, 0.90 },
}

local SHELL = "com.superlogical.terminal.shell"
local TERMINAL = "com.superlogical.terminal"
local LABEL = "lazygit"

-- Remembered floating popups keyed by the originating pane's block_id:
-- { layer_id = "layer:...", block_id = "block:..." }
M.popups = {}

local function fail(message)
  error("lazygit: " .. message, 0)
end

local function check(result, err)
  if result == nil then
    fail(tostring(err))
  end
  return result
end

local function cwd_of(block_id)
  if not block_id then
    return nil
  end
  local ok, p = pcall(rex.block.call, TERMINAL, "process", { block_id = block_id })
  if not ok or not p then
    return nil
  end
  local cwd = (p.foreground and p.foreground.cwd) or (p.child and p.child.cwd)
  if cwd and cwd ~= "" then
    return cwd
  end
  return nil
end

local function inspect_session(target_block_id)
  local view = check(rex.session.view {})
  local floating_layers = {}
  local window_id = nil
  local focused_lazygit_layer = nil

  for _, w in ipairs(view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      if layer.kind == "floating" then
        floating_layers[layer.layer_id] = layer
      end
      for _, b in ipairs(layer.blocks or {}) do
        if target_block_id and b.block_id == target_block_id then
          window_id = w.window_id
          if layer.kind == "floating" and b.label == LABEL then
            focused_lazygit_layer = layer
          end
        end
      end
    end
  end

  -- Prune popups whose floating layers have already closed.
  for origin_block, entry in pairs(M.popups) do
    local layer = floating_layers[entry.layer_id]
    if layer == nil then
      M.popups[origin_block] = nil
    elseif target_block_id and not focused_lazygit_layer then
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == target_block_id then
          focused_lazygit_layer = layer
          break
        end
      end
    end
  end

  return {
    floating_layers = floating_layers,
    window_id = window_id,
    focused_lazygit_layer = focused_lazygit_layer,
  }
end

local function restore_layer(entry)
  check(rex.session.set_layer_state {
    layer_id = entry.layer_id,
    state = "normal",
    focus = true,
  })
  return {
    layer_id = entry.layer_id,
    block_id = entry.block_id,
    state = "normal",
    reused = true,
  }
end

function M.open(ctx, args)
  ctx = ctx or {}
  args = args or {}
  local info = inspect_session(ctx.block_id)

  if ctx.block_id and M.popups[ctx.block_id] then
    return restore_layer(M.popups[ctx.block_id])
  end

  local cwd = (args.cwd and args.cwd ~= "" and args.cwd) or cwd_of(ctx.block_id)
  local block = {
    flavor = SHELL,
    label = LABEL,
    options = {
      command = { M.options.bin },
      cwd = cwd,
    },
  }

  local result = check(rex.session.new_layer {
    window_id = info.window_id,
    bounds = M.options.bounds,
    focus = true,
    layout = { block = block },
  })

  local block_id = result.block_ids and result.block_ids[1]
  if ctx.block_id and result.layer_id and block_id then
    M.popups[ctx.block_id] = {
      layer_id = result.layer_id,
      block_id = block_id,
    }
  end

  return {
    layer_id = result.layer_id,
    block_id = block_id,
  }
end

function M.toggle(ctx, args)
  ctx = ctx or {}
  args = args or {}
  local info = inspect_session(ctx.block_id)

  if info.focused_lazygit_layer then
    check(rex.session.set_layer_state {
      layer_id = info.focused_lazygit_layer.layer_id,
      state = "minimized",
    })
    return {
      layer_id = info.focused_lazygit_layer.layer_id,
      state = "minimized",
    }
  end

  if ctx.block_id and M.popups[ctx.block_id] then
    return restore_layer(M.popups[ctx.block_id])
  end

  return M.open(ctx, args)
end

function M.setup(opts)
  for k, v in pairs(opts or {}) do
    if M.options[k] == nil then
      rex.log("warn", "lazygit: ignoring unknown option " .. tostring(k))
    else
      M.options[k] = v
    end
  end

  rex.action {
    name = "lazygit_toggle",
    title = "Lazygit: Toggle Popup",
    description = "Open Lazygit in a floating layer for the focused pane, or minimize/restore it.",
    category = "Git",
    keywords = "lazygit git popup float diff stage commit",
    args = { cwd = "string?" },
    run = function(ctx, args)
      return M.toggle(ctx, args)
    end,
  }

  rex.action {
    name = "lazygit_open",
    title = "Lazygit: Open Popup",
    description = "Open or focus Lazygit in a floating layer for the focused pane.",
    category = "Git",
    keywords = "lazygit git popup float diff stage commit",
    args = { cwd = "string?" },
    run = function(ctx, args)
      return M.open(ctx, args)
    end,
  }

  return M
end

return M
