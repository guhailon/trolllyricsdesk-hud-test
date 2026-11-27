// HUDHelper.mm
// HUD Test — daemon enable/disable.
// Spawn mechanism adapted from TrollSpeed (MIT © 2023 Lessica),
// sources/HUDHelper.mm. Differences from the original, all deliberate:
//   - bundle ID / paths are com.guhailong.hudtest (see HUDPaths);
//   - the daemon plist is NOT shipped by a .deb installer: this IPA
//     installs it itself via a root-spawned "-install-daemon" run of
//     this same binary, which rewrites ProgramArguments[0] to the real
//     executable path (TrollStore may place the .app anywhere);
//   - launchctl is resolved at runtime (/var/jb/usr/bin first) instead
//     of assuming a fixed JBROOT path;
//   - no user-defaults / prefs helpers (v1 has no settings to sync).
// (Adapted code, © 2026 顾海龙集团, MIT — see README for attribution.)

#import <spawn.h>
#import <notify.h>
#import <string.h>
#import <errno.h>
#import <mach-o/dyld.h>
#import <sys/wait.h>

#import "HUDHelper.h"
#import "HUDPaths.h"
#import "HUDLog.h"

extern "C" char **environ;

#define POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE 1
extern "C" int posix_spawnattr_set_persona_np(const posix_spawnattr_t* __restrict, uid_t, uint32_t);
extern "C" int posix_spawnattr_set_persona_uid_np(const posix_spawnattr_t* __restrict, uid_t);
extern "C" int posix_spawnattr_set_persona_gid_np(const posix_spawnattr_t* __restrict, uid_t);

#define FADE_OUT_DURATION 0.25
#define NOTIFY_DISMISSAL_HUD "com.guhailong.notification.hud.dismissal"

/// Spawn a process as root (persona uid 0), like TrollSpeed does.
/// When wait is YES, blocks until the child exits and returns its exit
/// status (or -1 on spawn error); otherwise returns 0 and does not wait.
static int HUDSpawnAsRoot(const char *path, char *const args[], BOOL wait)
{
    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);
#if !TARGET_OS_SIMULATOR
    posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
    posix_spawnattr_set_persona_uid_np(&attr, 0);
    posix_spawnattr_set_persona_gid_np(&attr, 0);
#endif
    pid_t task_pid = 0;
    int rc = posix_spawn(&task_pid, path, NULL, &attr, args, environ);
    posix_spawnattr_destroy(&attr);
    if (rc != 0) {
        HUDLog(@"main: posix_spawn %@ failed: %s", @(path), strerror(rc));
        return -1;
    }
    if (!wait) {
        int unused = 0;
        waitpid(task_pid, &unused, WNOHANG);
        return 0;
    }
    // Wait for the child, retrying on EINTR (a signal must not spin us).
    int status = 0;
    pid_t w = 0;
    do {
        w = waitpid(task_pid, &status, 0);
    } while (w == -1 && errno == EINTR);
    if (w != -1) {
        HUDLog(@"main: spawned %@ pid %d exit %d", @(path), task_pid, WEXITSTATUS(status));
        return WEXITSTATUS(status);
    }
    HUDLog(@"main: waitpid for %@ pid %d failed: %s", @(path), task_pid, strerror(errno));
    return -1;
}

/// Spawn this binary with one argument, as root, and wait for it.
static int HUDSpawnSelfAsRoot(const char *arg)
{
    NSString *exe = HUDExecutablePath();
    char *args[] = { (char *)[exe UTF8String], (char *)arg, NULL };
    return HUDSpawnAsRoot([exe UTF8String], args, YES);
}

BOOL IsHUDEnabled(void)
{
    NSString *exe = HUDExecutablePath();
    char *args[] = { (char *)[exe UTF8String], (char *)"-check", NULL };
    int status = HUDSpawnAsRoot([exe UTF8String], args, YES);
    if (status < 0) return NO;
    // -check exits EXIT_FAILURE (1) when the daemon is alive, EXIT_SUCCESS
    // (0) when it is not — same inverted semantics as TrollSpeed.
    return status != 0;
}

/// Install the daemon plist (as root). Returns YES on success.
static BOOL HUDInstallDaemonPlist(void)
{
    int rc = HUDSpawnSelfAsRoot("-install-daemon");
    return rc == 0;
}

