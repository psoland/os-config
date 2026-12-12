{ pkgs, ... }:

{

  home.packages = [
    (pkgs.writeShellApplication {
      name = "mindmeld-install";
      runtimeInputs = with pkgs; [
        gh
        coreutils
        bash
      ];
      text = builtins.readFile ./install-mindmeld.sh;
    })
  ];

  programs.zsh.shellAliases = {
    ts-reauth = "/Applications/Tailscale.app/Contents/MacOS/Tailscale up --force-reauth";
  };

  imports = [
    ../../profiles/home/common.nix
    ../../modules/home/programs/browse.nix
    ../../modules/home/programs/ghostty.nix
    ../../modules/home/programs/rangr.nix
    ../../modules/home/programs/rex-config.nix
  ];

  programs.browse.mcpCommand = [
    "ssh"
    "-o"
    "BatchMode=yes"
    "-o"
    "HostKeyAlias=spark"
    "-T"
    "psoland@spark.mau-dinosaur.ts.net"
    "/home/psoland/.nix-profile/bin/browse"
    "mcp"
  ];

  programs.rex.config = ../../config/rex/work-mac.lua;
  dotfiles.clef.enable = true;

  home.stateVersion = "25.11";

}
