# HUD Test 0.2.1 — device test plan

Target phone: iPhone 11 / iOS 16.5 / Dopamine (rootless, TrollStore).
Test app: **HUD Test** (`com.guhailong.hudtest`), installed from
`HUD-Test-0.2.1.ipa` via TrollStore.

## Prerequisites (0.2.1 — read first)

The lyrics in this build do **not** come from the HUD app itself. The
snapshot is written by the **main app 桌面歌詞 1.0.6 / build 28**
(installed, activated, floating window working) while it is playing music;
the HUD daemon only **reads** that snapshot from the shared App Group.
So before testing:

1. Install / update the main app to **桌面歌詞 1.0.6 / build 28** and
   confirm its own floating window shows lyrics.
2. Play music in **汽水音樂** (the player the snapshot engine was built
   against) and leave it playing.
3. Then install `HUD-Test-0.2.1.ipa` via TrollStore, open **HUD Test**,
   tap **Enable HUD daemon**. The pill should show the live lyric line,
   not the test text.

When lyrics are showing, the pill looks like:

```
為你等天晴 · 桃枝渡晚
上一句歌詞（淡色小字）
當前歌詞行（粗體）
下一句歌詞（淡色小字）
```

When nothing is playing (or the main app is not running), the pill falls
back to the old test text — this is by design, not a failure:

```
HUD TEST
T+123s · UNLOCKED
```

## (0) Regression: reinstall over a stale 0.2.0 plist — do this FIRST

This is the one thing 0.2.1 exists to fix, so it runs before the lyric
matrix. The phone currently has **0.2.0 installed, with its old daemon
plist still on disk** (pointing at the pre-reinstall container path that
no longer exists).

- **Do:** install `HUD-Test-0.2.1.ipa` via TrollStore (reinstall over
  0.2.0 — do **not** delete anything by hand, do **not** remove the old
  plist), open **HUD Test**, tap **Enable HUD daemon** **once**.
- **Look for:** status reads **Daemon: RUNNING (pid N)** and the pill
  appears — with one tap, no manual file deletion, no second Enable.
- **Log proves it:** a `main: rewriting daemon plist (always on Enable)
  old=<old container path> -> new=<new container path>` line (the old
  value must be the stale 0.2.0 path, the new value the 0.2.1 path),
  then `main: launchctl unload (best-effort before reload)`, then
  `main: launchctl load …`, then `main: daemon started after launchctl
  load (3s check)` and `hud: start pid …`. If instead the log shows
  `main: daemon did not start after launchctl load (3s check)` and the
  status stays NOT RUNNING, 0.2.1 has **failed** — send the full log.
- **Then:** run the lyric matrix (a)–(e) below as usual.

## The lyric test matrix (0.2.0 — the new work, carried into 0.2.1)

Do the items in order. For each: what to do, what to look for, and which
log lines prove it (the app shows the log; **Refresh log** re-reads it).

### (a) 汽水音樂放歌跟行（行變即變）
- **Do:** play a song with synced lyrics in 汽水音樂, watch the pill.
- **Look for:** the bold line changes exactly when the sung line changes;
  the small song line on top stays the same song; prev/next lines move
  along with it.
- **Log proves it:** no new log line per lyric line (by design — only
  song changes are logged); the 60s `hud: tick … · <current line>` line
  carries the line that was showing at that minute.

### (b) 切歌（歌名＋行一起換）
- **Do:** skip to the next song in 汽水音樂.
- **Look for:** the song line on top AND the bold lyric line change
  together to the new song — not the old song's lyrics under a new title.
- **Log proves it:** `hud: lyrics now <新歌名> — <新歌手> (<N> lines)`
  with the new song's name.

### (c) 暫停／續播（行凍住／續走）
- **Do:** pause the music, wait ~10 seconds, then resume.
- **Look for:** while paused the bold line stays frozen on the same line
  (it must NOT keep advancing); after resume it starts following again.
- **Log proves it:** no `hud: lyrics fallback` line during the pause
  (paused is still "a song", not "no music"); the 60s tick line shows
  the same frozen line while paused.

### (d) 無歌時 fallback（停歌後顯示測試文字，不空白）
- **Do:** stop playback completely (close 汽水音樂 / stop the player so
  no player is detected), wait ~10 seconds.
- **Look for:** the pill switches back to `HUD TEST / T+Ns · UNLOCKED`
  test text. It must never go blank.
