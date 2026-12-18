{
  config,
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
  rexPackage = config.programs.rex.package;
  rexCli =
    if rexPackage != null then
      lib.escapeShellArg (lib.getExe rexPackage)
    else
      ''"$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"'';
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
    "rex/lazygit.lua".source = ../../../config/rex/lazygit.lua;
    "rex/rex-typst.lua".source = "${typst}/share/rex/rex-typst.lua";
    "rex/plannotator/annotate.lua".source = annotate;
    "rex/dotfiles-paths.lua".text = ''
      return {
        lazygit = "${lib.getExe pkgs.lazygit}",
        typst = "${lib.getExe typst}",
      }
    '';
    "hunk/extensions/lazygit.ts".source = ../../../config/hunk/extensions/lazygit.ts;
  };

  home.activation.setRexTheme = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if ! run ${lib.getExe pkgs.python3} ${../../../config/rex/set-mac-theme.py} \
        ${../../../config/ghostty/catppuccin-mocha} "Catppuccin Mocha"; then
        warnEcho "Rex theme update failed; continuing activation."
      fi
    ''
  );

  home.activation.reloadRex = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    (
      # apply may be running inside a Rex session on another server.
      unset REX_SERVER REX_BLOCK REX_SESSION
      rex_cli=${rexCli}
      if [[ -x "$rex_cli" ]] &&
         "$rex_cli" --autostart=false --timeout=2s server status >/dev/null 2>&1; then
        if ! run "$rex_cli" --autostart=false config reload; then
          warnEcho "Rex config reload failed; continuing activation."
        fi
      fi
    )
  '';
  # No forced links or adoption hooks: existing files must be migrated manually.
}
