{
  pkgs,
  lib,
  config,
  ...
}:

{
  home.packages = [
    # Temporary pin for 2.5.1; revert once NixOS/nixpkgs#602310 hits nixpkgs-unstable.
    (pkgs.callPackage ../../../packages/opencode.nix { })
  ];

  # Keep entrypoints and helpers in one store tree so relative imports also
  # resolve correctly when the loader follows Home Manager's symlinks.
  xdg.configFile."opencode/plugins" = {
    source = ../../../config/opencode/plugins;
    recursive = true;
  };

  # OpenCode atomically replaces cli.json when saving preferences. Install a
  # writable copy, not a symlink that only appears immutable. The repository
  # wins on every activation; close clients before activating to avoid
  # concurrent writes.
  home.activation.opencodeCliConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run mkdir -p ${lib.escapeShellArg "${config.xdg.configHome}/opencode"}
    run install -m 600 ${../../../config/opencode/cli.json} ${lib.escapeShellArg "${config.xdg.configHome}/opencode/cli.json.hm-tmp"}
    run mv -f ${lib.escapeShellArg "${config.xdg.configHome}/opencode/cli.json.hm-tmp"} ${lib.escapeShellArg "${config.xdg.configHome}/opencode/cli.json"}
  '';
}
