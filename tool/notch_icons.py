#!/usr/bin/env python3
"""Copies the Phosphor light glyphs the macOS notch player uses into the
Runner asset catalog as vector template images (docs/MACOS_NOTCH.md NI-D3).

Run from the repository root after changing the list:
    python3 tool/notch_icons.py
"""
import json
import pathlib
import re

ICONS = [
    "house", "magnifying-glass", "queue", "text-aa", "heart", "heart-fill",
    "x", "shuffle", "skip-back", "skip-forward", "play-fill", "pause-fill",
    "repeat", "repeat-once", "speaker-high", "speaker-slash", "music-note",
]
SOURCE = pathlib.Path("assets/icons/phosphor/light")
CATALOG = pathlib.Path("macos/Runner/Assets.xcassets/Notch")


def main() -> None:
    CATALOG.mkdir(parents=True, exist_ok=True)
    (CATALOG / "Contents.json").write_text(
        json.dumps({"info": {"author": "xcode", "version": 1},
                    "properties": {"provides-namespace": False}}, indent=2) + "\n")
    for name in ICONS:
        svg = (SOURCE / f"{name}.svg").read_text()
        # Template images use alpha only; give actool a plain fill and a size.
        svg = svg.replace('fill="currentColor"', 'fill="#000000"')
        svg = re.sub(r"<svg ", '<svg width="24" height="24" ', svg, count=1)
        folder = CATALOG / f"notch-{name}.imageset"
        folder.mkdir(exist_ok=True)
        (folder / f"{name}.svg").write_text(svg)
        (folder / "Contents.json").write_text(json.dumps({
            "images": [{"filename": f"{name}.svg", "idiom": "universal"}],
            "info": {"author": "xcode", "version": 1},
            "properties": {"preserves-vector-representation": True,
                           "template-rendering-intent": "template"},
        }, indent=2) + "\n")
    print(f"{len(ICONS)} icons in {CATALOG}")


if __name__ == "__main__":
    main()
