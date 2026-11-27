// HUDPaths.h
// HUD Test — rootless-aware paths. (New code, © 2026 顾海龙集团, MIT.)
//
// On Dopamine rootless (iOS 16.5) the jailbreak root is /var/jb: the daemon
// plist and the app bundle live under /var/jb, but the mobile user's home
// (/var/mobile/...) is REAL and must NOT be prefixed. TrollSpeed's
// JBROOT_PATH macros do the same split via libroot; here it is spelled out
// so the test does not depend on libroot/roothide.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// @"/var/jb" when the jailbreak root exists, otherwise @"" (rootful).
OBJC_EXTERN NSString *HUDJBRoot(void);

/// <jbroot>/Library/LaunchDaemons/com.guhailong.hudtest.plist
OBJC_EXTERN NSString *HUDDaemonPlistPath(void);

/// First launchctl that exists: <jbroot>/usr/bin/launchctl, then
/// /usr/bin/launchctl, then /bin/launchctl. Nil when none exists
/// (caller falls back to a direct -hud spawn and logs it).
OBJC_EXTERN NSString * _Nullable HUDLaunchctlPath(void);

/// /var/mobile/Library/Caches/com.guhailong.hudtest.pid (real path).
OBJC_EXTERN NSString *HUDPIDPath(void);

/// Absolute path of this process's executable.
OBJC_EXTERN NSString *HUDExecutablePath(void);

/// Path of the daemon plist template bundled inside the .app.
OBJC_EXTERN NSString *HUDDaemonPlistTemplatePath(void);

NS_ASSUME_NONNULL_END
