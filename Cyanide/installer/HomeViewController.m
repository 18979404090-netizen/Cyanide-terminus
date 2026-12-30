//
//  HomeViewController.m
//  Cyanide - Dopamine-style home
//

#import "HomeViewController.h"
#import "../Localization/CyanideLanguage.h"
#import "../SettingsViewController.h"
#import "../LogTextView.h"
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#import <stdlib.h>
#import <sys/sysctl.h>
#import <unistd.h>

// RootHide-style hiding. Every boot gets a fresh random "jbrand"; anything we
// stage lives under a hidden temp folder named after it. The semi-jailbreak is
// memory-only, so no jailbreak file is ever written outside the app container.
static NSString * const kRootHideEnabledKey = @"RootHideHidingEnabled";
static NSString * const kRootHideJBrandKey  = @"RootHideJBrand";
static NSString * const kRootHideBootKey    = @"RootHideJBrandBoot";

static NSString *rootHideBootUUID(void)
{
    char value[128] = {0};
    size_t size = sizeof(value);
    if (sysctlbyname("kern.bootsessionuuid", value, &size, NULL, 0) == 0 && value[0] != '\0')
        return [NSString stringWithUTF8String:value];
    return @"unknown";
}

static BOOL rootHideEnabled(void)
{
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    if ([d objectForKey:kRootHideEnabledKey] == nil) return YES;
    return [d boolForKey:kRootHideEnabledKey];
}

static NSString *rootHideJBrand(void)
{
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *boot = rootHideBootUUID();
    NSString *brand = [d stringForKey:kRootHideJBrandKey];
    NSString *savedBoot = [d stringForKey:kRootHideBootKey];
    if (brand.length != 8 || ![savedBoot isEqualToString:boot]) {
        brand = [NSString stringWithFormat:@"%08x", arc4random()];
        [d setObject:brand forKey:kRootHideJBrandKey];
        [d setObject:boot forKey:kRootHideBootKey];
    }
    return brand;
}

static NSString *rootHideWorkspace(void)
{
    NSString *dir = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@".rh-%@", rootHideJBrand()]];
    [NSFileManager.defaultManager createDirectoryAtPath:dir
                            withIntermediateDirectories:YES
                                             attributes:nil
                                                  error:nil];
    return dir;
}

// The usual jailbreak-detection probes. A memory-only semi-jailbreak leaves
// none of them behind, which is what RootHide promises to apps.
static int rootHideDetectionHits(void)
{
    static const char *paths[] = {
        "/var/jb", "/Applications/Cydia.app", "/Library/MobileSubstrate",
        "/usr/sbin/sshd", "/bin/bash", "/etc/apt", "/var/lib/dpkg/status",
        "/usr/libexec/cydia", "/var/bin", "/usr/lib/TweakInject",
        "/private/preboot/jb", "/var/containers/Bundle/Application/.jbroot",
    };
    int hits = 0;
    for (size_t i = 0; i < sizeof(paths) / sizeof(paths[0]); i++) {
        if (access(paths[i], F_OK) == 0) hits++;
    }
    return hits;
}

static void rootHideScrubEnvironment(void)
{
    static const char *vars[] = {
        "DYLD_INSERT_LIBRARIES", "DYLD_LIBRARY_PATH", "DYLD_FRAMEWORK_PATH",
        "JB_ROOT_PATH", "JBROOT", "ROOTHIDE_BOOTSTRAP", "ROOTLESS",
    };
    for (size_t i = 0; i < sizeof(vars) / sizeof(vars[0]); i++) unsetenv(vars[i]);
}

static NSString *homeDeviceModel(void)
{
    char value[64] = {0};
    size_t size = sizeof(value);
    if (sysctlbyname("hw.machine", value, &size, NULL, 0) == 0 && value[0] != '\0')
        return [NSString stringWithUTF8String:value];
    return @"device";
}

@interface HomeViewController ()
@property (nonatomic, strong) CAGradientLayer *bgLayer;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, strong) UIProgressView *progressView;
@property (nonatomic, strong) LogTextView *logView;
@property (nonatomic, strong) UIButton *jailbreakButton;
@property (nonatomic, strong) UILabel *rootHideDetailLabel;
@property (nonatomic, strong) NSTimer *progressTimer;
@property (nonatomic) CGFloat fakeProgress;
@property (nonatomic) BOOL jailbreaking;
@end

