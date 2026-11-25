#!/usr/bin/env python3
"""Accessibility rules that can be read from the code (the review of 2026-11-25), run by scripts/test.sh:
- no control without a name: Picker(""), TextField("") and Button("") give VoiceOver nothing to say (labelsHidden()
  hides a real title on screen and keeps it for VoiceOver);
- no accessibilityLabel on selectable text itself: SwiftUI recurses without end when an assistive technology reads it
  (found in Glimmer and Flimmer, 2026-11-16); the name goes on a group around it."""
import os, re, sys
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
dirs = [os.path.join(root, "App"), os.path.join(root, "Packages/DrommerKit/Sources/DrommerStage")]
problems = []
for d in dirs:
    for name in sorted(os.listdir(d)):
        if not name.endswith(".swift"): continue
        lines = open(os.path.join(d, name), encoding="utf-8").read().split("\n")
        for i, line in enumerate(lines):
            code = line.split("//", 1)[0]
            if re.search(r'\b(Picker|TextField|Button|Toggle|SecureField)\(""', code):
                problems.append(f"{name}:{i+1}: a control with an empty name")
            if ".textSelection(.enabled)" in code:
                # the selectable Text's own modifier chain: until a line that closes the view or starts another
                for j in range(i + 1, min(i + 8, len(lines))):
                    nxt = lines[j].strip()
                    if not nxt.startswith("."): break
                    if nxt.startswith(".accessibilityLabel"):
                        problems.append(f"{name}:{j+1}: accessibilityLabel on selectable text (put it on a group around it)")
# Alerts: Cancel through NSAlert.addCancelButton (Esc in every language); the price question and every delete through
# addRiskyButton (never Return; COMFORT 60).
app = os.path.join(root, "App")
for name in sorted(os.listdir(app)):
    if not name.endswith(".swift") or name == "Alerts.swift": continue
    text = open(os.path.join(app, name), encoding="utf-8").read()
    if re.search(r'addButton\(withTitle:\s*L10n\.t\("common\.cancel"\)\)', text):
        problems.append(f"{name}: an alert's Cancel without addCancelButton (Esc wouldn't answer it in Swedish)")
    for m in re.finditer(r'addButton\(withTitle:\s*L10n\.t\("([a-zA-Z.]+)"\)', text):
        if any(w in m.group(1) for w in ("delete", "remove", "generate", "describe", "Accept", "pay")):
            problems.append(f"{name}: \"{m.group(1)}\" deletes, costs or sends: use addRiskyButton")
paid = open(os.path.join(app, "AIActions.swift"), encoding="utf-8").read()
if "a.addRiskyButton(button)" not in paid or "addCancelButton()" not in paid:
    problems.append("AIActions.swift: the price question must have addCancelButton and addRiskyButton for the paid button")

if problems:
    print(f"check-a11y: {len(problems)} problem(s)"); [print("  " + p) for p in problems]; sys.exit(1)
print("check-a11y: every control has a name; no label on selectable text")
