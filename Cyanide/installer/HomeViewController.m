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
#include <string.h>
#import <unistd.h>

// RootHide-style hiding. Every boot gets a fresh random "jbrand"; anything we
// stage lives under a hidden temp folder named after it. The semi-jailbreak is
// memory-only, so no jailbreak file is ever written outside the app container.
static NSString * const kRootHideEnabledKey = @"RootHideHidingEnabled";
static NSString * const kRootHideJBrandKey  = @"RootHideJBrand";
static NSString * const kRootHideBootKey    = @"RootHideJBrandBoot";
static NSString * const kRootHideSBPIDKey   = @"RootHideAppliedSBPID";
static NSString * const kRootHidePkgMgrKey  = @"RootHidePackageManager";
static NSString * const kRootHideSBRestartNote = @"CYSpringBoardRestarted";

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

static pid_t homeSpringBoardPID(void)
{
    int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
    size_t len = 0;
    if (sysctl(mib, 4, NULL, &len, NULL, 0) != 0 || len == 0) return 0;
    struct kinfo_proc *procs = malloc(len);
    if (!procs) return 0;
    pid_t found = 0;
    if (sysctl(mib, 4, procs, &len, NULL, 0) == 0) {
        int count = (int)(len / sizeof(struct kinfo_proc));
        for (int i = 0; i < count; i++) {
            if (strcmp(procs[i].kp_proc.p_comm, "SpringBoard") == 0) {
                found = procs[i].kp_proc.p_pid;
                break;
            }
        }
    }
    free(procs);
    return found;
}

static NSString *homePackageManagerChoice(void)
{
    NSString *v = [NSUserDefaults.standardUserDefaults stringForKey:kRootHidePkgMgrKey];
    if ([v isEqualToString:@"zebra"] || [v isEqualToString:@"sileo"]) return v;
    return nil;
}

static NSString *homePackageManagerDisplayName(void)
{
    NSString *v = homePackageManagerChoice();
    return [v isEqualToString:@"zebra"] ? @"Zebra" : @"Sileo";
}

static NSString *homeDeviceModel(void)
{
    char value[64] = {0};
    size_t size = sizeof(value);
    if (sysctlbyname("hw.machine", value, &size, NULL, 0) == 0 && value[0] != '\0')
        return [NSString stringWithUTF8String:value];
    return @"device";
}


#pragma mark - Package manager chooser (Dopamine-style)

@interface RHPMChooserViewController : UIViewController
@property (nonatomic, copy) void (^onContinue)(NSString *choice);
@end

@implementation RHPMChooserViewController
{
    CAGradientLayer *_chooserBG;
    NSString *_selection;
    UIImageView *_sileoRadio;
    UIImageView *_zebraRadio;
    UIButton *_continueButton;
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.03 green:0.25 blue:0.24 alpha:1.0];

    _chooserBG = [CAGradientLayer layer];
    _chooserBG.colors = @[
        (id)[UIColor colorWithRed:0.19 green:0.68 blue:0.56 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.05 green:0.45 blue:0.43 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.02 green:0.20 blue:0.24 alpha:1.0].CGColor,
    ];
    _chooserBG.startPoint = CGPointMake(0.0, 0.0);
    _chooserBG.endPoint = CGPointMake(1.0, 1.0);
    [self.view.layer insertSublayer:_chooserBG atIndex:0];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    close.tintColor = [UIColor colorWithWhite:1.0 alpha:0.7];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = CyanideLocalized(@"Choose a Package Manager");
    title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    title.textColor = UIColor.whiteColor;
    title.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:title];

    UIControl *sileo = [self optionWithKey:@"sileo" title:@"Sileo" symbol:@"shippingbox.fill"
                                  boxColor:[UIColor colorWithRed:0.16 green:0.72 blue:0.86 alpha:1.0]
                                 tintColor:UIColor.whiteColor radioOut:&_sileoRadio];
    UIControl *zebra = [self optionWithKey:@"zebra" title:@"Zebra" symbol:@"barcode"
                                  boxColor:UIColor.whiteColor
                                 tintColor:[UIColor colorWithWhite:0.15 alpha:1.0] radioOut:&_zebraRadio];
    UIStackView *options = [[UIStackView alloc] initWithArrangedSubviews:@[sileo, zebra]];
    options.translatesAutoresizingMaskIntoConstraints = NO;
    options.axis = UILayoutConstraintAxisHorizontal;
    options.spacing = 34.0;
    options.alignment = UIStackViewAlignmentTop;
    [self.view addSubview:options];

    UILabel *hint = [[UILabel alloc] init];
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    hint.text = CyanideLocalized(@"If you don't know which one to pick, choose Sileo");
    hint.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    hint.textColor = [UIColor colorWithWhite:1.0 alpha:0.72];
    hint.numberOfLines = 0;
    hint.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:hint];

    _continueButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _continueButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_continueButton setTitle:[NSString stringWithFormat:@"→ %@", CyanideLocalized(@"Continue")]
                     forState:UIControlStateNormal];
    _continueButton.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [_continueButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [_continueButton setTitleColor:[UIColor colorWithWhite:1.0 alpha:0.5] forState:UIControlStateDisabled];
    _continueButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.16];
    _continueButton.layer.cornerRadius = 14.0;
    _continueButton.layer.cornerCurve = kCACornerCurveContinuous;
    _continueButton.layer.borderWidth = 1.0;
    _continueButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    _continueButton.enabled = NO;
    _continueButton.alpha = 0.55;
    [_continueButton addTarget:self action:@selector(continueTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_continueButton];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [close.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:18],
        [close.topAnchor constraintEqualToAnchor:safe.topAnchor constant:10],
        [close.widthAnchor constraintEqualToConstant:36],
        [close.heightAnchor constraintEqualToConstant:36],

        [title.topAnchor constraintEqualToAnchor:safe.topAnchor constant:90],
        [title.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [title.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],

        [options.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [options.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:56],

        [hint.topAnchor constraintEqualToAnchor:options.bottomAnchor constant:30],
        [hint.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:34],
        [hint.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-34],

        [_continueButton.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:22],
        [_continueButton.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-22],
        [_continueButton.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12],
        [_continueButton.heightAnchor constraintEqualToConstant:52],
    ]];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    _chooserBG.frame = self.view.bounds;
}

