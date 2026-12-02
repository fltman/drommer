#!/usr/bin/env python3
"""Sparkle as Drömmer has it (2026-12-02, as Jämmer): the pinned archive, the framework embedded and signed, its
licence in the app, the feed and the sandbox's installer launcher in Info.plist, the two mach-lookup names in the
entitlements, an updater that never starts in Debug, the release signing Sparkle from the inside out, and an appcast
template whose download's name is percent-encoded from NFC (Drömmer → Dr%C3%B6mmer) and whose items agree. Run by
scripts/checks.sh."""
import os, re, sys, unicodedata, urllib.parse, xml.etree.ElementTree as ET
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
read = lambda p: open(os.path.join(root, p), encoding="utf-8").read()
problems = []
def need(cond, msg):
    if not cond: problems.append(msg)

fetch, yml, updates = read("scripts/fetch-sparkle.sh"), read("project.yml"), read("App/Updates.swift")
sign, menu = read("scripts/sign-release.sh"), read("App/MainMenu.swift")
need("version=2.10.1" in fetch and "sha=1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27" in fetch, "fetch-sparkle.sh isn't pinned to 2.10.1 and its SHA-256")
need("DROMMER_FETCH_ALLOWED" in fetch, "fetch-sparkle.sh doesn't wait for Anders's yes")
need("Packages/DrommerKit/Vendor/" in read(".gitignore"), "the vendored Sparkle isn't ignored by git")
need(re.search(r"- framework: Packages/DrommerKit/Vendor/Sparkle/Sparkle\.framework\s+embed: true\s+codeSign: true", yml), "project.yml doesn't embed and sign Sparkle.framework")
need("Sparkle-LICENSE.txt" in yml, "Sparkle's licence isn't copied into the app")
need("CFBundleShortVersionString: $(MARKETING_VERSION)" in yml and "CFBundleVersion: $(CURRENT_PROJECT_VERSION)" in yml,
     "Info.plist doesn't take its version from MARKETING_VERSION and CURRENT_PROJECT_VERSION (Sparkle compares them)")
need("SUFeedURL: https://drommer.brattoo.com/appcast.xml" in yml, "SUFeedURL isn't https://drommer.brattoo.com/appcast.xml")
need("SUEnableInstallerLauncherService: true" in yml, "a sandboxed app needs Sparkle's installer launcher (SUEnableInstallerLauncherService)")
need("$(PRODUCT_BUNDLE_IDENTIFIER)-spks" in yml and "$(PRODUCT_BUNDLE_IDENTIFIER)-spki" in yml, "the entitlements lack Sparkle's two mach-lookup names")
need(re.search(r"SUPublicEDKey: [A-Za-z0-9+/]{43}=", yml), "Info.plist lacks the update key's public half (SUPublicEDKey, 32 bytes in base64)")
need(re.search(r"#if DEBUG\s+false\s+#else", updates), "the updater must never start in a Debug build")
need("SUPublicEDKey" in updates, "the updater must start only with the update key")
need("Updates.shared.start()" in read("App/AppDelegate.swift"), "the app never starts the updater")
need("menu.app.checkForUpdates" in menu, "no Check for Updates… in the app menu")
order = [sign.find(s) for s in ['Installer.xpc"', 'Downloader.xpc"', 'sign "$fw/Autoupdate"', 'sign "$fw/Updater.app"', 'Sparkle.framework"\n', 'sign --entitlements "$ent" "$app"']]
need(all(i >= 0 for i in order) and order == sorted(order), "sign-release.sh doesn't sign Sparkle from the inside out, then the app")

# The appcast template.
tpl = read("Config/appcast-template.xml")
ns = {"sparkle": "http://www.andymatuschak.org/xml-namespaces/sparkle"}
try:
    channel = ET.fromstring(tpl).find("channel")
except ET.ParseError as e:
    channel = None; problems.append(f"the appcast template isn't XML: {e}")
if channel is not None:
    items = channel.findall("item")
    need(items, "the appcast has no item")
    # The newest item is the app as it is built now: its version and build number.
    mv = re.search(r'MARKETING_VERSION: "([^"]+)"', yml); bv = re.search(r'CURRENT_PROJECT_VERSION: "([^"]+)"', yml)
    if items and mv and bv:
        top = items[0]
        need(top.findtext("sparkle:shortVersionString", namespaces=ns) == mv.group(1), f"the appcast's newest item isn't {mv.group(1)}")
        need(top.findtext("sparkle:version", namespaces=ns) == bv.group(1), f"the appcast's newest build isn't {bv.group(1)}")
    name = unicodedata.normalize("NFC", "Drömmer")
    for it in items:
        v = it.findtext("sparkle:shortVersionString", namespaces=ns) or ""
        url = it.find("enclosure").get("url") if it.find("enclosure") is not None else ""
        want = "https://drommer.brattoo.com/releases/" + urllib.parse.quote(f"{name}-{v}.zip")
        need(url == want, f"version {v}'s download is {url}, not {want}")
        need(it.findtext("title") == f"Version {v}", f"version {v}'s title differs")
        for lang, link in [("en", it.find("sparkle:releaseNotesLink", ns))]:
            need(link is not None and link.text == f"https://drommer.brattoo.com/releases/notes/{v}.en.html", f"version {v}'s English notes link differs")
        need(it.findtext("sparkle:minimumSystemVersion", namespaces=ns) == "27.0", f"version {v} doesn't ask for macOS 27")
    need("--" not in re.sub(r"<!--|-->", "", tpl.split("<rss")[0]), "the template's comment holds two hyphens in a row")

if problems:
    print(f"check-sparkle: {len(problems)} problem(s)"); [print("  " + p) for p in problems]; sys.exit(1)
print("check-sparkle: the pin, the framework, Info.plist, the entitlements, signing and the appcast template agree")
