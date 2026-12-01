#!/usr/bin/env python3
"""Drömmer's colours, not the system's (2026-12-01, Anders: "a user's system accent must not change Drömmer's
identity colour"; the contrast pass: macOS's own secondary grey is 3.4 : 1 on the light sheets).

In App/ and the DrommerKit sources:
- no system accent where Nattblå belongs: Color.accentColor / .accentColor, NSColor.controlAccentColor, .blue,
  systemBlue, NSColor.blue (Theme.accent and Theme.accentFill instead);
- no system greys for text: .foregroundStyle(.secondary / .tertiary / .quaternary) (Theme.secondary instead);
- SwiftUI is hosted only through App/WindowHosting.swift (hostingController, hostingView, NSWindow.host), which tints
  each window's root with Drömmer's accent for its chrome: macOS gives the app's own AccentColor only while the user's
  system accent is Multicolor, so a window that sets none shows the user's colour;
- the asset catalog's AccentColor is Theme.accentFill (ThemeColors.accentFill), the colour macOS gives the app's own
  controls when the user's system accent is Multicolor.
Comments are skipped. `--selftest` proves each rule catches its case.
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
RULES = [
    (re.compile(r"(?<![\w.])(?:Color)?\.accentColor\b"), "the system accent (.accentColor): use Theme.accent or Theme.accentFill"),
    (re.compile(r"\bcontrolAccentColor\b"), "the system accent (controlAccentColor): use Theme.accent or Theme.accentFill"),
    (re.compile(r"(?<![\w])(?:Color|NSColor)?\.(?:blue|systemBlue)\b(?!\w)"), "a system blue: use Theme.accent or Theme.accentFill"),
    (re.compile(r"foregroundStyle\(\s*\.(?:secondary|tertiary|quaternary)\s*\)"), "a system grey for text: use Theme.secondary"),
    (re.compile(r"\?\s*\.(?:secondary|tertiary)\s*:|:\s*\.(?:secondary|tertiary)\s*\)"), "a system grey for text: use Theme.secondary"),
    (re.compile(r"\bLabeledContent\(.*?,\s*value:"), "LabeledContent(_:value:) draws its value in the system's grey: give it a Text in Theme.secondary"),
]


HOSTING = re.compile(r"\bNSHosting(?:Controller|View)\s*\(\s*rootView:|\bCountedHosting\s*\(")
HOSTING_HOME = "App/WindowHosting.swift"


def code(line: str) -> str:
    """The line without a // comment (not inside a string: good enough for this source)."""
    i = line.find("//")
    return line if i < 0 else line[:i]


def scan(text: str, name: str) -> list[str]:
    out = []
    in_doc = False
    for n, line in enumerate(text.splitlines(), 1):
        s = line.strip()
        if s.startswith("/*"):
            in_doc = "*/" not in s
            continue
        if in_doc:
            in_doc = "*/" not in s
            continue
        c = code(line)
        for rx, why in RULES:
            if rx.search(c):
                out.append(f"{name}:{n}: {why}\n    {s}")
        if name != HOSTING_HOME and HOSTING.search(c):
            out.append(f"{name}:{n}: SwiftUI hosted without Drömmer's tint: use hostingController/hostingView/host(_:_:)\n    {s}")
    return out


def accent_asset() -> list[str]:
    asset = ROOT / "App/Assets.xcassets/AccentColor.colorset/Contents.json"
    theme = (ROOT / "Packages/DrommerKit/Sources/DrommerCore/Contrast.swift").read_text()
    m = re.search(r"accentFill: UInt32 = 0x([0-9A-Fa-f]{6})", theme)
    if not m:
        return ["Contrast.swift: ThemeColors.accentFill not found"]
    want = m.group(1).upper()
    colours = json.loads(asset.read_text())["colors"]
    out = []
    for c in colours:
        comp = c["color"]["components"]
        got = "".join(f"{int(comp[k], 16) if comp[k].startswith('0x') else round(float(comp[k]) * 255):02X}" for k in ("red", "green", "blue"))
        if got != want:
            out.append(f"{asset.relative_to(ROOT)}: AccentColor is #{got}, ThemeColors.accentFill is #{want}")
    return out


def selftest() -> None:
    bad = [
        "Text(x).foregroundStyle(.secondary)", ".tint(.accentColor)", "Color.accentColor", "NSColor.controlAccentColor",
        ".foregroundStyle(.blue)", "NSColor.systemBlue", ".foregroundStyle(on ? .secondary : .primary)",
        ".foregroundStyle(on ? .primary : .tertiary)", 'LabeledContent(r.0, value: r.1)', 'LabeledContent(L10n.t("a"), value: x)',
    ]
    good = [
        "Text(x).foregroundStyle(Theme.secondary)", ".tint(Theme.accent)", "// .accentColor is the system's",
        "let blueprint = 1", "case .blueSky:", "Theme.accentFill", "hostingController(SettingsView(), .system)",
    ]
    assert scan("w.contentView = NSHostingView(rootView: V())", "App/X.swift"), "raw hosting not caught"
    assert not scan("NSHostingController(rootView: view.chromeTint(chrome))", HOSTING_HOME), "hosting home flagged"
    for b in bad:
        assert scan(b, "t"), f"not caught: {b}"
    for g in good:
        assert not scan(g, "t"), f"false alarm: {g}"
    print("check-colours selftest: ok")


def main() -> int:
    if "--selftest" in sys.argv:
        selftest()
        return 0
    found = []
    for folder in ("App", "Packages/DrommerKit/Sources"):
        for p in sorted((ROOT / folder).rglob("*.swift")):
            found += scan(p.read_text(), str(p.relative_to(ROOT)))
    found += accent_asset()
    for f in found:
        print(f)
    if found:
        print(f"check-colours: {len(found)} place(s) use the system's colours where Drömmer's belong")
        return 1
    print("check-colours: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
