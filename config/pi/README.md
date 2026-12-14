# Pi in the dotfiles

[modules/home/programs/pi.nix](../../modules/home/programs/pi.nix) uses Home
Manager's `programs.pi-coding-agent` for the package, keybindings, and shared
instructions, and adds the command palette and prompts. The shared agent MCP
module still supplies MCP configuration. Pi's normal preferences, models, and
credentials stay local.

## Upstream subagents

Every profile with `programs.pi-coding-agent.enable = true` gets the Nix-built
[pi-subagents](https://github.com/nicobailon/pi-subagents) extension and its
commands, prompts, and skills. A host can set
`programs.pi-coding-agent.subagents.enable = false` to opt out. No `pi install`
is needed. Don't also load an npm-installed copy in the same Pi session.

After applying the Home Manager configuration, start a fresh Pi session:

- Use `/run reviewer <task>` for a foreground review, or add `--bg` for a
  detached run.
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
