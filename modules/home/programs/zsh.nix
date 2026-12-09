{ ... }:

{

  # Zsh setup
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    # Natively configure history exactly like OMZ did
    history = {
      size = 10000;
      save = 10000;
      path = "$HOME/.zsh_history";
      ignoreDups = true;
      share = true;
    };

    shellAliases = {
      ll = "eza -la --icons";
      cx = "claude --dangerously-skip-permissions";
      agy = "agy --dangerously-skip-permissions";

      # Nix flakes
      init-flake = "nix flake init -t path:$HOME/.dotfiles#devshell";
      init-flake-py = "nix flake init -t path:$HOME/.dotfiles#python";
      init-flake-ts = "nix flake init -t path:$HOME/.dotfiles#typescript";

      # Devenv
      init-devenv = "nix flake init -t path:$HOME/.dotfiles#devenv && devenv allow";
      init-devenv-py = "nix flake init -t path:$HOME/.dotfiles#devenv-python && devenv allow";
      init-devenv-ts = "nix flake init -t path:$HOME/.dotfiles#devenv-typescript && devenv allow";
      init-devenv-tf = "nix flake init -t path:$HOME/.dotfiles#devenv-terraform && devenv allow";

      # Neovim in current folder
      v = "nvim";

      # Lazydocker
      d = "lazydocker";
      g = "lazygit";

      # Hunk
      hd = "hunk diff";
      hdm = "hunk diff main";
      hds = "hunk diff --staged";

      # Zsh
      zs = "source ~/.zshrc";

      oc-serve = "opencode serve --port 4091";
      oc = "opencode";

      zombiehunt = "ps -eo pid,ppid,stat,cmd,user | awk '\$3~\"Z\"' | awk '\$5~\"$USER\"'";

      # Tmux
      t = "tmux a || tmux new";
      tn = "tmux";
      tl = "tmux ls";
      tpwd = "tmux display-message -p 'window=#{window_id} pane=#{pane_id}'";

      # Git
      gco = "git checkout";
      gb = "git branch";
      gs = "git status";
      gpl = "git pull";
      gps = "git push";
      gpf = "git push --force";
      gbl = "git branch --list";
      gd = "git diff";
      ga = "git add .";
      gc = "git commit -m";
      gbd = "git branch -D";
      gca = "git commit --amend --no-edit";
      grc = "git rebase --continue";
      gra = "git rebase --abort";
      grr = "git restore . && git clean -fd";

    };

    # Injecting extra configs
    initContent = ''
      if [[ -x /usr/local/bin/tailscale ]]; then
        alias tailscale='/usr/local/bin/tailscale'
      elif [[ -x /Applications/Tailscale.app/Contents/MacOS/Tailscale ]]; then
        alias tailscale='TAILSCALE_BE_CLI=1 /Applications/Tailscale.app/Contents/MacOS/Tailscale'
      fi

      source ${./zsh_functions.sh}
      source ${./zsh_devenv.sh}
      source ${./zsh_wt.sh}

      # Resolve project names such as knowit and mujo with `cd <name>`.
      cdpath=("$HOME/workspace/github")

      # In zsh, IGNOREEOF env var is ignored; use shell option instead
      setopt IGNORE_EOF

      # Let tmux/Herdr use Ctrl+S as prefix (disable XON/XOFF flow control)
      stty -ixon

      # Word navigation: opt+arrow (works locally and over SSH)
      # xterm-style sequences (\e[1;3C/D) and meta/emacs-style (\ef/\eb)
      bindkey '\e[1;3C' forward-word   # alt+right (xterm)
      bindkey '\e[1;3D' backward-word  # alt+left  (xterm)
      bindkey '\ef'     forward-word   # alt+right (meta/emacs)
      bindkey '\eb'     backward-word  # alt+left  (meta/emacs)

      # Word deletion: opt+backspace and opt+delete
      bindkey '\e^?'    backward-kill-word  # alt+backspace
      bindkey '\e[3;3~' kill-word           # alt+delete (xterm)
      bindkey '\ed'     kill-word           # alt+delete (meta/emacs)

      # Home/End behavior when terminal maps Cmd+Arrows to Ctrl+A/Ctrl+E
      bindkey '^A' beginning-of-line
      bindkey '^E' end-of-line
      bindkey -M viins '^A' beginning-of-line
      bindkey -M viins '^E' end-of-line

      # Ctrl+D: accept zsh-autosuggestions instead of EOF/listing
      bindkey '^D' autosuggest-accept

      # Temporarily disable SSH auto-attach while testing herdr.
      # if command -v tmux >/dev/null 2>&1; then
      #   if [[ -n "$SSH_CONNECTION" && -z "$TMUX" && -z "$VSCODE_IPC_HOOK_CLI" && "''${HERDR_ENV:-}" != 1 ]]; then
      #     tmux attach || tmux new
      #   fi
      # fi
    '';

    profileExtra = ''
      # Homebrew (Apple Silicon)
      if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
      fi
      # Homebrew (Intel) - harmless on Apple Silicon if not present
      if [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
      fi
    '';

  };

}
