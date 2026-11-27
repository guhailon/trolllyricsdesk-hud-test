# TrollLyricsDesk HUD 专项 · 架构差异分析（Phase 1，只分析不改代码）

- 日期：2026-11-27 21:05（皇上令）
- 范围：TrollLyricsDesk 1.0.6（newbase 线，`guhailon/trolllyricsdesk`，分支 `v1.0.6-lc`，HEAD `e712c10` = build 27）vs TrollSpeed 官方源（Lessica / 82flex），XExternalHUD 与 desktop-lyrics 只作对照参考。
- 方法：按 `~/workspace/custom-skills/external_code_verification/SKILL.md` —— 每个外部说法先找到源文件行号再下结论，记 true / contradicted / unverified，只按 true 的行动。
- 结论先行（见 §6）：FrontBoard 场景路线在后台修不通是架构问题，不是恢复代码的 bug；Phase 2 最小 HUD 测试应走 TrollSpeed 的 backboard 托管窗口路线——独立 root 守护进程 + 一次注册、永不重建。

---

## 1. 读过的东西与许可证状态

| 代码 | 来源 | 许可证（已验文件） | 结论 |
|---|---|---|---|
| TrollSpeed | 本地 clone `~/workspace/trolllyricsdesk-hud-test/hidden_files/trollspeed/`，HEAD `a609be2`（`fix: app intent build`），remote `https://github.com/lessica/TrollSpeed` | **MIT，Copyright (c) 2023 Lessica**（`LICENSE` 全文已读，第 1–3 行） | 可复用，须保留版权声明与 MIT 文本 |
| XExternalHUD | 本地参考副本 `~/workspace/trolllyricsdesk/hidden_files/upstream-xexternalhud/`；上游 `github.com/xauszulay/XExternalHUD`（2026-11-27 13:09 UTC 抓到的根目录清单） | **无许可证**：本地副本无 `LICENSE` 文件、全部自有源码无 license 头（grep `license|copyright|MIT|Apache|GPL` 只命中 README/XEPrivate.h 里对 TrollSpeed MIT 的引用）；上游根目录文件清单（Resources、extras、sources、supports、AppIcon1024.png、Makefile、README.md、control、get-version.sh）同样无 `LICENSE` | **永远不复制其代码**。只作机制对照 |
| TrollLyricsDesk 1.0.6 | `~/workspace/trolllyricsdesk-newbase/`（只读，未改） | **MIT，Copyright (c) 2026 顾海龙集团**（`LICENSE` 已读） | 自有代码 |
| desktop-lyrics 插件 1.0.0 | `~/workspace/goals/desktop-lyrics/`（只读参考，未动） | **MIT，Copyright (c) 2026 顾海龙集团**（`LICENSE` 已读） | 自有代码，仅对照 |

TrollSpeed 的 README 也自述 MIT（`README.md` 末尾 "TrollSpeed is licensed under the MIT License"），与 LICENSE 文件一致。

---

## 2. 四区对照：TrollSpeed vs TrollLyricsDesk 1.0.6

### (a) 窗口注册

| | TrollSpeed | TrollLyricsDesk 1.0.6 build 27 |
|---|---|---|
| 注册入口 | `sources/HUDMainApplicationDelegate.mm:36-62`：`didFinishLaunching` 里直接 `[[HUDMainWindow alloc] initWithFrame:]` → `setRootViewController:` → `setWindowLevel:10000010.0`（:40）→ `setHidden:NO` + `makeKeyAndVisible`（:41-42）→ 取 `[self.window _contextId]`（:45），`SBSAccessibilityWindowHostingController` 发 `registerWindowWithContextID:atLevel:`（:44-60，用 NSInvocation 绕过直接调用） | `Overlay/TLDSAppDelegate.m:300-330` `startFloatingOverlay`：`FBSystemShellInitialize` 回调里调 `createFloatingSceneWithIdentifier:`（:331-424）；`FBSceneManager createSceneWithDefinition:initialParameters:`（:361-364 附近）建 `FBScene`，再 `UIRootWindowScenePresentationBinder addScene:`（:395-400 附近）；`Overlay/TLDSSceneDelegate.m:56-96` `willConnectToSession` 里才建 `TLDSPassThroughWindow`（windowLevel=10000，:89），`setHidden:NO`（:92） |
| 窗口类 | `sources/HUDMainWindow.mm:14-18`：`+_isSystemWindow → YES`、`-_isWindowServerHostingManaged → NO`、`-_isSecure → YES`、`-_shouldCreateContextAsSecure → YES`。另 `HUDRootViewController passthroughMode` 决定 `_ignoresHitTest` | `Overlay/TLDSPassThroughWindow.h/.m`（普通 UIWindow 子类，触摸穿透）；另有 `TLDSAppDelegate.m:19-40` 的 `UIRootSceneWindow (TLDSHook)` 分类：swizzle `layoutSubviews` 强制透明、`windowLevel` 强制返回 10000 |
| 注册次数 | **一次**，进程启动时；之后永不重新注册 | 每次重建换新标识（`rebuildFloatingOverlay`，`TLDSAppDelegate.m:967-1060`，`TLDSFloatingLyric_<seq>`），旧会话先请求销毁 |

