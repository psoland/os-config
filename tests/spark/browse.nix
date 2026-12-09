# Run without activating Home Manager or starting a relay:
# nix build --impure --no-link --file tests/spark/browse.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.aarch64-linux;
  inherit (pkgs) lib;
  spark = flake.homeConfigurations.spark.config;
  workSpark = flake.homeConfigurations.psoland-work-spark.config;
  base = ../../config/opencode/opencode.json;
  browse = lib.findFirst (p: (p.pname or "") == "browse") null spark.home.packages;
  otherHosts = builtins.attrValues (builtins.removeAttrs flake.homeConfigurations [ "spark" ]);
  python = pkgs.python3.withPackages (ps: [ ps.json5 ]);
in
assert browse != null;
assert lib.all (
  host:
  !(lib.any (p: (p.pname or "") == "browse") host.config.home.packages)
  && !(host.config.programs.agentMcp.servers ? browse)
) otherHosts;
pkgs.runCommand "browse-spark-check" { nativeBuildInputs = [ python ]; } ''
  export HOME="$TMPDIR/home"
  mkdir -p "$HOME"
  python - <<'PY'
  import json
  import subprocess
  from pathlib import Path
  import json5

  with open("${base}") as source:
      base_cfg = json5.load(source)

  expected_spark_oc = dict(base_cfg)
  expected_spark_oc["mcp"] = {
      "servers": {
          "executor": {
              "type": "remote",
              "url": "https://executor.sh/mujo/mcp",
          },
          "browse": {
              "type": "local",
              "command": ["${browse}/bin/browse", "mcp"],
          },
      }
  }
  with open("${spark.xdg.configFile."opencode/opencode.json".source}") as source:
      assert json.load(source) == expected_spark_oc, "Spark OpenCode config mismatch"

  expected_spark_std = {
      "mcpServers": {
          "executor": {
              "url": "https://executor.sh/mujo/mcp",
          },
          "browse": {
              "command": "${browse}/bin/browse",
              "args": ["mcp"],
          },
      }
  }
  expected_non_browse_oc = dict(base_cfg)
  expected_non_browse_oc["mcp"] = {
      "servers": {
          "executor": {
              "type": "remote",
              "url": "https://executor.sh/mujo/mcp",
          },
      }
  }
  with open("${workSpark.xdg.configFile."opencode/opencode.json".source}") as source:
      assert json.load(source) == expected_non_browse_oc, "Non-browse OpenCode config mismatch"

  expected_non_browse_std = {
      "mcpServers": {
          "executor": {
              "url": "https://executor.sh/mujo/mcp",
          },
      }
  }
  expected_tinyfish = {
      "url": "https://agent.tinyfish.ai/mcp",
      "headers": {"X-TinyFish-Access-Mode": "keyless"},
      "exposure": "direct",
  }
  for label, pi_path, antigravity_path, expected in [
      (
          "spark",
          "${spark.home.file.".pi/agent/mcp.json".source}",
          "${spark.home.file.".gemini/config/mcp_config.json".source}",
          expected_spark_std,
      ),
      (
          "work-spark",
          "${workSpark.home.file.".pi/agent/mcp.json".source}",
          "${workSpark.home.file.".gemini/config/mcp_config.json".source}",
          expected_non_browse_std,
      ),
  ]:
      with open(antigravity_path) as source:
          assert json.load(source) == expected, f"{label} Antigravity MCP config mismatch"
      with open(pi_path) as source:
          assert json.load(source) == {
              "mcpServers": {**expected["mcpServers"], "tinyfish": expected_tinyfish},
          }, f"{label} Pi MCP config mismatch"

  assert subprocess.check_output(
      ["${browse}/bin/browse", "--version"], text=True
  ).strip() == "${browse.version}"
  wrapper = Path("${browse}/bin/browse").read_text()
  assert "export OPENCODE_BROWSER_AUTO_UPDATE='off'" in wrapper
  assert "${lib.getBin pkgs.ffmpeg}/bin" in wrapper
  PY
  touch "$out"
''