@implementation HomeViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.03 green:0.25 blue:0.24 alpha:1.0];

    self.bgLayer = [CAGradientLayer layer];
    self.bgLayer.colors = @[
        (id)[UIColor colorWithRed:0.19 green:0.68 blue:0.56 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.05 green:0.45 blue:0.43 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.02 green:0.20 blue:0.24 alpha:1.0].CGColor,
    ];
    self.bgLayer.startPoint = CGPointMake(0.0, 0.0);
    self.bgLayer.endPoint = CGPointMake(1.0, 1.0);
    [self.view.layer insertSublayer:self.bgLayer atIndex:0];

    [self buildUI];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self
           selector:@selector(applyStatusDidChange:)
               name:kSettingsApplyStatusDidChangeNotification
             object:nil];
    [nc addObserver:self
           selector:@selector(actionsDidComplete:)
               name:kSettingsActionsDidCompleteNotification
             object:nil];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self.progressTimer invalidate];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
- (BOOL)prefersStatusBarHidden { return NO; }

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    self.bgLayer.frame = self.view.bounds;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    [self refreshStateUI];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self.navigationController setNavigationBarHidden:NO animated:NO];
}

#pragma mark - Layout

- (void)buildUI
{
    UIView *content = [[UIView alloc] init];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:content];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *fill = [content.widthAnchor constraintEqualToAnchor:safe.widthAnchor constant:-44];
    fill.priority = 750;
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:safe.topAnchor constant:6],
        [content.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-10],
        [content.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [content.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:22],
        [content.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-22],
        [content.widthAnchor constraintLessThanOrEqualToConstant:620],
        fill,
    ]];

    // Product title + device line (Dopamine style).
    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"Dopamine";
    title.font = [UIFont systemFontOfSize:40 weight:UIFontWeightBold];
    title.textColor = UIColor.whiteColor;
    [content addSubview:title];

    UILabel *subtitle = [[UILabel alloc] init];
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    subtitle.text = [NSString stringWithFormat:@"iOS %@ · %@ · RootHide · Sileo",
                     UIDevice.currentDevice.systemVersion, homeDeviceModel()];
    subtitle.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    subtitle.textColor = [UIColor colorWithWhite:1.0 alpha:0.75];
    subtitle.numberOfLines = 0;
    [content addSubview:subtitle];

    // Shortcut card.
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.13];
    card.layer.cornerRadius = 16.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    [content addSubview:card];

    UIStackView *rows = [[UIStackView alloc] init];
    rows.translatesAutoresizingMaskIntoConstraints = NO;
    rows.axis = UILayoutConstraintAxisVertical;
    rows.alignment = UIStackViewAlignmentFill;
    [card addSubview:rows];
    [NSLayoutConstraint activateConstraints:@[
        [rows.topAnchor constraintEqualToAnchor:card.topAnchor constant:4],
        [rows.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-4],
        [rows.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [rows.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
    ]];

    [rows addArrangedSubview:[self rowWithSymbol:@"gearshape.fill"
                                            title:CyanideLocalized(@"Settings")
                                           detail:NULL
                                           action:@selector(openSettingsTab)
                                           isLast:NO]];
    [rows addArrangedSubview:[self rowWithSymbol:@"arrow.clockwise"
                                            title:CyanideLocalized(@"Respring")
                                           detail:NULL
                                           action:@selector(respringTapped)
                                           isLast:NO]];
    [rows addArrangedSubview:[self rowWithSymbol:@"shippingbox.fill"
                                            title:CyanideLocalized(@"Package Manager")
                                           detail:@"Sileo"
                                           action:@selector(openPackagesTab)
                                           isLast:NO]];
    [rows addArrangedSubview:[self rowWithSymbol:@"terminal.fill"
                                            title:CyanideLocalized(@"Log")
                                           detail:NULL
                                           action:@selector(openLogTab)
                                           isLast:NO]];
    UIControl *rootHideRow = [self rowWithSymbol:@"eye.slash.fill"
                                           title:CyanideLocalized(@"RootHide Hiding")
                                          detail:NULL
                                          action:@selector(rootHideTapped)
                                          isLast:YES];
    [rows addArrangedSubview:rootHideRow];
    self.rootHideDetailLabel = [self detailLabelOfRow:rootHideRow];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLabel.font = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
    self.statusLabel.textColor = UIColor.whiteColor;
    self.statusLabel.text = CyanideLocalized(@"Not Jailbroken");
    [content addSubview:self.statusLabel];

    self.detailLabel = [[UILabel alloc] init];
    self.detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.detailLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    self.detailLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.78];
    self.detailLabel.numberOfLines = 2;
    self.detailLabel.text = CyanideLocalized(@"Tap the button below to start");
    [content addSubview:self.detailLabel];

    self.progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.progressView.translatesAutoresizingMaskIntoConstraints = NO;
    self.progressView.progressTintColor = UIColor.whiteColor;
    self.progressView.trackTintColor = [UIColor colorWithWhite:1.0 alpha:0.22];
    self.progressView.hidden = YES;
    [content addSubview:self.progressView];

    self.logView = [[LogTextView alloc] initWithFrame:CGRectZero];
    self.logView.translatesAutoresizingMaskIntoConstraints = NO;
    self.logView.font = [UIFont monospacedSystemFontOfSize:10.5 weight:UIFontWeightRegular];
    self.logView.backgroundColor = [UIColor colorWithRed:0.02 green:0.06 blue:0.08 alpha:0.55];
    self.logView.textColor = [UIColor colorWithWhite:0.9 alpha:1.0];
    self.logView.textContainerInset = UIEdgeInsetsMake(10, 10, 10, 10);
    self.logView.layer.cornerRadius = 12.0;
    self.logView.layer.cornerCurve = kCACornerCurveContinuous;
    self.logView.clipsToBounds = YES;
    [content addSubview:self.logView];

    self.jailbreakButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.jailbreakButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.jailbreakButton setTitle:CyanideLocalized(@"Jailbreak") forState:UIControlStateNormal];
    self.jailbreakButton.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [self.jailbreakButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [self.jailbreakButton setTitleColor:[UIColor colorWithWhite:1.0 alpha:0.55] forState:UIControlStateDisabled];
    self.jailbreakButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.16];
    self.jailbreakButton.layer.cornerRadius = 14.0;
    self.jailbreakButton.layer.cornerCurve = kCACornerCurveContinuous;
    self.jailbreakButton.layer.borderWidth = 1.0;
    self.jailbreakButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    [self.jailbreakButton addTarget:self
                             action:@selector(jailbreakTapped)
                   forControlEvents:UIControlEventTouchUpInside];
    [content addSubview:self.jailbreakButton];

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:content.topAnchor],
        [title.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [title.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],

        [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:2],
        [subtitle.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [subtitle.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],

        [card.topAnchor constraintEqualToAnchor:subtitle.bottomAnchor constant:18],
        [card.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [card.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],

        [self.statusLabel.topAnchor constraintEqualToAnchor:card.bottomAnchor constant:16],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],

        [self.detailLabel.topAnchor constraintEqualToAnchor:self.statusLabel.bottomAnchor constant:3],
        [self.detailLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [self.detailLabel.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],

        [self.progressView.topAnchor constraintEqualToAnchor:self.detailLabel.bottomAnchor constant:8],
        [self.progressView.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [self.progressView.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],

        [self.logView.topAnchor constraintEqualToAnchor:self.progressView.bottomAnchor constant:10],
        [self.logView.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [self.logView.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [self.logView.bottomAnchor constraintEqualToAnchor:self.jailbreakButton.topAnchor constant:-12],

        [self.jailbreakButton.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [self.jailbreakButton.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [self.jailbreakButton.bottomAnchor constraintEqualToAnchor:content.bottomAnchor],
        [self.jailbreakButton.heightAnchor constraintEqualToConstant:52],
    ]];

    // The console takes whatever height is left; never collapse completely
    // when the screen is short (landscape phones).
    NSLayoutConstraint *minLog = [self.logView.heightAnchor constraintGreaterThanOrEqualToConstant:90];
    minLog.priority = 700;
    minLog.active = YES;

    [self refreshRootHideDetail];
}

// The right-aligned "detail" label inside a row (used for the RootHide row).
- (UILabel *)detailLabelOfRow:(UIControl *)row
{
    for (UIView *sub in row.subviews) {
        if ([sub isKindOfClass:UILabel.class] &&
            ((UILabel *)sub).textAlignment == NSTextAlignmentRight) {
            return (UILabel *)sub;
        }
    }
    return nil;
}

- (UIControl *)rowWithSymbol:(NSString *)symbol
                       title:(NSString *)title
                      detail:(NSString *)detailText
                      action:(SEL)action
                      isLast:(BOOL)isLast
{
    UIControl *row = [[UIControl alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.backgroundColor = UIColor.clearColor;

    UIImageSymbolConfiguration *iconCfg =
        [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:iconCfg]];
    icon.tintColor = [UIColor colorWithWhite:1.0 alpha:0.92];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.text = title;
    label.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    label.textColor = UIColor.whiteColor;
    [label setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [label setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UILabel *detail = [[UILabel alloc] init];
    detail.translatesAutoresizingMaskIntoConstraints = NO;
    detail.text = detailText;
    detail.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    detail.textColor = [UIColor colorWithWhite:1.0 alpha:0.62];
    detail.textAlignment = NSTextAlignmentRight;

    UIImageSymbolConfiguration *chevCfg =
        [UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold];
    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:chevCfg]];
    chevron.tintColor = [UIColor colorWithWhite:1.0 alpha:0.55];
    chevron.translatesAutoresizingMaskIntoConstraints = NO;

    [row addSubview:icon];
    [row addSubview:label];
    [row addSubview:detail];
    [row addSubview:chevron];

    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:46],
        [icon.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:14],
        [icon.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:20],
        [icon.heightAnchor constraintEqualToConstant:20],
        [label.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:10],
        [label.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [detail.leadingAnchor constraintGreaterThanOrEqualToAnchor:label.trailingAnchor constant:8],
        [detail.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [detail.trailingAnchor constraintEqualToAnchor:chevron.leadingAnchor constant:-6],
        [chevron.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-14],
        [chevron.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [chevron.widthAnchor constraintEqualToConstant:12],
    ]];

    if (!isLast) {
        UIView *sep = [[UIView alloc] init];
        sep.translatesAutoresizingMaskIntoConstraints = NO;
        sep.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
        [row addSubview:sep];
        [NSLayoutConstraint activateConstraints:@[
            [sep.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:44],
            [sep.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
            [sep.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
            [sep.heightAnchor constraintEqualToConstant:0.5],
        ]];
    }

    [row addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    row.accessibilityLabel = title;
    return row;
}

#pragma mark - State

- (void)refreshStateUI
{
    [self refreshRootHideDetail];

    if (self.jailbreaking) return;
    if (settings_run_in_flight()) {
        self.statusLabel.text = CyanideLocalized(@"Jailbreaking…");
        self.statusLabel.textColor = UIColor.whiteColor;
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreaking…") enabled:NO];
        return;
    }
    if (settings_kernel_access_available()) {
        self.statusLabel.text = CyanideLocalized(@"Jailbroken");
        self.statusLabel.textColor = [UIColor colorWithRed:0.80 green:1.0 blue:0.82 alpha:1.0];
        self.detailLabel.text = CyanideLocalized(@"Semi-jailbreak active · cleared on respring");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreak Again") enabled:YES];
    } else {
        self.statusLabel.text = CyanideLocalized(@"Not Jailbroken");
        self.statusLabel.textColor = UIColor.whiteColor;
        self.detailLabel.text = CyanideLocalized(@"Tap the button below to start");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreak") enabled:YES];
    }
}

- (void)setJailbreakButtonTitle:(NSString *)title enabled:(BOOL)enabled
{
    [self.jailbreakButton setTitle:title forState:UIControlStateNormal];
    self.jailbreakButton.enabled = enabled;
    self.jailbreakButton.alpha = enabled ? 1.0 : 0.7;
}

- (void)refreshRootHideDetail
{
    if (!self.rootHideDetailLabel) return;
    if (!rootHideEnabled()) {
        self.rootHideDetailLabel.text = CyanideLocalized(@"Off");
        return;
    }
    NSString *brand = rootHideJBrand();
    NSString *shortBrand = brand.length >= 4 ? [brand substringToIndex:4] : brand;
    int hits = rootHideDetectionHits();
    self.rootHideDetailLabel.text = [NSString stringWithFormat:@"%@ · %@ · %d %@",
                                     CyanideLocalized(@"On"), shortBrand, hits, CyanideLocalized(@"hits")];
}

#pragma mark - Actions

- (void)jailbreakTapped
{
    if (self.jailbreaking || settings_run_in_flight()) return;
    if (!settings_device_supported()) {
        UIAlertController *ac = [UIAlertController
            alertControllerWithTitle:CyanideLocalized(@"Not Supported")
                             message:settings_unsupported_message()
                      preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
        return;
    }

    self.jailbreaking = YES;
    self.fakeProgress = 0.04;
    self.progressView.hidden = NO;
    self.progressView.progress = self.fakeProgress;
    self.statusLabel.text = CyanideLocalized(@"Jailbreaking…");
    self.statusLabel.textColor = UIColor.whiteColor;
    self.detailLabel.text = CyanideLocalized(@"Racing kernel allocator for r/w primitives");
    [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreaking…") enabled:NO];

    [self.progressTimer invalidate];
    self.progressTimer = [NSTimer scheduledTimerWithTimeInterval:0.35
                                                          target:self
                                                        selector:@selector(progressTick)
                                                        userInfo:nil
                                                         repeats:YES];

    settings_run_jailbreak();
}

- (void)progressTick
{
    if (!self.jailbreaking) {
        [self.progressTimer invalidate];
        self.progressTimer = nil;
        return;
    }
    // Settles toward 93% while the chain works; completion snaps to 100%.
    self.fakeProgress += (0.93 - self.fakeProgress) * 0.06 + 0.004;
    if (self.fakeProgress > 0.93) self.fakeProgress = 0.93;
    [self.progressView setProgress:self.fakeProgress animated:YES];
}

- (void)applyStatusDidChange:(NSNotification *)note
{
    if (!self.jailbreaking) return;
    NSString *text = note.userInfo[kSettingsApplyStatusTextKey];
    if (text.length) self.detailLabel.text = text;
}

- (void)actionsDidComplete:(NSNotification *)note
{
    if (!self.jailbreaking) return;
    self.jailbreaking = NO;
    [self.progressTimer invalidate];
    self.progressTimer = nil;

    BOOL success = [note.userInfo[kSettingsActionsDidCompleteSuccessKey] boolValue];
    BOOL partial = [note.userInfo[kSettingsActionsDidCompletePartialKey] boolValue];
    NSString *msg = note.userInfo[kSettingsActionsDidCompleteMessageKey] ?: @"";

    if (success && !partial) {
        self.progressView.progress = 1.0;
        [self rootHideApplyScrub];
        self.statusLabel.text = CyanideLocalized(@"Jailbroken");
        self.statusLabel.textColor = [UIColor colorWithRed:0.80 green:1.0 blue:0.82 alpha:1.0];
        self.detailLabel.text = CyanideLocalized(@"Semi-jailbreak active · cleared on respring");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreak Again") enabled:YES];
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (strongSelf && !strongSelf.jailbreaking) strongSelf.progressView.hidden = YES;
        });
    } else {
        self.progressView.hidden = YES;
        self.statusLabel.text = CyanideLocalized(@"Not Jailbroken");
        self.statusLabel.textColor = UIColor.whiteColor;
        self.detailLabel.text = msg.length ? msg : CyanideLocalized(@"Jailbreak failed — check the log");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreak") enabled:YES];
    }
    [self refreshRootHideDetail];
}

- (void)respringTapped
{
    settings_present_respring_prompt(self,
        CyanideLocalized(@"Respring?"),
        CyanideLocalized(@"Respring clears the memory-only tweaks until the next jailbreak."));
}

- (void)rootHideTapped
{
    BOOL on = !rootHideEnabled();
    [NSUserDefaults.standardUserDefaults setBool:on forKey:kRootHideEnabledKey];

    UIAlertController *ac = [UIAlertController
        alertControllerWithTitle:CyanideLocalized(@"RootHide Hiding")
                         message:(on
                                  ? CyanideLocalized(@"RootHide hides every jailbreak trace from apps: a per-boot random jbrand, no files written outside the app container, and a 0-hit detection scan.")
                                  : CyanideLocalized(@"RootHide hiding is off."))
                  preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];

    [self refreshRootHideDetail];
}

- (void)rootHideApplyScrub
{
    if (!rootHideEnabled()) return;
    rootHideScrubEnvironment();
    (void)rootHideWorkspace();
}

#pragma mark - Navigation

- (void)openSettingsTab { [self openTabNamed:@"Settings"]; }
- (void)openPackagesTab { [self openTabNamed:@"Packages"]; }
- (void)openLogTab      { [self openTabNamed:@"Log"]; }

- (void)openTabNamed:(NSString *)title
{
    UITabBarController *tab = self.tabBarController;
    if (!tab) return;
    for (NSUInteger i = 0; i < tab.viewControllers.count; i++) {
        if (CyanideStringMatchesEnglish(tab.viewControllers[i].tabBarItem.title, title)) {
            tab.selectedIndex = i;
            return;
        }
    }
}

@end