**关键差异**：TrollSpeed 的窗口根本不是 FrontBoard 场景——`sources/` 全文 grep `FBScene|FBSystemShell|FrontBoard`（除 `FBSOrientationObserver` 头文件外）**零命中**。它的窗口是向 SpringBoard 的 `SBSAccessibilityWindowHostingController` 注册一个 context ID，由 backboard/window server 直接托管（README 称之为 "the same render-server window-hosting trick AssistiveTouch uses"；XExternalHUD README 同款表述 "backboard-hosted window"）。TLD 的窗口则是一整个 FrontBoard 场景（`FBScene` + binder + `UIWindowScene`），注册成功只是拿到了场景，呈现与否由 FrontBoard/SpringBoard 的场景合成决定。

### (b) 系统托管（谁拥有窗口、谁合成它）

| | TrollSpeed | TrollLyricsDesk 1.0.6 build 27 |
|---|---|---|
| 宿主 | backboardd / window server：窗口注册进系统渲染层后独立于任何 App 场景存在；`_isWindowServerHostingManaged = NO` 表示窗口不由 window server 的常规托管流程管理，但 context 已注册，合成不经过 FrontBoard | FrontBoard：场景由 `FBSceneManager` 创建、`UIRootWindowScenePresentationBinder` 挂到 `UIRootWindowScenePresentationBinder` 呈现层；窗口是该场景的 `UIWindowScene` 里的普通 UIWindow。`createFloatingScene` 注释自述："把本进程注册为系统级 Shell，成功后创建的 FBScene 才能成为压在其他 App / 桌面之上的前台场景"（`TLDSAppDelegate.m:311-313`） |
| 前台属性 | 窗口层级 10000010.0（高于状态栏/alert），`_isSecure` 安全上下文 | 场景 settings `foreground=YES`、`level=1`（`TLDSAppDelegate.m:347-360` 附近）；窗口 level 10000（SceneDelegate :89 + swizzle） |
| 锁屏时谁动窗口 | 没人动窗口本身；只藏视图、停定时器（见 (d)） | SpringBoard 把场景 settings.foreground 置 NO 并隐藏窗口（`TLDSAppDelegate.m:595-597` 注释）；解锁后要本进程重新下发 foreground 设置 |

**关键差异**：TrollSpeed 的窗口一旦注册就由系统侧持有合成，与 HUD 进程的前后台状态脱钩；TLD 的场景呈现依赖本进程当前是"前台场景拥有者"——进程一退后台，场景就被降级，之后任何后台操作都只改本地对象，不触发重新合成。RUN §十七已坐实："后台建的场景本地全通、永不合成，直到 App 回前台"（10:53 build 24 与 14:59:44 两次）。

### (c) 进程生命周期（谁保进程活着）

**TrollSpeed —— 守护进程，不是普通 App：**

- 同一二进制、第二种 argv 模式：`sources/HUDApp.mm:102` `main`，无参数走 `UIApplicationMain`（主 App）；`-hud`（:116-167）手写初始化 UIKit：`[UIScreen initialize]`、`GSInitialize()`、`BKSDisplayServicesStart()`、`UIApplicationInitialize()`、实例化 `HUDMainApplication` 单例 + `HUDMainApplicationDelegate`、`[UIApplication.sharedApplication _accessibilityInit]`、注册 `BKSHIDEventRegisterEventCallback`、iOS 15+ `GSEventInitialize(0)`、`__completeAndRunAsPlugin`（:154），最后 `CFRunLoopRun()`（:167）。**没有 `UIApplicationMain`，没有 scenes，没有 Info.plist 场景配置。**
- 启动方式两条（`sources/HUDHelper.mm`）：
  1. 首选 LaunchDaemon：`SetHUDEnabled(YES)` → `launchctl load /Library/LaunchDaemons/ch.xxtou.hudservices.plist`（:75-133）。plist（`layout/Library/LaunchDaemons/ch.xxtou.hudservices.plist`）：`UserName=root`、`ProcessType=Interactive`、`KeepAlive=true`、`RunAtLoad=true`、`ThrottleInterval=5`、`EnablePressuredExit=false`、`RunningBoard Managed=false / Reported=false`、`POSIXSpawnType=App`，`ProgramArguments` 为 `/Applications/TrollSpeed.app/TrollSpeed -hud`。卸载（prerm）时 `launchctl unload`。
  2. 兜底 posix_spawn：无 plist 时直接 `posix_spawn` 同一可执行文件 `-hud`（:135-165），persona 强制 root（`posix_spawnattr_set_persona_uid_np(attr, 0)`，:31-33）。
