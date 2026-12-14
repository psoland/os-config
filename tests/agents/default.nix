# Run without activating Home Manager:
# nix build --impure --no-link --file tests/agents/default.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  spark = flake.homeConfigurations.spark.config;
in
pkgs.runCommand "agents-config-check" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  python3 - <<'PY'
  import json
  import pathlib
  import re

  manifest = json.loads(pathlib.Path("${
    spark.home.file.".gemini/config/skills.json".source
  }").read_text())
  entries = manifest["entries"]
  assert entries, "skills.json entries should not be empty"

  for entry in entries:
      path = entry["path"]
      assert path.startswith("/") and not path.startswith("~"), f"path must be absolute: {path}"
      for item in entry.get("exclude", []):
          assert "*" not in item, f"wildcards are unsupported in skills.json: {item}"

  cmd_dir = pathlib.Path(entries[-1]["path"])
  assert cmd_dir.is_dir(), f"generated command skills dir missing: {cmd_dir}"
  generated = sorted(p.name for p in cmd_dir.iterdir() if p.is_dir())
  assert generated, "expected generated command skills"
  for name in generated:
      skill_md = (cmd_dir / name / "SKILL.md").read_text()
      match = re.match(r"^---\n(.*?)\n---\n", skill_md, re.DOTALL)
      assert match, f"{name}: missing YAML frontmatter"
      fm = match.group(1)
      assert f"name: {name}" in fm, f"{name}: missing name in frontmatter"
      assert "description:" in fm, f"{name}: missing description in frontmatter"
  PY
  touch "$out"
''