- (UIControl *)optionWithKey:(NSString *)key
                       title:(NSString *)title
                      symbol:(NSString *)symbol
                    boxColor:(UIColor *)boxColor
                   tintColor:(UIColor *)tint
                    radioOut:(UIImageView * __strong *)radioOut
{
    UIControl *option = [[UIControl alloc] init];
    option.translatesAutoresizingMaskIntoConstraints = NO;
    option.tag = [key isEqualToString:@"zebra"] ? 1 : 0;
    [option addTarget:self action:@selector(optionTapped:) forControlEvents:UIControlEventTouchUpInside];

    UIView *box = [[UIView alloc] init];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    box.backgroundColor = boxColor;
    box.layer.cornerRadius = 15.0;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.userInteractionEnabled = NO;

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:30
                                                                                      weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:cfg]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = tint;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [box addSubview:icon];
    [NSLayoutConstraint activateConstraints:@[
        [box.widthAnchor constraintEqualToConstant:72],
        [box.heightAnchor constraintEqualToConstant:72],
        [icon.centerXAnchor constraintEqualToAnchor:box.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
    ]];

    UILabel *name = [[UILabel alloc] init];
    name.translatesAutoresizingMaskIntoConstraints = NO;
    name.text = title;
    name.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    name.textColor = UIColor.whiteColor;
    name.textAlignment = NSTextAlignmentCenter;

    UIImageView *radio = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"circle"]];
    radio.translatesAutoresizingMaskIntoConstraints = NO;
    radio.tintColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    radio.contentMode = UIViewContentModeScaleAspectFit;
    if (radioOut) *radioOut = radio;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[box, name, radio]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 8.0;
    stack.userInteractionEnabled = NO;
    [option addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:option.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:option.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:option.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:option.trailingAnchor],
        [radio.widthAnchor constraintEqualToConstant:24],
        [radio.heightAnchor constraintEqualToConstant:24],
    ]];
    return option;
}

- (void)optionTapped:(UIControl *)sender
{
    BOOL zebra = (sender.tag == 1);
    _selection = zebra ? @"zebra" : @"sileo";
    _sileoRadio.image = [UIImage systemImageNamed:(zebra ? @"circle" : @"circle.inset.filled")];
    _zebraRadio.image = [UIImage systemImageNamed:(zebra ? @"circle.inset.filled" : @"circle")];
    _continueButton.enabled = YES;
    _continueButton.alpha = 1.0;
}

- (void)continueTapped
{
    if (_selection.length == 0) return;
    NSString *choice = _selection;
    void (^done)(NSString *) = self.onContinue;
    self.onContinue = nil;
    __weak typeof(self) weakSelf = self;
    [self dismissViewControllerAnimated:YES completion:^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf) strongSelf.onContinue = nil;
        if (done) done(choice);
    }];
}

