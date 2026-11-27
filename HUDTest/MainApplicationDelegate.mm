// MainApplicationDelegate.mm
// HUD Test — main app delegate: plain window + settings page. No scenes,
// no FrontBoard, no lyrics engine in this test.
// (New code, © 2026 顾海龙集团, MIT.)

#import "MainApplicationDelegate.h"
#import "MainViewController.h"
#import "HUDLog.h"

@implementation MainApplicationDelegate {
    MainViewController *_rootViewController;
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary<UIApplicationLaunchOptionsKey, id> *)launchOptions
{
    HUDLog(@"main: didFinishLaunching");
    _rootViewController = [[MainViewController alloc] init];
    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    [self.window setRootViewController:_rootViewController];
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationDidBecomeActive:(UIApplication *)application
{
    [_rootViewController refreshStatus];
}

@end
