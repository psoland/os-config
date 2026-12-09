# Run without activating Home Manager:
# nix build --impure --no-link --file tests/agents/default.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.aarch64-linux;
  spark = flake.homeConfigurations.spark.config;
  workMac = flake.darwinConfigurations.pettersoland-mac.config.home-manager.users.pettersoland;
  python = pkgs.python3;
in
assert
  builtins.readFile spark.home.file.".gemini/config/AGENTS.md".source
  == builtins.readFile ../../config/agents/AGENTS.md;
assert
  builtins.readFile workMac.home.file.".gemini/config/AGENTS.md".source
  == builtins.readFile ../../config/agents/AGENTS.md;
assert spark.programs.zsh.shellAliases.agy == "agy --dangerously-skip-permissions";
assert workMac.programs.zsh.shellAliases.agy == "agy --dangerously-skip-permissions";
# Pure-eval check for work Mac SSH-relayed Browse MCP (avoids building darwin derivations on Linux).
assert workMac.programs.agentMcp.servers.browse.command == "ssh";
assert
  workMac.programs.agentMcp.servers.browse.args
  == [
    "-o"
    "BatchMode=yes"
    "-o"
    "HostKeyAlias=spark"
    "-T"
    "psoland@spark.mau-dinosaur.ts.net"
    "/home/psoland/.nix-profile/bin/browse"
    "mcp"
  ];
pkgs.runCommand "agents-config-check" { nativeBuildInputs = [ python ]; } ''
  python3 - <<'PY'
  import json
  import pathlib
  import re

  manifest = json.loads(pathlib.Path("${spark.home.file.".gemini/config/skills.json".source}").read_text())
  entries = manifest["entries"]
  assert len(entries) == 2, f"expected 2 entries, got {len(entries)}"

  shared_entry, cmd_entry = entries
  assert shared_entry["path"] == "/home/psoland/.agents/skills"
  assert not shared_entry["path"].startswith("~")

  excluded = set(shared_entry["exclude"])
  for item in excluded:
      assert "*" not in item, f"wildcards are unsupported in skills.json: {item}"

  for must_exclude in [
      "agent-routing",
      "bro",
      "setup-pstack",
      "swarm",
      "poteto-help",
      "poteto-mode",
      "principle-fix-root-causes",
  ]:
      assert must_exclude in excluded, f"missing exclusion {must_exclude}"

  for must_keep in [
      "knowit-brand",
      "publish-mujo",
      "research-engine",
      "socratic-tutor",
      "tailnetctl",
  ]:
      assert must_keep not in excluded, f"unexpectedly excluded {must_keep}"

  cmd_dir = pathlib.Path(cmd_entry["path"])
  assert cmd_dir.is_absolute() and cmd_dir.is_dir()
  assert set(cmd_entry["exclude"]) == {"comments", "hunk", "kommentarer"}

  generated = sorted(p.name for p in cmd_dir.iterdir() if p.is_dir())
  assert generated == ["bro", "comments", "hunk", "kommentarer"]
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
