# nix build --impure --no-link --file tests/rex/config.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  inherit (flake.inputs.nixpkgs) lib;
  pkgs = flake.inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  spark = flake.homeConfigurations.spark.config;
  personalMac = flake.homeConfigurations.psoland-mac.config;
  workMac = flake.darwinConfigurations.pettersoland-mac.config.home-manager.users.pettersoland;
  managed = [
    spark
    personalMac
    workMac
  ];
  unmanaged = [
    flake.homeConfigurations.psoland-vm.config
    flake.homeConfigurations.psoland-vm-arm.config
    flake.homeConfigurations.psoland-work-spark.config
  ];
  files = [
    "rex/init.lua"
    "rex/shared.lua"
    "rex/rex-typst.lua"
    "rex/plannotator/annotate.lua"
    "rex/dotfiles-paths.lua"
  ];
  configured =
    home:
    home.programs.rex.enable
    && home.home.activation.reloadRex.after == [ "linkGeneration" ]
    && lib.all (name: builtins.hasAttr name home.xdg.configFile) files
    && lib.all (name: !home.xdg.configFile.${name}.force) files
    && builtins.length (lib.filter (p: (p.pname or "") == "rex-typst") home.home.packages) == 1;
  configOnly =
    home:
    home.programs.rex.package == null
    && !home.services.rex.enable
    && !(builtins.hasAttr ".local/bin/rex" home.home.file)
    && !(lib.any (p: (p.pname or "") == "rex") home.home.packages);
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
  '') files;
in
assert lib.all configured managed;
assert lib.all configOnly [
  personalMac
  workMac
];
assert spark.services.rex.enable;
assert spark.programs.rex.package != null;
assert builtins.readFile spark.programs.rex.config == builtins.readFile ../../config/rex/spark.lua;
assert
  builtins.readFile personalMac.programs.rex.config
  == builtins.readFile ../../config/rex/personal-mac.lua;
assert
  builtins.readFile workMac.programs.rex.config == builtins.readFile ../../config/rex/work-mac.lua;
assert lib.all (home: !(home.programs.rex.enable or false)) unmanaged;
pkgs.runCommand "rex-config-check" { nativeBuildInputs = [ pkgs.lua ]; } ''
  export HOME="$TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config"
  mkdir -p "$HOME"
  configDir="$XDG_CONFIG_HOME"
  ${links}

  ${lib.getExe rex} --autostart=false config check "$configDir/rex/init.lua"

  # Exercise the real modules with a minimal host, and verify the registered
  # actions, keybindings, and absolute paths without opening any panes.
  lua - "$configDir/rex" <<'LUA'
  local dir = arg[1]
  package.path = dir .. "/?.lua;" .. package.path
  local actions, keys = {}, {}
  rex = {
    action = function(action)
      assert(not actions[action.name], "duplicate action: " .. action.name)
      actions[action.name] = action
    end,
    bind = function(key, action) keys[key] = action end,
    log = function(_, message) error(message) end,
  }
  dofile(dir .. "/init.lua")
  assert(actions.typst_toggle)
  assert(actions.annotate_last)
  assert(actions.annotate_review_pick)
  assert(keys["ctrl+space>t"] == "typst_toggle")
  assert(keys["shift+cmd+n"] == "session.new")
  assert(keys["cmd+n"] == "client.window.new")
  assert(keys["shift+cmd+r"] == "session.rename")
  assert(keys["shift+cmd+t"] == "client.tab.rename")
  assert(keys["shift+cmd+o"] == "annotate_last")
  assert(keys["ctrl+cmd+p"] == "annotate_review_pick")
  assert(require("rex-typst").options.bin:match("^/nix/store/"))
  assert(require("plannotator.annotate").bin:match("^/nix/store/"))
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
