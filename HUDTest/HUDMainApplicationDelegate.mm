// HUDMainApplicationDelegate.mm
// HUD Test — one-time window registration. Adapted from TrollSpeed
// (MIT © 2023 Lessica), sources/HUDMainApplicationDelegate.mm:36-62.
// The window is registered ONCE at daemon start and never re-registered
// or rebuilt afterwards — that is the whole point of this test.
// One deliberate change: the original calls registerWindowWithContextID:
// via NSInvocation; the declaration header ships in this repo, so this
// calls the method directly. Same call, same arguments, same effect.
// (Adapted code, © 2026 顾海龙集团, MIT — see README for attribution.)

#import "HUDMainApplicationDelegate.h"
#import "HUDMainWindow.h"
#import "HUDRootViewController.h"
#import "HUDLog.h"
#import "SBSAccessibilityWindowHostingController.h"
#import "UIWindow+Private.h"

@implementation HUDMainApplicationDelegate {
    HUDRootViewController *_rootViewController;
    SBSAccessibilityWindowHostingController *_windowHostingController;
}

- (instancetype)init
{
    if (self = [super init])
    {
        HUDLog(@"hud: HUDMainApplicationDelegate init");
    }
    return self;
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary<UIApplicationLaunchOptionsKey, id> *)launchOptions
{
    HUDLog(@"hud: didFinishLaunching");

    _rootViewController = [[HUDRootViewController alloc] init];

    self.window = [[HUDMainWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    [self.window setRootViewController:_rootViewController];

    [self.window setWindowLevel:10000010.0];
    [self.window setHidden:NO];
    [self.window makeKeyAndVisible];

    _windowHostingController = [[SBSAccessibilityWindowHostingController alloc] init];
    unsigned int contextId = [self.window _contextId];
    double windowLevel = [self.window windowLevel];
    [_windowHostingController registerWindowWithContextID:contextId atLevel:windowLevel];
    HUDLog(@"hud: window registered contextId=%u level=%f", contextId, windowLevel);

    return YES;
}

@end
