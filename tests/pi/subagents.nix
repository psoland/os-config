# nix build --impure --no-link --file tests/pi/subagents.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  agentDir = "/dotfiles-pi-test-agent";
  bridge = "${agentDir}/extensions/pi-subagents.ts";
  hm =
    piOptions:
    (flake.inputs.home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        ../../modules/home/programs/pi.nix
        {
          home = {
            username = "pi-test";
            homeDirectory = if pkgs.stdenv.hostPlatform.isDarwin then "/Users/pi-test" else "/home/pi-test";
            stateVersion = "25.11";
          };
          programs.pi-coding-agent = {
            configDir = agentDir;
          }
          // piOptions;
        }
      ];
    }).config;
  enabled = hm {
    enable = true;
    # Control the test's execution mode and nested merge fixture independently of user defaults.
    subagents.settings = {
      asyncByDefault = false;
      scheduledRuns.enabled = false;
    };
  };
  optedOut = hm {
    enable = true;
    subagents.enable = false;
  };
  activation = pkgs.writeText "test-pi-subagents-activation.sh" ''
    set -euo pipefail
    errorEcho() { printf '%s\n' "$*" >&2; }
    ${enabled.home.activation.piSubagentsSettings.data}
  '';
in
assert !(builtins.hasAttr bridge (hm { enable = false; }).home.file);
assert !(builtins.hasAttr bridge optedOut.home.file);
pkgs.runCommand "pi-subagents-check"
  {
    nativeBuildInputs = [
      enabled.programs.pi-coding-agent.package
      pkgs.python3
      pkgs.git
    ];
    PI_TEST_SUBAGENTS_BRIDGE = enabled.home.file.${bridge}.source;
    PI_TEST_SUBAGENTS_ACTIVATION = activation;
    PI_TEST_SUBAGENTS_AGENT_DIR = agentDir;
  }
  ''
    mkdir -p tests/pi
    cp ${./test_command_palette.py} tests/pi/test_command_palette.py
    cp ${./test_subagents.py} tests/pi/test_subagents.py
    python3 -m unittest discover -s tests/pi -p 'test_subagents.py' -v
    touch "$out"
  ''
