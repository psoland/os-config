# Run without activating Home Manager or starting a relay:
# nix build --impure --no-link --file tests/spark/browse.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.aarch64-linux;
  inherit (pkgs) lib;
  spark = flake.homeConfigurations.spark.config;
  browse = lib.findFirst (p: (p.pname or "") == "browse") null spark.home.packages;
in
assert browse != null;
pkgs.runCommand "browse-spark-check" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  export HOME="$TMPDIR/home"
  mkdir -p "$HOME"
  python - <<'PY'
  import json
  import subprocess
  from pathlib import Path

  opencode_cfg = json.loads(Path("${
    spark.xdg.configFile."opencode/opencode.json".source
  }").read_text())
  assert opencode_cfg["mcp"]["servers"]["browse"] == {
      "type": "local",
      "command": ["${browse}/bin/browse", "mcp"],
  }

  expected_std = {"command": "${browse}/bin/browse", "args": ["mcp"]}
  for label, path in [
      ("antigravity", "${spark.home.file.".gemini/config/mcp_config.json".source}"),
      ("pi", "${spark.home.file.".pi/agent/mcp.json".source}"),
  ]:
      cfg = json.loads(Path(path).read_text())
      assert cfg["mcpServers"]["browse"] == expected_std, f"{label} browse MCP mismatch"

  assert subprocess.check_output(
      ["${browse}/bin/browse", "--version"], text=True
  ).strip() == "${browse.version}"
  wrapper = Path("${browse}/bin/browse").read_text()
  assert "export OPENCODE_BROWSER_AUTO_UPDATE='off'" in wrapper
  assert "${lib.getBin pkgs.ffmpeg}/bin" in wrapper
  PY
  touch "$out"
''
