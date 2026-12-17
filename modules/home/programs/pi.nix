{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.pi-coding-agent;
  chatgpt = builtins.fromJSON (builtins.readFile ../../../config/agents/chatgpt-models.json);
  modelOverrides = (pkgs.formats.json { }).generate "pi-model-overrides.json" {
    providers.openai.modelOverrides = lib.mapAttrs (_: _: {
      inherit (chatgpt) contextWindow;
    }) chatgpt.models;
  };
in
{
  imports = [ ./pi-subagents.nix ];

  config = lib.mkIf cfg.enable {
    programs.pi-coding-agent = {
      context = ../../../config/agents/AGENTS.md;
      keybindings = builtins.fromJSON (builtins.readFile ../../../config/pi/keybindings.json);
      settings = builtins.fromJSON (builtins.readFile ../../../config/pi/settings.json);
      mutableSettings = true;
      subagents.enable = lib.mkDefault true;
    };

    # Keep local endpoints and model metadata alongside the managed context limits.
    # Home Manager's models option instead owns the whole file when set.
    home.activation.piModelOverrides = lib.mkIf (cfg.models == { }) (
      lib.hm.dag.entryAfter [ "linkGeneration" ] (
        lib.hm.generators.mkImpureConfigMerger {
          inherit pkgs;
          format = "json";
          empty = "{}";
          mode = "600";
          path = "${cfg.configDir}/models.json";
          staticSettings = modelOverrides;
          jqOperation = ''
            if ($dynamic | type) == "object" then $dynamic * $static
            else error("expected a JSON object") end
          '';
        }
      )
    );

    # Pi uses xclip for clipboard access on X11.
    home.packages = lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.xclip ];

    home.file = {
      "${cfg.configDir}/extensions/command-palette.ts".source = ../../../config/pi/command-palette.ts;
      "${cfg.configDir}/prompts" = {
        source = ../../../config/agents/commands;
        recursive = true;
      };
    };
  };
}
