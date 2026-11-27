#!/usr/bin/env python3
"""Self-check for the HUD Test project (Phase 3).

Run from the repo root:  python3 check_hudtest.py
Checks: project file references exist, no hardcoded version in source,
entitlements present with the required keys, LICENSE/README attribution
present, the TrollSpeed reference clone is NOT tracked, no forbidden
code (XExternalHUD / JetsamHelper / MediaRemote / silent-audio
keepalive) in the new sources. The App Group snapshot transport
(group.com.hailong.TrollLyricsDesk, key "lyric.snapshot") IS required
in 0.2.0 — it is the designed transport, not a forbidden dependency.
Exit 0 = all PASS.
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(ROOT, "HUDTest")
fails = []


def check(cond, msg):
    print(("PASS " if cond else "FAIL ") + msg)
    if not cond:
        fails.append(msg)


def read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


# --- 1. project file references exist --------------------------------------
pbx = os.path.join(ROOT, "HUDTest.xcodeproj", "project.pbxproj")
check(os.path.exists(pbx), "project.pbxproj exists")
pbx_text = read(pbx) if os.path.exists(pbx) else ""
missing = []
for m in re.finditer(
    r"isa = PBXFileReference;\n\t\t\tlastKnownFileType = [^;]+;\n\t\t\tname = \"([^\"]+)\";\n\t\t\tpath = \"([^\"]+)\";",
    pbx_text,
):
    name, path = m.group(1), m.group(2)
    if path.endswith((".framework", ".app")):
        continue
    found = any(
        os.path.exists(os.path.join(ROOT, "HUDTest", p))
        for p in (path, os.path.join("headers", path))
    )
    if not found:
        missing.append(path)
check(not missing, f"all pbxproj file refs exist on disk (missing: {missing})")
check(pbx_text.count("{") == pbx_text.count("}"), "pbxproj braces balanced")
defined = set(re.findall(r"^\t\t([0-9A-F]{24}) /\*", pbx_text, re.M))
referenced = set(re.findall(r"\b([0-9A-F]{24})\b", pbx_text))
check(not (referenced - defined), "all pbxproj UUID references defined")

# --- 1b. every quoted #import resolves to a file in the project -------------
missing_imports = []
for dirpath, _dirs, files in os.walk(SRC):
    for fn in files:
        if fn.endswith((".mm", ".h")):
            for m in re.finditer(r'#import\s+"([^"]+)"', read(os.path.join(dirpath, fn))):
                imp = m.group(1)
                if not (os.path.exists(os.path.join(SRC, imp))
                        or os.path.exists(os.path.join(SRC, "headers", imp))):
                    missing_imports.append(f"{fn}: {imp}")
check(not missing_imports,
      f"all quoted imports resolve (missing: {missing_imports})")

# --- 2. no hardcoded version in source --------------------------------------
# Version lives only in project.pbxproj (MARKETING_VERSION / CURRENT_PROJECT_VERSION)
# and is read from the bundle at runtime (MainViewController). Info.plist uses
# $(MARKETING_VERSION) / $(CURRENT_PROJECT_VERSION) placeholders.
bad_version = []
for dirpath, _dirs, files in os.walk(SRC):
    for fn in files:
        if fn.endswith((".mm", ".h")):
            p = os.path.join(dirpath, fn)
            if "0.1.0" in read(p):
                bad_version.append(os.path.relpath(p, ROOT))
check(not bad_version, f"no hardcoded version in source (found in: {bad_version})")
check("$(MARKETING_VERSION)" in read(os.path.join(SRC, "Info.plist")),
      "Info.plist uses $(MARKETING_VERSION)")
check("$(CURRENT_PROJECT_VERSION)" in read(os.path.join(SRC, "Info.plist")),
      "Info.plist uses $(CURRENT_PROJECT_VERSION)")
check("MARKETING_VERSION = 0.2.0" in pbx_text, "pbxproj MARKETING_VERSION = 0.2.0")
check("CURRENT_PROJECT_VERSION = 2" in pbx_text, "pbxproj CURRENT_PROJECT_VERSION = 2")
check("PRODUCT_BUNDLE_IDENTIFIER = com.guhailong.hudtest" in pbx_text,
      "pbxproj bundle ID com.guhailong.hudtest")

# --- 3. entitlements ---------------------------------------------------------
ent = read(os.path.join(SRC, "HUDTest.entitlements"))
required_keys = [
    "com.apple.private.security.no-sandbox",
    "platform-application",
    "get-task-allow",
    "com.apple.frontboard.launchapplications",
    "com.apple.backboard.client",
    "com.apple.QuartzCore.displayable-context",
    "com.apple.QuartzCore.secure-mode",
    "com.apple.springboard.accessibility-window-hosting",
    "com.apple.springboard-ui.client",
    "com.apple.private.kernel.jetsam",
    "com.apple.private.memorystatus",
    "com.apple.private.persona-mgmt",
    "com.apple.runningboard.assertions.frontboard",
    "com.apple.security.exception.mach-lookup.global-name",
    "com.apple.security.iokit-user-client-class",
    "com.apple.security.application-groups",
]
for key in required_keys:
    check(key in ent, f"entitlements contain {key}")
for absent in ["com.apple.mediaremote", "hid.client", "hid.manager"]:
    check(absent not in ent.lower(), f"entitlements do NOT contain {absent}")

# --- 3b. vendored .tbd stubs (linked by path from OTHER_LDFLAGS) -------------
# Xcode 26.6's iOS SDK has no BackBoardServices/GraphicsServices/
# SpringBoardServices .tbd, so minimal stubs ship in HUDTest/Private/
# (same pattern as TrollLyricsDesk's Overlay/Private/*.tbd).
tbd_symbols = {
    "BackBoardServices.tbd": ["_BKSDisplayServicesStart"],
    "GraphicsServices.tbd": ["_GSInitialize", "_GSEventInitialize", "_GSEventPushRunLoopMode"],
    "SpringBoardServices.tbd": ["_SBSSpringBoardServerPort", "_SBGetScreenLockStatus"],
}
for tbd, syms in tbd_symbols.items():
    p = os.path.join(SRC, "Private", tbd)
    check(os.path.exists(p), f"vendored stub exists: HUDTest/Private/{tbd}")
    if os.path.exists(p):
        t = read(p)
        check("!tapi-tbd-v3" in t, f"{tbd} is a tapi-tbd-v3 stub")
        check("PrivateFrameworks/%s.framework/%s" % (tbd[:-4], tbd[:-4]) in t,
              f"{tbd} install-name points at the on-device framework")
        for s in syms:
            check(s in t, f"{tbd} exports {s}")
check("BackBoardServices.tbd" in pbx_text and "GraphicsServices.tbd" in pbx_text
      and "SpringBoardServices.tbd" in pbx_text,
      "pbxproj OTHER_LDFLAGS links the three vendored .tbd stubs")
check("-weak_framework" not in pbx_text,
      "pbxproj does NOT use -weak_framework (SDK has no such .tbd)")

# --- 4. daemon plist template --------------------------------------------------
daemon = read(os.path.join(SRC, "HUDTestDaemon.plist"))
for key in ["com.guhailong.hudtest", "KeepAlive", "RunAtLoad", "UserName",
            "<string>root</string>", "ProcessType", "Interactive",
            "ThrottleInterval", "EnablePressuredExit", "RunningBoard"]:
    check(key in daemon, f"daemon plist contains {key}")
check('"-hud"' in daemon or "<string>-hud</string>" in daemon,
      "daemon plist runs -hud")

# --- 5. LICENSE / README attribution -------------------------------------------
lic = read(os.path.join(ROOT, "LICENSE"))
check("Lessica" in lic and "2023" in lic, "LICENSE names Lessica (2023)")
check("MIT License" in lic, "LICENSE is MIT text")
check("顾海龙" in lic, "LICENSE names 顾海龙集团")
readme = read(os.path.join(ROOT, "README.md"))
check("Lessica" in readme and "TrollSpeed" in readme,
      "README attributes TrollSpeed / Lessica")
check("XExternalHUD" in readme and "NOT" in readme,
      "README states XExternalHUD code was NOT used")

# --- 6. reference clone must NOT be tracked -------------------------------------
tracked = subprocess.run(
    ["git", "ls-files"], cwd=ROOT, capture_output=True, text=True
).stdout.splitlines() if os.path.isdir(os.path.join(ROOT, ".git")) else []
check(not any(f.startswith("hidden_files/") for f in tracked),
      "git ls-files contains no hidden_files/ entries")
check(os.path.exists(os.path.join(ROOT, ".gitignore")), ".gitignore exists")
check("hidden_files/" in read(os.path.join(ROOT, ".gitignore")),
      ".gitignore excludes hidden_files/")

# --- 7. forbidden code must not be in the new sources ---------------------------
# headers/ holds TrollSpeed's private-framework declarations; a declaration
# there is not a use, so the HID needle is checked only in real sources.
sources = ""
sources_no_headers = ""
for dirpath, _dirs, files in os.walk(SRC):
    for fn in files:
        if fn.endswith((".mm", ".h")):
            text = read(os.path.join(dirpath, fn))
            sources += text
            if "headers" not in os.path.relpath(dirpath, SRC).split(os.sep):
                sources_no_headers += text
for needle, why in [
    ("BypassJetsamByProcess", "dead JetsamHelper code must not be copied"),
    ("JetsamHelper", "JetsamHelper must not be copied"),
    ("MediaRemote", "no MediaRemote in this project"),
    ("XExternalHUD", "XExternalHUD code must never be copied"),
    ("AVAudioEngine", "no silent-audio keepalive (proven insufficient)"),
    ("FBScene", "no FrontBoard scene in the HUD route"),
    ("FBSystemShell", "no FrontBoard shell in the HUD route"),
]:
    check(needle not in sources, f"sources do NOT contain {needle} ({why})")
# 0.2.0: the App Group snapshot transport is REQUIRED, not forbidden.
# The daemon reads the snapshot the main app writes — same group, same key.
check("lyric.snapshot" in sources,
      'sources contain snapshot key "lyric.snapshot"')
check("group.com.hailong.TrollLyricsDesk" in sources,
      "sources contain App Group group.com.hailong.TrollLyricsDesk")
check("BKSHIDEventRegisterEventCallback" not in sources_no_headers,
      "sources do NOT call BKSHIDEventRegisterEventCallback (no HID touch pipeline in v1)")

# --- 8. mechanism markers that MUST be present ----------------------------------
for needle, why in [
    ("10000010.0", "window level 10000010.0"),
    ("registerWindowWithContextID", "one-time window registration"),
    ("_isSystemWindow", "system window override"),
    ("_isWindowServerHostingManaged", "hosting-managed override"),
    ("_isSecure", "secure window override"),
    ("com.apple.springboard.lockstate", "lock-state notification"),
    ("GSInitialize()", "hand UIKit init: GSInitialize"),
    ("BKSDisplayServicesStart()", "hand UIKit init: BKSDisplayServicesStart"),
    ("UIApplicationInitialize()", "hand UIKit init: UIApplicationInitialize"),
    ("__completeAndRunAsPlugin", "hand UIKit init: __completeAndRunAsPlugin"),
    ("CFRunLoopRun()", "daemon run loop"),
    ("SBSpringBoardDidLaunchNotification", "SpringBoard relaunch handler"),
    ("posix_spawnattr_set_persona_uid_np", "root persona spawn"),
    ("launchctl", "launchctl load/unload"),
    ("lyric.snapshot", "snapshot key read from the App Group"),
    ("application-groups", "App Group snapshot transport"),
    ("group.com.hailong.TrollLyricsDesk", "shared App Group ID"),
]:
    check(needle in sources, f"sources contain {needle} ({why})")

print()
if fails:
    print("FAILURES: %d" % len(fails))
    sys.exit(1)
print("ALL CHECKS PASSED")
