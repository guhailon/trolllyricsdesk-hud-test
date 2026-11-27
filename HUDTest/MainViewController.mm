// MainViewController.mm
// HUD Test — settings page: enable/disable the HUD daemon, show its status
// (from the PID file), and show the shared log file.
// The version string is read from the bundle at runtime — it is never
// hardcoded in source (see check_hudtest.py).
// (New code, © 2026 顾海龙集团, MIT.)

#import "MainViewController.h"
#import "HUDHelper.h"
#import "HUDLog.h"
#import "HUDPaths.h"

@implementation MainViewController {
    UILabel *_titleLabel;
    UILabel *_statusLabel;
    UITextView *_logView;
    UIButton *_enableButton;
    UIButton *_disableButton;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    NSString *build = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleVersion"];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.text = [NSString stringWithFormat:@"HUD Test %@ (%@)", version, build];
    _titleLabel.font = [UIFont boldSystemFontOfSize:22];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_titleLabel];

    UILabel *subLabel = [[UILabel alloc] init];
    subLabel.text = @"Backboard-hosted lyrics window — live lyrics from the main app.";
    subLabel.font = [UIFont systemFontOfSize:13];
    subLabel.textColor = [UIColor secondaryLabelColor];
    subLabel.textAlignment = NSTextAlignmentCenter;
    subLabel.numberOfLines = 0;
    subLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:subLabel];

    _statusLabel = [[UILabel alloc] init];
    _statusLabel.text = @"Daemon: unknown";
    _statusLabel.font = [UIFont systemFontOfSize:16];
    _statusLabel.textAlignment = NSTextAlignmentCenter;
    _statusLabel.numberOfLines = 0;
    _statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_statusLabel];

    _enableButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_enableButton setTitle:@"Enable HUD daemon" forState:UIControlStateNormal];
    _enableButton.titleLabel.font = [UIFont boldSystemFontOfSize:18];
    [_enableButton addTarget:self action:@selector(onEnable) forControlEvents:UIControlEventTouchUpInside];
    _enableButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_enableButton];

    _disableButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_disableButton setTitle:@"Disable HUD daemon" forState:UIControlStateNormal];
    _disableButton.titleLabel.font = [UIFont systemFontOfSize:18];
    [_disableButton addTarget:self action:@selector(onDisable) forControlEvents:UIControlEventTouchUpInside];
    _disableButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_disableButton];

    UILabel *logTitle = [[UILabel alloc] init];
    logTitle.text = @"Daemon log";
    logTitle.font = [UIFont boldSystemFontOfSize:14];
    logTitle.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:logTitle];

    UIButton *refreshButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [refreshButton setTitle:@"Refresh log" forState:UIControlStateNormal];
    [refreshButton addTarget:self action:@selector(refreshLog) forControlEvents:UIControlEventTouchUpInside];
    refreshButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:refreshButton];

    _logView = [[UITextView alloc] init];
    _logView.editable = NO;
    _logView.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    _logView.layer.borderColor = [UIColor separatorColor].CGColor;
    _logView.layer.borderWidth = 1;
    _logView.layer.cornerRadius = 8;
    _logView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_logView];

    UILayoutGuide *guide = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_titleLabel.topAnchor constraintEqualToAnchor:guide.topAnchor constant:16],
        [_titleLabel.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:16],
        [_titleLabel.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-16],
        [subLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:6],
        [subLabel.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:16],
        [subLabel.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-16],
        [_statusLabel.topAnchor constraintEqualToAnchor:subLabel.bottomAnchor constant:24],
        [_statusLabel.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:16],
        [_statusLabel.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-16],
        [_enableButton.topAnchor constraintEqualToAnchor:_statusLabel.bottomAnchor constant:16],
        [_enableButton.centerXAnchor constraintEqualToAnchor:guide.centerXAnchor],
        [_disableButton.topAnchor constraintEqualToAnchor:_enableButton.bottomAnchor constant:8],
        [_disableButton.centerXAnchor constraintEqualToAnchor:guide.centerXAnchor],
        [logTitle.topAnchor constraintEqualToAnchor:_disableButton.bottomAnchor constant:24],
        [logTitle.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:16],
        [refreshButton.centerYAnchor constraintEqualToAnchor:logTitle.centerYAnchor],
        [refreshButton.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-16],
        [_logView.topAnchor constraintEqualToAnchor:logTitle.bottomAnchor constant:8],
        [_logView.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:16],
        [_logView.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-16],
        [_logView.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor constant:-16],
    ]];

    [self refreshStatus];
    [self refreshLog];
}

- (void)refreshStatus
{
    NSString *pidString = [NSString stringWithContentsOfFile:HUDPIDPath()
                                                    encoding:NSUTF8StringEncoding
                                                       error:nil];
    BOOL running = IsHUDEnabled();
    if (running && pidString) {
        _statusLabel.text = [NSString stringWithFormat:@"Daemon: RUNNING (pid %@)", [pidString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]];
        _statusLabel.textColor = [UIColor systemGreenColor];
    } else {
        _statusLabel.text = @"Daemon: NOT RUNNING";
        _statusLabel.textColor = [UIColor systemRedColor];
    }
}

- (void)refreshLog
{
    NSString *log = [NSString stringWithContentsOfFile:HUDLogFilePath()
                                              encoding:NSUTF8StringEncoding
                                                 error:nil];
    if (!log || log.length == 0) {
        _logView.text = @"(no log yet)";
        return;
    }
    // Show the last ~120 lines.
    NSArray<NSString *> *lines = [log componentsSeparatedByString:@"\n"];
    if (lines.count > 120) {
        lines = [lines subarrayWithRange:NSMakeRange(lines.count - 120, 120)];
    }
    _logView.text = [lines componentsJoinedByString:@"\n"];
    [_logView scrollRangeToVisible:NSMakeRange(_logView.text.length, 0)];
}

- (void)onEnable
{
    _statusLabel.text = @"Daemon: enabling…";
    _statusLabel.textColor = [UIColor labelColor];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        HUDLog(@"main: enable requested");
        SetHUDEnabled(YES);
        HUDLog(@"main: enable done");
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshStatus];
            [self refreshLog];
        });
    });
}

- (void)onDisable
{
    _statusLabel.text = @"Daemon: disabling…";
    _statusLabel.textColor = [UIColor labelColor];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        HUDLog(@"main: disable requested");
        SetHUDEnabled(NO);
        HUDLog(@"main: disable done");
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshStatus];
            [self refreshLog];
        });
    });
}

@end
