{ pkgs, ... }:

{
  imports = [
    ../../profiles/home/common.nix
    ../../modules/home/programs/browse.nix
    ../../modules/home/programs/ghostty.nix
    ../../modules/home/programs/rex.nix
    ./desktop.nix
    ./desktop-apps.nix
    ../../modules/home/services/syncthing.nix
    ../../modules/home/services/caddy.nix
    ../../modules/home/services/cloudflared.nix
    ../../modules/home/services/nix-disk-cleanup.nix
    ./services/model-serving
    ./services/tailnet
  ];

  # Rex panes don't inherit SSH markers, so Pi must explicitly emit OSC 52.
  home.sessionVariables.PI_CLIPBOARD_OSC52 = "1";

  # Pi's extension loader cannot resolve package subpath exports from a Nix store
  # symlink. Use the System One transport from the Pi package installed by common.nix.
  home.file.".pi/agent/extensions/clef.ts".source = pkgs.replaceVars ../../config/clef/pi.ts {
    systemOneModule = "${pkgs.pi-coding-agent}/lib/node_modules/pi-monorepo/node_modules/@earendil-works/pi-ai/dist/api/typesafe-system-one.js";
  };
  xdg.configFile."opencode/plugins/clef-spark.js".source = ../../config/clef/opencode.js;

  home.stateVersion = "25.11";
}
