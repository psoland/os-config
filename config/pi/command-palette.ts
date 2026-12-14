import { getAgentDir, type ExtensionAPI, type ExtensionContext } from "@earendil-works/pi-coding-agent";
import { fuzzyFilter, Input, matchesKey, SelectList, truncateToWidth, type AutocompleteProvider, type SelectItem } from "@earendil-works/pi-tui";
import { randomUUID } from "node:crypto";
import { mkdirSync, readdirSync, readFileSync, renameSync, rmSync, unlinkSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const shortcut = "ctrl+p";
const draftName = /^\d{13}-[0-9a-f-]{36}\.txt$/;

interface Action extends SelectItem {
  run(): void | Promise<void>;
}

type Choice = { item: SelectItem; delete?: boolean };

function pick(ctx: ExtensionContext, title: string, items: SelectItem[], canDelete = false) {
  return ctx.ui.custom<Choice | undefined>((tui, theme, keys, done) => {
    const input = new Input({ prompt: "> ", placeholder: "Search…", placeholderStyle: (s) => theme.fg("dim", s) });
    const listTheme = {
      selectedPrefix: (s: string) => theme.fg("accent", s),
      selectedText: (s: string) => theme.fg("accent", s),
      description: (s: string) => theme.fg("muted", s),
      scrollInfo: (s: string) => theme.fg("dim", s),
      noMatch: (s: string) => theme.fg("dim", s),
    };
    const visible = Math.max(1, Math.min(8, tui.terminal.rows - 7));
    let list = new SelectList(items, visible, listTheme);
    return {
      get focused() { return input.focused; },
      set focused(value: boolean) { input.focused = value; },
      capturesViewportInput: true,
      invalidate() { input.invalidate(); },
      render(width: number) {
        const hint = canDelete ? "Enter restore · Ctrl+D delete · Esc close" : "Enter select · Esc close";
        return [
          theme.fg("accent", title),
          ...input.render(width),
          ...list.render(width),
          theme.fg("dim", hint),
        ].map((line) => truncateToWidth(line, width));
      },
      handleInput(data: string) {
        if (keys.matches(data, "tui.select.cancel") || matchesKey(data, shortcut)) {
          done(undefined);
          return;
        }
        const confirm = keys.matches(data, "tui.select.confirm");
        const remove = canDelete && matchesKey(data, "ctrl+d");
        if (confirm || remove) {
          const item = list.getSelectedItem();
          if (item) done({ item, delete: remove });
          return;
        }
        if (keys.matches(data, "tui.select.up") || keys.matches(data, "tui.select.down") ||
            keys.matches(data, "tui.select.pageUp") || keys.matches(data, "tui.select.pageDown")) {
          list.handleInput(data);
        } else {
          const before = input.getValue();
          input.handleInput(data);
          if (input.getValue() !== before) {
            const matches = fuzzyFilter(items, input.getValue().trim(), (item) => `${item.label} ${item.description ?? ""}`);
            list = new SelectList(matches, visible, listTheme);
          }
        }
        tui.requestRender();
      },
    };
  }, { overlay: true, overlayOptions: { anchor: "top-center", width: "85%", maxWidth: 88, margin: 1 } });
}

function saveDraft(dir: string, text: string) {
  mkdirSync(dir, { recursive: true, mode: 0o700 });
  const path = join(dir, `${Date.now()}-${randomUUID()}.txt`);
  const pending = `${path}.tmp`;
  try {
    writeFileSync(pending, text, { encoding: "utf8", mode: 0o600, flag: "wx" });
    renameSync(pending, path);
  } finally {
    rmSync(pending, { force: true });
  }
}

function draftNames(dir: string): string[] {
  try {
    return readdirSync(dir, { withFileTypes: true })
      .filter((entry) => entry.isFile() && draftName.test(entry.name))
      .map((entry) => entry.name)
      .sort().reverse();
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === "ENOENT") return [];
    throw error;
  }
}

