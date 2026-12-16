{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.agentMcp;
  jsonFormat = pkgs.formats.json { };
  python = pkgs.python3.withPackages (ps: [ ps.json5 ]);

  staticServers =
    (builtins.fromJSON (builtins.readFile ../../../config/agents/mcp.json)).mcpServers or { };
  piServers = (builtins.fromJSON (builtins.readFile ../../../config/agents/pi-mcp.json)).mcpServers;

  normalizeServer =
    name: server:
    let
      hasUrl = (server.url or null) != null;
      hasCommand = (server.command or null) != null;
    in
    assert lib.assertMsg (
      hasUrl != hasCommand
    ) "programs.agentMcp.servers.${name} must specify exactly one of `url` or `command`";
    if hasUrl then
      {
        inherit (server) url;
      }
      // lib.optionalAttrs ((server.headers or { }) != { }) {
        inherit (server) headers;
      }
    else
      {
        inherit (server) command;
        args = server.args or [ ];
      }
      // lib.optionalAttrs ((server.env or { }) != { }) {
        inherit (server) env;
      };

  mergedServers = lib.mapAttrs normalizeServer (staticServers // cfg.servers);

  toOpencodeServer =
    _name: server:
    if server ? url then
      {
        type = "remote";
        inherit (server) url;
      }
      // lib.optionalAttrs (server ? headers) {
        inherit (server) headers;
      }
    else
      {
        type = "local";
        command = [ server.command ] ++ server.args;
      }
      // lib.optionalAttrs (server ? env) {
        environment = server.env;
      };

  standardMcpFile = jsonFormat.generate "agent-mcp.json" {
    mcpServers = mergedServers;
  };

  piMcpFile = jsonFormat.generate "pi-mcp.json" {
    mcpServers = mergedServers // piServers;
  };

  opencodeMcpFile = jsonFormat.generate "opencode-mcp-servers.json" (
    lib.mapAttrs toOpencodeServer mergedServers
  );

  chatgptModels = ../../../config/agents/chatgpt-models.json;
  opencodeConfigFile = pkgs.runCommand "opencode.json" { nativeBuildInputs = [ python ]; } ''
    python - ${../../../config/opencode/opencode.json} ${opencodeMcpFile} ${chatgptModels} "$out" <<'PY'
    import json
    import sys
    import json5

    with open(sys.argv[1]) as source:
        config = json5.load(source)
    with open(sys.argv[2]) as source:
        servers = json.load(source)

    config["mcp"] = {"servers": servers}

    with open(sys.argv[3]) as source:
        chatgpt = json.load(source)
    context = chatgpt["contextWindow"]
    output = chatgpt["maxOutputTokens"]
    models = config.setdefault("providers", {}).setdefault("openai", {}).setdefault("models", {})
    for model, variants in chatgpt["models"].items():
        for model_id in [model, *variants]:
            # Leave room for the full output budget within the subscription window.
            models.setdefault(model_id, {})["limit"] = {
                "context": context, "input": context - output, "output": output,
            }

    with open(sys.argv[4], "w") as output:
        json.dump(config, output, indent=2)
        output.write("\n")
    PY
  '';

  serverType = lib.types.submodule {
    options = {
      url = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Remote Streamable HTTP MCP server URL.";
      };
      headers = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        description = "Optional HTTP headers for a remote MCP server.";
      };
      command = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Executable for a local stdio MCP server.";
      };
      args = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Arguments for a local stdio MCP server.";
      };
      env = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        description = "Environment variables for a local stdio MCP server.";
      };
    };
  };
in
{
  options.programs.agentMcp.servers = lib.mkOption {
    type = lib.types.attrsOf serverType;
    default = { };
    description = "Additional MCP servers merged on top of config/agents/mcp.json and rendered for OpenCode, Pi, and Antigravity.";
  };

  config = {
    home.file.".pi/agent/mcp.json".source = piMcpFile;
    home.file.".gemini/config/mcp_config.json" = {
      source = standardMcpFile;
      # Replace Antigravity's initial empty mcp_config.json on first activation.
      force = true;
    };
    xdg.configFile."opencode/opencode.json".source = opencodeConfigFile;
  };
}