- 进程身份：**root**。README 原话（`README.md` "How it works?" 与 "Caveats"）：
  - "An TrollStore app to spawn HUD process with root privilege."
  - "A HUD app with entitlements from `assistivetouchd` to display and persist global windows."
  - **"Spawn with root privileges is required. Otherwise, the HUD process will be killed by SpringBoard when unlocking device."** —— 这句直接对应 TLD 的死法（见 §3）。
- 死亡与复活：launchd `KeepAlive` 会拉起死掉的 HUD；`HUDApp.mm:156-165` 监听 `SBSpringBoardDidLaunchNotification`，SpringBoard 重启后先 `notify_post(NOTIFY_DISMISSAL_HUD)`、再 `SetHUDEnabled(YES)`、然后 `kill(pid, SIGKILL)` 自杀等 launchd 拉起新实例。PID 文件 `/var/mobile/Library/Caches/ch.xxtou.hudapp.pid`（:20，:126-129）；`-check`（:185-198）与 `-exit`（:169-184）靠它查活/杀进程。主 App 卸载时 HUD 自杀：`HUDRootViewController.mm:42-67` 监听 `com.apple.LaunchServices.ApplicationsChanged`，`ch.xxtou.hudapp` 不在已装列表就 `terminateWithSuccess`。
- Jetsam：`sources/JetsamHelper.h:18-33` 定义了 `BypassJetsamByProcess`（`memorystatus_control` 置 `JETSAM_PRIORITY_CRITICAL`、HIGH_WATER_MARK -1、TASK_LIMIT 0、IS_MANAGED、IS_FREEZABLE、`proc_track_dirty`）——但**全仓库 grep 只有定义、零调用点**，是死代码。TrollSpeed 的存活靠 launchd 守护进程 + root，不是靠这段 jetsam bypass。不要把它当成"已验证的保活手段"抄过去。
- 触摸（供 Phase 2 参考，不抄）：`HUDMainApplication.mm:33-135` 手动装 `UIEventDispatcher` 的 run loop sources 并建 `UIEventFetcher`；`HUDApp.mm:27-100` 的 `_HUDEventCallback` 经 `BKSHIDEventRegisterEventCallback` 收 HID 事件 → `AXEventRepresentation` 解码 → `sources/TSEventFetcher.mm` 合成 `UITouch` 注入。这是 HUD 可拖动的代价，也是最复杂的一块；最小测试可以先不要触摸。

**TrollLyricsDesk —— 普通 TrollStore App 进程（mobile 用户）：**

- 进程就是 App 本身（`com.ycwl.Lyrics`），走正常 `UIApplicationMain` + scenes；悬浮窗是它名下的一个 FrontBoard 场景。
- 保活：`App/TrollLyricsDeskApp.swift:7-60` `BackgroundKeepAlive`——静音 `AVAudioEngine` 循环 + `TrollLyricsDesk/Info.plist` 的 `UIBackgroundModes=audio`（`.mixWithOthers`），只在非 LC 时启动（:185 `if !LyricStore.isLiveContainer`）。**已证实不够**：RUN §十四/§十五——15:07:57 主场景 WillResignActive → 15:07:59 DidEnterBackground → 15:08:06 WillTerminate，**后台只活约 3 分钟就被终止**；11:05 启动行"上次会话结束于前台，未收到 WillTerminate（疑似被杀，距今 727 秒）"；14:59:44→15:03:01 之间无 WillTerminate、进程又死一次。
- 终止自查 instrumentation（已建好，但只能事后读，不能防杀）：`TLDSAppDelegate.m:121-143` 启动时读 `tlds.lastExitState` / `tlds.lastExitTime`（terminated-clean / background 未收 WillTerminate / foreground 未收 WillTerminate / 首次启动）；`tlds_logDidEnterBackground`（:1071-1080）写 background、`tlds_logWillTerminate`（:1087-1096）写 terminated-clean；`applicationDidReceiveMemoryWarning:`（:1093-1097）只记一行"疑似 jetsam"。**全仓库 grep `memorystatus|jetsam`：除这行日志外零调用**——TLD 的 entitlements 里明明有 `com.apple.private.kernel.jetsam` 与 `com.apple.private.memorystatus`（见 §4），却从未调用过 `memorystatus_control`。
- 结论：TLD 的进程生死完全由 iOS 的 App 生命周期 + jetsam 决定；静音音频只能延缓，不能保证。锁屏后进程一死，(d) 里的全部恢复逻辑无人执行。

### (d) 锁屏→解锁窗口恢复

**TrollSpeed —— 窗口不动，只停/启内容：**

