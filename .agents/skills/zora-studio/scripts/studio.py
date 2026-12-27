#!/usr/bin/env python3
"""ZORA Design Skill command line: install the skill, seed projects, build tokens, check contrast and audit UI code.

Standard library only (Python 3.10+). Every command that writes into a project is additive: it never
overwrites a file whose content differs, and `--dry-run` shows the plan first.

  python scripts/studio.py doctor                      validate this skill (frontmatter, links, tokens, contrast, dist)
  python scripts/studio.py contrast [--tokens FILE]    WCAG contrast report for the token pairs
  python scripts/studio.py tokens [--tokens FILE] [--out DIR]
                                                       generate CSS, Tailwind v4, Flutter, Compose, SwiftUI, DTCG
  python scripts/studio.py install PROJECT [--agents claude,codex,cursor,copilot,gemini,windsurf,cline|all]
  python scripts/studio.py install --global [--agents claude,codex]
  python scripts/studio.py init PROJECT [--stage-conflicts]
                                                       seed AGENTS.md, docs/design, docs/agents, repo skills
  python scripts/studio.py check PROJECT [--strict]    audit raw colours, missing docs, token drift
  python scripts/studio.py bundle                      write install-zora-studio.py (single-file installer)
"""
from __future__ import annotations

import argparse
import base64
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SKILL_NAME = "zora-studio"
TOKENS = ROOT / "tokens" / "tokens.json"
DIST = ROOT / "tokens" / "dist"

# What ships when the skill is installed into a project or a user skills folder.
SKILL_PAYLOAD = ["SKILL.md", "agents", "references", "tokens", "assets", "scripts/studio.py"]
AGENT_CHOICES = ["claude", "codex", "cursor", "copilot", "gemini", "windsurf", "cline"]


def out(msg: str = "") -> None:
    print(msg)


def warn(msg: str) -> None:
    print(msg, file=sys.stderr)


# --------------------------------------------------------------------------- colour maths

def hex_rgb(value: str) -> tuple[float, float, float]:
    v = value.lstrip("#")
    if not re.fullmatch(r"#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?", value):
        raise ValueError(f"not a hex colour: {value}")
    return tuple(int(v[i:i + 2], 16) / 255 for i in (0, 2, 4))  # type: ignore[return-value]


