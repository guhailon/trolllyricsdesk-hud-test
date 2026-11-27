// HUDPaths.mm
// HUD Test — rootless-aware paths. (New code, © 2026 顾海龙集团, MIT.)

#import "HUDPaths.h"
#import <mach-o/dyld.h>

NSString *HUDJBRoot(void)
{
    static NSString *root = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        root = [[NSFileManager defaultManager] fileExistsAtPath:@"/var/jb"] ? @"/var/jb" : @"";
    });
    return root;
}

NSString *HUDDaemonPlistPath(void)
{
    return [HUDJBRoot() stringByAppendingString:@"/Library/LaunchDaemons/com.guhailong.hudtest.plist"];
}

NSString * _Nullable HUDLaunchctlPath(void)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *candidates = @[
        [HUDJBRoot() stringByAppendingString:@"/usr/bin/launchctl"],
        @"/usr/bin/launchctl",
        @"/bin/launchctl",
    ];
    for (NSString *path in candidates) {
        if ([fm fileExistsAtPath:path]) return path;
    }
    return nil;
}

NSString *HUDPIDPath(void)
{
    return @"/var/mobile/Library/Caches/com.guhailong.hudtest.pid";
}

NSString *HUDExecutablePath(void)
{
    uint32_t size = 0;
    _NSGetExecutablePath(NULL, &size);
    char *buf = (char *)calloc(1, size);
    _NSGetExecutablePath(buf, &size);
    NSString *path = [NSString stringWithUTF8String:buf];
    free(buf);
    return path;
}

NSString *HUDDaemonPlistTemplatePath(void)
{
    return [[NSBundle mainBundle] pathForResource:@"HUDTestDaemon" ofType:@"plist"];
}
