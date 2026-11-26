{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  plannotator = pkgs.callPackage ../../../packages/plannotator-tui.nix { };
  typst = pkgs.callPackage ../../../packages/rex-typst.nix { };
  annotate = pkgs.runCommand "rex-annotate-${plannotator.version}.lua" { } ''
    ${lib.getExe plannotator} rex install --print > "$out"
  '';
in
{
  imports = [ inputs.rex.homeModules.default ];

  programs.rex = {
    enable = true;
    # macOS keeps the downloaded app and its own server/CLI. Spark overrides
    # this in rex.nix; configuration does not require a Nix-installed Rex.
    package = lib.mkDefault null;
    sshGuard = false;
  };

  home.packages = [ typst ];
  xdg.configFile = {
    "rex/shared.lua".source = ../../../config/rex/shared.lua;
    "rex/rex-typst.lua".source = "${typst}/share/rex/rex-typst.lua";
    "rex/plannotator/annotate.lua".source = annotate;
    "rex/dotfiles-paths.lua".text = ''
      return {
        typst = "${lib.getExe typst}",
      }
    '';
  };
  # No forced links or adoption hooks: existing files must be migrated manually.
}
