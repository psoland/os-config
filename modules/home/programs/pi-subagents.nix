{
  config,
  lib,
  pkgs,
  ...
}:
let
  pi = config.programs.pi-coding-agent;
  cfg = pi.subagents;
  json = pkgs.formats.json { };
  upstream = "${cfg.package}/lib/node_modules/pi-subagents";
  settings = json.generate "pi-subagents-settings.json" cfg.settings;
  settingsPath = "${pi.configDir}/extensions/subagent/config.json";
in
{
  options.programs.pi-coding-agent.subagents = {
    enable = lib.mkEnableOption "the upstream pi-subagents extension managed by Home Manager";
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../../../packages/pi-subagents.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ../../../packages/pi-subagents.nix { }";
      description = "Package providing pi-subagents under lib/node_modules/pi-subagents.";
    };
    settings = lib.mkOption {
      type = lib.types.attrsOf json.type;
      default = { };
      description = ''
        Values managed in pi-subagents' user config.json. Declared values take
        precedence on activation. Other settings and runtime state remain writable.
      '';
    };
  };

  config = lib.mkIf (pi.enable && cfg.enable) {
    programs.pi-coding-agent.subagents.settings = {
      asyncByDefault = lib.mkDefault false;
      missions.enabled = lib.mkDefault false;
      scheduledRuns.enabled = lib.mkDefault false;
      globalConcurrencyLimit = lib.mkDefault 3;
      maxSubagentSpawnsPerRun = lib.mkDefault 8;
      maxSubagentSpawnsPerSession = lib.mkDefault 32;
    };

    # Use the published extension and its resources directly; Pi itself does not
    # need a package declaration in its mutable settings.json or an npm install.
    home.file."${pi.configDir}/extensions/pi-subagents.ts".text = ''
      import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
      import subagents from "${upstream}/bundle/index.js";

      export default function (pi: ExtensionAPI) {
        subagents(pi);
        pi.on("resources_discover", () => ({
          skillPaths: ["${upstream}/skills"],
          promptPaths: ["${upstream}/prompts"],
        }));
      }
    '';

    # Link individual definitions without replacing the user's agents directory.
    home.file."${pi.configDir}/agents" = {
      source = ../../../config/pi/agents;
      recursive = true;
    };

    home.activation.piSubagentsSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] (
      lib.hm.generators.mkImpureConfigMerger {
        inherit pkgs;
        format = "json";
        empty = "{}";
        mode = "600";
        path = settingsPath;
        staticSettings = settings;
        jqOperation = ''
          if ($dynamic | type) == "object" then $dynamic * $static
          else error("expected a JSON object") end
        '';
      }
    );
  };
}
