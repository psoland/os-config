# Repository Guide

This repository manages multi-platform user environments and host setups with Nix flakes, Home Manager, and `nix-darwin`.

> **Note:** `config/agents/AGENTS.md` is the *global user-level* instruction file deployed to coding agents. This file is strictly for working on this dotfiles repository.

## Architecture & Layout

- `flake.nix` — Single entrypoint defining `homeConfigurations`, `darwinConfigurations`, `packages`, `templates`, `devShells`, and `formatter` across `x86_64-linux`, `aarch64-linux`, and `aarch64-darwin`.
- `profiles/home/common.nix` — Shared baseline imported by every host.
- `hosts/<host>/` — Thin per-host composition files wiring `common.nix` with opt-in modules/services, plus host-specific bootstrap and system installer scripts.
- `modules/home/{programs,services}/` — Reusable Home Manager modules.
- `modules/darwin/` — `nix-darwin` macOS system modules (Homebrew, Dock, system defaults); loaded at the `darwinConfigurations` level, not inside Home Manager.
- `packages/` — Custom Nix derivations, wrapped CLIs, pinned binary/npm packages, and system proxy bundles.
- `config/` — Non-Nix configs, scripts, editor/agent plugins, and shared agent assets consumed by Nix modules.
- `scripts/` — Repository maintenance scripts (e.g., `update-pins.py`).
- `templates/` — Project starter templates (`nix flake init`).
- `tests/` — Non-activating Nix evaluation/smoke checks and sandboxed Python/Node unit tests.

## Host Isolation & System Boundaries

- **Cross-platform guards:** Guard OS-specific packages and services with `pkgs.stdenv.hostPlatform.isLinux` / `isDarwin`.
- **Personal vs. work isolation:** `hosts/spark/work.nix` intentionally imports only `profiles/home/common.nix`. Keep personal desktop apps, model serving, and network/proxy services opt-in per host—never add them to `common.nix`.
- **macOS split:** `pettersoland-mac` uses `nix-darwin` + Home Manager; `psoland-mac` is standalone Home Manager.
- **Home Manager vs. root/system boundary:** Home Manager manages user-space config and `systemd --user` units only. Root-owned system services and bootstrap scripts (e.g., `hosts/spark/tailnet-proxy.sh`, `hosts/spark/gpu-clock-limit.sh`, `hosts/*/bootstrap.sh`) live outside Home Manager and are not updated by `apply`.

## Packages & Pinning

- **Source hierarchy:** Prefer `nixpkgs` first; use `flake.nix` inputs (with `inputs.nixpkgs.follows = "nixpkgs"`) for external flakes or source repos; use `packages/` for custom or prebuilt binary/npm packages.
- **Pinned packages:** Any pinned binary or npm package tracked in `packages/pins.json` (read via `builtins.fromJSON` in `packages/<name>.nix`) must also register a matching release fetcher in `RELEASES` inside `scripts/update-pins.py`—the updater enforces exact key parity so `update --pins` continues to work.
- **Binary wrapping:** When Nix owns a CLI, disable upstream self-updaters in the wrapper and preserve signed/native binaries (`dontStrip` / `dontFixup` where appropriate). Self-updating macOS GUI apps (such as Rangr, Mindmeld, or Rex.app) are intentionally left writable outside the Nix store, with Nix managing only config or install helpers.

## Configuration Ownership & State Boundaries

- **Agent assets (single source of truth):** Global agent instructions, skills, and commands live in `config/agents/` and are fanned out to Claude Code, Codex, Pi, OpenCode, and Antigravity (`modules/home/programs/antigravity.nix` filters skills and converts commands to skills).
- **MCP servers:** Declare shared MCP servers in `config/agents/mcp.json` (Pi-only entries in `config/agents/pi-mcp.json`) and extend them per host via `programs.agentMcp.servers` in `modules/home/programs/agent-mcp.nix`, which renders configs for OpenCode, Pi, and Antigravity together. Do not hand-edit generated MCP targets.
- **Declarative vs. mutable files:**
  - Default to Nix-store symlinks via `home.file` / `xdg.configFile`.
  - When a tool mutates its own config, use an out-of-store symlink (`mkOutOfStoreSymlink`, e.g., `modules/home/programs/nvim.nix`) or an activation script that installs a writable copy or merges declarative hooks (e.g., `opencode.nix`, `herdr.nix`).
  - Keep secrets and host-local runtime state (API tokens, vLLM `models.json`/registry, app pairings) outside the repository and unmanaged.
- **Composable module options:** Wire cross-module behavior through repo options (`dotfiles.*` and `programs.*`, such as `dotfiles.caddy.configText`, `dotfiles.tailscaleServe.routes`, `dotfiles.clef`, `programs.agentMcp.servers`) rather than duplicating files or listeners.

## Testing Guidelines

Keep tests focused on catching real breakage without creating friction when extending hosts or tweaking preferences:

- **Test behavior and invariants:** Add tests for non-trivial logic, root/system scripts, live config-mutation hooks, and genuine package/config smoke checks (e.g., binary execution, cross-platform ELF/Mach-O headers, syntax/schema validation such as TOML parsing or YAML frontmatter).
- **Do not mirror personal config:** Never assert specific models, themes, keybindings, aliases, hardcoded skill/command lists, full-file snapshots of unrelated settings (e.g., all MCP servers), or hardcoded pinned versions that already live in `packages/pins.json` / `flake.lock`.
- **Do not assert host exclusivity:** Never maintain hardcoded lists of hosts that must or must not include a package or module. Adding a package to another machine should not require updating tests; when validating a module across hosts, filter dynamically (e.g., hosts with `programs.<name>.enable`).
- **Delete obsolete tests:** Remove tests for retired custom packages or one-off migrations (e.g., once a package moves to `nixpkgs`).

## Workflow, Formatting & Verification

- **Git tracking:** Nix flake evaluation only sees git-tracked files (stage new files before running flake builds; tests using `path:` read the working tree).
- **Formatting:** Format Nix changes with `nix fmt .` (`nixfmt-tree`). General Nix flake patterns live in `.agents/skills/nix-best-practices/SKILL.md`.
- **Do not activate by default:** Never run `apply`, activate Home Manager/`nix-darwin`, or run `sudo` host installers unless explicitly asked.
- **Validation:**
  - Run relevant Nix checks without activating via `nix build --impure --no-link --file tests/<area>/<test>.nix`.
  - Run sandboxed unit tests for changed scripts/plugins (`python3 -m unittest ...` under `tests/`, `node --test tests/opencode/*.test.mjs`).
  - When changing `profiles/home/common.nix` or shared modules, verify that all configured targets (`homeConfigurations` and `darwinConfigurations`) evaluate cleanly, not just the current host.