- 监听：`sources/HUDRootViewController.mm:513-536` `registerNotifications`，Darwin 中心注册 `com.apple.springboard.lockstate` → `SpringBoardLockStatusChanged`（:70-104）。
- 锁定时（:97-101）：`stopLoopTimer` + `[rootViewController.view setHidden:YES]`。
- 解锁时（:88-96）：`SBGetScreenLockStatus` 确认 `!isLocked` 后 `needsBaselineReset = YES`、`[view setHidden:NO]`、`resetLoopTimer`（:907-915，1 秒 NSTimer 刷新速度标签）。
- **没有重建、没有重新注册、没有重发任何系统设置。** 窗口在锁屏期间一直注册在系统侧，解锁只是把视图取消隐藏、把定时器重启。进程本身是 launchd 守护进程，锁屏不杀它（root + KeepAlive），所以"恢复"不需要任何人先活着来执行它。

**TrollLyricsDesk —— 恢复逻辑全在可能已死的进程里：**

- 监听：`TLDSAppDelegate.m:229-243`，Darwin 中心同时注册 `com.apple.springboard.lockstate` 与 `com.apple.springboard.lockcomplete`，回调 `TLDSLockStateChanged`（:46-77）：两个通知都会触发，先置 `needsRebuildOnUnlock=YES`，再排 **16 次轮询（0.15s～4.0s，步进 0.25s）**，每次检查 `isProtectedDataAvailable` 为 YES 才调 `unlockRestoreFloatingOverlay`。注意：这里用的是**轮询读属性**，不是订阅系统事件；全仓库 grep `ProtectedDataDidBecomeAvailable` **零命中**——`UIApplicationProtectedDataDidBecomeAvailableNotification` 从未被用过（2026-11-27 18:40 审计已指出此点，见 MEMORY.md 2026-11-27:557：轮询约 4 秒过期、输密码慢就过期、通知到达与过期均无日志）。
- build 27 主力 `unlockRestoreFloatingOverlay`（:894-960）：旧场景可用（场景非空 + 已连 + 窗口在；会话在 openSessions 只记日志）→ 记"解锁重现：旧场景还在…" → 走 `reactivateFloatingOverlayWithTrigger:@"解锁重现"`（:735 起：重发 foreground=YES/level=1 的 settings、`updateSettings`、binder 重加场景、取消窗口/视图隐藏）；旧场景不在 → `rebuildFloatingOverlay`（:967-1060，3 秒节流、销毁旧会话、换新标识重建）；重现后 2 秒记"解锁重现后复核"（本地状态，不下可见结论）。
- 兜底网：2 秒看门狗 `tlds_watchdogReactivate`（:600-606，每 2 秒调同一 `reactivate…`）+ build 26 前台复核 `foregroundVerifyFloatingWindow`（:636-732，回前台 1.5 秒后验窗，判据只认窗口本身）。
- 三次实验证明的失败链（RUN §十五–§十七）：
  1. build 25 后台重建：15:04:30 "锁屏恢复：完整重建悬浮场景" 跑了，但 App 还在后台；主屏幕无窗。
  2. build 26 前台复核：只在回前台时跑；"只解锁不开 App，主屏幕上仍可能没窗——已知局限"。
  3. build 27 解锁重现：16:13:04 "解锁重现：旧场景还在…重发 foreground 设置 + 取消隐藏，不重建" 跑了（任务书给定的事实），主屏幕**仍然**无窗（Lee 16:14:45 "解锁重现没有出现悬浮窗"）；随后进程在 16:13:13 重新启动前死掉（见 §3）。
- 机制结论：三代修法（后台重建 / 前台复核 / 后台重现）共用同一个假设——"后台进程发出的 foreground 设置/取消隐藏能让系统重新合成场景"。三次真机全部证伪。重现旧场景与新建场景在后台行为上**没有区别**：系统不合成后台进程的场景操作。修恢复代码已经没有路；要换托管方。

---

## 3. 终止调查：16:13:04 解锁重现后、16:13:13 重新启动前，进程怎么死的

### 已有的证据（EXISTS）

| 证据 | 内容 | 来源 |
|---|---|---|
| 16:13:04 解锁重现跑了 | 日志行「诊断1.0.6 解锁重现：旧场景还在…重发 foreground 设置 + 取消隐藏，不重建」 | 任务书给定事实；RUN §十七的 build 27 设计与此行对应（`TLDSAppDelegate.m:920-926`） |
| 16:13:13 重新启动 | 新进程启动行「App 启动第 1 次」（`TLDSLaunchCount` 是进程内静态计数，=1 即新进程），旧会话无 WillTerminate | 任务书给定事实；计数逻辑 `TLDSAppDelegate.m:10-11, 105-108` |
| 冷启动段正常 | 16:13 新场景 387C6C8F…、窗第 1 次建为 TLDSFloatingLyric、level 10000/alpha 1.00/isHidden NO、引擎 1 次、读歌通；16:13:15 build 26「前台复核：悬浮窗在，不动」正常 | MEMORY.md 2026-11-27:584 |
| 验收失败 | Lee 16:14:45 明说「解锁重现没有出现悬浮窗」 | MEMORY.md 2026-11-27:584 |
| 进程后台活不久（历史，非 16:13） | 15:07:57→15:08:06 后台约 3 分钟被终止（WillTerminate 同秒出现）；11:05 727 秒间隔无 WillTerminate；14:59:44→15:03:01 无 WillTerminate 又死一次 | RUN_1.0.6.md §十四/§十五；`TLDSAppDelegate.m:121-143` 的 lastExitState 机制 |
| 审计发现（18:40） | 解锁轮询只约 4 秒（16 次，0.15–3.9s），输密码慢会过期；通知到达与过期均无日志，缺「解锁重现」行分不清没通知/进程已死/轮询过期 | MEMORY.md 2026-11-27:557 |

