#!/usr/bin/env python3
"""The string catalog's check (SIBLINGS "Språk"):

- every key has English and Swedish, both translated, with the same placeholders (numbered %1$@ apart from plain %@);
- every key the app uses (L10n.t / L10n.f, the register's op.* and cmd.* titles) is in the catalog;
- every key in the catalog is used;
- no user-visible text is written straight into a SwiftUI or AppKit call in App/;
- no logic compares against a catalog text (a condition on a word the user sees breaks in the other language).

Exit 1 with the findings, or print a one-line summary.
"""
import json, os, re, sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
catalog = json.load(open(os.path.join(root, "App/Localizable.xcstrings"), encoding="utf-8"))["strings"]
problems = []
placeholder = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f)")

values = {}
counts = set()   # keys with plural forms (COMFORT 20): used through L10n.count only
for key, entry in catalog.items():
    locs = entry.get("localizations", {})
    plural = {lang: locs.get(lang, {}).get("variations", {}).get("plural") for lang in ("en", "sv")}
    if any(plural.values()):
        counts.add(key)
        texts = []
        for lang in ("en", "sv"):
            forms = plural[lang] or {}
            if set(forms) != {"one", "other"}:
                problems.append(f"{key} ({lang}): a count needs exactly the forms one and other, has {sorted(forms)}")
            for form, unit in forms.items():
                value = unit.get("stringUnit", {}).get("value", "")
                if unit.get("stringUnit", {}).get("state") != "translated" or not value:
                    problems.append(f"{key} ({lang}, {form}): not translated")
                if placeholder.findall(value) != ["%lld"]:
                    problems.append(f"{key} ({lang}, {form}): a count's form has exactly one number, %lld: \"{value}\"")
                texts.append(value)
        values[key] = tuple(texts)
        continue
    for lang in ("en", "sv"):
        unit = locs.get(lang, {}).get("stringUnit", {})
        if unit.get("state") != "translated" or not unit.get("value"):
            problems.append(f"{key}: no translated {lang}")
    en = locs.get("en", {}).get("stringUnit", {}).get("value", "")
    sv = locs.get("sv", {}).get("stringUnit", {}).get("value", "")
    values[key] = (en, sv)
    if sorted(placeholder.findall(en)) != sorted(placeholder.findall(sv)):
        problems.append(f"{key}: placeholders differ: {placeholder.findall(en)} vs {placeholder.findall(sv)}")

swift = {}
for d, _, files in os.walk(os.path.join(root, "App")):
    for f in files:
        if f.endswith(".swift"):
            p = os.path.join(d, f)
            swift[os.path.relpath(p, root)] = open(p, encoding="utf-8").read()

used = set()
for path, text in swift.items():
    for m in re.finditer(r'L10n\.[tf]\(\s*"([^"\\]+)"', text):
        used.add(m.group(1))
        if m.group(1) in counts: problems.append(f"{path}: {m.group(1)} is a count; use L10n.count(key, n)")
    for m in re.finditer(r'L10n\.count\(\s*"([^"\\]+)"', text):
        used.add(m.group(1))
        if m.group(1) not in counts: problems.append(f"{path}: L10n.count(\"{m.group(1)}\") is not a count (no #one and #other)")
    # MainMenu's helper: item("menu.file.new", …).
    for m in re.finditer(r'\bitem\(\s*"([a-zA-Z.]+)"', text):
        used.add(m.group(1))
    # Keys chosen at run time: a literal ternary inside L10n.t(…), and the register's prefixes.
    for m in re.finditer(r'L10n\.[tf]\([^)]*\?\s*"([^"]+)"\s*:\s*"([^"]+)"', text):
        used.update(m.groups())
    for m in re.finditer(r'\.off\("([^"]+)"\)', text):
        used.add(m.group(1))

# A job's label is a catalog key the window shows while it runs (JobBoard.start(kind:label:) in the router).
router = open(os.path.join(root, "Packages/DrommerKit/Sources/DrommerAgent/Router.swift"), encoding="utf-8").read()
for m in re.finditer(r'label: "(job\.[a-zA-Z.]+)"', router):
    used.add(m.group(1))
