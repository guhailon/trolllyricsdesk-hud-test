// main.mm
// HUD Test — one binary, two argv modes. Hand-initialized UIKit in -hud
// mode adapted from TrollSpeed (MIT © 2023 Lessica), sources/HUDApp.mm:
//   no-arg  -> normal app (UIApplicationMain, settings page)
//   -hud    -> HUD daemon: GSInitialize / BKSDisplayServicesStart /
//              UIApplicationInitialize / instantiate HUDMainApplication /
//              _accessibilityInit / __completeAndRunAsPlugin / CFRunLoopRun
//   -check  -> exit 1 when the daemon is alive, 0 when it is not
//              (TrollSpeed's inverted semantics, kept on purpose)
//   -exit   -> SIGKILL the daemon via the PID file
//   -install-daemon -> (root) install the launchd plist, see HUDHelper
// The HID event callback in the original is NOT copied (v1: no touch).
// (Adapted code, © 2026 顾海龙集团, MIT — see README for attribution.)

#import <notify.h>
#import <signal.h>
#import <unistd.h>
#import <sys/stat.h>
#import <mach-o/dyld.h>
#import <objc/runtime.h>

#import "HUDLog.h"
#import "HUDPaths.h"
#import "HUDHelper.h"
#import "BackboardServices.h"
#import "UIApplication+Private.h"

static int InstallDaemonPlist(void)
{
    NSString *templatePath = HUDDaemonPlistTemplatePath();
    if (!templatePath) {
        HUDLog(@"install-daemon: template HUDTestDaemon.plist not found in bundle");
        return 1;
    }
    NSMutableDictionary *plist = [[NSMutableDictionary alloc] initWithContentsOfFile:templatePath];
    if (!plist) {
        HUDLog(@"install-daemon: cannot read template %@", templatePath);
        return 1;
    }
    // Point the daemon at this exact binary: TrollStore may install the
    // .app anywhere, so the shipped path is only a placeholder.
    plist[@"ProgramArguments"] = @[ HUDExecutablePath(), @"-hud" ];
    NSString *destPath = HUDDaemonPlistPath();
    NSString *destDir = [destPath stringByDeletingLastPathComponent];
    NSError *error = nil;
    [[NSFileManager defaultManager] createDirectoryAtPath:destDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:&error];
    if (![plist writeToFile:destPath atomically:YES]) {
        HUDLog(@"install-daemon: cannot write %@", destPath);
        return 1;
    }
    chmod([destPath UTF8String], 0644);
    HUDLog(@"install-daemon: wrote %@ (ProgramArguments[0]=%@)", destPath, HUDExecutablePath());
    return 0;
}

int main(int argc, char *argv[])
{
    @autoreleasepool
    {
        if (argc <= 1) {
            return UIApplicationMain(argc, argv, @"MainApplication", @"MainApplicationDelegate");
        }

        NSString *pidPath = HUDPIDPath();

        if (strcmp(argv[1], "-hud") == 0)
        {
            pid_t pid = getpid();
            HUDLog(@"hud: start pid %d", pid);

            NSString *pidString = [NSString stringWithFormat:@"%d", pid];
            [pidString writeToFile:pidPath
                        atomically:YES
                          encoding:NSUTF8StringEncoding
                             error:nil];

            [UIScreen initialize];
            CFRunLoopGetCurrent();

            GSInitialize();
            BKSDisplayServicesStart();
            UIApplicationInitialize();

            UIApplicationInstantiateSingleton(objc_getClass("HUDMainApplication"));
            static id<UIApplicationDelegate> appDelegate = [[objc_getClass("HUDMainApplicationDelegate") alloc] init];
            [UIApplication.sharedApplication setDelegate:appDelegate];
            [UIApplication.sharedApplication _accessibilityInit];

            [NSRunLoop currentRunLoop];

            if (@available(iOS 15.0, *)) {
                GSEventInitialize(0);
                GSEventPushRunLoopMode(kCFRunLoopDefaultMode);
            }

            [UIApplication.sharedApplication __completeAndRunAsPlugin];

            static int springboardBootToken = 0;
            notify_register_dispatch("SBSpringBoardDidLaunchNotification", &springboardBootToken, dispatch_get_main_queue(), ^(int token) {
                notify_cancel(token);
                notify_post("com.guhailong.notification.hud.dismissal");
                // Re-enable HUD after SpringBoard is launched.
                SetHUDEnabled(YES);
                // Exit the current instance of HUD.
                kill(pid, SIGKILL);
            });

            CFRunLoopRun();
            return EXIT_SUCCESS;
        }
        else if (strcmp(argv[1], "-exit") == 0)
        {
            NSString *pidString = [NSString stringWithContentsOfFile:pidPath
                                                            encoding:NSUTF8StringEncoding
                                                               error:nil];
            if (pidString) {
                pid_t pid = (pid_t)[pidString intValue];
                kill(pid, SIGKILL);
                unlink([pidPath UTF8String]);
                HUDLog(@"hud: -exit killed pid %d", pid);
            }
            return EXIT_SUCCESS;
        }
        else if (strcmp(argv[1], "-check") == 0)
        {
            NSString *pidString = [NSString stringWithContentsOfFile:pidPath
                                                            encoding:NSUTF8StringEncoding
                                                               error:nil];
            if (pidString) {
                pid_t pid = (pid_t)[pidString intValue];
                int killed = kill(pid, 0);
                return (killed == 0 ? EXIT_FAILURE : EXIT_SUCCESS);
            }
            else return EXIT_SUCCESS;  // No PID file, so HUD is not running
        }
        else if (strcmp(argv[1], "-install-daemon") == 0)
        {
            return InstallDaemonPlist();
        }
    }
    return EXIT_SUCCESS;
}