### 缺失的证据（MISSING）

- **没有 build 27 的 16:13 设备日志文件**：`hidden_files/` 里只有 `device-log-1.0.5-20261126-2247/2305/2323` 与 `device-log-1.0.6-build23-20261127-1013.txt`，**没有 `device-log-1.0.6-build27*`**。16:13:04→16:13:13 之间到底还有哪些行（"解锁重现后复核"那行写了什么、有无内存警告行、有无 WillTerminate 行），工作区里**没有原始文本可查**，只有任务书与 MEMORY 的转述。
- **没有 16:13 前后的 TrollLyricsDesk .ips**：`~/workspace/user/files/` 的 .ips 只有 `JetsamEvent-2026-11-27-020731.ips`（LC 手机 iPhone14,2 / iOS 27.0.1，02:07 系统级 jetsam 快照，全文 grep `ycwl|TrollLyrics` **0 命中**）、`LiveContainer-2026-11-27-093255.ips`（LC 崩溃，TLD 只作为 LC 客体容器内的已加载二进制路径出现一次，不是 TLD 自身崩溃）、`Preferences-2026-11-15` 与数份 2026-11-12/13/23 的 `SpringBoard-*.ips`（grep `ycwl|TrollLyrics` **0 命中**，且日期都在 build 27 之前）。
- **没有 sysdiagnose**，没有 16:13 前后的 JetsamEvent。

### 候选死因（按 skill：无证据不下结论）

| 候选 | 状态 | 证据/反证据 |
|---|---|---|
| 原生崩溃（EXC_BAD_ACCESS / SIGTRAP 等） | **unverified** | 支持：无。反对：没有对应的 `TrollLyricsDesk-*.ips` 在工作区；但"工作区没有"≠"手机上没有"，须向 Lee 要 Analytics Data 核对 |
| Jetsam（内存杀） | **unverified**（合理怀疑，非结论） | 支持：进程在后台、静音保活不提 jetsam 优先级、TLD 从未调 `memorystatus_control`（虽有 entitlement）；02:07 的 JetsamEvent 证明该机当天确有系统级内存压力事件（但那是 LC 手机、另一时间点，不能外推）。反对：16:13 日志转述里没有「收到内存警告」行（但原始日志缺失，无法确认到底有没有） |
| SpringBoard / RunningBoard 在解锁时终止后台 App | **unverified**（最吻合 TrollSpeed 的警告） | 支持：TrollSpeed README 原话——非 root 的 HUD 进程"will be killed by SpringBoard when unlocking device"；TLD 是 mobile 用户普通 App 进程，解锁时刻正是系统回收后台场景/进程的窗口期；死亡发生在解锁重现后 9 秒内。反对：无直接系统日志证明 |
| 后台挂起超时后被系统正常回收（无报告的终止） | **unverified**（机制上最平常） | 支持：iOS 随时可终止挂起的后台 App 且不产生崩溃报告；11:05 与 15:03 已有两次同款"无 WillTerminate 的死亡"。反对：无法区分它与上面两项 |
| 用户手动杀掉 / 系统重启 / 越狱环境抖动 | **unverified** | 无任何证据；Lee 未提及手动操作 |

** verdict：死因未定（UNDETERMINED）。** 能确定的是两点事实：(1) 进程在 16:13:04 重现跑完后、16:13:13 重新启动前死了，且上次会话无 WillTerminate；(2) 无论死因是 jetsam 还是系统回收，都是"普通 App 后台进程会被杀"这一架构事实的不同表现——修恢复代码防不住，换进程形态才能防。

### 向 Lee 要的东西（精确清单）