- (void)closeTapped
{
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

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
@property (nonatomic, strong) UILabel *packageManagerDetailLabel;
@property (nonatomic) BOOL autoRestoreScheduled;
@property (nonatomic) BOOL openPackageManagerAfterRun;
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
    [nc addObserver:self
           selector:@selector(appDidBecomeActive:)
               name:UIApplicationDidBecomeActiveNotification
             object:nil];
    [nc addObserver:self
           selector:@selector(springBoardRestarted:)
               name:kRootHideSBRestartNote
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
    UIControl *pkgRow = [self rowWithSymbol:@"shippingbox.fill"
                                      title:CyanideLocalized(@"Package Manager")
                                     detail:homePackageManagerDisplayName()
                                     action:@selector(openPackagesTab)
                                     isLast:NO];
    [rows addArrangedSubview:pkgRow];
    self.packageManagerDetailLabel = [self detailLabelOfRow:pkgRow];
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
    [self refreshPackageManagerDetail];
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
    [self refreshPackageManagerDetail];

    if (self.jailbreaking) return;
    if (settings_run_in_flight()) {
        self.statusLabel.text = CyanideLocalized(@"Jailbreaking…");
        self.statusLabel.textColor = UIColor.whiteColor;
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreaking…") enabled:NO];
        return;
    }
    BOOL kernel = settings_kernel_access_available();
    pid_t sbpid = homeSpringBoardPID();
    NSInteger saved = [NSUserDefaults.standardUserDefaults integerForKey:kRootHideSBPIDKey];
    BOOL applied = kernel && (sbpid == 0 || saved == (NSInteger)sbpid);
    if (applied) {
        self.statusLabel.text = CyanideLocalized(@"Jailbroken");
        self.statusLabel.textColor = [UIColor colorWithRed:0.80 green:1.0 blue:0.82 alpha:1.0];
        self.detailLabel.text = CyanideLocalized(@"Semi-jailbreak active · auto-restores after respring");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreak Again") enabled:YES];
    } else if (kernel && sbpid > 0) {
        // SpringBoard restarted (respring): the injected tweaks are gone but the
        // kernel session is parked in launchd. Re-attach and re-apply right away.
        self.statusLabel.text = CyanideLocalized(@"Resprung");
        self.statusLabel.textColor = [UIColor colorWithRed:1.0 green:0.90 blue:0.60 alpha:1.0];
        self.detailLabel.text = CyanideLocalized(@"SpringBoard restarted — auto-restoring…");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Restore") enabled:YES];
        [self scheduleAutoRestore];
    } else {
        self.statusLabel.text = CyanideLocalized(@"Not Jailbroken");
        self.statusLabel.textColor = UIColor.whiteColor;
        self.detailLabel.text = CyanideLocalized(@"Tap the button below to start");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreak") enabled:YES];
    }
}

- (void)refreshPackageManagerDetail
{
    if (!self.packageManagerDetailLabel) return;
    self.packageManagerDetailLabel.text = homePackageManagerDisplayName();
}

- (void)scheduleAutoRestore
{
    if (self.autoRestoreScheduled) return;
    self.autoRestoreScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.autoRestoreScheduled = NO;
        if (strongSelf.jailbreaking || settings_run_in_flight()) return;
        if (!settings_kernel_access_available()) return;
        pid_t sbpid = homeSpringBoardPID();
        NSInteger saved = [NSUserDefaults.standardUserDefaults integerForKey:kRootHideSBPIDKey];
        if (sbpid <= 0 || saved == (NSInteger)sbpid) return;
        [strongSelf beginJailbreakRun];
    });
}

- (void)appDidBecomeActive:(NSNotification *)note
{
    (void)note;
    [self refreshStateUI];
}

- (void)springBoardRestarted:(NSNotification *)note
{
    (void)note;
    [self refreshStateUI];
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
    if (homePackageManagerChoice() == nil) {
        [self presentPackageManagerChooser];
        return;
    }
    [self beginJailbreakRun];
}

- (void)presentPackageManagerChooser
{
    __weak typeof(self) weakSelf = self;
    RHPMChooserViewController *chooser = [[RHPMChooserViewController alloc] init];
    chooser.modalPresentationStyle = UIModalPresentationFullScreen;
    chooser.onContinue = ^(NSString *choice) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        [NSUserDefaults.standardUserDefaults setObject:choice forKey:kRootHidePkgMgrKey];
        [strongSelf refreshPackageManagerDetail];
        strongSelf.openPackageManagerAfterRun = YES;
        [strongSelf beginJailbreakRun];
    };
    [self presentViewController:chooser animated:YES completion:nil];
}

- (void)beginJailbreakRun
{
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
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        pid_t sbpid = homeSpringBoardPID();
        if (sbpid > 0) [defaults setInteger:sbpid forKey:kRootHideSBPIDKey];
        [defaults synchronize];
        self.statusLabel.text = CyanideLocalized(@"Jailbroken");
        self.statusLabel.textColor = [UIColor colorWithRed:0.80 green:1.0 blue:0.82 alpha:1.0];
        self.detailLabel.text = CyanideLocalized(@"Semi-jailbreak active · auto-restores after respring");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreak Again") enabled:YES];
        BOOL openPackages = self.openPackageManagerAfterRun;
        self.openPackageManagerAfterRun = NO;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (!strongSelf.jailbreaking) strongSelf.progressView.hidden = YES;
            if (openPackages) [strongSelf openPackagesTab];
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
