#!/usr/bin/env python3 -I
"""English buttons and menu items are in Title Case (the-apps/SIBLINGS.md, "Språk"; Apple's guidelines). After Glimmer's.

    scripts/check-title-case.py <titles file>...     exit 0 = every title passes
    scripts/check-title-case.py --selftest           the rule against titles that must pass and titles that must not
    scripts/check-title-case.py --source             the English of every menu command, operation and button the code
                                                     names (scripts/checks.sh, so a new one is caught before a GUI run)

The titles are read from the running English app, not from the source (scripts/axtitles.swift: every item of every
menu, and every button in the states scripts/e2e-a11y.sh visits, one "menu<TAB>title" or "button<TAB>title" per line),
so a title that comes from the register, a variable or a package is checked like one written in a view.

Apple's rule: capitalise every word except articles, coordinating conjunctions and prepositions of four letters or
fewer, unless first or last; "to" in an infinitive stays lower case.
"""
import re, sys

SMALL = {"a", "an", "the", "and", "or", "but", "nor", "for", "to", "in", "of", "on", "at", "by", "as", "per", "vs", "via",
         "with", "from", "into", "onto", "over", "off", "out", "up"}   # Apple: prepositions of four letters or fewer
# Words that are never anything but small words, so a capital on one inside a title is a fault (the others can be
# adverbs: "Zoom In", "Move Up").
ALWAYS_SMALL = {"a", "an", "the", "and", "or", "of", "for", "with", "from"}
# Written their own way: units, names that are lower case, and the system's own items.
OWN_WAY = {"px", "pt", "min", "s", "x", "×", "e.g.", "presenter-2", "macOS", "iPhone", "iPad", "drommer", "fal"}
# Not titles of Drömmer's own: what the person or the test named (a talk, a file), numbers and percentages, symbols.
SKIP = re.compile(r"^(?:.*\.(?:png|jpe?g|heic|mov|mp4|drommer|pdf|html?)|Untitled.*|Namnlös.*|.*\d+ ?%.*|[^A-Za-z]*)$", re.I)

def problem(title):
    text = re.sub(r"[“\"].*?[”\"]", "Q", title)           # a quoted name inside a title is the person's
    text = re.sub(r"\(.*?\)", "", text).replace("…", "").strip()   # a parenthesis is a note, not the title
    words = [w for w in re.split(r"[\s/–—]+", text) if w]
    bad = []
    for i, word in enumerate(words):
        core = word.strip(".,:;!?'’›→+-")
        if not core or not core[0].isalpha() or core in OWN_WAY: continue
        if any(c.isupper() for c in core[1:]) and core[0].islower(): continue   # iPhone-like
        first_or_last = i == 0 or i == len(words) - 1
        if core[0].islower() and (core.lower() not in SMALL or first_or_last): bad.append(core)
        if core[0].isupper() and core.lower() in ALWAYS_SMALL and not first_or_last and not (i > 0 and words[i - 1].endswith(":")):
            bad.append(core + " (should be lower case)")
    return bad

if sys.argv[1:] == ["--selftest"]:
    good = ["Save Slide to Library", "Share with Audience…", "Import presenter-2 Talk…", "Move Up", "Show Title on the Stage",
            "Stop Presenting", "Edit in Glimmer", "Delete “Invented Talk” from the Library?", "Start or Stop Timer", "Go On by Itself"]
    wrong = ["Save slide to library", "Share With Audience…", "Start or stop timer", "Remove The Key", "Add a slide"]
    missed = [t for t in good if problem(t)] + [t for t in wrong if not problem(t)]
    if missed: print("check-title-case selftest failed:", missed); sys.exit(1)
    print(f"check-title-case selftest: {len(good)} titles pass, {len(wrong)} are caught"); sys.exit(0)

def source_titles():
    """(kind, English title) for the register's menu commands and operations, and every button the app's code names:
    Button(L10n.t("key")), Button(L10n.t(flag ? "a" : "b")) and an alert's addButton/addRiskyButton(withTitle:)."""
    import glob, os
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    table = {}
    for line in open(os.path.join(root, "scripts/strings.tsv"), encoding="utf8"):
        parts = line.rstrip("\n").split("\t")
        if len(parts) >= 2: table[parts[0]] = parts[1]
    titles = [("menu", en) for key, en in table.items() if re.match(r"(cmd|menu|op)\.", key) and "#" not in key]
    for path in glob.glob(os.path.join(root, "App/*.swift")):
        code = open(path, encoding="utf8").read()
        keys = re.findall(r'Button\(\s*L10n\.t\("([^"]+)"\)', code) + re.findall(r'withTitle:\s*L10n\.t\("([^"]+)"\)', code)
        keys += [k for pair in re.findall(r'Button\(\s*L10n\.t\(\w+ \? "([^"]+)" : "([^"]+)"\)', code) for k in pair]
        titles += [("button", table[k]) for k in keys if k in table]
    return titles

seen, fails = {}, 0
lines = [(k, t, "source") for k, t in source_titles()] if sys.argv[1:] == ["--source"] else \
        [(*line.rstrip("\n").partition("\t")[::2], path) for path in sys.argv[1:] for line in open(path, encoding="utf8")]
for kind, title, path in lines:
    if title and not SKIP.match(title): seen.setdefault((kind, title), path)
for (kind, title), path in sorted(seen.items()):
    bad = problem(title)
    if bad:
        fails += 1
        print(f"✘ {kind}: “{title}” ({', '.join(bad)})")
menus = sum(1 for k, _ in seen if k == "menu"); buttons = len(seen) - menus
print(f"{fails} of {len(seen)} titles are not in Title Case." if fails else f"All {menus} menu items and {buttons} button titles are in Title Case.")
sys.exit(1 if fails else 0)