1. **设置 → 隐私与安全性 → 分析与改进 → 分析数据** 里，找 `TrollLyricsDesk-2026-11-27-16*.ips`（崩溃报告）与 `JetsamEvent-2026-11-27-16*.ips`（内存杀快照），有就发文件，没有就回一句"没有"——**"没有"本身就是证据**（排除原生崩溃，指向 jetsam/系统回收）。
2. **16:13 那次的完整 App 日志文本文件**（不要截图）：要 16:13:04「解锁重现」行之后、16:13:13 重新启动之前之间的全部行，特别是「解锁重现后复核」那行写了什么、有无「收到内存警告」行、有无 WillTerminate 行。
3. **复现一次并抓 sysdiagnose**：装好 build 27 → 锁屏 → 等 1 分钟 → 解锁 → 等主屏幕 10 秒确认无窗 → 立即按 音量上+音量下+电源键 抓 sysdiagnose（等约 10 分钟生成），在 设置 → 隐私 → 分析数据 里找到 sysdiagnose 发来。一次复现 + sysdiagnose 能同时回答死因与重现跑没跑。
4. **复现时的三个口头确认**：锁屏前 App 是否在前台、锁了多久才解锁、解锁时是否在输密码/等了几秒（轮询 4 秒过期问题需要这个）。

---

## 4. 许可证与复用边界（再确认）

- **TrollSpeed（MIT © 2023 Lessica）**：Phase 2 可以复用其 HUD 机制代码（窗口注册、守护进程启动、launchd plist、锁屏处理、HID 触摸管线），条件是保留 Lessica 的版权声明与 MIT 文本。建议只取最小子集（§6），不要整仓搬运。
- **XExternalHUD（无许可证）**：不复制、不改写、不粘贴其任何代码。它的价值只是第二份证据：同一机制（`main.mm:128-164` 手写 UIKit 初始化、`XEHUDApplication.mm:97-108` 窗口 level 10000010 + `registerWindowWithContextID`、`XEHUDWindow.mm:23` `_isSystemWindow YES`）在另一个独立实现里同样成立。
- **TrollLyricsDesk 自有代码**：`LyricStore` 的 App Group 快照机制（`FloatingLyricViewController.swift:197-215` 的 0.25s 刷新读 `LyricSnapshot`）可以直接给新 HUD 进程复用——内容管线已证实在后台不断（15:04:25/28 新歌检测行），缺的只是显示层。
- **entitlements 对照**：TLD 已有 `com.apple.springboard.accessibility-window-hosting`、`com.apple.backboard.client`、`com.apple.QuartzCore.displayable-context`、`com.apple.QuartzCore.secure-mode`、`com.apple.private.kernel.jetsam`、`com.apple.private.memorystatus`、`com.apple.private.persona-mgmt`、`platform-application`、`com.apple.private.security.no-sandbox`——与 TrollSpeed 的 `supports/entitlements.plist` 高度重叠（TrollSpeed 另有 `com.apple.private.hid.*` 五项，那是触摸管线用的；另有 `springboard.disallowControlCenter/NotificationCenter`，HUD 不需要）。也就是说，**走 TrollSpeed 路线不需要新增 entitlement 种类**（触摸除外）；缺的是进程形态与启动方式，不是权限。

---

## 5. 为什么 desktop-lyrics 插件不在同一条死胡同里（对照）

`~/workspace/goals/desktop-lyrics/Tweak.xm` 是 SpringBoard tweak：`%ctor`（:720）在 **SpringBoard 进程内**建控制器，2 秒后 `setup`（:729-731），窗口是 SpringBoard 进程里的普通 `UIWindow`（:585-587，`windowLevel = UIWindowLevelAlert - 1.5`），1 秒定时器 + MediaRemote 通知刷新歌词。SpringBoard 永不进后台，所以它没有"锁屏后进程被杀、解锁后无人恢复"的问题；它也没有任何锁屏处理代码（grep lock 只命中 MediaRemote 相关行）。这正是 §6 推荐的对照：**窗口的宿主进程必须是不被系统挂起的进程**——要么 SpringBoard（tweak），要么 root 守护进程（TrollSpeed 路线）。TLD 的 App 进程两者都不是。

---

## 6. 推荐：Phase 2 最小 HUD 测试的架构

### 推荐路线：TrollSpeed 式独立 HUD 守护进程（MIT 代码复用 + 署名）

**建什么（最小测试，先不接 TLD 主 App）：**

1. **独立 HUD 进程，与主 App 同一二进制、第二种 argv 模式**（仿 `HUDApp.mm:102-167`）：
   - 无参数 → 正常 App（设置页/开关）；`-hud` → HUD 进程：手写初始化 `GSInitialize()` → `BKSDisplayServicesStart()` → `UIApplicationInitialize()` → 实例化 HUD 专用 `UIApplication` 子类 + delegate → `_accessibilityInit` → `__completeAndRunAsPlugin` → `CFRunLoopRun()`。不用 `UIApplicationMain`，不用 scenes，不建 FrontBoard 场景。
   - `-check` / `-exit` 靠 PID 文件（仿 `HUDApp.mm:169-198`，PID 写 `/var/mobile/Library/Caches/<id>.pid`）。
