# nix build --impure --no-link --file tests/packages/updates.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  inherit (pkgs) lib;
  home =
    if pkgs.stdenv.hostPlatform.isDarwin then
      flake.homeConfigurations.psoland-mac.config
    else if pkgs.stdenv.hostPlatform.isAarch64 then
      flake.homeConfigurations.spark.config
    else
      flake.homeConfigurations.psoland-vm.config;
  hunk = home.programs.hunk.package;
  herdr = flake.inputs.herdr.packages.${builtins.currentSystem}.herdr;
  computer = pkgs.callPackage ../../packages/open-computer-use.nix { };
  browse = pkgs.callPackage ../../packages/browse.nix { };
  varlock = lib.findFirst (
    p: lib.getName p == "varlock"
  ) (throw "varlock is not installed") home.home.packages;
in
pkgs.runCommand "updated-package-smoke-check" { } ''
  export HOME="$TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config"
  export XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state"
  mkdir -p "$HOME"
  ${hunk}/bin/hunk --version | grep -F '${hunk.version}'
  ${herdr}/bin/herdr --version | grep -F '${herdr.version}'
  ${varlock}/bin/varlock --version | grep -F '${varlock.version}'
  ${computer}/bin/open-computer-use --help >/dev/null
  ${lib.optionalString (pkgs.stdenv.hostPlatform.system == "aarch64-linux") ''
    ${browse}/bin/browse --version | grep -Fx '${browse.version}'
  ''}
  touch "$out"
''
