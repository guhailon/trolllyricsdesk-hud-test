# HUD Test — minimal backboard-hosted window test (Phase 3: lyrics via snapshot)

A standalone test app that answers one question: **can a root launchd daemon
hold a system-level floating window visible on the home screen, across app
switches and lock/unlock, with zero dependencies?**

- Bundle ID `com.guhailong.hudtest`, version 0.2.0 / build 2, "HUD Test".
- Same binary, two modes: no argument = a simple settings page (enable/disable
  the daemon, show its status from the PID file, show its log); `-hud` = the
  HUD daemon (hand-initialized UIKit, one-time window registration, never
  rebuilt). `-check` / `-exit` work via the PID file, like TrollSpeed.
- The floating window shows the live lyric line when the main
  TrollLyricsDesk app (1.0.6/build 28) is playing music: current line in
  bold, song title (`歌名 · 歌手`) above it, previous/next line dimmed
  below — read once a second from the shared App Group snapshot
  (`lyric.snapshot`, see `docs/RUN_0.2.0.md`). With no music / no snapshot
  it falls back to the old test text (`HUD TEST / T+Ns · UNLOCKED`), never
  a blank window. **Still no MediaRemote, no LRCLIB, no activation, no
  touch in the daemon** — the snapshot is written by the main app, the
  daemon only reads it. The 0.1.0 mechanism (backboard window, root daemon)
  is unchanged underneath.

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
                             (0.2.0: lyric display, fallback test text)
  HUDLyricsSnapshot.*       read-only App Group snapshot reader (0.2.0)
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

Push to `hud-0.2.0` → GitHub Actions builds on `macos-latest` and uploads
`HUD-Test-0.2.0.ipa` + `HUD-Test-0.2.0-dSYM.zip` as run artifacts. No
secrets needed. This VM has no Xcode, so a local "build" is the self-check
only:

```
python3 check_hudtest.py
```

## Test

See `TESTING.md` — install via TrollStore, Enable, then the lyric matrix
(a–e: follow the line, song change, pause/resume, no-music fallback,
lock→unlock with lyrics) plus the 0.1.0 five-item mechanism matrix kept
as a regression. Send back the log file shown in the app (or
`/var/mobile/Library/Caches/com.guhailong.hudtest.log`).
