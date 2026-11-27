# HUD Test 0.1.0 — device test plan

Target phone: iPhone 11 / iOS 16.5 / Dopamine (rootless, TrollStore).
Test app: **HUD Test** (`com.guhailong.hudtest`), installed from
`HUD-Test-0.1.0.ipa` via TrollStore. The floating window shows only:

```
HUD TEST
T+123s · UNLOCKED
```

`T+` counts seconds since the HUD daemon started. If the number keeps
growing, the daemon process is alive and its 1s timer is running. If the
window is visible at all, the backboard-hosted window registration works.

## Install

1. Send the IPA to the phone, open in TrollStore, Install.
2. Open **HUD Test** (home screen icon; it may show a plain white icon —
   the test build has no app icon yet, that is expected).
3. Tap **Enable HUD daemon**. Wait ~5 seconds. Status should read
   **Daemon: RUNNING (pid N)** and the floating pill should appear near the
   top of the screen (also visible on the home screen after pressing Home).
4. If the status stays NOT RUNNING after 10 seconds, tap **Refresh log**
   and send the log (see "Logs to send back") — do not retry Enable
   repeatedly; the log tells us which step failed.

## Disable / uninstall

- **Disable HUD daemon** in the app: the pill fades out and the daemon
  stops. Re-enable any time.
- Deleting the app: the daemon notices the app is gone, removes its own
  launchd plist and exits by itself. If the pill is still there a minute
  after deleting the app, reboot once and tell us.

## The 5-item test matrix

Do the items in order. For each: what to do, what to look for, and which
log lines prove it (the app shows the log; **Refresh log** re-reads it).

### (1) Return to home screen
- **Do:** Enable the daemon, then press Home (or swipe up) to the home screen.
- **Look for:** the `HUD TEST / T+Ns` pill visible on the home screen,
  counter increasing every second.
- **Log proves it:** `hud: window registered contextId=...` (once, at start)
  and `hud: tick T+60s (daemon alive)` every 60s.

### (2) Switch apps
- **Do:** open any other app (e.g. Settings, Safari), then switch to another
  app, then come back.
- **Look for:** the pill stays visible on top of every app, counter keeps
  increasing (no reset to a small number — a reset means the daemon died
  and launchd restarted it).
- **Log proves it:** no new `hud: start pid ...` line during the switches;
  `tick` lines keep the same run going.

### (3) Lock → unlock (once)
- **Do:** lock the phone, wait 10 seconds, unlock.
- **Look for:** while locked, nothing to see (screen off). After unlock, the
  pill is back on the home screen (or lock screen wallpaper, then home
  screen) with the counter still increasing. The pill must appear **without
  opening the HUD Test app**.
- **Log proves it:** `hud: locked, view hidden` then
  `hud: unlocked, view shown`, with no `hud: start` in between.

### (4) 10 consecutive lock → unlock cycles
- **Do:** lock, wait ~5 seconds, unlock, wait ~5 seconds — 10 times in a row.
- **Look for:** the pill comes back every single time, counter never resets,
  no missing cycle. If any cycle fails, note which cycle number it was.
- **Log proves it:** 10 × (`locked, view hidden` → `unlocked, view shown`),
  zero `hud: start` lines in between, `tick` lines continuing.

### (5) Background running 30 minutes
- **Do:** enable the daemon, lock the phone, leave it alone for 30 minutes
  (use other apps or just leave it locked — do not open HUD Test).
- **Look for:** after 30 minutes, unlock: pill visible, counter shows
  ~1800s or more. This is the survival test — TrollLyricsDesk's old
  app-process route died after ~3 minutes in the background.
- **Log proves it:** `tick` lines spanning the whole 30 minutes, no
  `hud: start` restart in the middle.

## Pass / fail

- **PASS:** all 5 items show the pill + a never-resetting counter, and the
  log matches the "proves it" lines above.
- **FAIL (useful):** any item where the pill is missing or the counter
  reset — send the log plus which item and what you saw. A clean failure
  with a log tells us exactly which step broke (spawn / registration /
  lock handling / survival).

## Logs to send back

In the app, tap **Refresh log** and screenshot the log, or copy the file
`/var/mobile/Library/Caches/com.guhailong.hudtest.log` and send it as a
file (full text, not a screenshot, if possible). Always include:
- which of the 5 items you ran, and for each: pill visible? counter correct?
- the full log file.

## Known risks (what this test is designed to expose)

1. **Rootless daemon install (biggest risk).** TrollSpeed ships as a `.deb`
   whose installer places the plist as root. This IPA installs the plist
   itself via a root-spawned copy. If `launchctl` is not where we look
   (`/var/jb/usr/bin/launchctl`, `/usr/bin/launchctl`, `/bin/launchctl`),
   Enable falls back to a direct root spawn with **no launchd KeepAlive** —
   the daemon will run but will not restart if killed. The log will say
   `no launchctl found, direct -hud spawn` in that case.
2. **Root persona spawn.** The main app (mobile user) spawns the daemon as
   root via `posix_spawnattr_set_persona_uid_np` + the `persona-mgmt`
   entitlement — exactly TrollSpeed's mechanism, but it has never been
   exercised from this bundle ID on this phone. If Enable fails, the log
   shows `posix_spawn ... failed`.
3. **iOS 16.5 / Dopamine specifics.** Hand UIKit init, the
   `SBSAccessibilityWindowHostingController` registration and the
   `SpringBoardDidLaunchNotification` relaunch path are all version
   sensitive. TrollSpeed is maintained for TrollStore-supported versions,
   but this exact build has never run on this phone.
4. **Unlock timing.** Lock handling hides/shows only; if the pill is slow
   to return after unlock (more than ~2 seconds), note the delay — the
   `unlocked, view shown` timestamp vs. your unlock time tells us.
