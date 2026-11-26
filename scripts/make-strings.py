#!/usr/bin/env python3
"""Writes App/Localizable.xcstrings from scripts/strings.tsv (key, English, Swedish; a count as key#one and key#other).
Edit the table, run this."""
import csv, json, os, sys
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rows = list(csv.DictReader(open(os.path.join(root, "scripts/strings.tsv"), encoding="utf-8"), delimiter="\t"))
strings = {}
# A count is two rows, key#one and key#other (COMFORT 20, as Jämmer's catalog): a plural variation in each language,
# used in the code through L10n.count(key, n).
for r in rows:
    key, _, form = r["key"].partition("#")
    if form:
        if form not in ("one", "other"): sys.exit(f"{r['key']}: a count's forms are #one and #other")
        entry = strings.setdefault(key, {"extractionState": "manual", "localizations": {lang: {"variations": {"plural": {}}} for lang in ("en", "sv")}})
        for lang in ("en", "sv"):
            forms = entry["localizations"][lang].get("variations", {}).get("plural")
            if forms is None or form in forms: sys.exit(f"duplicate or mixed key {r['key']}")
            forms[form] = {"stringUnit": {"state": "translated", "value": r[lang]}}
        continue
    if key in strings: sys.exit(f"duplicate key {key}")
    strings[key] = {"extractionState": "manual", "localizations": {
        lang: {"stringUnit": {"state": "translated", "value": r[lang]}} for lang in ("en", "sv")}}
out = {"sourceLanguage": "en", "strings": dict(sorted(strings.items())), "version": "1.0"}
with open(os.path.join(root, "App/Localizable.xcstrings"), "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, indent=2)
    f.write("\n")
print(f"{len(strings)} strings")