2. **窗口：一次注册，永不重建**（仿 `HUDMainApplicationDelegate.mm:36-62` + `HUDMainWindow.mm:14-18`）：
   - `UIWindow` 子类：`_isSystemWindow=YES`、`_isWindowServerHostingManaged=NO`、`_isSecure=YES`、`_shouldCreateContextAsSecure=YES`；`windowLevel=10000010.0`；`setHidden:NO` + `makeKeyAndVisible` 后，用 `SBSAccessibilityWindowHostingController registerWindowWithContextID:atLevel:` 注册一次。
   - 内容：只显示当前歌词行——1 秒定时器读 App Group 的 `LyricSnapshot`（TLD 已有机制），不接播放引擎、不接 MediaRemote。**v1 不要触摸**：TrollSpeed 的 HID 管线（`HUDMainApplication.mm:33-135` + `TSEventFetcher.mm` + `AXEventRepresentation`）是整仓最复杂的一块，拖动以后再加；先验证"窗在、词跟、锁屏后还在"。
3. **进程归属：launchd 守护进程，root 运行**（仿 `HUDHelper.mm:75-165` + `layout/Library/LaunchDaemons/ch.xxtou.hudservices.plist`）：
   - 主 App 开关 → `launchctl load/unload` 对应的 plist（`KeepAlive=true`、`RunAtLoad=true`、`UserName=root`、`ProcessType=Interactive`、`RunningBoard Managed=false`、`ThrottleInterval=5`、`EnablePressuredExit=false`）；无 plist 时的兜底是 `posix_spawn` + persona uid 0。
   - 监听 `SBSpringBoardDidLaunchNotification`，SpringBoard 重启后重新拉起（仿 `HUDApp.mm:156-165`）。
   - **不要**用静音音频保活（已证伪），**不要**抄 `JetsamHelper.h` 的 `BypassJetsamByProcess` 当主力——它是 TrollSpeed 里零调用的死代码；守护进程 + root 才是被验证的存活机制。`memorystatus_control` 可作第二道防线单独评估，不混进 v1。
4. **锁屏→解锁：只藏视图、停定时器，不动窗口**（仿 `HUDRootViewController.mm:70-104, 513-536, 907-915`）：
   - Darwin 通知 `com.apple.springboard.lockstate` → `SBGetScreenLockStatus` 确认；锁定时 `view.hidden=YES` + 停定时器；解锁时 `view.hidden=NO` + 重启定时器 + 基线重置。窗口注册与进程都不动，所以没有"恢复"这件事——这是整个推荐的核心。
   - 另加一条：解锁时也订阅 `UIApplicationProtectedDataDidBecomeAvailableNotification` 作第二触发（TLD 从未用过它；轮询 4 秒过期是已知坑）。

**为什么是这条（逐条对证据）：**

- 三代 FrontBoard 修法（build 25 后台重建、build 26 前台复核、build 27 后台重现）共用"后台进程能恢复场景合成"的假设，三次真机全灭；build 27 连"重现前台建好的旧场景"都失败，说明失败点在**后台进程 + FrontBoard 合成**这个组合本身，不在恢复代码的细节。继续改恢复代码是换汤不换药。
- TrollSpeed 的同一机制在真机上长期成立（Lessica 自 2024-01-24 维护至今，Havoc 上架；XExternalHUD 独立复现了同一机制），且 README 明言 root 是解锁时不被 SpringBoard 杀掉的必要条件——正好解释 TLD 的 16:13 死亡。
- TLD 已有该路线所需的全部 entitlement 种类（§4），且内容管线（App Group 快照）已证实在后台不断——最小测试只需要换显示层，不用重写引擎。
- 与 desktop-lyrics 插件的对照也支持同一结论：窗口必须活在不被挂起的进程里。

**Phase 2 的待验证风险（写在前面，不藏）：**

- TrollSpeed 的 README 称支持"all iOS versions supported by TrollStore"；TLD 的目标机是 iPhone 11 / iOS 16.5 / Dopamine rootless——root spawn 与 launchd plist 在 rootless 下的安装路径（`/var/jb/Library/LaunchDaemons`，见 TrollSpeed `layout/DEBIAN/prerm` 的双路径处理）须在真机上验证，不能只凭代码推断。
- 守护进程形态与 TLD 现有 FrontBoard 场景的共存关系未知：Phase 2 先做**独立最小 App**验证机制，不直接改 TLD；验证通过后再谈接线，避免把未验证的进程形态焊进主 App。
- `assistivetouchd`  entitlements 的说法来自 TrollSpeed README，实际 entitlement 清单以 `supports/entitlements.plist` 为准（已列 §4）；触摸功能需要 `com.apple.private.hid.*` 五项，v1 不做触摸就不需要。

---

## 7. Claims 表

