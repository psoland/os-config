# nix build --impure --no-link --file tests/agents/model-limits.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  agentDir = "/dotfiles-pi-model-test";
  hm =
    (flake.inputs.home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        ../../modules/home/programs/pi.nix
        ../../modules/home/programs/agent-mcp.nix
        {
          home = {
            username = "pi-test";
            homeDirectory = if pkgs.stdenv.hostPlatform.isDarwin then "/Users/pi-test" else "/home/pi-test";
            stateVersion = "25.11";
          };
          programs.pi-coding-agent = {
            enable = true;
            configDir = agentDir;
            subagents.enable = false;
          };
        }
      ];
    }).config;
  activation = pkgs.writeText "test-pi-model-activation.sh" ''
    set -euo pipefail
    errorEcho() { printf '%s\n' "$*" >&2; }
    ${hm.home.activation.piModelOverrides.data}
  '';
in
pkgs.runCommand "agent-model-limits-check" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  python3 - <<'PY'
  import json
  from pathlib import Path
  import subprocess

  source = json.loads(Path("${../../config/agents/chatgpt-models.json}").read_text())
  opencode = json.loads(Path("${hm.xdg.configFile."opencode/opencode.json".source}").read_text())
  agent = Path("agent").resolve()
  target = agent / "models.json"
  script = Path("${activation}").read_text().replace("${agentDir}", str(agent))

  # Install on a fresh profile, then reapply with local providers and metadata.
  subprocess.run(["bash", "-c", script], check=True)
  pi = json.loads(target.read_text())
  overrides = pi["providers"]["openai"]["modelOverrides"]
  fixture = next(iter(source["models"]))
  local = {"baseUrl": "http://127.0.0.1:1234/v1", "models": [{"id": "local-model"}]}
  pi["providers"]["local"] = local
  overrides[fixture] = {"contextWindow": 1, "name": "Local display name"}
  target.write_text(json.dumps(pi))
  subprocess.run(["bash", "-c", script], check=True)
  pi = json.loads(target.read_text())
  assert pi["providers"]["local"] == local
  overrides = pi["providers"]["openai"]["modelOverrides"]
  assert overrides[fixture]["name"] == "Local display name"

  for model, variants in source["models"].items():
      context = overrides[model]["contextWindow"]
      assert context == source["contextWindow"]
      for model_id in [model, *variants]:
          limit = opencode["providers"]["openai"]["models"][model_id]["limit"]
          assert limit["context"] == context
          assert 0 < limit["input"] == context - limit["output"]

  target.write_text("broken JSON")
  assert subprocess.run(["bash", "-c", script], capture_output=True).returncode != 0
  assert target.read_text() == "broken JSON"
  PY
  touch "$out"
''