void SetHUDEnabled(BOOL isEnabled)
{
    notify_post(NOTIFY_DISMISSAL_HUD);
    NSString *plistPath = HUDDaemonPlistPath();
    NSString *launchctl = HUDLaunchctlPath();

    if (isEnabled) {
        // 0.2.1: ALWAYS rewrite the daemon plist on Enable. The old
        // "install only if missing" rule left a stale plist behind after
        // a TrollStore reinstall (container UUID changed, so the old
        // ProgramArguments[0] pointed at a binary that no longer exists;
        // launchctl load still exits 0 without ever starting it).
        // Rewriting is idempotent: same path in, same plist out.
        NSString *oldArg0 = nil;
        NSDictionary *oldPlist = [[NSDictionary alloc] initWithContentsOfFile:plistPath];
        NSArray *oldArgs = oldPlist[@"ProgramArguments"];
        if ([oldArgs isKindOfClass:[NSArray class]] && oldArgs.count > 0 &&
            [oldArgs[0] isKindOfClass:[NSString class]]) {
            oldArg0 = oldArgs[0];
        }
        NSString *exePath = HUDExecutablePath();
        HUDLog(@"main: daemon plist ProgramArguments[0] old=%@ new=%@",
               oldArg0 ?: @"(no old plist / unreadable)", exePath);
        HUDLog(@"main: rewriting daemon plist (always on Enable) old=%@ -> new=%@",
               oldArg0 ?: @"(no old plist / unreadable)", exePath);
        if (!HUDInstallDaemonPlist()) {
            HUDLog(@"main: daemon plist install FAILED, falling back to direct spawn");
        }
        if ([[NSFileManager defaultManager] fileExistsAtPath:plistPath] && launchctl) {
            // launchd may still hold the old job from the stale plist:
            // unload first (best-effort, rc ignored), then load.
            char *unloadArgs[] = { (char *)[launchctl UTF8String], (char *)"unload", (char *)[plistPath UTF8String], NULL };
            int unloadRc = HUDSpawnAsRoot([launchctl UTF8String], unloadArgs, YES);
            HUDLog(@"main: launchctl unload (best-effort before reload) rc %d", unloadRc);
            char *args[] = { (char *)[launchctl UTF8String], (char *)"load", (char *)[plistPath UTF8String], NULL };
            HUDSpawnAsRoot([launchctl UTF8String], args, YES);
            HUDLog(@"main: launchctl load %@", plistPath);
            // Give launchd a moment to start the daemon, then say so
            // plainly either way. This blocks the caller for 3s: the
            // Enable button calls SetHUDEnabled on a background queue,
            // and the SpringBoard-relaunch path only delays killing the
            // old instance by 3s — both acceptable (see docs/RUN_0.2.1.md).
            [NSThread sleepForTimeInterval:3.0];
            if (IsHUDEnabled()) {
                HUDLog(@"main: daemon started after launchctl load (3s check)");
            } else {
                HUDLog(@"main: daemon did not start after launchctl load (3s check)");
            }
            return;
        }
        // Fallback (same as TrollSpeed when there is no plist): spawn -hud
        // directly as root. No launchd KeepAlive in this mode — if the
        // daemon dies it stays dead until re-enabled. See TESTING.md.
        if (!launchctl) HUDLog(@"main: no launchctl found, direct -hud spawn");
        NSString *exe = HUDExecutablePath();
        posix_spawnattr_t attr;
        posix_spawnattr_init(&attr);
#if !TARGET_OS_SIMULATOR
        posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
        posix_spawnattr_set_persona_uid_np(&attr, 0);
        posix_spawnattr_set_persona_gid_np(&attr, 0);
#endif
        posix_spawnattr_setpgroup(&attr, 0);
        posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);
        pid_t task_pid = 0;
        char *args[] = { (char *)[exe UTF8String], (char *)"-hud", NULL };
        int rc = posix_spawn(&task_pid, [exe UTF8String], NULL, &attr, args, environ);
        posix_spawnattr_destroy(&attr);
        if (rc != 0) {
            HUDLog(@"main: direct -hud spawn failed: %s", strerror(rc));
            return;
        }
        HUDLog(@"main: spawned -hud pid %d (direct, no launchd)", task_pid);
        int unused = 0;
        waitpid(task_pid, &unused, WNOHANG);
        return;
    }

    // Disable.
    [NSThread sleepForTimeInterval:FADE_OUT_DURATION];
    if ([[NSFileManager defaultManager] fileExistsAtPath:plistPath] && launchctl) {
        char *args[] = { (char *)[launchctl UTF8String], (char *)"unload", (char *)[plistPath UTF8String], NULL };
        HUDSpawnAsRoot([launchctl UTF8String], args, YES);
        HUDLog(@"main: launchctl unload %@", plistPath);
        return;
    }
    int rc = HUDSpawnSelfAsRoot("-exit");
    HUDLog(@"main: -exit spawn rc %d", rc);
}
