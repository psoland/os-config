{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.clef;
  baseUrl = builtins.toJSON cfg.baseUrl;
in
{
  options.dotfiles.clef = {
    enable = lib.mkEnableOption "Clef Flash in Pi and OpenCode Code Mode";
    baseUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://clef.mujo.no/v1";
      description = "System One base URL, including /v1.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Resolve the System One implementation from the installed Pi package,
    # since the extension loader cannot resolve this subpath from a Nix symlink.
    home.file.".pi/agent/extensions/clef.ts".source = pkgs.replaceVars ../../../config/clef/pi.ts {
      inherit baseUrl;
      systemOneModule = builtins.toJSON "${pkgs.pi-coding-agent}/lib/node_modules/pi-monorepo/node_modules/@earendil-works/pi-ai/dist/api/typesafe-system-one.js";
    };
    xdg.configFile."opencode/plugins/clef-spark.js".source =
      pkgs.replaceVars ../../../config/clef/opencode.js { inherit baseUrl; };
  };
}
