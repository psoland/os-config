{
  config,
  lib,
  pkgs,
  ...
}:

let
  browse = pkgs.callPackage ../../../packages/browse.nix { };
  mcpCommand = config.programs.browse.mcpCommand;
  python = pkgs.python3.withPackages (ps: [ ps.json5 ]);
  server = pkgs.writeText "browse-mcp.json" (
    builtins.toJSON {
      type = "local";
      command =
        if mcpCommand != null then
          mcpCommand
        else
          [
            "${browse}/bin/browse"
            "mcp"
          ];
    }
  );
in
{
  options.programs.browse.mcpCommand = lib.mkOption {
    type = lib.types.nullOr (lib.types.listOf lib.types.str);
    default = null;
    description = "Command to start Browse MCP via another host. When null, install and use the local Browse package.";
  };

  config = {
    home.packages = lib.optional (mcpCommand == null) browse;

    # Parse the shared JSONC config at build time to add the host's Browse entry.
    xdg.configFile."opencode/opencode.json".source = lib.mkForce (
      pkgs.runCommand "opencode-with-browse.json" { nativeBuildInputs = [ python ]; } ''
        python - ${../../../config/opencode/opencode.json} ${server} "$out" <<'PY'
        import json
        import sys
        import json5

        with open(sys.argv[1]) as source:
            config = json5.load(source)
        with open(sys.argv[2]) as source:
            server = json.load(source)
        config.setdefault("mcp", {}).setdefault("servers", {})["browse"] = server
        with open(sys.argv[3], "w") as output:
            json.dump(config, output, indent=2)
            output.write("\n")
        PY
      ''
    );
  };
}
