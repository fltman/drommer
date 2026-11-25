#!/usr/bin/env python3
"""Typechecks every Swift snippet the GUI test scripts run (heredocs between <<'SWIFT' and SWIFT) and the helpers,
so a mistake in a script is found here and never spends a GUI run (2026-11-25: a missing import ended one)."""
import glob, os, re, subprocess, sys, tempfile
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bad = 0
with tempfile.TemporaryDirectory() as tmp:
    for script in sorted(glob.glob(os.path.join(root, "scripts", "*.sh"))):
        for i, m in enumerate(re.finditer(r"<<'SWIFT'\n(.*?)\nSWIFT", open(script).read(), re.S)):
            path = os.path.join(tmp, f"{os.path.basename(script)}-{i}.swift")
            open(path, "w").write(m.group(1))
            r = subprocess.run(["swiftc", "-typecheck", path], capture_output=True, text=True)
            if r.returncode: bad += 1; print(f"{os.path.basename(script)} snippet {i}:\n{r.stderr}")
    for helper in glob.glob(os.path.join(root, "scripts", "*.swift")):
        r = subprocess.run(["swiftc", "-typecheck", helper], capture_output=True, text=True)
        if r.returncode: bad += 1; print(f"{os.path.basename(helper)}:\n{r.stderr}")
print("check-snippets: " + ("all Swift in the test scripts typechecks" if not bad else f"{bad} problem(s)"))
sys.exit(1 if bad else 0)
