#!/usr/bin/env python3
"""Writes App/Localizable.xcstrings from scripts/strings.tsv (key, English, Swedish). Edit the table, run this."""
import csv, json, os, sys
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rows = list(csv.DictReader(open(os.path.join(root, "scripts/strings.tsv"), encoding="utf-8"), delimiter="\t"))
strings = {}
for r in rows:
    if r["key"] in strings: sys.exit(f"duplicate key {r['key']}")
    strings[r["key"]] = {"extractionState": "manual", "localizations": {
        lang: {"stringUnit": {"state": "translated", "value": r[lang]}} for lang in ("en", "sv")}}
out = {"sourceLanguage": "en", "strings": dict(sorted(strings.items())), "version": "1.0"}
with open(os.path.join(root, "App/Localizable.xcstrings"), "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, indent=2)
    f.write("\n")
print(f"{len(strings)} strings")
