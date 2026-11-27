# HUD Test 0.2.0 — run note (lyric engine via App Group snapshot)

Branch `hud-0.2.0`, from main HEAD `e2a8d6d`. Version 0.2.0 / build 2.
CI builds the IPA; this note is the implementation record, not a build claim.

## 1. Scope (0.2.0 minimum only)

- The daemon reads the main app's lyric snapshot from the shared App Group
  and shows: current lyric line (bold 17pt) + song line (small, `歌名 · 歌手`)
  + previous / next line (small, dim, only when they exist).
- No snapshot / no music → the old test text (`HUD TEST / T+Ns · UNLOCKED`),
  never a blank window. Song change follows the snapshot.
- Still NOT done: touch, lock-screen lyric restore, LC work, any
  MediaRemote / LRCLIB / activation in the daemon. The daemon never writes
  the snapshot and never touches playback.

## 2. Transport + snapshot format alignment

Transport: App Group shared storage. Main app writes, daemon reads, once
per 1s timer tick (the main floating window uses 0.25s; 1s is enough here —
a lyric line lasts seconds).

Source of truth (read, not copied by memory): main project branch
`v1.0.6-lc`, HEAD `c5c2c27` (build 28), file `Lyrics/LyricStore.swift`.

| Item | Main project (LyricStore.swift) | HUD-Test 0.2.0 (HUDLyricsSnapshot.mm) |
|---|---|---|
| App Group ID | `groupID` L21-L22 = `group.com.hailong.TrollLyricsDesk` | `kGroupID`, same string |
| Snapshot key | `dataKey` L24 = `lyric.snapshot` | `kSnapshotKey`, same string |
| No-music flag | `noMusicKey` L62 = `lyric.noMusic` | `kNoMusicKey`, same string; checked before the snapshot, as in `FloatingLyricViewController.swift` L218-L221 |
| Snapshot struct | `LyricSnapshot` L3-L16: title L5, artist L6, lyrics L8, startedAt L10, isPlaying L11, elapsedWhenPaused L13, opacity L14, fontSize L15 | Same fields read from the JSON dict; opacity/fontSize read but not yet used for display (fixed 17pt/11pt — see §5) |
| Lyric line | `LyricLine` (`Lyrics/LyricLine.swift` L3-L7): id (UUID string), time (seconds), text | Same three keys; `id` ignored (order + time are enough) |
| startedAt encoding | `Date`, `JSONEncoder` default = seconds since 2001-01-01 | `dateWithTimeIntervalSinceReferenceDate:` on the JSON number |
| Offset key | `offsetKeyPrefix` L75 = `lyric.timeOffset\|`, key = prefix + `stableSongIdentity.lowercased()` (L82-L84) | Same construction |
| Elapsed | `currentElapsed` L134-L150: playing → `elapsedWhenPaused + (now - startedAt)`, clamped ≥ 0; paused → `elapsedWhenPaused` | Same, in `currentDisplayAtDate:` |
| Current line | `currentLyric` L152-L167: elapsed + per-song `timeOffset`, last line with `time <= elapsed` | Same loop (first line wins when elapsed precedes all lines — main returns nil there, HUD shows line 0 so the window is never empty; only behavioural difference, see §5) |
| Separators | `songIdentityParts` L218-L236: `[" — ", " – ", " - ", " · ", "—", "–"]`, first separator with non-empty head/tail wins | `HUDSnapshotSeparators`, identical table and order |
| Stable identity | `stableSongIdentity` L296-L300: field carrying a separator wins, else title | `HUDStableSongIdentity`, identical |
| Song title split | `searchTerms` L311-L328: only splits on `" · "`, artist field first, then title; `" — "` order is ambiguous and never guessed | `HUDSearchTerms`, identical |
| Empty-lyrics fallback | `lyricLocation` L254-L294 + `FloatingLyricViewController.refresh()` L232-L268: the field that is NOT the fixed identity string is the lyric line, else `"♪ <title>"` | `HUDLyricLocationFor` + same fallback branch, including the ≥ 8-char pure-CJK artist last resort |

