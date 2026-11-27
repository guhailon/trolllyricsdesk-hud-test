# HUD Test 0.2.1 — run note (always rewrite the daemon plist on Enable)

Branch `hud-0.2.1`, from 0.2.0 HEAD `fc7f6ed`. Version 0.2.1 / build 3.
CI builds the IPA; this note is the implementation record, not a build claim.

## 1. Root cause (verified on Lee's iPhone 11, 0.2.0)

Two Enable taps, both `launchctl load` exit 0, but zero `hud: start` lines
anywhere, `-check` exit 0 every time, status NOT RUNNING, and no
`installing daemon plist` line in the log.

- `HUDTest/HUDHelper.mm:107` (0.2.0): the plist was installed only when
  the file did **not** exist.
- `main.mm` `InstallDaemonPlist`: writes the *current* binary path into
  the plist's `ProgramArguments[0]`.
- TrollStore reinstall moved the app to a new container UUID (old
  `EF2A91CA…` → new `315659ED…`), so the surviving old plist still
  pointed at a binary path that no longer exists. `launchctl load` only
  loads the job — it does not verify the path — so it exits 0 while
  launchd can never start the binary.
- Disable only unloads; it does not delete the plist, so reinstalling
  never rewrote it either.

## 2. Changes (0.2.1, minimal — items 1–4 only)

- `HUDTest/HUDHelper.mm` — `SetHUDEnabled(YES)`:
  1. **Always rewrite the plist on Enable.** Before rewriting, read the
     existing plist's `ProgramArguments[0]` (logged as
     `(no old plist / unreadable)` when there is none / it cannot be
     read), then call the existing `HUDInstallDaemonPlist()`. No more
     "skip install if the file exists". Rewriting is idempotent — same
     path in, same plist out.
  2. **Diagnostic logs.** Enable logs
     `main: daemon plist ProgramArguments[0] old=<old> new=<new>` and
     `main: rewriting daemon plist (always on Enable) old=<old> -> new=<new>`.
     After `launchctl load`, it waits 3 seconds and calls `IsHUDEnabled()`:
     running → `main: daemon started after launchctl load (3s check)`;
     not running → `main: daemon did not start after launchctl load (3s check)`.
  3. **Unload before load.** Before `load`, one best-effort `launchctl
     unload` (rc ignored, logged as
     `main: launchctl unload (best-effort before reload) rc <n>`), because
     launchd may still hold the old job from the stale plist.
  - Disable logic untouched. Direct-spawn fallback (no `launchctl`) untouched.
- `HUDTest/MainViewController.mm:37` — subtitle fixed (0.2.0 missed it):
  `Backboard-hosted window test — no lyrics, no touch.` →
  `Backboard-hosted lyrics window — live lyrics from the main app.`
- `HUDTest.xcodeproj/project.pbxproj`: MARKETING_VERSION 0.2.1 (×2),
  CURRENT_PROJECT_VERSION 3 (×2). No Info.plist touched.
- `.github/workflows/build.yml`: all `0.2.0` strings → `0.2.1`
  (IPA / dSYM artifact names).
- `check_hudtest.py`: §2 version asserts 0.2.1 / 3.
- `README.md`, `TESTING.md`: version references synced; TESTING.md gains
  regression item **(0)** before the lyric matrix: reinstall over the
  stale 0.2.0 plist → one Enable tap → RUNNING, no manual file deletion.

## 3. The 3-second wait — where it blocks, and why it is acceptable

- Enable button (`MainViewController.onEnable`): calls `SetHUDEnabled`
  on a background queue — the UI is not blocked.
- SpringBoard-relaunch path (`main.mm`, daemon's
  `SBSpringBoardDidLaunchNotification` handler): calls `SetHUDEnabled(YES)`
  on the main queue, so the old instance is killed ~3 seconds later than
  before. Only a delay in killing an instance that is about to exit
  anyway — acceptable, no behaviour change.

## 4. Not changed

Snapshot reading (`HUDLyricsSnapshot`), fallback, lock hide/show +
timer stop/start, entitlements (App Group already added in 0.2.0),
all other logic, direct-spawn fallback.

## 5. Regression acceptance (the one that matters)

Lee's phone has 0.2.0 installed with the stale plist. Install 0.2.1
over it, tap Enable **once** — the daemon must start (`hud: start`,
status RUNNING) with no manual file deletion. See TESTING.md item (0).
Then the lyric matrix (a)–(e) as usual.

## 6. Files changed

- `HUDTest/HUDHelper.mm` (Enable path only)
- `HUDTest/MainViewController.mm` (subtitle line only)
- `HUDTest.xcodeproj/project.pbxproj` (version ×2, build ×2)
- `.github/workflows/build.yml` (0.2.0 → 0.2.1)
- `check_hudtest.py` (§2 asserts)
- `README.md`, `TESTING.md`
- This file.
