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
  for name in dsh-app-boot libreoffice-kit libreoffice-kit-wasm; do
    test -f "${package}/lib/deepseek-harness/node_modules/@deepseek-ai/$name/package.json"
  done
  ${package}/bin/dsh --version | grep -F '${package.version}'
  ${package}/bin/dsh --help >/dev/null
  touch "$out"
''
