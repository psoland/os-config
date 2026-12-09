{
  config,
  lib,
  pkgs,
  ...
}:

let
  browse = pkgs.callPackage ../../../packages/browse.nix { };
  mcpCommand = config.programs.browse.mcpCommand;
  commandList =
    if mcpCommand != null then
      mcpCommand
    else
      [
        "${browse}/bin/browse"
        "mcp"
      ];
in
{
  options.programs.browse.mcpCommand = lib.mkOption {
    type = lib.types.nullOr (lib.types.listOf lib.types.str);
    default = null;
    description = "Command to start Browse MCP via another host. When null, install and use the local Browse package.";
  };

  config = {
    home.packages = lib.optional (mcpCommand == null) browse;

    programs.agentMcp.servers.browse = {
      command = builtins.head commandList;
      args = builtins.tail commandList;
    };
  };
}