- **Log proves it:** `hud: lyrics fallback (no music)` (or
  `hud: lyrics fallback (no snapshot)` if the main app was closed).

### (e) 鎖屏解鎖後歌詞還在跟（不用開 App）
- **Do:** with music playing and lyrics showing, lock the phone, wait
  10 seconds, unlock — **do not open the HUD Test app**.
- **Look for:** after unlock the pill is back showing the current lyric
  line, still following the song.
- **Log proves it:** `hud: locked, view hidden` then
  `hud: unlocked, view shown`, with no `hud: start` in between, and no
  `hud: lyrics fallback` line — the lyrics resume without re-opening
  anything.

## The 0.1.0 mechanism matrix (regression — kept)

The five 0.1.0 items still apply; 0.2.0 does **not** need the full set
re-run, but item (3) lock→unlock must be re-verified together with the
lyrics — that is lyric item (e) above. The other four are regression-only
(re-run them if the daemon or window code ever changes again).

### (1) Return to home screen
- **Do:** Enable the daemon, then press Home (or swipe up) to the home screen.
- **Look for:** the pill visible on the home screen, counter/lyrics live.
- **Log proves it:** `hud: window registered contextId=...` (once, at start)
  and `hud: tick T+60s (daemon alive)` every 60s.

### (2) Switch apps
- **Do:** open any other app (e.g. Settings, Safari), then switch to another
  app, then come back.
- **Look for:** the pill stays visible on top of every app, no reset.
- **Log proves it:** no new `hud: start pid ...` line during the switches;
  `tick` lines keep the same run going.

### (3) Lock → unlock (once) — re-verify with lyrics in 0.2.0, see (e)
- **Do:** lock the phone, wait 10 seconds, unlock.
- **Look for:** after unlock, the pill is back without opening the HUD
  Test app.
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

## Pass / fail

- **PASS:** lyric items (a)–(e) all behave as described, and the pill
  never goes blank.
- **FAIL (useful):** any item where the pill shows the wrong song's
  lyrics, freezes while playing, goes blank, or stays on test text while
  the main app is clearly playing with lyrics — send the log plus which
  item and what you saw. A clean failure with a log tells us exactly
  which step broke (snapshot read / song change / pause handling /
  fallback / lock handling).

## Logs to send back

In the app, tap **Refresh log** and screenshot the log, or copy the file
`/var/mobile/Library/Caches/com.guhailong.hudtest.log` and send it as a
file (full text, not a screenshot, if possible). Always include:
- which items you ran, and for each: what the pill showed vs. expected.
- the full log file.

## Known risks (what this test is designed to expose)

1. **App Group readability from the daemon (the big 0.2.0 unknown).**
   The daemon runs as root with the `application-groups` entitlement, but
   whether it can actually read the suite the TrollStore main app writes
   has never been tried. If the pill stays on test text while the main
   app is playing with lyrics, the log will show
   `hud: lyrics fallback (no snapshot)` — that outcome is itself the
   answer, and the fix (read the group container plist directly) is a
   separate next build, not bundled here.
2. **Rootless daemon install (0.1.0 risk, unchanged).** TrollSpeed ships
   as a `.deb` whose installer places the plist as root. This IPA installs
   the plist itself via a root-spawned copy. If `launchctl` is not where
   we look (`/var/jb/usr/bin/launchctl`, `/usr/bin/launchctl`,
   `/bin/launchctl`), Enable falls back to a direct root spawn with
   **no launchd KeepAlive** — the daemon will run but will not restart
   if killed. The log will say `no launchctl found, direct -hud spawn`
   in that case.
3. **Root persona spawn.** The main app (mobile user) spawns the daemon as
   root via `posix_spawnattr_set_persona_uid_np` + the `persona-mgmt`
   entitlement — exactly TrollSpeed's mechanism, but it has never been
   exercised from this bundle ID on this phone. If Enable fails, the log
   shows `posix_spawn ... failed`.
4. **iOS 16.5 / Dopamine specifics.** Hand UIKit init, the
   `SBSAccessibilityWindowHostingController` registration and the
   `SpringBoardDidLaunchNotification` relaunch path are all version
   sensitive. TrollSpeed is maintained for TrollStore-supported versions,
   but this exact build has never run on this phone.
5. **Unlock timing.** Lock handling hides/shows only; if the pill is slow
   to return after unlock (more than ~2 seconds), note the delay — the
   `unlocked, view shown` timestamp vs. your unlock time tells us.
