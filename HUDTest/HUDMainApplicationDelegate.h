// HUDMainApplicationDelegate.h
// HUD Test — app delegate for the -hud daemon process. Adapted from
// TrollSpeed (MIT © 2023 Lessica), sources/HUDMainApplicationDelegate.h.
// (Adapted code, © 2026 顾海龙集团, MIT — see README for attribution.)

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface HUDMainApplicationDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

NS_ASSUME_NONNULL_END