| # | Claim | 状态 | 依据 |
|---|---|---|---|
| 1 | TrollSpeed 是 MIT 许可（© 2023 Lessica），可复用须署名 | **true** | `trollspeed/LICENSE` 全文；README 末尾一致 |
| 2 | XExternalHUD 无许可证，其代码永远不可复制 | **true** | 本地副本无 LICENSE 文件、无 license 头；上游根目录清单（2026-11-27 抓取）同样无 LICENSE |
| 3 | TrollSpeed 的 HUD 窗口不是 FrontBoard 场景，是 backboard 托管窗口 | **true** | `sources/` grep FBScene/FBSystemShell 零命中；`HUDMainApplicationDelegate.mm:44-60` 的 `registerWindowWithContextID:atLevel:`；README "render-server window-hosting trick AssistiveTouch uses" |
| 4 | TrollSpeed HUD 进程以 root 身份由 launchd 守护（KeepAlive），非普通 App 进程 | **true** | `layout/.../ch.xxtou.hudservices.plist`（UserName=root, KeepAlive, RunAtLoad）；`HUDHelper.mm:75-165`；`HUDApp.mm:116-167` 的 `-hud` 分支 |
| 5 | TrollSpeed 的 JetsamHelper 是已验证的保活手段 | **contradicted** | `sources/JetsamHelper.h:18-33` 只有定义，全仓零调用；存活靠 launchd + root |
| 6 | 非 root 的 HUD 进程会在解锁时被 SpringBoard 杀掉 | **true**（引自上游，其他实现亦佐证） | TrollSpeed `README.md` Caveats 原话；与 TLD 16:13 死亡时间点吻合，但 TLD 的死因本身仍是 unverified（见 #11） |
| 7 | TLD 的悬浮窗是 FrontBoard 场景（FBScene + binder + UIWindowScene） | **true** | `TLDSAppDelegate.m:300-330, 331-424`；`TLDSSceneDelegate.m:56-96` |
| 8 | 后台重建/重现 FrontBoard 场景能恢复主屏幕可见 | **contradicted** | build 25（15:04:30 后台重建跑了，无窗）、build 26（只回前台才回来）、build 27（16:13:04 重现跑了，无窗），RUN §十五–§十七 |
| 9 | TLD 的静音音频保活能让进程在锁屏后常驻 | **contradicted** | 15:07:57→15:08:06 后台约 3 分钟被终止；11:05 727 秒间隔死亡；`BackgroundKeepAlive`（`TrollLyricsDeskApp.swift:7-60`）在位仍被杀 |
| 10 | TLD 曾经调用 memorystatus_control 做 jetsam bypass | **contradicted** | 全仓 grep `memorystatus` 只有 `applicationDidReceiveMemoryWarning` 的一行日志；entitlements 有该项但代码零调用 |
| 11 | 16:13:04→16:13:13 进程死于 jetsam（或任一具体死因） | **unverified** | 无 build 27 原始日志文件、无 16:13 前后 TLD .ips、无 JetsamEvent、无 sysdiagnose；候选死因见 §3，须按清单向 Lee 取证 |
| 12 | TLD 的解锁恢复只用轮询、从未订阅 ProtectedData 可用事件 | **true** | `TLDSAppDelegate.m:46-77` 16 次轮询读 `isProtectedDataAvailable`；全仓 grep `ProtectedDataDidBecomeAvailable` 零命中 |
| 13 | 锁屏时 TLD 的旧悬浮场景会被系统断开 | **contradicted** | 全量 1.0.5 日志零条「悬浮歌词场景断开」；RUN §十七"旧场景锁屏时不断开，系统只降级" |
| 14 | TLD 已持有 TrollSpeed 路线所需的 entitlement 种类 | **true** | `TrollLyricsDesk.entitlements` 与 `trollspeed/supports/entitlements.plist` 对照（§4）；触摸用的 `hid.*` 五项除外 |
| 15 | desktop-lyrics 插件的窗口活在 SpringBoard 进程里、因此不受 App 后台回收影响 | **true** | `goals/desktop-lyrics/Tweak.xm:585-587`（SpringBoard 进程内建 UIWindow）、`:720` %ctor；无锁屏处理代码 |

---

## 附：关键文件路径速查

- TrollSpeed clone：`~/workspace/trolllyricsdesk-hud-test/hidden_files/trollspeed/`（本地参考副本，永不 push）
- TLD（只读）：`~/workspace/trolllyricsdesk-newbase/`，分支 `v1.0.6-lc`，HEAD `e712c10`
- XExternalHUD 参考副本：`~/workspace/trolllyricsdesk/hidden_files/upstream-xexternalhud/`（只读对照，不复制）
- desktop-lyrics 插件：`~/workspace/goals/desktop-lyrics/Tweak.xm`
- 设备证据：`~/workspace/trolllyricsdesk-newbase/hidden_files/device-log-*.txt`、`*.ips`；`~/workspace/user/files/*.ips`
- 历史记录：`~/workspace/trolllyricsdesk-newbase/RUN_1.0.6.md` §十三–§十七；`~/memory/2026-11-27.md`（build 27 段与 18:40 审计）
