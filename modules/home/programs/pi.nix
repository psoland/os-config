{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.pi-coding-agent;
in
{
  imports = [ ./pi-subagents.nix ];

  config = lib.mkIf cfg.enable {
    programs.pi-coding-agent = {
      context = ../../../config/agents/AGENTS.md;
      keybindings = builtins.fromJSON (builtins.readFile ../../../config/pi/keybindings.json);
      subagents.enable = lib.mkDefault true;
    };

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
