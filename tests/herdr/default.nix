# nix build --impure --no-link --file tests/herdr/default.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  home = flake.homeConfigurations.spark.config;
  python = pkgs.python3.withPackages (ps: [ ps.tomlkit ]);
  source = ../..;
in
assert home.home.file.".claude/hooks/herdr-agent-state.sh".executable;
assert home.home.file.".codex/herdr-agent-state.sh".executable;
assert home.home.activation.herdrAdoptIntegrations.after == [ "writeBoundary" ];
assert home.home.activation.herdrAdoptIntegrations.before == [ "linkGeneration" ];
pkgs.runCommand "herdr-dotfiles-check"
  {
    nativeBuildInputs = [
      python
      pkgs.nodejs
    ];
  }
  ''
    export PYTHONDONTWRITEBYTECODE=1
    python ${source}/tests/herdr/test_integrations.py
    node --test ${source}/tests/opencode/herdr-agent.test.mjs
    python - <<'PY'
    import tomlkit
    from pathlib import Path
    tomlkit.parse(Path("${source}/config/herdr/config.toml").read_text())
    PY
    touch "$out"
  ''
