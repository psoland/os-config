# OS Config

Declarative machine setup with:
- Linux/macOS bootstrap via shell scripts
- user environment via Home Manager + flakes

## Current Scope

- Primary targets: Oracle Ubuntu VMs, personal and company Spark DGX Ubuntu hosts, a personal MacBook, and a work MacBook (Apple Silicon)
- Users configured by bootstrap: `psoland` (personal), `pettersoland` (work)
- Home Manager targets in this repo: `psoland-vm`, `psoland-vm-arm`, `spark`, `psoland-work-spark`, `psoland-mac`, and `pettersoland-mac`

Tmux's session picker also supports unobtrusive, aligned
[agent-state indicators](config/tmux/README.md), initially integrated with OpenCode V2.

Herdr's [Balanced profile and agent integrations](config/herdr/README.md) are
also managed through Home Manager, including an OpenCode V2 terminal bridge.

[Rex configuration and plugins](config/rex/README.md) are managed for personal
Spark and both Macs. macOS keeps the downloaded Rex app; dotfiles manage its Lua
configuration, Rex Annotate, and Typst preview. Follow the one-time manual
migration instructions before applying on a machine with an existing config.

[Plannotator TUI](https://github.com/plannotator/plannotator-tui) is installed on
all hosts through the shared Home Manager profile. Run `plannotator-tui plan.md`
to annotate a plan, `plannotator-tui last` to review an agent reply, or
`plannotator-tui review` to review local changes. The pinned release and platform
hashes live in `packages/pins.json`; run `update --pins` and reapply Home Manager
to upgrade. Configuration and review state remain writable in its normal XDG
directories; no agent hooks or Herdr plugins are installed.

Build it independently with `nix build .#plannotator-tui` or launch it with
`nix run .#plannotator-tui -- plan.md`. Validate the native CLI, all host profiles,
and platform artifacts with
`nix build --impure --no-link --file tests/plannotator/package.nix`.

[Herdr Core](config/herdr/core.md) is installed alongside TUI for the native
mobile app, with SSH-discoverable launchers and a shared-agent terminal workflow.

OpenCode V2 is pinned for Linux and Apple Silicon macOS. Both `opencode` and
`opencode2` run V2; the V1 package is no longer installed. Existing credentials,
configuration, and session data are retained.
Check the package and all host profiles with
`nix build --impure --no-link --file tests/opencode/package.nix`.

## Repository Layout

```
os-config/
├── flake.nix                     # Home Manager configs + template output
├── hosts/
│   ├── oracle/
│   │   ├── bootstrap.sh          # Oracle Ubuntu bootstrap (runs as root)
│   │   └── default.nix           # Host-specific HM module wiring
│   ├── spark/
│   │   ├── bootstrap.sh          # Spark DGX bootstrap (runs as root)
│   │   ├── gpu-clock-limit.sh    # Personal Spark system GPU clock cap installer/remover
│   │   ├── spark-gpu-clock-limit.service # System service template (not Home Manager)
│   │   ├── tailnet-proxy.sh      # Private tailnet HTTPS proxy installer/remover (tailnetctl in services/tailnet)
│   │   ├── personal.nix          # Personal Spark services and desktop apps
│   │   ├── work.nix              # Company Spark common profile only
│   │   └── services/             # Spark-only services
│   └── mac/
│       ├── bootstrap.sh          # macOS bootstrap (runs as your user, takes profile arg)
│       ├── personal.nix          # Personal Mac HM module wiring
│       └── work.nix              # Work Mac HM module wiring
├── modules/
│   ├── darwin/                    # Shared nix-darwin modules
│   └── home/
│       ├── programs/              # Reusable Home Manager program modules
│       └── services/              # Reusable Home Manager service modules
├── profiles/
│   └── home/
│       └── common.nix             # Shared Home Manager profile
└── templates/
    ├── devshell/                  # Generic flake devShell template
    ├── python/                    # Python flake devShell template
    ├── typescript/                # TypeScript flake devShell template
    ├── devenv/                    # Generic devenv template
    ├── devenv-python/             # Python + uv devenv template
    ├── devenv-typescript/         # TypeScript devenv template
    └── devenv-terraform/          # Terraform devenv template
```

## Bootstrap Scripts

### Linux bootstrap scripts (Oracle + Spark)

The Linux scripts run as root and follow this core flow:

1. Updates apt packages (`apt-get update && apt-get upgrade -y`)
2. Installs core tools (`ufw`, `zsh`, `git`)
3. Installs Tailscale
4. Installs Docker (official convenience script)
5. Configures `psoland` user for zsh + docker (Oracle bootstrap creates user; Spark expects it to already exist)
6. Oracle bootstrap copies `/home/ubuntu/.ssh/authorized_keys` to `/home/psoland/.ssh/` when present
7. Adds UFW allow rules for OpenSSH and mosh ports
8. Clones this repo to `/home/psoland/.dotfiles`
9. Installs Nix (Determinate Systems installer) if missing
10. Writes selected flake target to `~/.dotfiles/.hm-flake`
11. Applies Home Manager automatically for that target

Notes:
- UFW rules are added, but UFW is not enabled automatically.
- Repo path after bootstrap is `~/.dotfiles` for `psoland`.
- `tailscale up` is intentionally left as a manual final step because it requires interactive auth.

### macOS bootstrap script (Apple Silicon)

The macOS script runs as the normal user (not root) and takes a required
profile argument:

```bash
./bootstrap.sh personal    # → psoland-mac       (user: psoland)
./bootstrap.sh work        # → pettersoland-mac  (user: pettersoland)
```

The script:

1. Parses and validates the profile argument
2. Verifies macOS + Apple Silicon (`arm64`) + expected user/home for that profile
3. Ensures Xcode Command Line Tools are installed (opens installer prompt if missing)
4. Installs Homebrew (if missing)
5. Installs Nix (if missing)
6. Clones this repo to `~/.dotfiles` and writes `~/.dotfiles/.hm-flake`
7. Backs up conflicting dotfiles/configs to `~/.dotfiles-backup/<timestamp>/`
8. Builds and activates the appropriate `darwinConfiguration` via `darwin-rebuild`

Profile differences:

| Profile | Flake | User | Modules |
|---------|-------|------|---------|
| `personal` | `psoland-mac` | `psoland` | nix-darwin + `common.nix` only |
| `work` | `pettersoland-mac` | `pettersoland` | nix-darwin + `common.nix` + `darwin.nix` (Homebrew, Raycast, Outlook, dock settings) |

Notes:
- If Xcode CLT is not installed, the script triggers installation and exits; rerun it after CLT completes.
- macOS system and Homebrew management use nix-darwin. `modules/darwin/darwin.nix` is a nix-darwin module (not a Home Manager module) loaded at the `darwinConfigurations` level.

## Quick Start

Linux scripts: run as root (`sudo`).
MacBook script: run as `psoland` (non-root) on Apple Silicon.

### Oracle Ubuntu VM

```bash
curl -fsSL https://raw.githubusercontent.com/psoland/os-config/main/hosts/oracle/bootstrap.sh | sudo bash
```

### Spark DGX Ubuntu

```bash
curl -fsSL https://raw.githubusercontent.com/psoland/os-config/main/hosts/spark/bootstrap.sh | sudo bash
```

The bootstrap above is for the personal Spark. Do not run it on the company
Spark, whose system and `aiservices` account are managed separately.

#### Browse (personal Spark)

The personal `spark` profile installs a pinned ARM64 [Browse](https://github.com/anomalyco/browse)
CLI and registers its local MCP server in OpenCode. Other hosts are unchanged.
The relay starts on demand and defaults to loopback (`127.0.0.1`); no service,
firewall changes, or remote connection is needed when Chrome runs on Spark too.

After applying the profile:

1. Install Chrome if needed (`install-spark-desktop-apps` installs Chrome and ChatGPT).
2. Add the [Browse extension](https://chromewebstore.google.com/detail/mfnicocicmmlkpjnaffgihfjhdgjkdjg)
   to Chrome on Spark.
3. Run `browse pair`. In the extension's options, expand **advanced**, enter the
   printed pairing code, and connect to the local relay (normally `localhost:19988`;
   use the port printed by Browse if it selects another).
4. Run `browse status` to verify the browser connection. Check `/mcps` in OpenCode
   for the `browse` server.

Do not run the upstream installer or `browse install` to configure OpenCode:
Home Manager owns its config. Pairing keys and other runtime state stay in
Browse's private XDG directories, outside this repository. Browse controls your
signed-in browser, so enable it only for agents you trust.

The wrapper disables CLI self-updates, including for the on-demand relay. Update
the version and source hash in `packages/browse.nix`, then reapply Home Manager;
the Chrome Web Store updates the extension separately. After a CLI upgrade, when
no agent is using the browser, run `browse relay restart` and reconnect Browse
in `/mcps` if needed. FFmpeg is included on Browse's PATH for recording tools.

Validate the package, generated config, and host isolation without activating:

```bash
nix build --impure --no-link --file tests/spark/browse.nix
```

#### Personal Spark GPU clock cap

The personal Spark bootstrap installs a **2200 MHz maximum GPU clock** using
`nvidia-smi -lgc 0,2200` and enables `spark-gpu-clock-limit.service` to reapply it
at boot. This is a root-owned system service, independent of Home Manager; it
does not change the company Spark configuration or discover other machines.
The installer requires a working GB10 GPU and tests the cap before writing the
service. Lower clocks can reduce heat/power but may slow compute-heavy workloads.

On an existing personal Spark, install it without rerunning the bootstrap:

```bash
cd ~/.dotfiles
sudo bash hosts/spark/gpu-clock-limit.sh install
# Optional custom maximum (MHz):
sudo bash hosts/spark/gpu-clock-limit.sh install 2000
```

Inspect the service and current GPU clocks under load:

```bash
systemctl status spark-gpu-clock-limit.service
nvidia-smi --query-gpu=name,clocks.gr,temperature.gpu,power.draw --format=csv
```

Remove the persistent cap and restore NVIDIA default clocks (not previous custom
clock settings):

```bash
sudo bash hosts/spark/gpu-clock-limit.sh remove
```

For a local bootstrap run, use
`sudo env SPARK_GPU_CLOCK_MAX_MHZ=2000 bash hosts/spark/bootstrap.sh` to select a
different maximum, or set it to `0` to skip installation. Skipping does not remove
an existing cap. Stopping/restarting the service resets GPU clocks to defaults
before a subsequent start reapplies the cap. Home Manager switches do not update
this service; rerun the standalone installer after changing its template.

### Personal account on the company Spark

Create the Ubuntu account on the company Spark:

```bash
sudo adduser --shell /usr/bin/zsh psoland
sudo usermod --append --groups sudo,docker psoland
```

The `sudo` and `docker` groups are appropriate for this personal administrator
account. Docker access is root-equivalent and should not be granted to regular
employee accounts.

From another machine, install the public SSH key used for this account:

```bash
ssh-copy-id psoland@<company-spark-tailscale-name>
```

Log in as `psoland`, then clone and activate this repository:

```bash
git clone https://github.com/psoland/os-config.git ~/.dotfiles
printf '%s\n' psoland-work-spark >~/.dotfiles/.hm-flake
cd ~/.dotfiles
nix build .#homeConfigurations.psoland-work-spark.activationPackage
./result/activate
```

The company Spark target imports only the common Home Manager profile, including
the shared shell, development tools, and OpenCode and Codex CLIs. It does not
install Ghostty, Syncthing, or the Chrome/ChatGPT installer, and it does not
enable the OpenCode server, Tailscale Serve routes, Caddy, the Cloudflare tunnel,
code-server, or model-serving services. Those can be added later by importing
their modules from `hosts/spark/work.nix`.

### MacBook (Apple Silicon)

Run as your normal user (NOT root) on Apple Silicon. The script takes a
required profile argument and validates the user/home match.

```bash
# Personal Mac (psoland, nix-darwin + common.nix only)
curl -fsSL https://raw.githubusercontent.com/psoland/os-config/main/hosts/mac/bootstrap.sh | bash -s -- personal

# Work Mac (pettersoland, nix-darwin + common.nix + darwin.nix)
curl -fsSL https://raw.githubusercontent.com/psoland/os-config/main/hosts/mac/bootstrap.sh | bash -s -- work
```

Notes:
- The script installs nix-darwin and Home Manager together. macOS settings (Dock,
  Finder, etc.) and Homebrew casks/brews/mas are managed by nix-darwin via
  `modules/darwin/darwin.nix`.
- After bootstrap, open a new terminal so the new `~/.zshrc` and `~/.zprofile`
  are loaded.
- Homebrew stays on `PATH` via `~/.zprofile` (set from `modules/home/programs/zsh.nix`),
  so brew-installed CLIs and casks still work.

### Clone and run locally

```bash
git clone https://github.com/psoland/os-config.git
cd os-config
sudo bash hosts/oracle/bootstrap.sh
```

## After Bootstrap

### Linux hosts (Oracle/Spark)

1. Authenticate Tailscale:

```bash
sudo tailscale up
```

2. Switch to the configured user:

```bash
sudo su - psoland
```

3. Log out/in (or reboot) to pick up shell/session changes.

### MacBook

1. Open a new terminal window so the new `~/.zshrc`/`~/.zprofile` load.
2. Verify key tools resolve as expected:

```bash
which nvim tmux starship git
```

3. If dotfiles were moved, review backups in `~/.dotfiles-backup/<timestamp>/`.

#### Rangr (both Macs)

Both Mac profiles provide `rangr-install`. Applying the dotfiles only installs
this helper; it does not download, launch, or update Rangr.

```bash
gh auth login # use an account with access to the private joexbayer/rangr repository
rangr-install                       # latest release
rangr-install v0.1.11-b6dea635de      # a specific release
```

The helper resolves the release once, downloads its installer into a temporary
directory, and runs it with that same tag. This explicitly executes code from
the release, so run it only while you trust that repository. The upstream
installer verifies the app archive's SHA-256 and expected Apple Developer ID
signature, installs `/Applications/Rangr.app`, and links `~/.local/bin/rangr`
(on PATH through Home Manager). It preserves an existing `nexus.app` installation
for Rangr's own rename/migration.

The app remains writable and outside the Nix store so its built-in updater works;
GitHub credentials stay in `gh`. Nix manages the helper, not the app version,
removal, or rollback. An update that changes Rangr's server can restart panes:
prefer its in-app updater and confirmation when sessions are running. Selecting
a release tag here does not disable later in-app updates.

Settings at `~/.config/nexus/config.toml`, workspaces, runtime state, and Keychain
pairings remain unmanaged. Do not commit them or replace them with read-only
Home Manager symlinks. Remote access and pairing remain explicit actions in Rangr.

You can also install directly from this checkout before applying the profile:

```bash
bash ~/.dotfiles/hosts/mac/install-rangr.sh
```

The upstream `NEXUS_INSTALL_DIR` and `NEXUS_NO_CLI` overrides are passed through.
Apple Silicon macOS is required; Linux profiles do not include this helper.
Run the isolated wrapper tests without downloading or installing Rangr:

```bash
python3 tests/mac/rangr_install_test.py
```

#### Mindmeld (work Mac)

The work Mac profile provides `mindmeld-install`, which uses your authenticated
GitHub CLI to run the installer from `Knowit-Objectnet/mindmeld`:

```bash
gh auth login # if you are not already signed in with access to the repository
mindmeld-install
```

It installs the latest release in `/Applications/Mindmeld.app` and opens it.
Mindmeld then updates itself. Run the command again to reinstall the latest
release, or pass a different existing destination, e.g. `mindmeld-install ~/Applications`.

You can also install directly from this checkout before applying the profile:

```bash
bash ~/.dotfiles/hosts/mac/install-mindmeld.sh
```

#### Reapplying the configuration

Home Manager is already applied by bootstrap. Re-run manually only if needed:

```bash
cd ~/.dotfiles
nix build .#homeConfigurations.$(tr -d '\n' < ~/.dotfiles/.hm-flake).activationPackage
./result/activate
```

On macOS, use `darwin-rebuild` instead:

```bash
cd ~/.dotfiles
darwin-rebuild switch --flake .#$(tr -d '\n' < ~/.dotfiles/.hm-flake)
```

If `~/.dotfiles/.hm-flake` does not exist, use one of these explicitly:

```bash
# Linux
nix build .#homeConfigurations.psoland-vm.activationPackage
nix build .#homeConfigurations.psoland-vm-arm.activationPackage
nix build .#homeConfigurations.spark.activationPackage
nix build .#homeConfigurations.psoland-work-spark.activationPackage
./result/activate

# macOS
darwin-rebuild switch --flake .#psoland-mac
darwin-rebuild switch --flake .#pettersoland-mac
```

## Configurations

| Name | User | System | Type |
|------|------|--------|------|
| `psoland-vm` | `psoland` | `x86_64-linux` | Home Manager |
| `psoland-vm-arm` | `psoland` | `aarch64-linux` | Home Manager |
| `spark` | `psoland` | `aarch64-linux` | Home Manager |
| `psoland-work-spark` | `psoland` | `aarch64-linux` | Home Manager |
| `psoland-mac` | `psoland` | `aarch64-darwin` | nix-darwin |
| `pettersoland-mac` | `pettersoland` | `aarch64-darwin` | nix-darwin |

## Common Operations

### Render Markdown as a standard PDF

`pdf` converts Markdown to PDF using Pandoc's default Typst layout and
Liberation Serif, without the Knowit template or branding. It is installed
by the shared Home Manager profile (`markdown-pdf` remains an alias):

```bash
pdf path/to/notes.md                   # PDF beside the Markdown file
pdf path/to/notes.md path/to/notes.pdf # choose an output path
```

Images are resolved relative to the Markdown file or the directory where you
run the command. For one-off use without activating Home Manager, run
`nix run path:$HOME/.dotfiles#pdf -- path/to/notes.md`.

### Render Markdown with the Knowit proposal template

The shared Home Manager profile installs `knowit-pdf`, including Pandoc, Typst,
the proposal template, the approved black Knowit logo, and Arial. After applying
the Home Manager configuration, use it from any directory:

```bash
knowit-pdf path/to/proposal.md                    # PDF beside the Markdown file
knowit-pdf path/to/proposal.md path/to/output.pdf # choose an output path
```

The command reads `title`, `subtitle`, `author`, `client`, `date`, `proposal-id`,
`contact-name`, and `contact-email` from YAML front matter. Without a `logo`
field it uses the bundled logo; the original proposals' default `logo` path is
also recognized. A different `logo` path should be absolute or relative to the
Markdown file. Markdown images are resolved relative to the Markdown file,
then the invocation directory, then the bundled assets.

For one-off use without activating Home Manager, run
`nix run path:$HOME/.dotfiles#knowit-pdf -- path/to/proposal.md`.
The packaged template and logo are in `packages/knowit-pdf/`.

### Manage Tailscale Serve routes

The personal Spark and Oracle profiles manage Tailscale Serve routes. The work
Spark profile does not.

Tailscale Serve routes are declared through `dotfiles.tailscaleServe.routes`. This configuration is authoritative: reloading it resets Tailscale Serve before recreating all declared routes, so do not maintain additional routes manually.

Service modules can contribute routes with:

```nix
dotfiles.tailscaleServe.routes = [
  {
    path = "/example";
    target = "http://127.0.0.1:8080";
  }
];
```

Paths must start with `/` and must remain unique when ignoring a trailing slash. The OpenCode service reconciles the registry when it starts. To apply route changes without restarting OpenCode, activate the Home Manager configuration and then reload Serve directly:

```bash
apply
tailscale-serve-reload
```

### Clean up Nix disk usage

Oracle Home Manager configurations import `modules/home/services/nix-disk-cleanup.nix`. It installs a persistent monthly user timer that removes Home Manager generations and Nix profile history older than 30 days, then runs Nix store garbage collection. Other hosts can opt in by importing the same module from their host configuration.

Check or run the cleanup manually with:

```bash
systemctl --user list-timers nix-disk-cleanup.timer
systemctl --user start nix-disk-cleanup.service
journalctl --user -u nix-disk-cleanup.service
```

System journal cleanup is intentionally separate because it requires root privileges. Vacuum archived journal data until journal usage is below 500 MB with:

```bash
sudo journalctl --vacuum-size=500M
```

### Update flake inputs and package pins

```bash
cd ~/.dotfiles
update                      # refresh flake.lock
update nixpkgs              # refresh only one flake input
update --pins               # refresh packages/pins.json
update --pins --check       # preview available pin updates
update --pins browse        # refresh only selected pinned package(s)
git diff                    # review before applying
apply
```

`update --pins` checks stable releases of Browse, Herdr Core, Open Computer Use,
Plannotator TUI, and Varlock. It downloads, verifies against upstream digests,
and hashes every supported artifact for changed versions before writing the pin
file. Pass `--check` to preview updates without modifying `packages/pins.json`,
or pass package names to update a subset. From a shell without the `update`
function, use `python3 scripts/update-pins.py`. Flake inputs fixed to a tag or
commit and the other package pins are updated manually.

### Use project templates

Flake dev shell templates:

```bash
init-flake      # generic devShell
init-flake-py   # Python + uv devShell
init-flake-ts   # TypeScript devShell
```

Devenv templates:

```bash
init-devenv      # generic devenv
init-devenv-py   # Python + uv devenv
init-devenv-ts   # TypeScript devenv
init-devenv-tf   # Terraform devenv
```

The aliases use local templates from `path:$HOME/.dotfiles`, so template edits work before they are committed.

Equivalent direct commands:

```bash
nix flake init -t path:$HOME/.dotfiles#devshell
nix flake init -t path:$HOME/.dotfiles#python
nix flake init -t path:$HOME/.dotfiles#typescript

nix flake init -t path:$HOME/.dotfiles#devenv && devenv allow
nix flake init -t path:$HOME/.dotfiles#devenv-python && devenv allow
nix flake init -t path:$HOME/.dotfiles#devenv-typescript && devenv allow
nix flake init -t path:$HOME/.dotfiles#devenv-terraform && devenv allow
```

### sync-and-apply alias

This repo provides a `syncapply` command that:
1. goes to `~/.dotfiles`
2. pulls latest changes with rebase
3. selects target in this order: `HOME_MANAGER_FLAKE` env var -> `~/.dotfiles/.hm-flake` -> fail if still unset
4. On Linux: builds the selected Home Manager activation package and activates it
5. On macOS: runs `darwin-rebuild switch --flake .#<target>`

Usage:

```bash
syncapply
```

## Spark vLLM model serving

The default image is pinned to **v0.34.0**. Before recreating an existing
container, verify CUDA 13 driver compatibility and test the model's quantization,
tool/reasoning parsers, and generation settings. Model Runner V1 has been removed;
remove `VLLM_USE_V2_MODEL_RUNNER=0` from any host-local overrides. The default
block size changed from 16 to 64; use `extraArgs: ["--block-size", "16"]` in a
model's local JSON if it requires the old behavior. The explicit 60% GPU memory
budget is retained because this host shares its GPU with other processes.
See the [upstream upgrade notes](https://github.com/vllm-project/vllm/releases/tag/v0.34.0).
Updating dotfiles does not recreate running containers.

Spark keeps the vLLM tooling and defaults in Home Manager, while the frequently
changed model list is local to the host. Add or edit models in:

```bash
~/.config/vllm/models.json
```

The editable file only needs model-specific values:

```json
{
  "models": [
    {
      "name": "borealis",
      "model": "NbAiLab/borealis-27b"
    },
    {
      "name": "laguna",
      "model": "poolside/Laguna-S-2.1",
      "gpuMemoryUtilization": 0.8
    }
  ]
}
```

After editing, reconcile the registry and Caddy routes:

```bash
vllmctl update
vllmctl list
vllmctl start <name>
```

`vllmctl update` assigns ports to new models and preserves previous assignments
by model name. Assigned ports and other derived values live in
`~/.local/state/vllm/registry.json`; the editable JSON is not modified. Set a
`port` explicitly in the editable file only when an override is needed.

Useful commands:

```bash
vllmctl plan          # configured names/routes/ports
vllmctl update        # validate models, preserve/assign ports, and reload Caddy
vllmctl doctor        # registry, Docker, NVIDIA, port, image, and stale-container checks
vllmctl logs <name>
vllmctl recreate <name>  # apply changed settings to an existing container
```

## Spark FIM completions

FIM completions are served by a manual `systemd --user` service using `llama.cpp` on `127.0.0.1:8012`.

```bash
fim-start
fim-restart
fim-start-debug
fim-health
fim-log
fim-status
fim-stop
```

Neovim reads the completion endpoint from `~/.config/nvim-fim.lua`, generated by the Spark Home Manager config.

## Private tailnet services on Spark (`*.mujo.no`, `*.mujo.dev`)

On the personal Spark, any local app can get a trusted HTTPS URL like
`https://agents.mujo.no` that works only on your tailnet:

```bash
tailnetctl add agents 3000              # https://agents.mujo.no -> 127.0.0.1:3000
tailnetctl add bench.mujo.dev 3001      # another configured domain
tailnetctl add v2.nagori.previews.mujo.no 18491  # nested hostname
tailnetctl ls                           # URL, port, and whether it's listening
tailnetctl rm bench.mujo.dev            # remove route (warns if app is still listening)
tailnetctl rm --stop bench.mujo.dev     # remove route and stop your listener on that port
tailnetctl status                       # proxy's systemd status
```

A bare name uses the first domain in `zones` in `config/tailnet/spark.json`
(`mujo.no`). A full hostname can be any depth below a listed domain. Adding or
removing a route needs no rebuild. A new nested hostname may take a moment to
work over HTTPS while Caddy obtains its certificate.

How it works: for each domain, a wildcard DNS record points `*.<domain>` at the
Spark's Tailscale address, so every device on the tailnet resolves the names
without hosts files, and nothing outside the tailnet can connect. A system Caddy
(`mujo-tailnet-caddy.service`) listens only on `100.127.53.67:443`. Caddy uses a
wildcard certificate for first-level names and gets an individual certificate
for each registered nested hostname. Both use the Cloudflare DNS challenge
with the same token. Public certificate transparency logs can show the nested
hostnames; the applications are still reachable only on the tailnet.
`tailnetctl` uses a root-installed helper to validate and write one snippet per
service under `/etc/mujo-tailnet/routes/` and reload Caddy. The installer grants
`routeUser` in the host's tailnet JSON passwordless access to that helper only.
The helper accepts only `add` and `rm` for hostnames in the configured zones;
it generates the Caddy configuration itself and only proxies to loopback ports.
No password is needed for day-to-day route changes.

Bind apps to `127.0.0.1`. Development servers that check the `Host` header (Vite,
for example) must allow `<name>.mujo.no`. Anyone who can reach the Spark on your
tailnet can open every service, because Tailscale grants work per machine and
port, not per hostname. Add authentication in apps you don't want open to the
whole tailnet.

### One-time setup

1. **DNS:** in the Cloudflare dashboard for `mujo.no`, under **DNS → Records**,
   add an `A` record named `*` with IPv4 address `100.127.53.67`, proxy status
   **DNS only** (grey cloud), and TTL Auto. This record is managed by hand; if the
   Spark's Tailscale address changes, update it here and in
   `config/tailnet/spark.json`. Explicit records, such as names published with
   Cloudflare Tunnel, still take precedence over the wildcard.
2. **Certificate token:** in Cloudflare, go to **My Profile → API Tokens → Create
   Token** and name it `mujo-tailnet-caddy`. Create one permission policy scoped to
   the specific zones (not "Entire Account" or "All zones") with **DNS Write** and
   **Zone Read**, both under "DNS & Zones". Store the token without putting it on
   the command line:

   ```bash
   sudo install -d -m 0755 /etc/mujo-tailnet
   sudoedit /etc/mujo-tailnet/cloudflare-token   # paste; nano: Enter, then Ctrl+X
   sudo chmod 0600 /etc/mujo-tailnet/cloudflare-token
   ```

   New tokens start with `cfut_` (user) or `cfat_` (account); both work.
3. **Install `tailnetctl`:** run `apply`. It's part of the personal Spark Home
   Manager profile.
4. **Install the proxy** (also rerun after changing `packages/tailnet-proxy.nix`
   or `config/tailnet/spark.json`):

   ```bash
   cd ~/.dotfiles
   nix build 'path:.#tailnet-proxy' --out-link result-tailnet-proxy
   sudo bash hosts/spark/tailnet-proxy.sh install "$(readlink -f result-tailnet-proxy)"
   ```

   The installer checks the token's permissions, the Tailscale address, and that
   nothing (including Tailscale Serve) already uses port 443. It then enables
   `mujo-tailnet-caddy.service`. If UFW is enabled, allow the port on the tailnet
   interface only: `sudo ufw allow in on tailscale0 to any port 443 proto tcp`.

To upgrade an existing installation for passwordless or nested route management,
rerun step 4 once. Use `./result-tailnet-proxy/bin/tailnetctl` immediately, or run `apply`
to update the `tailnetctl` on your PATH.

Check it from another tailnet device with `curl https://test.mujo.no/`. It should
return the 404 "No tailnet service is configured" page over valid HTTPS. Don't
use `curl -k`, because certificate trust is part of the check.

### Adding another domain

Any domain in the same Cloudflare account works the same way:

1. Add a DNS-only `A` record `*` → `100.127.53.67` in that domain, as in step 1.
2. Edit the `mujo-tailnet-caddy` token in Cloudflare and add the domain to its
   zone resources (DNS Edit + Zone Read). The token value doesn't change.
3. Add the domain to `zones` in `config/tailnet/spark.json`, then run `apply`
   (for `tailnetctl`) and rebuild and reinstall the proxy (step 4). Caddy then
   gets a separate wildcard certificate for that domain.

Cloudflare's DNS wildcard also resolves deeper names, so no `*.*` record is
needed. An explicit record or delegation on a branch can take precedence. If
that happens, use a different branch or add a more specific DNS-only record that
points to Spark. The bare zone apex (for example, `mujo.dev`) is not a route.

### Rotating the token

Roll it in Cloudflare (**API Tokens → mujo-tailnet-caddy → Roll**), save the new
value with `sudoedit /etc/mujo-tailnet/cloudflare-token`, then run
`sudo systemctl restart mujo-tailnet-caddy`. A reload isn't enough: the token is
read only at startup.

### Troubleshooting

- **Names don't resolve on a device:** check `dig +short test.mujo.no`. Some
  routers block public DNS answers with private addresses (DNS-rebinding
  protection); add an exception or use Tailscale's DNS.
- **Connection refused:** check `tailnetctl status`. The proxy retries every
  10 seconds until the Tailscale address exists, so it can lag after boot.
- **"No tailnet service is configured for …" (404):** HTTPS works, but there's no
  route for that name. Check `tailnetctl ls`.
- **502 Bad Gateway:** the route exists but nothing answers on its port, or the
  app listens on another address than `127.0.0.1`.
- **"Cloudflare token has an unexpected format":** the token file has quotes,
  spaces or extra lines. Edit it with `sudoedit`. The proxy checks this itself
  because the Cloudflare plugin would print a rejected token into the journal.
- **Certificate errors:** look for `obtaining certificate` and `error` lines in
  `sudo journalctl -u mujo-tailnet-caddy -n 100`. A Cloudflare permission error
  means the token lacks DNS Write or Zone Read for that domain.
- **`tailnetctl add` says the helper is missing or sudo requires a password:**
  reinstall the system proxy as in step 4 and use the configured `routeUser`.
- **`tailnetctl add` says "reload failed":** it restores the previous route.
  Check the journal as above.

To uninstall, run `sudo bash hosts/spark/tailnet-proxy.sh remove`. This revokes the
passwordless permission and keeps the token, routes, and certificates. Delete the
wildcard DNS record separately.

Tests (no credentials, DNS changes, or installation):

```bash
nix build --impure --no-link --file tests/spark/tailnet-proxy.nix
python3 -m unittest discover -s tests/spark -p 'tailnet_proxy_test.py'
```

## Private tailnet services on ocmax (`*.psoland.dev`)

Cloudflare's DNS-only wildcard `A` record for `*.psoland.dev` points to
`100.96.63.62`, the Tailscale IP of `ocmax`. Caddy listens on that address only
and obtains a trusted wildcard certificate via Cloudflare DNS. Miniflux runs
behind Caddy at `https://rss.psoland.dev`; the Docker stack publishes only
Miniflux's loopback port, with PostgreSQL available on the Docker network.

On `ocmax`, create a Cloudflare API token with **DNS Write** and **Zone Read**
scoped to `psoland.dev` only. Save it directly in the root-owned credential file:

```bash
sudo install -d -m 0755 /etc/mujo-tailnet
sudo touch /etc/mujo-tailnet/cloudflare-token
sudo chmod 0600 /etc/mujo-tailnet/cloudflare-token
sudoedit /etc/mujo-tailnet/cloudflare-token
```

Build and install the proxy, then register the Miniflux route:

```bash
cd ~/.dotfiles
nix build 'path:.#ocmax-tailnet-proxy' --out-link result-tailnet-proxy
sudo bash hosts/spark/tailnet-proxy.sh install "$(readlink -f result-tailnet-proxy)"
./result-tailnet-proxy/bin/tailnetctl add rss 8080
```

For a fresh Miniflux deployment, run these commands from `~/.dotfiles`:

```bash
install -d -m 0700 ~/stacks/miniflux
install -m 0644 hosts/ocmax/miniflux/compose.yaml ~/stacks/miniflux/compose.yaml
cd ~/stacks/miniflux
test -e .env || (umask 077; printf 'POSTGRES_PASSWORD=%s\n' "$(openssl rand -hex 24)" > .env)
docker compose up -d --wait
docker compose exec application /usr/bin/miniflux -create-admin
```

Choose the Miniflux username and password at the prompts, then open
`https://rss.psoland.dev` from a tailnet device. PostgreSQL data is stored
in the Docker volume `miniflux_db`. Keep the existing `.env` on upgrades,
copy in the updated Compose file, and run `docker compose pull` followed
by `docker compose up -d --wait`.

For additional services, use `~/.dotfiles/result-tailnet-proxy/bin/tailnetctl`;
bare names use `psoland.dev` on `ocmax`.

## Serving other things through Caddy

Caddy is managed by `modules/home/services/caddy.nix` via `dotfiles.caddy.configText`. Modules can append additional site blocks with `lib.mkAfter`:

```nix
{ lib, ... }:

{
  dotfiles.caddy.configText = lib.mkAfter ''
    my-service.example.com {
      reverse_proxy 127.0.0.1:8080
    }
  '';
}
```

The personal model proxy listens only on `127.0.0.1:18000`, with a private admin
listener at `127.0.0.1:2020`, to avoid the `aiservices` account's existing
8000/2019 listeners. Compose additional model routes into the same site block;
do not add a duplicate listener. To reach the models from other tailnet devices,
use `tailnetctl add models 18000` instead of adding listeners to this user service.

## Troubleshooting

### Nix not available in current shell

Open a new shell session, then check:

```bash
nix --version
```

### Home Manager switch fails

```bash
cd ~/.dotfiles
nix build .#homeConfigurations.$(tr -d '\n' < ~/.dotfiles/.hm-flake).activationPackage --show-trace
./result/activate
```

### SSH or firewall issues

```bash
sudo ufw status
tailscale status
```

## code-server over Tailscale

This repo enables `code-server` for the personal Spark host only.

Spark config uses:
- `bindAddr = 127.0.0.1:8080`
- `auth = none`

This is designed for Blink + SSH tunnel usage over Tailscale.

Apply config:

```bash
cd ~/.dotfiles
apply
```

Connect from iPad/Blink (or any Tailnet device):

1. Start tunnel from Blink:

```bash
ssh -N -L 8080:127.0.0.1:8080 spark
```

2. In another Blink tab, open Code against localhost:

```bash
code http://localhost:8080
```

Notes:
- This avoids exposing `code-server` on LAN/public interfaces.
- `code-server` is not enabled for Oracle or the work Spark unless you add it there.
