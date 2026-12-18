# Rex configuration

Home Manager manages Lua configuration and plugins on personal Spark and both
Macs. The Macs keep the normally downloaded Rex app, its updates, and its
app-managed server (`programs.rex.package = null`). Only Spark installs Rex
through Nix and runs the systemd user service. Other hosts are unchanged.

## Files

| File in this directory | Used as |
| --- | --- |
| `shared.lua` | Shared plugin setup and keybindings |
| `lazygit.lua` | Floating Lazygit popup actions (`lazygit_toggle`, `lazygit_open`) |
| `spark.lua` | Personal Spark's `~/.config/rex/init.lua` |
| `personal-mac.lua` | Personal Mac's `~/.config/rex/init.lua` |
| `work-mac.lua` | Work Mac's `~/.config/rex/init.lua` |

Each machine file loads `shared.lua` first, then applies its own settings.
Common preferences belong in `shared.lua`; machine-specific ones belong after
`require("shared")` in the appropriate file. Do not put secrets in these files:
they enter Git and the Nix store.

## One-time manual migration

Do this on each Mac before applying the new profile. No migration or merge
script is run, and existing files are not forcibly overwritten.

1. Clone or update these dotfiles.
2. Back up the existing config directory outside the repo:

   ```sh
   cp -R ~/.config/rex ~/.config/rex.before-dotfiles
   ```

   Choose another backup name if that destination already exists. If there is
   no existing config directory, skip this step.
3. Copy the contents of the existing `init.lua` into the appropriate
   `config/rex/personal-mac.lua` or `config/rex/work-mac.lua`, **after** the
   `require("shared")` line. Preserve any other Lua modules it requires by adding
   them to the repo and declaring their links in
   `modules/home/programs/rex-config.nix`. Unmanaged files in `~/.config/rex`
   remain in place, so this can also be done gradually.
4. Once backed up and copied, move the old `~/.config/rex/init.lua` out of the
   way, for example:

   ```sh
   mv ~/.config/rex/init.lua ~/.config/rex/init.lua.before-dotfiles
   ```

   If you previously installed either plugin by hand, also move aside any
   existing files that Home Manager reports as collisions:
   `shared.lua`, `dotfiles-paths.lua`, `rex-typst.lua`, and
   `plannotator/annotate.lua`. Do not delete the entire Rex config directory.
5. Apply the appropriate dotfiles profile using `apply`. Its existing behavior
   stages repo changes; review them first. The first Typst source build can
   take a while.
6. Check and reload using the CLI supplied by your installed Rex app:

   ```sh
   rex config check && rex config reload
   ```

If you set `REX_CONFIG` to another location, remove that override or migrate it
deliberately: this setup uses the normal `~/.config/rex/init.lua`.
Edit the files in this repo afterward, not the read-only Home Manager symlinks.
Repeat the backup/copy steps on Spark if it has an existing `init.lua`.

## After applying updates

`apply` reloads Rex's config after installing the new files on the machine
being updated. It skips Rex if the server isn't running, and a reload failure
doesn't stop activation. Reloading keeps existing sessions running.

Use `rex keymap` to check the loaded bindings or `rex config reload` to reload
manually. To check or reload Spark from your Mac, use the host label shown by
`rex hosts`:

```sh
rex -S psoland@spark-rex config reload
rex -S psoland@spark-rex keymap
```

## Theme

Home Manager sets Rex to dark appearance with Catppuccin Mocha on both Macs.
It uses the same palette file as Ghostty and preserves other custom themes.
If Rex was open during activation, reopen the app if it still shows the old
theme. On iOS, import the palette manually under **Settings → Themes**.

## Shortcuts

- **Cmd+Shift+N:** New session
- **Cmd+N:** New macOS window
- **Cmd+Shift+R:** Rename session
- **Cmd+Shift+T:** Rename tab (replaces Rex's default Undo Close shortcut)
- **Ctrl+Tab / Ctrl+Shift+Tab:** Next / previous tab within a session (Rex defaults)
- **``Cmd+` ``:** Cycle through Rex's macOS windows (macOS default; key varies by keyboard layout)

## Plugins

- **Rex Annotate:** uses the pinned `plannotator-tui` package. Its Lua module is
  generated at build time with `rex install --print`, which writes nothing into
  your home directory and embeds the package's absolute executable path.
  The upstream default shortcuts are Shift+Cmd+O (agent replies),
  Alt+Shift+Cmd+O (newest reply), Ctrl+Cmd+O (folder), and Ctrl+Cmd+P (change
  picker). Other review actions are available through the Annotate palette.
- **Lazygit popup:** `Ctrl+Cmd+G` toggles a floating Lazygit layer for the
  focused pane's working directory (and `Ctrl+G` inside Hunk opens the same
  popup and refreshes the diff when Lazygit exits).
- **Typst preview:** `Ctrl+Space`, then `t`, toggles a preview beside the editor.
  `packages/rex-typst.nix` builds a pinned upstream revision and installs its Lua
  module. No separate Typst compiler is needed. Upstream has not declared a
  license, so the package is marked unfree. The downloaded macOS app should have
  its `rex` CLI available on PATH for the preview's editor integration.

The plugins run on the machine hosting the session. Install/configure them on
Spark for Spark sessions and on each Mac for that Mac's local sessions.
Configuration reload does not restart the Spark service or end its sessions.

## Validation

```sh
nix build --impure --no-link --file tests/rex/config.nix
nix build path:.#rex-typst --no-link
```

The config test checks all host profiles and loads the generated native config
with `rex config check`, without connecting to or starting a Rex server.
It cannot validate a different version of the downloaded macOS app; run its own
`rex config check` after applying there.
