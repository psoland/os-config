{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.antigravity;
  jsonFormat = pkgs.formats.json { };

  skillsRoot = ../../../config/agents/skills;
  commandsRoot = ../../../config/agents/commands;

  skillDirNames = builtins.attrNames (
    lib.filterAttrs (_name: type: type == "directory") (builtins.readDir skillsRoot)
  );

  prefixExcludedSkills = builtins.filter (
    name: lib.any (prefix: lib.hasPrefix prefix name) cfg.excludedSkillPrefixes
  ) skillDirNames;

  # Antigravity skills.json matches exact folder names (no wildcards),
  # so expand prefixes into explicit skill names at evaluation time.
  resolvedExcludedSkills = lib.unique (
    lib.sort builtins.lessThan (cfg.excludedSkills ++ prefixExcludedSkills)
  );

  commandSkills =
    pkgs.runCommand "antigravity-command-skills" { nativeBuildInputs = [ pkgs.python3 ]; } ''
      python3 - ${commandsRoot} "$out" <<'PY'
      import pathlib
      import re
      import sys

      src_dir = pathlib.Path(sys.argv[1])
      out_dir = pathlib.Path(sys.argv[2])
      out_dir.mkdir(parents=True, exist_ok=True)

      for path in sorted(src_dir.glob("*.md")):
          name = path.stem
          raw = path.read_text(encoding="utf-8")
          match = re.match(r"^---\r?\n(.*?)\r?\n---\r?\n?(.*)$", raw, re.DOTALL)
          if match:
              fm, body = match.group(1), match.group(2)
              if not re.search(r"(?m)^name\s*:", fm):
                  fm = f"name: {name}\n{fm}"
              if not re.search(r"(?m)^description\s*:", fm):
                  fm = f"{fm}\ndescription: Run the {name} command."
              content = f"---\n{fm}\n---\n{body}"
          else:
              content = f"---\nname: {name}\ndescription: Run the {name} command.\n---\n\n{raw}"

          skill_dir = out_dir / name
          skill_dir.mkdir(parents=True, exist_ok=True)
          (skill_dir / "SKILL.md").write_text(content, encoding="utf-8")
      PY
    '';

  skillsManifest = jsonFormat.generate "antigravity-skills.json" {
    entries = [
      {
        # Antigravity does not expand `~` in skills.json, so emit an absolute path.
        path = "${config.home.homeDirectory}/.agents/skills";
        exclude = resolvedExcludedSkills;
      }
      {
        path = "${commandSkills}";
        exclude = lib.unique (lib.sort builtins.lessThan cfg.excludedCommands);
      }
    ];
  };
in
{
  options.programs.antigravity = {
    excludedSkills = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "agent-routing"
        # Use the command-generated `bro` skill from config/agents/commands/bro.md instead of pstack's copy.
        "bro"
        "setup-pstack"
        "swarm"
      ];
      description = "Exact skill directory names from config/agents/skills to exclude in Antigravity.";
    };

    excludedSkillPrefixes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "poteto-"
        "principle-"
      ];
      description = "Skill name prefixes from config/agents/skills to expand and exclude in Antigravity.";
    };

    excludedCommands = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "comments"
        "hunk"
        "kommentarer"
      ];
      description = "Command names (without .md) from config/agents/commands to exclude from generated Antigravity skills.";
    };
  };

  config = {
    home.packages = [ pkgs.antigravity-cli ];

    home.file.".gemini/config/AGENTS.md".source = ../../../config/agents/AGENTS.md;
    home.file.".gemini/config/skills.json".source = skillsManifest;
  };
}