function draftPreview(value: string, text: string): SelectItem {
  const firstLine = text.trimStart().slice(0, 250).split(/\r?\n/, 1)[0];
  const label = firstLine.replace(/\p{Cc}/gu, " ").trim() || "(draft)";
  const description = new Date(Number(value.slice(0, 13))).toLocaleString();
  return { value, label, description };
}

export default function commandPalette(pi: ExtensionAPI) {
  let open = false;
  let autocomplete: AutocompleteProvider | undefined;
  pi.on("session_start", (_event, ctx) => {
    // Unlike pi.getCommands(), the editor catalog also contains native commands.
    // Keep the current provider so the palette respects the active session's resources.
    autocomplete = undefined;
    if (ctx.mode !== "tui") return;
    ctx.ui.addAutocompleteProvider((current) => {
      autocomplete = current;
      return current;
    });
  });
  pi.registerShortcut(shortcut, {
    description: "Open command palette",
    async handler(ctx) {
      if (open) return;
      open = true;
      try {
        const dir = join(getAgentDir(), "prompt-stash");
        const names = draftNames(dir);
        const draft = ctx.ui.getEditorText();
        function editorIsEmpty() {
          if (!ctx.ui.getEditorText()) return true;
          ctx.ui.notify("Stash or clear the current draft first.", "warning");
          return false;
        }
        function restore(name: string) {
          if (!editorIsEmpty()) return;
          const path = join(dir, name);
          ctx.ui.setEditorText(readFileSync(path, "utf8"));
          unlinkSync(path);
          ctx.ui.notify("Draft restored.", "info");
        }

        // Local actions run directly. Slash commands are staged for review.
        const actions: Action[] = [];
        if (draft.trim()) {
          actions.push({
            value: "stash", label: "Stash prompt", description: "Save and clear the current draft",
            run() {
              const text = ctx.ui.getEditorText();
              if (!text.trim()) return;
              saveDraft(dir, text);
              ctx.ui.setEditorText("");
              ctx.ui.notify("Draft stashed.", "info");
            },
          });
        }
        if (names.length > 0) {
          actions.push({
            value: "stash-list", label: "Stash list", description: "Find, restore, or delete drafts",
            async run() {
              const items = draftNames(dir).flatMap((name) => {
                try {
                  return [draftPreview(name, readFileSync(join(dir, name), "utf8"))];
                } catch (error) {
                  if ((error as NodeJS.ErrnoException).code === "ENOENT") return [];
                  throw error;
                }
              });
              if (items.length === 0) return ctx.ui.notify("No stashed drafts.", "info");
              const choice = await pick(ctx, "Stashed prompts", items, true);
              if (!choice) return;
              if (!choice.delete) return restore(choice.item.value);
              if (await ctx.ui.confirm("Delete stashed prompt?", truncateToWidth(choice.item.label, 70))) {
                unlinkSync(join(dir, choice.item.value));
                ctx.ui.notify("Stashed draft deleted.", "info");
              }
            },
          }, {
            value: "stash-pop", label: "Stash pop", description: "Restore the latest draft",
            run() {
              const latest = draftNames(dir)[0];
              if (latest) restore(latest);
              else ctx.ui.notify("No stashed drafts.", "info");
            },
          });
        }
        const suggestions = await autocomplete?.getSuggestions(["/"], 0, 1, {
          signal: new AbortController().signal,
        }).catch(() => null);
        const commands = suggestions?.items ?? pi.getCommands().map(({ name, description }) => ({ value: name, description }));
        for (const { value, description } of commands) {
          const slash = value.startsWith("/") ? value : `/${value}`;
          actions.push({
            value: slash, label: slash, description,
            run() { if (editorIsEmpty()) ctx.ui.setEditorText(`${slash} `); },
          });
        }
        if (actions.length === 0) return ctx.ui.notify("No palette actions available.", "info");
        const choice = await pick(ctx, "Command palette", actions);
        if (choice) await actions.find((action) => action.value === choice.item.value)?.run();
      } catch (error) {
        const code = (error as NodeJS.ErrnoException).code;
        ctx.ui.notify(`Command palette: ${code === "ENOENT" ? "That draft is no longer available" : code ?? "action failed"}.`, "error");
      } finally {
        open = false;
      }
    },
  });
}
