#!/usr/bin/env python3
"""Every text field in App/ follows a value set through accessibility (COMFORT 83): each SwiftUI TextField and
SecureField bound to text carries .followsAccessibilityValue(<its binding>) in its own modifier chain (on the
constructor's line, or a following line that starts with "."). Without it, Voice Control's text shows in the field and
never reaches the binding, so Done, Save or Test acts on the old text (DrommerStage/AXValueFollower.swift).
  python3 -I scripts/check-ax-follow.py [--selftest]"""
import os, re, sys

FIELD = re.compile(r'\b(TextField|SecureField)\(')


def problems_in(name, text):
    lines = text.split("\n")
    out = []
    for i, line in enumerate(lines):
        code = line.split("//", 1)[0]
        for m in FIELD.finditer(code):
            if "text:" not in code[m.end():] and not any("text:" in l for l in lines[i + 1:i + 3]):
                continue   # not bound to text (a number with a format): not covered by the follower
            chain = [code[m.end():]]
            for nxt in lines[i + 1:i + 12]:
                s = nxt.strip()
                if not s.startswith("."): break
                chain.append(s)
            if not any(".followsAccessibilityValue(" in c for c in chain):
                out.append(f"{name}:{i + 1}: a {m.group(1)} without .followsAccessibilityValue(…)")
    return out


def selftest():
    good = 'TextField("A", text: $a).followsAccessibilityValue($a)\n    .onSubmit { }\n'
    good2 = 'SecureField("K", text: $k)\n    .labelsHidden()\n    .followsAccessibilityValue($k)\n'
    bad = 'TextField("A", text: $a)\n    .onSubmit { }\n'
    bad2 = 'SecureField("K", text: $k).onSubmit { save() }\nButton("Save") { }.followsAccessibilityValue($k)\n'
    comment = '// TextField("A", text: $a) in a comment\n'
    assert problems_in("t", good) == [] and problems_in("t", good2) == [] and problems_in("t", comment) == []
    assert len(problems_in("t", bad)) == 1, problems_in("t", bad)
    assert len(problems_in("t", bad2)) == 1, "the follower on the next view isn't the field's"
    print("check-ax-follow --selftest: ok")


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        selftest(); sys.exit(0)
    app = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "App")
    found, fields = [], 0
    for name in sorted(os.listdir(app)):
        if not name.endswith(".swift"): continue
        text = open(os.path.join(app, name), encoding="utf-8").read()
        fields += sum(len(FIELD.findall(l.split("//", 1)[0])) for l in text.split("\n"))
        found += problems_in(name, text)
    if found:
        print(f"check-ax-follow: {len(found)} problem(s)"); [print("  " + p) for p in found]; sys.exit(1)
    print(f"check-ax-follow: all {fields} text fields follow a value set through accessibility")