register = open(os.path.join(root, "Packages/DrommerKit/Sources/DrommerAgent/Operations.swift"), encoding="utf-8").read()
for m in re.finditer(r'Operation\(name: "([a-z_]+)"', register):
    used.add("op." + m.group(1))
for m in re.finditer(r'Command\(id: "([a-zA-Z0-9.]+)"', register):
    used.add("cmd." + m.group(1))
# Every operation and command has its name in the catalog (an undo step or a menu item would show the bare key).
catalog_keys = set(line.split("\t", 1)[0] for line in open(os.path.join(root, "scripts/strings.tsv"), encoding="utf-8") if "\t" in line)
for m in re.finditer(r'Operation\(name: "([a-z_]+)"', register):
    if "op." + m.group(1) not in catalog_keys: problems.append(f"op.{m.group(1)}: an operation without a name in scripts/strings.tsv")
for m in re.finditer(r'Command\(id: "([a-zA-Z0-9.]+)"', register):
    if "cmd." + m.group(1) not in catalog_keys: problems.append(f"cmd.{m.group(1)}: a command without a name in scripts/strings.tsv")

# The provider register (DrommerAI/Providers.swift): every service shows its short terms at its key field
# (PROVIDERS rule 8) as terms.<id>, which must be in the catalog.
providers = open(os.path.join(root, "Packages/DrommerKit/Sources/DrommerAI/Providers.swift"), encoding="utf-8").read()
for m in re.finditer(r'Provider\(\s*id: "([a-z]+)"', providers):
    used.add("terms." + m.group(1))
    if "terms." + m.group(1) not in catalog_keys:
        problems.append(f"terms.{m.group(1)}: a provider without its terms in scripts/strings.tsv (PROVIDERS rule 8)")

# A family of keys chosen at run time: L10n.t("transition.\(…)") uses every key that starts with "transition.".
for text in swift.values():
    for m in re.finditer(r'L10n\.[tf]\(\s*"([a-zA-Z.]+\.)\\\(', text):
        used.update(k for k in catalog if k.startswith(m.group(1)))

# A key handed on to a helper (big("presenter.prev", …), StateBadge(key: …)) is a literal that names a key.
for text in swift.values():
    for m in re.finditer(r'"([a-z][a-zA-Z0-9]*\.[a-zA-Z0-9.]+)"', text):
        if m.group(1) in catalog:
            used.add(m.group(1))

used = {k for k in used if not k.endswith(".")}
for key in sorted(used - catalog.keys()):
    problems.append(f"{key}: used in the app but missing from the catalog")
for key in sorted(catalog.keys() - used):
    problems.append(f"{key}: in the catalog but never used")

# Text written straight into a view or a menu: Text("Word"), Button("Word"), Label("Word", …), .help("Word"), title: "Word".
literal = re.compile(r'(?:\bText|\bButton|\bLabel|\bToggle|\.help|\.navigationTitle|NSMenuItem\(title:)\(\s*"([^"\\]*[A-Za-zÅÄÖåäö][^"\\]*)"')
for path, text in swift.items():
    for m in literal.finditer(text):
        problems.append(f"{path}: text written in code instead of the catalog: \"{m.group(1)}\"")

# Logic on a word the user sees.
words = {v for pair in values.values() for v in pair if len(v) > 3}
for path, text in swift.items():
    for m in re.finditer(r'(?:==|!=|hasPrefix\(|hasSuffix\(|contains\()\s*"([^"]+)"', text):
        if m.group(1) in words:
            problems.append(f"{path}: compares against a text the user sees: \"{m.group(1)}\"")

if problems:
    print("check-strings: " + str(len(problems)) + " problem(s)")
    for p in problems:
        print("  " + p)
    sys.exit(1)
print(f"check-strings: {len(catalog)} keys in English and Swedish ({len(counts)} counts with plural forms), all used, none missing")
