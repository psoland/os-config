# nix build --impure --no-link --file tests/packages/deepseek.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  package = pkgs.callPackage ../../packages/deepseek-harness.nix {
    src = flake.inputs.deepseek-harness;
  };
in
pkgs.runCommand "deepseek-harness-smoke-check" { } ''
  export HOME="$TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config"
  export XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state"
  mkdir -p "$HOME"
  ${package}/bin/dsh --version | grep -F '${package.version}'
  ${package}/bin/dsh --help >/dev/null
  touch "$out"
''