def luminance(value: str) -> float:
    def channel(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (channel(c) for c in hex_rgb(value))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ratio(fg: str, bg: str) -> float:
    a, b = sorted((luminance(fg), luminance(bg)), reverse=True)
    return (a + 0.05) / (b + 0.05)


def load_tokens(path: Path | None = None) -> dict:
    path = path or TOKENS
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def verify_grayscale(tokens: dict) -> None:
    for name, theme in tokens["themes"].items():
        for role, color in theme.items():
            red, green, blue = hex_rgb(color)
            if red != green or green != blue:
                raise ValueError(f"{name}/{role} must be grayscale: {color}")


def composite(overlay: str, background: str) -> str:
    channels = hex_rgb(overlay)
    if len(overlay) != 9:
        raise ValueError(f"contrast overlay must use RRGGBBAA: {overlay}")
    alpha = int(overlay[-2:], 16) / 255
    blended = (round(255 * (top * alpha + base * (1 - alpha)))
               for top, base in zip(channels, hex_rgb(background)))
    return "#" + "".join(f"{channel:02X}" for channel in blended)


def contrast_rows(tokens: dict) -> list[tuple[str, str, str, str, float, float]]:
    rows = []
    for theme_name, theme in tokens["themes"].items():
        for group in tokens.get("contrast", {}).values():
            overlay = group.get("overlay")
            for fg in group["fg"]:
                for bg in group["bg"]:
                    foreground, background = theme[fg], theme[bg]
                    if len(foreground) != 7 or len(background) != 7:
                        raise ValueError(f"contrast pair {theme_name}/{fg}/{bg} must use opaque hex colours")
                    if overlay:
                        background = composite(theme[overlay], background)
                    surface = f"{overlay} over {bg}" if overlay else bg
                    rows.append((theme_name, fg, surface, f"{foreground} on {background}", ratio(foreground, background), group["min"]))
    return rows


def cmd_contrast(args) -> int:
    tokens = load_tokens(Path(args.tokens) if args.tokens else None)
    if tokens.get("palette") == "grayscale":
        verify_grayscale(tokens)
    failures = 0
    out(f"{'theme':6} {'foreground':15} {'background':14} {'pair':22} {'ratio':>6}  min")
    for theme, fg, bg, pair, value, minimum in contrast_rows(tokens):
        ok = value >= minimum
        failures += not ok
        out(f"{theme:6} {fg:15} {bg:14} {pair:22} {value:6.2f}  {minimum}  {'ok' if ok else 'FAIL'}")
    out(f"\n{failures} failing pair(s)." if failures else "\nAll pairs pass.")
    return 1 if failures else 0


# --------------------------------------------------------------------------- token generators

def kebab(name: str) -> str:
    return re.sub(r"(?<!^)(?=[A-Z])", "-", name).lower()


def camel_upper(name: str) -> str:
    return name[0].upper() + name[1:]


def bezier(values: list[float]) -> str:
    return "cubic-bezier(" + ", ".join(f"{v:g}" for v in values) + ")"


def font_stack(tokens: dict, role: str) -> str:
    fam = tokens["typography"]["families"][role]["family"]
    fallback = tokens["typography"]["fallback"]
    if role == "mono":
        fallback = ["ui-monospace", "SFMono-Regular", "Menlo", "Consolas", "monospace"]
    items = [f'"{fam}"'] + [f'"{f}"' if " " in f else f for f in fallback]
    return ", ".join(items)


def theme_vars(theme: dict, indent: str = "  ") -> str:
    return "\n".join(f"{indent}--color-{kebab(k)}: {v};" for k, v in theme.items())


def gen_css(t: dict) -> str:
    lines = [
        f"/* ZORA Design Skill tokens v{t['version']} - generated by scripts/studio.py from tokens/tokens.json. Do not edit. */",
        ":root {",
        "  color-scheme: light;",
    ]
    for role in ("display", "body", "mono"):
        lines.append(f"  --font-{role}: {font_stack(t, role)};")
    for name, spec in t["typography"]["scale"].items():
        lines.append(f"  --text-{name}: {spec['size'] / 16:g}rem;")
        lines.append(f"  --text-{name}--line-height: {spec['line'] / 16:g}rem;")
    for name, w in t["typography"]["weights"].items():
        lines.append(f"  --weight-{name}: {w};")
    for k, v in t["spacing"].items():
        lines.append(f"  --space-{k}: {v}px;")
    for k, v in t["radius"].items():
        lines.append(f"  --radius-{k}: {v}px;")
    lay = t["layout"]
    lines += [
        f"  --inset: clamp({lay['insetMobile']}px, 4vw, {lay['insetWide'] + 16}px);",
        f"  --content-app: {lay['contentApp']}px;",
        f"  --content-marketing: {lay['contentMarketing']}px;",
        f"  --measure-text: {lay['measureText']}px;",
        f"  --touch-target: {lay['touchTarget']}px;",
        f"  --focus-width: {lay['focusRing']}px;",
        f"  --focus-offset: {lay['focusOffset']}px;",
    ]
    for k, v in t["size"]["icon"].items():
        lines.append(f"  --icon-{k}: {v}px;")
    for k, v in t["size"]["control"].items():
        lines.append(f"  --control-{k}: {v}px;")
    for k, v in t["motion"]["duration"].items():
        lines.append(f"  --duration-{k}: {v}ms;")
    for k, v in t["motion"]["easing"].items():
        lines.append(f"  --ease-{k}: {bezier(v)};")
    exp = t["motion"]["profiles"]["expressive"]
    for k, v in exp["duration"].items():
        if k != "staggerMaxItems":
            lines.append(f"  --duration-{kebab(k)}: {v}ms;")
    for k, v in exp["easing"].items():
        lines.append(f"  --ease-{kebab(k)}: {bezier(v)};")
    for k, v in t["zIndex"].items():
        lines.append(f"  --z-{k}: {v};")
    ov, md = t["elevation"]["overlay"], t["elevation"]["modal"]
    lines += [
        f"  --shadow-overlay: 0 {ov['y']}px {ov['blur']}px rgb(22 22 22 / {ov['alpha']}), 0 {ov['y2']}px {ov['blur2']}px rgb(22 22 22 / {ov['alpha2']});",
        f"  --shadow-modal: 0 {md['y']}px {md['blur']}px rgb(22 22 22 / {md['alpha']});",
        theme_vars(t["themes"]["light"]),
        "}",
        "",
        "@media (prefers-color-scheme: dark) {",
        "  :root:not([data-theme=\"light\"]) {",
        "    color-scheme: dark;",
        theme_vars(t["themes"]["dark"], "    "),
        "    --shadow-overlay: 0 2px 6px rgb(0 0 0 / .3), 0 12px 32px rgb(0 0 0 / .4);",
        "    --shadow-modal: 0 24px 64px rgb(0 0 0 / .6);",
        "  }",
        "}",
        "",
        ":root[data-theme=\"dark\"] {",
        "  color-scheme: dark;",
        theme_vars(t["themes"]["dark"]),
        "  --shadow-overlay: 0 2px 6px rgb(0 0 0 / .3), 0 12px 32px rgb(0 0 0 / .4);",
        "  --shadow-modal: 0 24px 64px rgb(0 0 0 / .6);",
        "}",
        "",
        "@media (prefers-reduced-motion: reduce) {",
        "  :root {",
    ]
    for k in list(t["motion"]["duration"]) + [kebab(k) for k in exp["duration"] if k != "staggerMaxItems"]:
        lines.append(f"    --duration-{k}: 0ms;")
    lines += ["  }", "}", ""]
    return "\n".join(lines)


def gen_tailwind(t: dict) -> str:
    """Tailwind v4: @theme registers the same variable names studio.css uses, so utilities like
    bg-canvas, text-text-secondary, rounded-card and font-display work and follow the theme."""
    light, dark = t["themes"]["light"], t["themes"]["dark"]
    lines = [
        f"/* ZORA Design Skill for Tailwind CSS v4 - v{t['version']}. Generated; do not edit. */",
        "/* Usage: @import \"tailwindcss\"; @import \"./studio.tailwind.css\"; */",
        "@custom-variant dark (&:where([data-theme=dark], [data-theme=dark] *));",
        "",
        "@theme {",
    ]
    for role in ("display", "body", "mono"):
        lines.append(f"  --font-{'sans' if role == 'body' else role}: {font_stack(t, role)};")
    for k, v in light.items():
        lines.append(f"  --color-{kebab(k)}: {v};")
    for name, spec in t["typography"]["scale"].items():
        lines.append(f"  --text-{name}: {spec['size'] / 16:g}rem;")
        lines.append(f"  --text-{name}--line-height: {spec['line'] / 16:g}rem;")
    for k, v in t["radius"].items():
        lines.append(f"  --radius-{k}: {v}px;")
    for k, v in t["motion"]["duration"].items():
        lines.append(f"  --duration-{k}: {v}ms;")
    for k, v in t["motion"]["easing"].items():
        lines.append(f"  --ease-{k}: {bezier(v)};")
    lines += ["  --spacing: 4px;", "}", "", "@layer base {",
              "  :root[data-theme=\"dark\"] {", "    color-scheme: dark;"]
    lines += [f"    --color-{kebab(k)}: {v};" for k, v in dark.items()]
    lines += ["  }", "  @media (prefers-color-scheme: dark) {", "    :root:not([data-theme=\"light\"]) {", "      color-scheme: dark;"]
    lines += [f"      --color-{kebab(k)}: {v};" for k, v in dark.items()]
    lines += ["    }", "  }", "  @media (prefers-reduced-motion: reduce) {", "    :root {"]
    lines += [f"      --duration-{k}: 0ms;" for k in t["motion"]["duration"]]
    lines += ["    }", "  }", "}", ""]
    return "\n".join(lines)


def argb(value: str) -> str:
    v = value.lstrip("#").upper()
    if len(v) == 8:  # RRGGBBAA -> AARRGGBB
        v = v[6:] + v[:6]
    else:
        v = "FF" + v
    return "0x" + v


def gen_dart(t: dict) -> str:
    light, dark = t["themes"]["light"], t["themes"]["dark"]
    roles = list(light)
    lines = [
        f"// ZORA Design Skill tokens v{t['version']} - generated by scripts/studio.py. Do not edit.",
        "// Wire these into ThemeData + a ThemeExtension (see references/platforms/flutter.md).",
        "import 'package:flutter/animation.dart';",
        "import 'package:flutter/painting.dart';",
        "",
        "/// Semantic colour roles for one theme.",
        "class StudioColorRoles {",
        "  const StudioColorRoles({" + ", ".join(f"required this.{r}" for r in roles) + "});",
    ]
    lines += [f"  final Color {r};" for r in roles]
    lines += ["}", "", "abstract final class StudioPalette {"]
    for name, theme in (("light", light), ("dark", dark)):
        lines.append(f"  static const {name} = StudioColorRoles(")
        lines += [f"    {r}: Color({argb(theme[r])})," for r in roles]
        lines.append("  );")
    lines += ["}", "", "abstract final class StudioFonts {",
              f"  static const display = '{t['typography']['families']['display']['family']}';",
              f"  static const body = '{t['typography']['families']['body']['family']}';",
              "  static const fallback = <String>[" + ", ".join(f"'{f}'" for f in t["typography"]["fallback"] if f[0].isalpha() and f != "sans-serif") + "];",
              "}", "", "/// Size / line height in logical pixels.", "abstract final class StudioType {"]
    for name, spec in t["typography"]["scale"].items():
        lines.append(f"  static const {name} = (size: {spec['size']}.0, height: {spec['line'] / spec['size']:.4f}, weight: {spec['weight']}, display: {str(spec['family'] == 'display').lower()});")
    lines += ["}", "", "abstract final class Space {"]
    lines += [f"  static const double s{v} = {v};" for v in sorted(set(t["spacing"].values())) if v]
    lines += ["}", "", "abstract final class Radii {"]
    lines += [f"  static const double {k} = {v};" for k, v in t["radius"].items()]
    lines += ["}", "", "abstract final class StudioMotion {"]
    lines += [f"  static const {k} = Duration(milliseconds: {v});" for k, v in t["motion"]["duration"].items()]
    lines += [f"  static const {k} = Cubic({', '.join(str(float(x)) for x in v)});" for k, v in t["motion"]["easing"].items()]
    lines += ["}", "", "abstract final class StudioLayout {"]
    lines += [f"  static const double {k} = {v};" for k, v in t["layout"].items()]
    lines += ["}", ""]
    return "\n".join(lines)


def gen_kotlin(t: dict) -> str:
    light, dark = t["themes"]["light"], t["themes"]["dark"]
    roles = list(light)
    lines = [
        f"// ZORA Design Skill tokens v{t['version']} - generated by scripts/studio.py. Do not edit.",
        "// Map into MaterialTheme + CompositionLocal (see references/platforms/compose.md).",
        "package studio.tokens",
        "",
        "import androidx.compose.animation.core.CubicBezierEasing",
        "import androidx.compose.runtime.Immutable",
        "import androidx.compose.ui.graphics.Color",
        "import androidx.compose.ui.unit.dp",
        "import androidx.compose.ui.unit.sp",
        "",
        "@Immutable",
        "data class StudioColors(",
    ]
    lines += [f"    val {r}: Color," for r in roles]
    lines += [")", ""]
    for name, theme in (("Light", light), ("Dark", dark)):
        lines.append(f"val Studio{name}Colors = StudioColors(")
        lines += [f"    {r} = Color({argb(theme[r])})," for r in roles]
        lines += [")", ""]
    lines += ["object StudioSpace {"]
    lines += [f"    val s{v} = {v}.dp" for v in sorted(set(t["spacing"].values())) if v]
    lines += ["}", "", "object StudioRadius {"]
    lines += [f"    val {k} = {v}.dp" for k, v in t["radius"].items()]
    lines += ["}", "", "object StudioTypeScale {"]
    for name, spec in t["typography"]["scale"].items():
        lines.append(f"    val {name} = {spec['size']}.sp to {spec['line']}.sp")
    lines += ["}", "", "object StudioMotion {"]
    lines += [f"    const val {k}Ms = {v}" for k, v in t["motion"]["duration"].items()]
    lines += [f"    val {k} = CubicBezierEasing({', '.join(f'{float(x)}f' for x in v)})" for k, v in t["motion"]["easing"].items()]
    lines += ["}", "", "object StudioLayout {"]
    lines += [f"    val {k} = {v}.dp" for k, v in t["layout"].items()]
    lines += ["}", ""]
    return "\n".join(lines)


def gen_swift(t: dict) -> str:
    light, dark = t["themes"]["light"], t["themes"]["dark"]
    lines = [
        f"// ZORA Design Skill tokens v{t['version']} - generated by scripts/studio.py. Do not edit.",
        "// See references/platforms/swiftui.md for wiring fonts, Dynamic Type and reduce motion.",
        "import SwiftUI",
        "#if canImport(UIKit)",
        "import UIKit",
        "#elseif canImport(AppKit)",
        "import AppKit",
        "#endif",
        "",
        "extension Color {",
        "    init(studioHex hex: UInt32, alpha: Double = 1) {",
        "        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,",
        "                  blue: Double(hex & 0xFF) / 255, opacity: alpha)",
        "    }",
        "    /// A colour that follows the system appearance.",
        "    static func studio(light: Color, dark: Color) -> Color {",
        "        #if canImport(UIKit)",
        "        return Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })",
        "        #else",
        "        return Color(NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(dark) : NSColor(light) })",
        "        #endif",
        "    }",
        "}",
        "",
        "enum StudioColor {",
    ]

    def swift_color(value: str) -> str:
        v = value.lstrip("#")
        alpha = int(v[6:8], 16) / 255 if len(v) == 8 else 1
        suffix = f", alpha: {alpha:.8g}" if len(v) == 8 else ""
        return f"Color(studioHex: 0x{v[:6].upper()}{suffix})"

    for r in light:
        lines.append(f"    static let {r} = Color.studio(light: {swift_color(light[r])}, dark: {swift_color(dark[r])})")
    lines += ["}", "", "enum StudioSpace {"]
    lines += [f"    static let s{v}: CGFloat = {v}" for v in sorted(set(t["spacing"].values())) if v]
    lines += ["}", "", "enum StudioRadius {"]
    lines += [f"    static let {k}: CGFloat = {v}" for k, v in t["radius"].items()]
    lines += ["}", "", "enum StudioMotion {"]
    lines += [f"    static let {k}: Double = {v / 1000:g}" for k, v in t["motion"]["duration"].items()]
    for k, v in t["motion"]["easing"].items():
        lines.append(f"    static func {k}(_ duration: Double) -> Animation {{ .timingCurve({', '.join(f'{x:g}' for x in v)}, duration: duration) }}")
    lines += ["}", "", "enum StudioType {"]
    for name, spec in t["typography"]["scale"].items():
        fam = t["typography"]["families"][spec["family"]]["family"]
        lines.append(f"    static let {name} = (family: \"{fam}\", size: CGFloat({spec['size']}), lineHeight: CGFloat({spec['line']}), weight: {spec['weight']})")
    lines += ["}", ""]
    return "\n".join(lines)


def gen_dtcg(t: dict) -> str:
    """Generate the DTCG interchange representation."""
    def color_group(theme: dict) -> dict:
        return {k: {"$type": "color", "$value": {
            "colorSpace": "srgb", "components": list(hex_rgb(v)),
            "alpha": int(v[-2:], 16) / 255 if len(v) == 9 else 1,
        }} for k, v in theme.items()}

    def dimensions(values: dict) -> dict:
        return {k: {"$type": "dimension", "$value": {"value": v, "unit": "px"}} for k, v in values.items()}

    doc = {
        "$description": f"ZORA Design Skill v{t['version']} (generated)",
        "color": {name: color_group(theme) for name, theme in t["themes"].items()},
        "space": dimensions(t["spacing"]),
        "radius": dimensions(t["radius"]),
        "duration": {k: {"$type": "duration", "$value": {"value": v, "unit": "ms"}} for k, v in t["motion"]["duration"].items()},
        "easing": {k: {"$type": "cubicBezier", "$value": v} for k, v in t["motion"]["easing"].items()},
        "font": {k: {"$type": "fontFamily", "$value": v["family"]} for k, v in t["typography"]["families"].items()},
        "type": {k: {"$type": "typography", "$value": {
            "fontFamily": f"{{font.{v['family']}}}",
            "fontSize": {"value": v["size"], "unit": "px"},
            "lineHeight": v["line"] / v["size"],
            "fontWeight": v["weight"],
            "letterSpacing": {"value": v["tracking"] * v["size"], "unit": "px"},
        }} for k, v in t["typography"]["scale"].items()},
    }
    return json.dumps(doc, indent=2) + "\n"


GENERATORS = {
    "studio.css": gen_css,
    "studio.tailwind.css": gen_tailwind,
    "studio_tokens.dart": gen_dart,
    "StudioTokens.kt": gen_kotlin,
    "StudioTokens.swift": gen_swift,
    "tokens.dtcg.json": gen_dtcg,
}


def build_tokens(tokens: dict) -> dict[str, str]:
    return {name: fn(tokens) for name, fn in GENERATORS.items()}


def cmd_tokens(args) -> int:
    tokens = load_tokens(Path(args.tokens) if args.tokens else None)
    if tokens.get("palette") == "grayscale":
        verify_grayscale(tokens)
    target = Path(args.out) if args.out else DIST
    formats = dict(zip(("css", "tailwind", "dart", "kotlin", "swift", "dtcg"), GENERATORS))
    selected = {part.strip() for part in args.format.split(",")} if args.format else formats.keys()
    unknown = selected - formats.keys()
    if unknown:
        raise ValueError(f"unknown token format(s): {', '.join(sorted(unknown))}")
    outputs = {name: GENERATORS[name](tokens) for key, name in formats.items() if key in selected}
    target.mkdir(parents=True, exist_ok=True)
    for name, content in outputs.items():
        (target / name).write_text(content, encoding="utf-8", newline="\n")
        out(f"wrote {target / name}")
    return 0


# --------------------------------------------------------------------------- safe copying

class Plan:
    """Collects additive writes; never replaces a different existing file."""

    def __init__(self, root: Path | None = None) -> None:
        self.root = root
        self.writes: list[tuple[Path, bytes]] = []
        self.same: list[Path] = []
        self.conflicts: list[tuple[Path, bytes]] = []

    def add(self, dest: Path, data: bytes) -> None:
        if self.root is not None and not dest.resolve().is_relative_to(self.root):
            raise ValueError(f"destination points outside project: {dest}")
        for parent in dest.parents:
            if (parent.exists() or parent.is_symlink()) and not parent.is_dir():
                raise ValueError(f"destination parent is not a directory: {parent}")
        if dest.is_symlink() and not dest.exists():
            self.conflicts.append((dest, data))
        elif dest.exists():
            if dest.is_file() and normalise(dest.read_bytes()) == normalise(data):
                self.same.append(dest)
            else:
                self.conflicts.append((dest, data))
        else:
            self.writes.append((dest, data))

    def report(self, base: Path, dry: bool, stage: bool = False, *, require_clean: bool = False) -> int:
        def rel(p: Path) -> str:
            try:
                return str(p.relative_to(base))
            except ValueError:
                return str(p)
        verb = "would write" if dry else "wrote"
        blocked = require_clean and bool(self.conflicts)
        if blocked:
            out("Install has conflicts. New payload files can be written after the conflicts are resolved.")
        for path, data in ([] if blocked else self.writes):
            if not dry:
                path.parent.mkdir(parents=True, exist_ok=True)
                with path.open("xb") as output:
                    output.write(data)
            out(f"  {verb:12} {rel(path)}")
        if self.same:
            out(f"  {'unchanged':12} {len(self.same)} file(s) already up to date")
        for path, data in self.conflicts:
            if stage:
                staged = path.with_name(path.name + ".studio-new")
                if dry:
                    out(f"  {'CONFLICT':12} {rel(path)} -> would stage {rel(staged)}")
                    continue
                staged.parent.mkdir(parents=True, exist_ok=True)
                try:
                    with staged.open("xb") as output:
                        output.write(data)
                except FileExistsError:
                    out(f"  {'CONFLICT':12} {rel(staged)} already exists; review that copy")
                else:
                    out(f"  {'CONFLICT':12} {rel(path)} -> staged {rel(staged)}; merge by hand")
            else:
                out(f"  {'CONFLICT':12} {rel(path)} exists and differs; left untouched")
        if self.conflicts and not stage:
            out("\nConflicting files were not changed. Re-run with --stage-conflicts to write *.studio-new copies to merge.")
        return int(bool(self.conflicts))


def normalise(data: bytes) -> bytes:
    return data.replace(b"\r\n", b"\n")


def payload_files() -> list[tuple[Path, Path]]:
    files = []
    for entry in SKILL_PAYLOAD:
        path = ROOT / entry
        if path.is_file():
            files.append((path, Path(entry)))
        elif path.is_dir():
            for f in sorted(path.rglob("*")):
                if f.is_file() and "__pycache__" not in f.parts:
                    files.append((f, f.relative_to(ROOT)))
    return files


def adapter_text(name: str) -> bytes:
    return (ROOT / "assets" / "adapters" / name).read_bytes()


def parse_agents(value: str | None, default: list[str]) -> list[str]:
    if not value:
        return default
    if value == "all":
        return AGENT_CHOICES
    agents = list(dict.fromkeys(a.strip() for a in value.split(",") if a.strip()))
    if not agents:
        raise ValueError("provide at least one agent")
    bad = [a for a in agents if a not in AGENT_CHOICES]
    if bad:
        raise SystemExit(f"unknown agent(s): {', '.join(bad)}; choose from {', '.join(AGENT_CHOICES)} or all")
    return agents


def cmd_install(args) -> int:
    if args.global_:
        if args.project:
            raise ValueError("choose a project or --global")
        agents = parse_agents(args.agents, ["claude", "codex"])
        if set(agents) - {"claude", "codex"}:
            raise ValueError("global install supports claude and codex; use a project path for other adapters")
        home = Path.home()
        targets = []
        if "claude" in agents:
            targets.append(home / ".claude" / "skills" / SKILL_NAME)
        if any(a != "claude" for a in agents):
            targets.append(home / ".agents" / "skills" / SKILL_NAME)
            if "codex" in agents:
                targets.append(Path(os.environ.get("CODEX_HOME", home / ".codex")) / "skills" / SKILL_NAME)
        plan = Plan()
        for target in targets:
            for src, rel in payload_files():
                plan.add(target / rel, src.read_bytes())
        out(f"Installing {SKILL_NAME} for: {', '.join(agents)}")
        return plan.report(home, args.dry_run, args.stage_conflicts, require_clean=True)

    project = Path(args.project or ".").resolve()
    if not project.is_dir():
        raise SystemExit(f"project directory does not exist: {project}")
    agents = parse_agents(args.agents, ["claude", "codex"])
    skill_dir = project / ".agents" / "skills" / SKILL_NAME
    plan = Plan(project)
    targets = [skill_dir]
    claude_dir = project / ".claude" / "skills" / SKILL_NAME
    if "claude" in agents and claude_dir.resolve() != skill_dir.resolve():
        targets.append(claude_dir)
    for target in targets:
        for src, rel in payload_files():
            plan.add(target / rel, src.read_bytes())
    if "cursor" in agents:
        plan.add(project / ".cursor" / "rules" / f"{SKILL_NAME}.mdc", adapter_text("cursor.mdc"))
    if "copilot" in agents:
        plan.add(project / ".github" / "instructions" / f"{SKILL_NAME}.instructions.md", adapter_text("copilot.instructions.md"))
    if "windsurf" in agents:
        plan.add(project / ".windsurf" / "rules" / f"{SKILL_NAME}.md", adapter_text("windsurf.md"))
    if "cline" in agents:
        plan.add(project / ".clinerules" / f"{SKILL_NAME}.md", adapter_text("cline.md"))
    if "gemini" in agents:
        plan.add(project / "GEMINI.md", adapter_text("GEMINI.md"))
    out(f"Installing {SKILL_NAME} into {project} for: {', '.join(agents)}")
    status = plan.report(project, args.dry_run, args.stage_conflicts, require_clean=True)
    if status == 0 and not args.dry_run:
        out("\nNext: `python .agents/skills/zora-studio/scripts/studio.py init .` to seed AGENTS.md and docs/design if this project has none.")
    return status


# --------------------------------------------------------------------------- init (project kit)

def kit_plan(project: Path) -> Plan:
    kit = ROOT / "assets" / "project-kit"
    plan = Plan(project)
    for f in sorted(kit.rglob("*")):
        if not f.is_file():
            continue
        rel = f.relative_to(kit)
        if rel.parts[0] == "skill-templates":
            dest = project / ".agents" / "skills" / f.stem / "SKILL.md"
        else:
            dest = project / rel
        plan.add(dest, f.read_bytes())
    plan.add(project / "docs" / "design" / "tokens.json", TOKENS.read_bytes())
    return plan


def cmd_init(args) -> int:
    project = Path(args.project).resolve()
    if not project.is_dir():
        raise SystemExit(f"project directory does not exist: {project}")
    out(f"Seeding the ZORA Design Skill project kit into {project}")
    plan = kit_plan(project)
    status = plan.report(project, args.dry_run, args.stage_conflicts)
    if status == 0 and not args.dry_run:
        out("\nNext: fill docs/design/DESIGN_SYSTEM.md's product section, log overrides in docs/agents/DECISIONS.md,"
            "\nthen generate a stack adapter: python .agents/skills/zora-studio/scripts/studio.py tokens --tokens docs/design/tokens.json --out <theme dir>")
    return status


# --------------------------------------------------------------------------- check (project audit)

UI_SUFFIXES = {
    "web": {".css", ".scss", ".tsx", ".jsx", ".vue", ".svelte"},
    "flutter": {".dart"},
    "compose": {".kt"},
    "swift": {".swift"},
}
SKIP_DIRS = {"node_modules", "build", "dist", "Pods", "coverage", "test", "tests", "integration_test", "__tests__"}
GENERATED_UI_DIRS = {
    "android/app/src/main/assets/public",
    "ios/App/App/public",
}
RAW_COLOUR = re.compile(r"#[0-9a-fA-F]{6}\b|#[0-9a-fA-F]{8}\b|#[0-9a-fA-F]{3}\b(?![0-9a-fA-F-])|Color\(0x[0-9A-Fa-f]{8}\)|Colors\.[a-z]+[A-Za-z0-9]*|rgba?\(\s*\d")
TOKEN_FILE_HINT = re.compile(r"(token|theme|palette|colou?r|brand|studio)", re.I)


def detect_stacks(project: Path) -> list[str]:
    stacks = []
    if (project / "package.json").exists():
        stacks.append("web")
    if (project / "pubspec.yaml").exists():
        stacks.append("flutter")
    if any(project.glob("*.gradle.kts")) or any(project.glob("settings.gradle*")):
        stacks.append("compose")
    if any(project.glob("*.xcodeproj")) or (project / "Package.swift").exists():
        stacks.append("swift")
    return stacks or ["web"]


def iter_ui_files(project: Path, stacks: list[str]):
    suffixes = set().union(*(UI_SUFFIXES[stack] for stack in stacks))
    for folder, dirs, files in os.walk(project):
        current = Path(folder)
        dirs[:] = sorted(
            d for d in dirs
            if d not in SKIP_DIRS and not d.startswith(".")
            and (current / d).relative_to(project).as_posix() not in GENERATED_UI_DIRS
        )
        for name in sorted(files):
            path = current / name
            if (path.suffix in suffixes and not path.is_symlink()
                and not path.stem.endswith((".test", ".spec", "_test"))):
                yield path


def cmd_check(args) -> int:
    project = Path(args.project).resolve()
    if not project.is_dir():
        raise ValueError(f"project directory does not exist: {project}")
    stacks = detect_stacks(project)
    issues, notes = [], []
    out(f"ZORA Design Skill check: {project} ({', '.join(stacks)})\n")

    design_docs = [p for p in ("docs/design/DESIGN_SYSTEM.md", ".ai/design/DESIGN_SYSTEM.md") if (project / p).exists()]
    if not (project / "AGENTS.md").exists():
        issues.append("AGENTS.md missing: agents have no shared entry point (run `init`).")
    if not design_docs:
        issues.append("No design system doc (docs/design/DESIGN_SYSTEM.md or .ai/design/DESIGN_SYSTEM.md).")
    else:
        notes.append(f"design doc: {design_docs[0]}")
    decisions = [p for p in ("docs/agents/DECISIONS.md", "docs/design/DESIGN_DECISIONS.md", ".ai/memory/DECISIONS.md") if (project / p).exists()]
    if not decisions:
        issues.append("No decision log for product overrides (docs/agents/DECISIONS.md).")

    for candidate in ("docs/design/tokens.json", "docs/design/DESIGN_TOKENS.json"):
        path = project / candidate
        if path.exists():
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
                version = data.get("version") or data.get("baseline", {}).get("version") if isinstance(data, dict) else None
                current = load_tokens()["version"]
                if version and version != current:
                    notes.append(f"{candidate} is v{version}; skill is v{current}. See references/workflows.md#upgrade.")
                if data.get("palette") == "grayscale":
                    verify_grayscale(data)
                if "themes" in data:
                    failing = [r for r in contrast_rows(data) if r[4] < r[5]] if "contrast" in data else []
                    for theme, fg, bg, pair, value, minimum in failing:
                        issues.append(f"contrast {theme} {fg}/{bg} {pair} = {value:.2f} < {minimum}")
            except (AttributeError, TypeError, KeyError, ValueError) as exc:
                issues.append(f"{candidate} could not be read: {exc}")

    hits: list[str] = []
    for f in iter_ui_files(project, stacks):
        rel = f.relative_to(project)
        if TOKEN_FILE_HINT.search(f.name):
            continue  # token sources and theme adapters are where raw values belong
        try:
            text = f.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        for n, line in enumerate(text.splitlines(), 1):
            stripped = line.strip()
            if stripped.startswith(("//", "/*", "*", "#!")) or "studio-allow" in line:
                continue
            if RAW_COLOUR.search(line):
                hits.append(f"{rel}:{n}: {stripped[:110]}")
    if hits:
        limit = None if args.strict else 25
        issues.append(f"{len(hits)} raw colour literal(s) outside token/theme files (mark deliberate exceptions with `studio-allow`):")
        issues.extend("    " + h for h in hits[:limit])
        if limit and len(hits) > limit:
            issues.append(f"    ... {len(hits) - limit} more (use --strict to list all)")

    for n in notes:
        out(f"note   {n}")
    for i in issues:
        out(f"issue  {i}" if not i.startswith("    ") else i)
    out(f"\n{'No issues found.' if not issues else 'Review the issues above; log intentional exceptions in the decision log.'}")
    return 1 if (issues and args.strict) else 0


# --------------------------------------------------------------------------- doctor (self-validation)

def frontmatter(text: str) -> dict:
    text = text.replace("\r\n", "\n")
    m = re.match(r"^---\n(.*?)\n---\n", text, re.S)
    if not m:
        return {}
    fields = {}
    for line in m.group(1).splitlines():
        if ":" in line and not line.startswith(" "):
            k, v = line.split(":", 1)
            fields[k.strip()] = v.strip()
    return fields


def cmd_doctor(args) -> int:
    problems: list[str] = []
    skill = frontmatter((ROOT / "SKILL.md").read_text(encoding="utf-8"))
    if skill.get("name") != SKILL_NAME:
        problems.append(f"SKILL.md name must be {SKILL_NAME}")
    if not (60 <= len(skill.get("description", "")) <= 1024):
        problems.append("SKILL.md description must be 60-1024 characters")
    lines = (ROOT / "SKILL.md").read_text(encoding="utf-8").count("\n")
    if lines > 500:
        problems.append(f"SKILL.md is {lines} lines; keep it under 500 and move detail to references/")

    for tpl in sorted((ROOT / "assets" / "project-kit" / "skill-templates").glob("*.md")):
        fm = frontmatter(tpl.read_text(encoding="utf-8"))
        if fm.get("name") != tpl.stem or len(fm.get("description", "")) < 40:
            problems.append(f"{tpl.relative_to(ROOT)}: name must equal file stem and description be >= 40 chars")

    for md in sorted(ROOT.rglob("*.md")):
        if any(p in (".archive", "node_modules", "dist") for p in md.relative_to(ROOT).parts):
            continue
        text = md.read_text(encoding="utf-8")
        text = re.sub(r"```.*?```", "", text, flags=re.S)
        for target in re.findall(r"\]\(([^)\s]+)\)", text):
            if re.match(r"^(https?:|mailto:|#)", target):
                continue
            clean = target.split("#")[0]
            if md.parent.parts[-1:] == ("project-kit",) or "project-kit" in md.parts:
                continue  # project-kit links resolve inside the target project
            if not (md.parent / clean).exists():
                problems.append(f"{md.relative_to(ROOT)}: broken link {target}")

    tokens = load_tokens()
    if tokens.get("palette") != "grayscale":
        problems.append("the ZORA baseline must declare a grayscale palette")
    verify_grayscale(tokens)
    light, dark = tokens["themes"]["light"], tokens["themes"]["dark"]
    if set(light) != set(dark):
        problems.append(f"themes differ in roles: {sorted(set(light) ^ set(dark))}")
    for theme, fg, bg, pair, value, minimum in contrast_rows(tokens):
        if value < minimum:
            problems.append(f"contrast {theme} {fg}/{bg} {pair} = {value:.2f} < {minimum}")

    for name, text in build_tokens(tokens).items():
        path = DIST / name
        if not path.exists() or normalise(path.read_bytes()) != normalise(text.encode()):
            problems.append(f"tokens/dist/{name} is stale; run `python scripts/studio.py tokens`")

    bundle = ROOT / "install-zora-studio.py"
    if bundle.exists() and normalise(bundle.read_bytes()) != normalise(render_bundle().encode()):
        problems.append("install-zora-studio.py is stale; run `python scripts/studio.py bundle`")

    if problems:
        out("Doctor found problems:\n- " + "\n- ".join(problems))
        return 1
    out(f"ZORA Design Skill v{tokens['version']} OK: skill metadata, links, {len(contrast_rows(tokens))} contrast pairs, generated tokens.")
    return 0


# --------------------------------------------------------------------------- bundle

BUNDLE_TEMPLATE = '''#!/usr/bin/env python3
"""Offline ZORA Design Skill v{version} installer. Run with --help for options."""
import base64
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

FILES = {files}

if __name__ == "__main__":
    with TemporaryDirectory(prefix="zora-studio-") as folder:
        root = Path(folder)
        for name, data in FILES.items():
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(base64.b64decode(data))
        raise SystemExit(subprocess.call([
            sys.executable, str(root / "scripts/studio.py"), "install", *sys.argv[1:]
        ]))
'''


def render_bundle() -> str:
    text_suffixes = {".css", ".dart", ".json", ".kt", ".md", ".mdc", ".py", ".svg", ".swift", ".yaml"}
    files = {}
    for src, rel in payload_files():
        data = src.read_bytes()
        if rel.suffix in text_suffixes:
            data = normalise(data)
        files[rel.as_posix()] = base64.b64encode(data).decode()
    body = "{\n" + "".join(f"    {k!r}: {v!r},\n" for k, v in files.items()) + "}"
    return BUNDLE_TEMPLATE.format(version=load_tokens()["version"], files=body)


def cmd_bundle(args) -> int:
    target = ROOT / "install-zora-studio.py"
    target.write_text(render_bundle(), encoding="utf-8", newline="\n")
    out(f"wrote {target} ({len(payload_files())} files embedded)")
    return 0


# --------------------------------------------------------------------------- main

def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="studio.py", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("doctor", help="validate this skill")
    p.set_defaults(fn=cmd_doctor)

    p = sub.add_parser("contrast", help="WCAG contrast report")
    p.add_argument("--tokens")
    p.set_defaults(fn=cmd_contrast)

    p = sub.add_parser("tokens", help="generate platform token files")
    p.add_argument("--tokens", help="token source (default: this skill's tokens/tokens.json)")
    p.add_argument("--out", help="output directory (default: tokens/dist)")
    p.add_argument("--format", help="comma list filter, e.g. css,dart")
    p.set_defaults(fn=cmd_tokens)

    p = sub.add_parser("install", help="install the skill into a project or for the user")
    p.add_argument("project", nargs="?")
    p.add_argument("--global", dest="global_", action="store_true")
    p.add_argument("--agents", help=f"comma list of {','.join(AGENT_CHOICES)} or all (default: claude,codex)")
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--stage-conflicts", action="store_true")
    p.set_defaults(fn=cmd_install)

    p = sub.add_parser("init", help="seed the project kit (AGENTS.md, docs/design, docs/agents, repo skills)")
    p.add_argument("project")
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--stage-conflicts", action="store_true")
    p.set_defaults(fn=cmd_init)

    p = sub.add_parser("check", help="audit a project against the system")
    p.add_argument("project", nargs="?", default=".")
    p.add_argument("--strict", action="store_true", help="list every hit and exit 1 on issues (CI)")
    p.set_defaults(fn=cmd_check)

    p = sub.add_parser("bundle", help="write the single-file installer")
    p.set_defaults(fn=cmd_bundle)

    args = parser.parse_args(argv)
    try:
        return args.fn(args)
    except (KeyError, OSError, TypeError, ValueError) as exc:
        warn(f"ZORA {args.cmd}: {exc}")
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
