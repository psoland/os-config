# Pi in the dotfiles

[modules/home/programs/pi.nix](../../modules/home/programs/pi.nix) uses Home
Manager's `programs.pi-coding-agent` for the package, keybindings, and shared
instructions, and adds the command palette and prompts. The shared agent MCP
module still supplies MCP configuration. Unmanaged preferences, local providers,
and credentials stay local.

## Model shortlist

Edit [`settings.json`](settings.json) to change the shared `enabledModels` list.
After applying the configuration and starting a new Pi session, `Ctrl+L` opens
this shortlist for models available on that machine. Press `Tab` in the picker
for the full catalog. Each machine still needs credentials for the providers it
uses.

Home Manager replaces `enabledModels` on each activation while preserving other
keys in Pi's writable `settings.json`. The next activation overwrites local edits
saved from `/scoped-models`; update the file in this repo to share them.

## Model metadata

[Shared ChatGPT model limits](../agents/chatgpt-models.json) describe the
subscription window for the current OpenAI models, not the public API-key
window. Home Manager merges their context overrides into Pi's writable
`models.json` on activation without replacing local providers or other model
metadata. If a host sets Home Manager's `programs.pi-coding-agent.models`, that
option owns the whole file instead. OpenCode uses the same limits, including
its speed variants.

## Upstream subagents

Every profile with `programs.pi-coding-agent.enable = true` gets the Nix-built
[pi-subagents](https://github.com/nicobailon/pi-subagents) extension and its
commands, prompts, and skills. A host can set
`programs.pi-coding-agent.subagents.enable = false` to opt out. No `pi install`
is needed. Don't also load an npm-installed copy in the same Pi session.

After applying the Home Manager configuration, start a fresh Pi session:

- Use `/run neon <task>`, `/run sol <task>`, or `/run luna <task>` to
  delegate to a specific model without switching the parent session. The
  [definitions](agents/) add no role prompt and start with a fresh
  conversation by default. Sign in to the corresponding provider in Pi on
  each host where you want to use it.
- Use `/run reviewer <task>` for a foreground review, or add `--bg` to any
  `/run` command for a detached run.
- Use `/subagents-fleet` to inspect or stop work, and `/subagents-doctor` for
  diagnostics. Both are searchable in `Ctrl+P`.

Schedules and automatic mission creation are off by default. Change managed
settings through `programs.pi-coding-agent.subagents.settings`; each activation reapplies
those values while preserving other keys in
`~/.pi/agent/extensions/subagent/config.json`. The file is writable for the
extension. Run state and model credentials are not part of the dotfiles.

The npm manifest and lock are in `packages/pi-subagents/`. When updating the
upstream version, refresh the lock with
`npm install --prefix packages/pi-subagents --package-lock-only --legacy-peer-deps --ignore-scripts`,
then update `npmDepsHash` in `packages/pi-subagents.nix` and run:

```sh
nix build --impure --no-link --file tests/pi/subagents.nix
```
