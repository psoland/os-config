# Shared Home Manager profile.
{
  pkgs,
  lib,
  inputs,
  ...
}:

let
  open-computer-use = pkgs.callPackage ../../packages/open-computer-use.nix { };
  knowit-pdf = pkgs.callPackage ../../packages/knowit-pdf.nix { };
  markdown-pdf = pkgs.callPackage ../../packages/markdown-pdf.nix { };
  plannotator-tui = pkgs.callPackage ../../packages/plannotator-tui.nix { };
  deepseek-harness = pkgs.callPackage ../../packages/deepseek-harness.nix {
    src = inputs.deepseek-harness;
  };
  varlock = pkgs.runCommand "varlock-1.25.0" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
    mkdir -p "$out/lib/varlock" "$out/bin"
    tar -xzf ${
      pkgs.fetchurl {
        url = "https://registry.npmjs.org/varlock/-/varlock-1.25.0.tgz";
        hash = "sha256-ysUahWu3E05Riot2bOMNUmA1yqIntW6jzIB+qMxDBcc=";
      }
    } -C "$out/lib/varlock" --strip-components=1
    makeWrapper ${pkgs.nodejs}/bin/node "$out/bin/varlock" --add-flags "$out/lib/varlock/bin/cli.js"
  '';
in
{

  imports = [
    ../../modules/home/programs/tmux.nix
    ../../modules/home/programs/zsh.nix
    ../../modules/home/programs/starship.nix
    ../../modules/home/programs/nvim.nix
    ../../modules/home/programs/opencode2.nix
    ../../modules/home/programs/clef.nix
    ../../modules/home/programs/agent-mcp.nix
    ../../modules/home/programs/antigravity.nix
    ../../modules/home/programs/herdr.nix
    ../../modules/home/programs/herdr-core.nix
    ../../modules/home/services/taildrop.nix
    inputs.hunk.homeManagerModules.default
  ];

  # Ghostty terminfo: ghostty itself is Linux-only in nixpkgs; on macOS the
  # Ghostty.app bundle ships its own terminfo, so we only need this on Linux.
  home.file.".terminfo" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    source = "${pkgs.ghostty.terminfo}/share/terminfo";
    # Link per file so other modules (e.g. Rex) can add entries alongside.
    recursive = true;
  };

  # Packages that should be installed in all systems
  home.packages =
    with pkgs;
    [
      devenv
      mosh
      htop
      fastfetch
      ripgrep
      fd
      jq
      lazygit
      lazydocker
      lazysql
      pgcli
      codex
      claude-code
      pi-coding-agent
      #      deepseek-harness
      open-computer-use
      knowit-pdf
      markdown-pdf
      plannotator-tui
      gh
      git-lfs
      lsof
      devpod
      cloudflared
      bitwarden-cli
      varlock
      nodejs
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      # macOS uses Apple clang from Xcode CLT.
      gcc
      xclip # Pi uses this to access the X11 clipboard.
    ]
    ++ [

      # Fetch and apply changes
      (writeShellScriptBin "syncapply" ''
        set -euo pipefail
        cd "$HOME/.dotfiles"
        git pull --rebase

        flake="''${HOME_MANAGER_FLAKE:-}"
        if [ -z "$flake" ] && [ -f "$HOME/.dotfiles/.hm-flake" ]; then
          flake="$(tr -d '\n' < "$HOME/.dotfiles/.hm-flake")"
        fi
        if [ -z "$flake" ]; then
          echo "No Home Manager target selected. Set HOME_MANAGER_FLAKE or create ~/.dotfiles/.hm-flake." >&2
          exit 1
        fi

        if [ "$(uname -s)" = "Darwin" ]; then
          case "$flake" in
            pettersoland-mac)
              nix build ".#darwinConfigurations.$flake.system"
              sudo ./result/activate
              ;;
            *)
              nix build ".#homeConfigurations.$flake.activationPackage"
              ./result/activate
              ;;
          esac
        else
          nix build ".#homeConfigurations.$flake.activationPackage"
          ./result/activate
        fi
      '')

      # Apply changes
      (writeShellScriptBin "apply" ''
        set -euo pipefail
        cd "$HOME/.dotfiles"

        git add .

        flake="''${HOME_MANAGER_FLAKE:-}"
        if [ -z "$flake" ] && [ -f "$HOME/.dotfiles/.hm-flake" ]; then
          flake="$(tr -d '\n' < "$HOME/.dotfiles/.hm-flake")"
        fi
        if [ -z "$flake" ]; then
          echo "No Home Manager target selected. Set HOME_MANAGER_FLAKE or create ~/.dotfiles/.hm-flake." >&2
          exit 1
        fi

        if [ "$(uname -s)" = "Darwin" ]; then
          case "$flake" in
            pettersoland-mac)
              nix build ".#darwinConfigurations.$flake.system"
              sudo ./result/activate
              ;;
            *)
              nix build ".#homeConfigurations.$flake.activationPackage"
              ./result/activate
              ;;
          esac
        else
          nix build ".#homeConfigurations.$flake.activationPackage"
          ./result/activate
        fi
      '')

      # Tmux developer layouts
      (writeShellScriptBin "td" (builtins.readFile ./td.sh))
      (writeShellScriptBin "tdl" (builtins.readFile ./tdl.sh))
      (writeShellScriptBin "ts" (builtins.readFile ./ts.sh))

      # Pi-coding-agent installed through npx. Keep this as a reference while
      # using the reproducible nixpkgs package above.
      # (writeShellScriptBin "pi" ''
      #   exec ${nodejs}/bin/npx -y @earendil-works/pi-coding-agent@latest "$@"
      # '')

    ];

  programs.hunk = {
    enable = true;
    package = inputs.hunk.packages.${pkgs.stdenv.hostPlatform.system}.hunk;
    enableGitIntegration = false;
    settings = {
      theme = "catppuccin-mocha";
    };
  };

  # Configs from config folder
  home.file.".claude/CLAUDE.md".source = ../../config/agents/AGENTS.md;
  home.file.".codex/AGENTS.md".source = ../../config/agents/AGENTS.md;
  home.file.".pi/agent/AGENTS.md".source = ../../config/agents/AGENTS.md;
  home.file.".agents/skills" = {
    source = ../../config/agents/skills;
    recursive = true;
  };
  home.file.".claude/skills" = {
    source = ../../config/agents/skills;
    recursive = true;
  };
  home.file.".claude/commands" = {
    source = ../../config/agents/commands;
    recursive = true;
  };
  home.file.".codex/prompts" = {
    source = ../../config/agents/commands;
    recursive = true;
  };
  home.file.".pi/agent/prompts" = {
    source = ../../config/agents/commands;
    recursive = true;
  };
  xdg.configFile."lazygit/config.yml".source = ../../config/lazygit/config.yml;
  xdg.configFile."opencode/AGENTS.md".source = ../../config/agents/AGENTS.md;
  xdg.configFile."opencode/tui.json".source = ../../config/opencode/tui.json;
  xdg.configFile."opencode/commands" = {
    source = ../../config/agents/commands;
    recursive = true;
  };
  xdg.configFile."opencode/tui-plugins/worktree-session-picker.js".source =
    ../../config/opencode/tui-plugins/worktree-session-picker.js;

  # Other configs
  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;

    config = {
      global = {
        hide_env_diff = true;
      };
    };
  };

  # Hiding logs in direnv
  home.sessionVariables = {
    DIRENV_LOG_FORMAT = "";
  };

  # Git setup
  programs.git = {
    enable = true;
    settings = {
      user.name = "Petter Søland";
      user.email = "petter.soland@gmail.com";
      init.defaultBranch = "main";
      pull.rebase = true;
      push.default = "current";
      push.autoSetupRemote = true;
      credential.helper = "!${pkgs.gh}/bin/gh auth git-credential";

    };
    lfs.enable = true;
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.eza = {
    enable = true;
    enableZshIntegration = true;
    icons = "auto";
  };

  # Home Manager needs to be able to update itself
  programs.home-manager.enable = true;
}
