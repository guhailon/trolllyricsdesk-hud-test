# HUD Test — minimal backboard-hosted window test (Phase 2)

A standalone test app that answers one question: **can a root launchd daemon
hold a system-level floating window visible on the home screen, across app
switches and lock/unlock, with zero dependencies?**

- Bundle ID `com.guhailong.hudtest`, version 0.1.0 / build 1, "HUD Test".
- Same binary, two modes: no argument = a simple settings page (enable/disable
  the daemon, show its status from the PID file, show its log); `-hud` = the
  HUD daemon (hand-initialized UIKit, one-time window registration, never
  rebuilt). `-check` / `-exit` work via the PID file, like TrollSpeed.
- The floating window shows only test text: a fixed string, a live counter
  (seconds since the daemon started) and the lock state, refreshed by a 1s
  timer. **No lyrics engine, no MediaRemote, no LRCLIB, no activation, no
  touch in v1, no App Group dependency.** If the window stays visible and the
  counter keeps ticking, the mechanism works; everything else is Phase 3.

## Architecture in one paragraph

This follows the TrollSpeed route proven in
`docs/ARCHITECTURE_ANALYSIS.md` §6: the HUD is not a FrontBoard scene owned
by an app process (that route dies in the background — three generations of
TrollLyricsDesk restore code all failed on device), it is a backboard-hosted
window registered once with SpringBoard's
`SBSAccessibilityWindowHostingController` at level 10000010.0, owned by a
separate root process kept alive by launchd (`KeepAlive`, `RunAtLoad`).
Lock/unlock only hides/shows the view and stops/starts the timer — the
window and the process never move, so there is nothing to "restore".

## Attribution — what was borrowed from TrollSpeed

TrollSpeed by Lessica (MIT, Copyright (c) 2023 Lessica,
https://github.com/lessica/TrollSpeed) is the source of the HUD mechanism.
Borrowed, adapted to bundle ID `com.guhailong.hudtest` and to rootless
TrollStore installs:

- `main.mm` — the `-hud` hand UIKit initialization and `-check`/`-exit`
  (from `sources/HUDApp.mm`); the HID touch callback was **not** copied.
- `HUDMainWindow` — the four system-window overrides
  (from `sources/HUDMainWindow.mm`); `_ignoresHitTest` is YES in v1 (no touch).
- `HUDMainApplicationDelegate` — one-time window registration
  (from `sources/HUDMainApplicationDelegate.mm`); the call is direct instead
  of via `NSInvocation`, same method and arguments.
- `HUDMainApplication` — dismissal fade-out handler only
  (from `sources/HUDMainApplication.mm`); the touch/event-dispatcher setup
  was **not** copied.
- `HUDRootViewController` — lock-state hide/show via
  `com.apple.springboard.lockstate` + `SBGetScreenLockStatus`
  (from `sources/HUDRootViewController.mm`); speed/FPS/gestures/prefs were
  **not** copied.
- `HUDHelper` — root persona `posix_spawn` + `launchctl load/unload` + the
  direct `-hud` spawn fallback (from `sources/HUDHelper.mm`); the plist
  install step is new (see below).
- `headers/` — the private-framework declaration headers used by the above
  (from TrollSpeed `headers/`), unchanged except for an attribution comment.
- `HUDTestDaemon.plist` — launchd keys follow TrollSpeed's
  `ch.xxtou.hudservices.plist` exactly.

New code (© 2026 顾海龙集团): `HUDLog`, `HUDPaths` (rootless path rules),
the `-install-daemon` mode, the main-app settings page, the
`UIApplicationProtectedDataDidBecomeAvailable` second unlock
trigger, and the uninstall self-cleanup (a TrollStore IPA has no `.deb`
prerm, so the daemon removes its own plist when the app is deleted).

**XExternalHUD code was NOT used** — it has no license, so nothing from it
was copied, read for copying, or re-implemented from its source. It served
only as a second witness that the same mechanism exists in an independent
implementation (see `docs/ARCHITECTURE_ANALYSIS.md` §1, claim 2).

Also **not** copied: TrollSpeed's `JetsamHelper.h` `BypassJetsamByProcess`
(zero call sites in TrollSpeed — dead code) and silent-audio keepalive
(proven insufficient on TrollLyricsDesk).

## Rootless install (the key device risk)

A `.deb` installer drops the daemon plist as root. A TrollStore IPA cannot,
so the main app installs it itself: on Enable, it spawns itself as root
(`-install-daemon`, persona uid 0 — the same mechanism TrollSpeed uses),
which copies the bundled `HUDTestDaemon.plist` template to
`/var/jb/Library/LaunchDaemons/com.guhailong.hudtest.plist`, rewriting
`ProgramArguments[0]` to the real executable path first (TrollStore may
place the `.app` anywhere). Then `launchctl load` runs, also as root.
`launchctl` is resolved at runtime (`/var/jb/usr/bin/launchctl` first); if
no `launchctl` exists the fallback is a direct root `-hud` spawn with no
launchd KeepAlive. See `TESTING.md` — this path is the main thing the
device test must prove.

## Layout

```
HUDTest/            Xcode project (single app target, ObjC++)
  main.mm           entry point, argv modes
  HUDHelper.*       enable/disable, root spawn, launchctl
  HUDPaths.*        rootless-aware paths
  HUDLog.*          shared log file
  HUDMainApplication.* / HUDMainApplicationDelegate.* / HUDMainWindow.*
  HUDRootViewController.*   floating window content + lock handling
  MainApplication.* / MainApplicationDelegate.* / MainViewController.*
  Info.plist / HUDTest.entitlements / HUDTestDaemon.plist
  headers/          TrollSpeed private-framework headers (MIT, attributed)
  Private/          minimal .tbd stubs for BackBoardServices,
                    GraphicsServices, SpringBoardServices (Xcode 26.6's SDK
                    ships no such .tbd; same pattern as TrollLyricsDesk's
                    Overlay/Private/*.tbd)
HUDTest.xcodeproj/  project + shared scheme
.github/workflows/build.yml   macOS CI: archive unsigned, zsign, IPA + dSYM
check_hudtest.py    self-check (run before pushing)
docs/ARCHITECTURE_ANALYSIS.md   Phase 1 analysis (why this route)
hidden_files/       reference clones — NEVER pushed (see .gitignore)
```

## Build

Push to `main` → GitHub Actions builds on `macos-latest` and uploads
`HUD-Test-0.1.0.ipa` + `HUD-Test-0.1.0-dSYM.zip` as run artifacts. No
secrets needed. This VM has no Xcode, so a local "build" is the self-check
only:

```
python3 check_hudtest.py
```

## Test

See `TESTING.md` — install via TrollStore, Enable, then the 5-item matrix
(home screen, app switch, lock→unlock, 10× lock→unlock, 30 min background).
Send back the log file shown in the app (or
`/var/mobile/Library/Caches/com.guhailong.hudtest.log`).
