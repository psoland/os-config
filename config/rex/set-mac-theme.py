"""Install a Ghostty palette in the macOS Rex user's preferences."""

import itertools
import json
import plistlib
import subprocess
import sys
from pathlib import Path

CUSTOM_THEMES = "Workspace.customThemes"
DARK_THEME = "Workspace.darkThemeID"
APPEARANCE = "Workspace.appearance"
MANAGED_ID = "custom-18D0D3D0-F287-4CD0-B61C-92E8C08AD3EB"


def srgb(red, green, blue):
    return dict(red=red / 255, green=green / 255, blue=blue / 255,
                alpha=1, colorSpace="srgb")


def theme_from_ghostty(text, name):
    colors = {}
    for line in text.splitlines():
        key, _, value = line.partition("=")
        if key.strip() == "palette":
            key, _, value = value.partition("=")
        if value.strip().startswith("#"):
            colors[key.strip()] = srgb(*bytes.fromhex(value.strip()[1:]))

    # Rex stores the 16 Ghostty colors followed by the standard xterm colors.
    cube = itertools.product((0, 95, 135, 175, 215, 255), repeat=3)
    grayscale = ((level,) * 3 for level in range(8, 239, 10))
    palette_base = {
        str(index): srgb(*color)
        for index, color in enumerate(itertools.chain(cube, grayscale), start=16)
    }
    return {
        "id": MANAGED_ID,
        "name": name,
        "appearance": "dark",
        "createdAt": 0,
        "source": {"ghosttyFile": {"fileName": name}},
        "palette": {
            "ansi": [colors[str(index)] for index in range(16)],
            "background": colors["background"],
            "foreground": colors["foreground"],
            "cursor": colors["cursor-color"],
            "cursorText": colors["cursor-text"],
            "selectionBackground": colors["selection-background"],
            "selectionForeground": colors["selection-foreground"],
            "paletteBase": palette_base,
            "paletteGenerate": False,
            "paletteHarmonious": False,
            "paletteOverrides": {},
        },
    }


def apply_theme(domain, theme):
    defaults = "/usr/bin/defaults"
    current = plistlib.loads(subprocess.check_output([defaults, "export", domain, "-"]))
    custom_themes = json.loads(current.get(CUSTOM_THEMES, b"[]"))
    if not isinstance(custom_themes, list) or not all(
        isinstance(entry, dict) and isinstance(entry.get("id"), str)
        for entry in custom_themes
    ):
        raise ValueError("Rex custom themes are in an unrecognized format")

    updates = {APPEARANCE: "dark"}
    for installed in custom_themes:
        if all(installed.get(key) == theme[key] for key in ("name", "appearance", "palette")):
            updates[DARK_THEME] = installed["id"]
            break
    else:
        custom_themes = [entry for entry in custom_themes if entry["id"] != MANAGED_ID]
        custom_themes.append(theme)
        updates[CUSTOM_THEMES] = json.dumps(custom_themes, separators=(",", ":")).encode()
        updates[DARK_THEME] = MANAGED_ID

    if any(current.get(key) != value for key, value in updates.items()):
        subprocess.run([defaults, "import", domain, "-"],
                       input=plistlib.dumps(updates), check=True)


if __name__ == "__main__":
    apply_theme(
        "com.superlogical.rex",
        theme_from_ghostty(Path(sys.argv[1]).read_text(), sys.argv[2]),
    )
