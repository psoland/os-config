{ ... }:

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

  home.stateVersion = "25.11";
}
