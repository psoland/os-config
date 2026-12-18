# nix build --impure --no-link --file tests/rex/config.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  inherit (flake.inputs.nixpkgs) lib;
  pkgs = flake.inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  allHomes = builtins.map (h: h.config) (builtins.attrValues flake.homeConfigurations) ++ [
    flake.darwinConfigurations.pettersoland-mac.config.home-manager.users.pettersoland
  ];
  managed = lib.filter (home: home.programs.rex.enable or false) allHomes;
  workMac = flake.darwinConfigurations.pettersoland-mac.config.home-manager.users.pettersoland;
  rexFiles = home: lib.filterAttrs (name: _: lib.hasPrefix "rex/" name) home.xdg.configFile;
  configured =
    home:
    lib.elem "linkGeneration" home.home.activation.reloadRex.after
    && lib.all (file: !file.force) (builtins.attrValues (rexFiles home));
  # Also usable on x86_64 Linux, where no real host enables Rex yet.
  nativeHome =
    (flake.inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = import flake.inputs.nixpkgs {
        system = builtins.currentSystem;
        config.allowUnfree = true;
      };
      extraSpecialArgs = {
        inputs = flake.inputs;
      };
      modules = [
        ../../modules/home/programs/rex-config.nix
        {
          home.username = "rex-test";
          home.homeDirectory = "/tmp/opencode/rex-test";
          home.stateVersion = "25.11";
          programs.rex.config = ../../config/rex/spark.lua;
        }
      ];
    }).config;
  rex = flake.inputs.rex.packages.${builtins.currentSystem}.rex;
  links = lib.concatMapStringsSep "\n" (name: ''
    mkdir -p "$(dirname "$configDir/${name}")"
    ln -s ${nativeHome.xdg.configFile.${name}.source} "$configDir/${name}"
  '') (builtins.attrNames (rexFiles nativeHome));
in
assert managed != [ ];
assert lib.all configured managed;
pkgs.runCommand "rex-config-check" { nativeBuildInputs = [ pkgs.lua ]; } ''
  export HOME="$TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config"
  mkdir -p "$HOME"
  configDir="$XDG_CONFIG_HOME"
  ${links}

  ${lib.getExe rex} --autostart=false config check "$configDir/rex/init.lua"

  # Exercise the real modules with a minimal host, and verify no duplicate
  # actions and resolved store paths without opening any panes.
  lua - "$configDir/rex" <<'LUA'
  local dir = arg[1]
  package.path = dir .. "/?.lua;" .. package.path
  local actions = {}
  rex = {
    action = function(action)
      assert(not actions[action.name], "duplicate action: " .. action.name)
      actions[action.name] = action
    end,
    bind = function() end,
    log = function(_, message) error(message) end,
  }
  dofile(dir .. "/init.lua")
  assert(require("lazygit").options.bin:match("^/nix/store/"))
  assert(require("rex-typst").options.bin:match("^/nix/store/"))
  assert(require("plannotator.annotate").bin:match("^/nix/store/"))

  -- Exercise lazygit popup open, reuse, toggle minimize/restore, and pruning.
  local layers = {
    {
      layer_id = "layer:tiled",
      kind = "tiled",
      blocks = { { block_id = "block:hunk", label = "shell" } },
    },
  }
  local new_layer_calls = {}
  local state_calls = {}
  local next_id = 0
  rex.block = {
    call = function(creator, method, req)
      assert(creator == "com.superlogical.terminal" and method == "process")
      if req.block_id == "block:hunk" then
        return { foreground = { cwd = "/repo/from-pane" } }
      end
      return {}
    end,
  }
  rex.session = {
    view = function()
      return { windows = { { window_id = "window:1", layers = layers } } }
    end,
    new_layer = function(req)
      next_id = next_id + 1
      local lid = "layer:lg-" .. next_id
      local bid = "block:lg-" .. next_id
      new_layer_calls[#new_layer_calls + 1] = req
      layers[#layers + 1] = {
        layer_id = lid,
        kind = "floating",
        blocks = { { block_id = bid, label = req.layout.block.label } },
      }
      return { layer_id = lid, block_ids = { bid } }
    end,
    set_layer_state = function(req)
      state_calls[#state_calls + 1] = req
      for _, l in ipairs(layers) do
        if l.layer_id == req.layer_id then
          l.state = req.state
        end
      end
      return { revision = #state_calls }
    end,
  }

  -- Open from pane cwd
  local first = actions.lazygit_open.run({ block_id = "block:hunk" }, {})
  assert(first.layer_id == "layer:lg-1" and first.block_id == "block:lg-1")
  assert(new_layer_calls[1].window_id == "window:1")
  assert(new_layer_calls[1].focus == true)
  assert(new_layer_calls[1].layout.block.options.cwd == "/repo/from-pane")

  -- Opening again from same pane reuses & focuses existing layer
  local reused = actions.lazygit_open.run({ block_id = "block:hunk" }, { cwd = "/ignored" })
  assert(reused.reused == true and reused.block_id == "block:lg-1")
  assert(#new_layer_calls == 1)
  assert(state_calls[1].state == "normal" and state_calls[1].focus == true)

  -- Toggling while focused inside lazygit minimizes it
  local minimized = actions.lazygit_toggle.run({ block_id = "block:lg-1" }, {})
  assert(minimized.state == "minimized" and minimized.layer_id == "layer:lg-1")
  assert(state_calls[2].state == "minimized")

  -- Toggling from originating pane restores it
  local restored = actions.lazygit_toggle.run({ block_id = "block:hunk" }, {})
  assert(restored.reused == true and restored.state == "normal")
  assert(state_calls[3].state == "normal" and state_calls[3].focus == true)

  -- After lazygit exits and its floating layer disappears, open creates a fresh one with explicit cwd
  table.remove(layers, 2)
  local second = actions.lazygit_open.run({ block_id = "block:hunk" }, { cwd = "/repo/explicit" })
  assert(second.layer_id == "layer:lg-2" and second.block_id == "block:lg-2")
  assert(#new_layer_calls == 2)
  assert(new_layer_calls[2].layout.block.options.cwd == "/repo/explicit")
  LUA

  source ${flake.inputs.home-manager}/lib/bash/home-manager.sh
  reload_rex() {
    ${workMac.home.activation.reloadRex.data}
  }
  reload_rex # Rex is not installed.

  app_cli="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
  mkdir -p "$(dirname "$app_cli")"
  export REX_CALLS="$TMPDIR/rex-calls"
  export REX_SERVER=remote REX_SESSION=remote REX_BLOCK=remote
  cat > "$app_cli" <<'SH'
  #!${pkgs.runtimeShell}
  [[ -z "''${REX_SERVER:-}''${REX_SESSION:-}''${REX_BLOCK:-}" ]] || exit 99
  printf '%s\n' "$*" >> "$REX_CALLS"
  case "$*" in
    "--autostart=false --timeout=2s server status") exit "$REX_STATUS" ;;
    "--autostart=false config reload") exit "$REX_RELOAD_STATUS" ;;
    *) exit 99 ;;
  esac
  SH
  chmod +x "$app_cli"

  REX_STATUS=1 REX_RELOAD_STATUS=0 reload_rex
  test "$(cat "$REX_CALLS")" = "--autostart=false --timeout=2s server status"

  REX_STATUS=0 REX_RELOAD_STATUS=1 reload_rex > "$TMPDIR/rex-warning"
  test "$(tail -n 1 "$REX_CALLS")" = "--autostart=false config reload"
  grep -Fq "Rex config reload failed; continuing activation." "$TMPDIR/rex-warning"

  touch "$out"
''