Write side (main project): `LyricStore.save()` L108-L117 encodes with
`JSONEncoder()` (default date strategy) and stores under `dataKey`;
`PlaybackCoordinator.poll()` writes `lyric.noMusic`. The daemon only calls
`initWithSuiteName:` + `dataForKey:` / `boolForKey:` / `objectForKey:` —
no writes to the suite anywhere in HUD-Test.

## 3. Entitlements diff (0.1.0 → 0.2.0)

Exactly ONE added key, in `HUDTest/HUDTest.entitlements`:

```xml
<key>com.apple.security.application-groups</key>
<array>
    <string>group.com.hailong.TrollLyricsDesk</string>
</array>
```

All other entitlements are byte-identical (only the header comment was
updated to stop claiming App Group is excluded). No MediaRemote key,
no `hid.*` key. `check_hudtest.py` §3 now requires
`com.apple.security.application-groups` and §7 requires the snapshot key
and group ID in source, while still forbidding MediaRemote / FBScene /
JetsamHelper / XExternalHUD / AVAudioEngine.

## 4. Files changed

- `HUDTest/HUDLyricsSnapshot.h` / `.mm` (new): snapshot reader + the
  three faithful ports above + display-frame resolution.
- `HUDTest/HUDRootViewController.mm`: 1s tick now calls
  `HUDLyricsSnapshot.currentDisplayAtDate:`; label is an
  `NSAttributedString` (song 11pt dim, current bold 17pt, prev/next 11pt
  dimmer); fallback is the old test text. Lock hide/show + timer
  start/stop logic untouched.
- `HUDTest/HUDTest.entitlements`: + application-groups (see §3).
- `HUDTest.xcodeproj/project.pbxproj`: MARKETING_VERSION 0.2.0 (×2),
  CURRENT_PROJECT_VERSION 2 (×2); new file refs + build file for
  HUDLyricsSnapshot.h/.mm (UUIDs `9A6D1644A1AFDA989C32D341`,
  `D4EBF624D3710C9CA9959EF2`, `4592C39F18AD9933916E8FF0`).
- `.github/workflows/build.yml`: IPA/dSYM artifact names 0.2.0.
- `check_hudtest.py`: §2 version asserts 0.2.0/2; §3 application-groups
  moved from forbidden to required; §7 App Group needles removed, snapshot
  key + group ID now required; §8 markers added.
- `README.md`, `TESTING.md`: version numbers + 0.2.0 test matrix.
- This file.

## 5. Known limits / open questions

1. **Suite readability is a device-pending item.** Whether a root daemon
   with the application-groups entitlement can actually read the suite the
   TrollStore main app writes is UNPROVEN until the device test. If the
   suite reads empty on device, the next step is a fallback that reads the
   group container plist directly — deliberately NOT bundled here (one
   suspect per build).
2. **First-line edge:** if playback starts before the first lyric timestamp,
   the main project shows `"♪ <title>"` (currentLyric nil); HUD shows line
   0 instead, so the pill is never empty. Cosmetic only.
3. **Fixed display sizes:** snapshot `opacity` / `fontSize` are parsed but
   not applied (HUD uses fixed 17pt bold / 11pt). The main app's per-user
   sizes are a later polish, not a 0.2.0 item.
4. **No local compile:** this VM has no Xcode, so the ObjC was verified by
   `check_hudtest.py` (93 PASS / 0 FAIL, incl. pbxproj braces + UUID
   references + import resolution) plus careful review — NOT by a build.
   The CI build result is the compile verdict; the parent agent watches it.
5. **Log lines to look for on device** (see TESTING.md for the matrix):
   `hud: lyrics now <歌名> — <歌手> (<N> lines)` on song change,
   `hud: lyrics fallback (<reason>)` when leaving lyric mode,
   60s `hud: tick … · <current line, truncated>`.
