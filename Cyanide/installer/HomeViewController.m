//
//  HomeViewController.m
//  Cyanide - Dopamine-style home
//

#import "HomeViewController.h"
#import "../Localization/CyanideLanguage.h"
#import "../SettingsViewController.h"
#import "../LogTextView.h"
#import "../lab/CYLabTheme.h"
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
    self.view.backgroundColor = CYLabBG();
    _chooserBG = CYLabMakeBackdrop(self.view);

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    close.tintColor = CYLabDim();
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = CyanideLocalized(@"Choose a Package Manager");
    title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    title.textColor = CYLabText();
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
    hint.textColor = CYLabDim();
    hint.numberOfLines = 0;
    hint.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:hint];

    _continueButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _continueButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_continueButton setTitle:[NSString stringWithFormat:@"→ %@", CyanideLocalized(@"Continue")]
                     forState:UIControlStateNormal];
    _continueButton.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [_continueButton setTitleColor:CYLabBG() forState:UIControlStateNormal];
    [_continueButton setTitleColor:[CYLabBG() colorWithAlphaComponent:0.5] forState:UIControlStateDisabled];
    _continueButton.backgroundColor = CYLabAccent();
    _continueButton.layer.cornerRadius = 14.0;
    _continueButton.layer.cornerCurve = kCACornerCurveContinuous;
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


#pragma mark - Status ring (v10)

@interface RHRingView : UIView
@property (nonatomic, strong) CAShapeLayer *trackLayer;
@property (nonatomic, strong) CAShapeLayer *progressLayer;
@property (nonatomic, strong) UILabel *label;
- (void)setProgress:(CGFloat)progress text:(NSString *)text;
@end

@implementation RHRingView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;

        self.trackLayer = [CAShapeLayer layer];
        self.trackLayer.fillColor = [UIColor clearColor].CGColor;
        self.trackLayer.strokeColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
        self.trackLayer.lineWidth = 5.0;
        [self.layer addSublayer:self.trackLayer];

        self.progressLayer = [CAShapeLayer layer];
        self.progressLayer.fillColor = [UIColor clearColor].CGColor;
        self.progressLayer.strokeColor = CYLabAccent().CGColor;
        self.progressLayer.lineWidth = 5.0;
        self.progressLayer.lineCap = kCALineCapRound;
        self.progressLayer.strokeEnd = 0.0;
        [self.layer addSublayer:self.progressLayer];

        self.label = [[UILabel alloc] initWithFrame:CGRectZero];
        self.label.translatesAutoresizingMaskIntoConstraints = NO;
        self.label.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightBold];
        self.label.textColor = CYLabText();
        self.label.textAlignment = NSTextAlignmentCenter;
        self.label.text = @"0%";
        [self addSubview:self.label];
        [NSLayoutConstraint activateConstraints:@[
            [self.label.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [self.label.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        ]];
    }
    return self;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat inset = 3.0;
    CGRect rect = CGRectInset(self.bounds, inset, inset);
    UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:rect];
    self.trackLayer.path = path.CGPath;
    self.progressLayer.path = path.CGPath;
    // Use bounds/position (not frame): setting a frame on a rotated layer
    // shifts it off-centre every time the view is laid out again.
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    for (CAShapeLayer *l in @[self.trackLayer, self.progressLayer]) {
        l.bounds = self.bounds;
        l.position = center;
    }
    self.progressLayer.transform = CATransform3DMakeRotation(-M_PI_2, 0, 0, 1);
}

- (void)setProgress:(CGFloat)progress text:(NSString *)text
{
    if (progress < 0) progress = 0;
    if (progress > 1) progress = 1;
    self.progressLayer.strokeEnd = progress;
    self.label.text = text;
    self.progressLayer.strokeColor = (progress >= 1.0 ? CYLabGood() : CYLabAccent()).CGColor;
}

@end

@interface HomeViewController ()
@property (nonatomic, strong) CAGradientLayer *bgLayer;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) RHRingView *ringView;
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
    self.view.backgroundColor = CYLabBG();
    self.bgLayer = CYLabMakeBackdrop(self.view);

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
    NSLayoutConstraint *fill = [content.widthAnchor constraintEqualToAnchor:safe.widthAnchor constant:-40];
    fill.priority = 750;
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:safe.topAnchor constant:4],
        [content.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-10],
        [content.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [content.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:20],
        [content.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-20],
        [content.widthAnchor constraintLessThanOrEqualToConstant:620],
        fill,
    ]];

    // ---- Header: RootHide wordmark + version pill ----
    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"Aurora";
    title.font = [UIFont systemFontOfSize:32 weight:UIFontWeightHeavy];
    title.textColor = CYLabText();
    [content addSubview:title];

    UILabel *version = CYLabMakePill(@"v2.2.1 · AURORA", CYLabAccent());
    [version.heightAnchor constraintEqualToConstant:22].active = YES;
    [content addSubview:version];

    UILabel *subtitle = [[UILabel alloc] init];
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    subtitle.text = [NSString stringWithFormat:@"%@ · iPadOS %@ · Terminus KRW",
        homeDeviceModel(), UIDevice.currentDevice.systemVersion];
    subtitle.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    subtitle.textColor = CYLabDim();
    subtitle.numberOfLines = 0;
    [content addSubview:subtitle];

    // ---- Hero card: state + ring ----
    UIView *hero = [[UIView alloc] init];
    hero.translatesAutoresizingMaskIntoConstraints = NO;
    hero.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.07];
    hero.layer.cornerRadius = 20.0;
    hero.layer.cornerCurve = kCACornerCurveContinuous;
    hero.layer.borderColor = CYLabStroke().CGColor;
    hero.layer.borderWidth = 1.0;
    [content addSubview:hero];

    self.ringView = [[RHRingView alloc] initWithFrame:CGRectZero];
    self.ringView.translatesAutoresizingMaskIntoConstraints = NO;
    [hero addSubview:self.ringView];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLabel.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    self.statusLabel.textColor = CYLabText();
    self.statusLabel.text = CyanideLocalized(@"Not Jailbroken");
    self.statusLabel.adjustsFontSizeToFitWidth = YES;
    self.statusLabel.minimumScaleFactor = 0.7;
    [hero addSubview:self.statusLabel];

    self.detailLabel = [[UILabel alloc] init];
    self.detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.detailLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    self.detailLabel.textColor = CYLabDim();
    self.detailLabel.numberOfLines = 2;
    self.detailLabel.text = CyanideLocalized(@"Tap the button below to start");
    [hero addSubview:self.detailLabel];

    self.progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.progressView.translatesAutoresizingMaskIntoConstraints = NO;
    self.progressView.progressTintColor = CYLabAccent();
    self.progressView.trackTintColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    self.progressView.hidden = YES;
    [hero addSubview:self.progressView];

    // ---- Quick tiles (2 columns x 3) ----
    UILabel *packagesDetail = nil;
    UIControl *respringTile = [self tileWithSymbol:@"arrow.clockwise"
                                              title:CyanideLocalized(@"Respring")
                                             detail:nil
                                             action:@selector(respringTapped)
                                          detailOut:NULL];
    UIControl *labTile = [self tileWithSymbol:@"flask.fill"
                                        title:CyanideLocalized(@"Lab")
                                       detail:nil
                                       action:@selector(openLabTab)
                                    detailOut:NULL];
    UIControl *pkgTile = [self tileWithSymbol:@"shippingbox.fill"
                                        title:CyanideLocalized(@"Packages")
                                       detail:homePackageManagerDisplayName()
                                       action:@selector(openPackagesTab)
                                    detailOut:&packagesDetail];
    UIControl *logTile = [self tileWithSymbol:@"terminal.fill"
                                        title:CyanideLocalized(@"Log")
                                       detail:nil
                                       action:@selector(openLogTab)
                                    detailOut:NULL];
    UIControl *setTile = [self tileWithSymbol:@"gearshape.fill"
                                        title:CyanideLocalized(@"Settings")
                                       detail:nil
                                       action:@selector(openSettingsTab)
                                    detailOut:NULL];
    UILabel *hideDetail = nil;
    UIControl *hideTile = [self tileWithSymbol:@"eye.slash.fill"
                                         title:CyanideLocalized(@"RootHide")
                                        detail:@""
                                        action:@selector(rootHideTapped)
                                     detailOut:&hideDetail];
    self.rootHideDetailLabel = hideDetail;
    self.packageManagerDetailLabel = packagesDetail;

    UIStackView *rowA = [[UIStackView alloc] initWithArrangedSubviews:@[respringTile, labTile]];
    UIStackView *rowB = [[UIStackView alloc] initWithArrangedSubviews:@[pkgTile, logTile]];
    UIStackView *rowC = [[UIStackView alloc] initWithArrangedSubviews:@[setTile, hideTile]];
    for (UIStackView *row in @[rowA, rowB, rowC]) {
        row.axis = UILayoutConstraintAxisHorizontal;
        row.spacing = 10.0;
        row.distribution = UIStackViewDistributionFillEqually;
    }
    UIStackView *grid = [[UIStackView alloc] initWithArrangedSubviews:@[rowA, rowB, rowC]];
    grid.translatesAutoresizingMaskIntoConstraints = NO;
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 10.0;
    [content addSubview:grid];

    // ---- Console ----
    self.logView = [[LogTextView alloc] initWithFrame:CGRectZero];
    self.logView.translatesAutoresizingMaskIntoConstraints = NO;
    self.logView.font = [UIFont monospacedSystemFontOfSize:10.5 weight:UIFontWeightRegular];
    self.logView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.045];
    self.logView.textColor = CYLabText();
    self.logView.textContainerInset = UIEdgeInsetsMake(10, 10, 10, 10);
    self.logView.layer.cornerRadius = 14.0;
    self.logView.layer.cornerCurve = kCACornerCurveContinuous;
    self.logView.layer.borderColor = CYLabStroke().CGColor;
    self.logView.layer.borderWidth = 1.0;
    self.logView.clipsToBounds = YES;
    [content addSubview:self.logView];

    // ---- Primary button ----
    self.jailbreakButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.jailbreakButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.jailbreakButton setTitle:CyanideLocalized(@"Jailbreak") forState:UIControlStateNormal];
    self.jailbreakButton.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    [self.jailbreakButton setTitleColor:CYLabBG() forState:UIControlStateNormal];
    [self.jailbreakButton setTitleColor:[CYLabBG() colorWithAlphaComponent:0.5] forState:UIControlStateDisabled];
    self.jailbreakButton.backgroundColor = CYLabAccent();
    self.jailbreakButton.layer.cornerRadius = 16.0;
    self.jailbreakButton.layer.cornerCurve = kCACornerCurveContinuous;
    [self.jailbreakButton addTarget:self
                             action:@selector(jailbreakTapped)
                   forControlEvents:UIControlEventTouchUpInside];
    [content addSubview:self.jailbreakButton];

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:content.topAnchor],
        [title.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],

        [version.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [version.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],

        [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:0],
        [subtitle.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [subtitle.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],

        [hero.topAnchor constraintEqualToAnchor:subtitle.bottomAnchor constant:14],
        [hero.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [hero.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],

        [self.ringView.topAnchor constraintEqualToAnchor:hero.topAnchor constant:16],
        [self.ringView.trailingAnchor constraintEqualToAnchor:hero.trailingAnchor constant:-16],
        [self.ringView.widthAnchor constraintEqualToConstant:62],
        [self.ringView.heightAnchor constraintEqualToConstant:62],
        [self.ringView.bottomAnchor constraintLessThanOrEqualToAnchor:hero.bottomAnchor constant:-16],

        [self.statusLabel.topAnchor constraintEqualToAnchor:hero.topAnchor constant:16],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor constant:16],
        [self.statusLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.ringView.leadingAnchor constant:-10],

        [self.detailLabel.topAnchor constraintEqualToAnchor:self.statusLabel.bottomAnchor constant:2],
        [self.detailLabel.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor constant:16],
        [self.detailLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.ringView.leadingAnchor constant:-10],

        [self.progressView.topAnchor constraintEqualToAnchor:self.detailLabel.bottomAnchor constant:12],
        [self.progressView.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor constant:16],
        [self.progressView.trailingAnchor constraintEqualToAnchor:self.ringView.leadingAnchor constant:-12],
        [self.progressView.bottomAnchor constraintEqualToAnchor:hero.bottomAnchor constant:-16],
        [hero.heightAnchor constraintGreaterThanOrEqualToConstant:94],

        [grid.topAnchor constraintEqualToAnchor:hero.bottomAnchor constant:10],
        [grid.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [grid.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],

        [self.logView.topAnchor constraintEqualToAnchor:grid.bottomAnchor constant:10],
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

- (UIControl *)tileWithSymbol:(NSString *)symbol
                         title:(NSString *)title
                        detail:(nullable NSString *)detailText
                        action:(SEL)action
                     detailOut:(UILabel * __strong *)detailOut
{
    UIControl *tile = [[UIControl alloc] init];
    tile.translatesAutoresizingMaskIntoConstraints = NO;
    tile.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    tile.layer.cornerRadius = 16.0;
    tile.layer.cornerCurve = kCACornerCurveContinuous;
    tile.layer.borderColor = CYLabStroke().CGColor;
    tile.layer.borderWidth = 1.0;

    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:cfg]];
    icon.tintColor = CYLabAccent();
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [icon.widthAnchor constraintEqualToConstant:22].active = YES;
    [icon.heightAnchor constraintEqualToConstant:22].active = YES;

    UILabel *label = [[UILabel alloc] init];
    label.text = title;
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    label.textColor = CYLabText();
    label.textAlignment = NSTextAlignmentCenter;

    UILabel *detail = [[UILabel alloc] init];
    detail.text = detailText;
    detail.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightMedium];
    detail.textColor = CYLabDim();
    detail.textAlignment = NSTextAlignmentCenter;
    detail.hidden = (detailText.length == 0);

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label, detail]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 3.0;
    stack.userInteractionEnabled = NO;
    [tile addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [tile.heightAnchor constraintEqualToConstant:70],
        [stack.centerXAnchor constraintEqualToAnchor:tile.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:tile.centerYAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:tile.leadingAnchor constant:4],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:tile.trailingAnchor constant:-4],
    ]];

    if (detailOut) *detailOut = detail;
    [tile addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    tile.accessibilityLabel = title;
    return tile;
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
        self.statusLabel.textColor = CYLabText();
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreaking…") enabled:NO];
        return;
    }
    BOOL kernel = settings_kernel_access_available();
    pid_t sbpid = homeSpringBoardPID();
    NSInteger saved = [NSUserDefaults.standardUserDefaults integerForKey:kRootHideSBPIDKey];
    BOOL applied = kernel && (sbpid == 0 || saved == (NSInteger)sbpid);
    if (applied) {
        self.statusLabel.text = CyanideLocalized(@"Jailbroken");
        self.statusLabel.textColor = CYLabGood();
        self.detailLabel.text = CyanideLocalized(@"Semi-jailbreak active · auto-restores after respring");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreak Again") enabled:YES];
        [self.ringView setProgress:1.0 text:@"100%"];
    } else if (kernel && sbpid > 0) {
        // SpringBoard restarted (respring): the injected tweaks are gone but the
        // kernel session is parked in launchd. Re-attach and re-apply right away.
        self.statusLabel.text = CyanideLocalized(@"Resprung");
        self.statusLabel.textColor = CYLabWarn();
        self.detailLabel.text = CyanideLocalized(@"SpringBoard restarted — auto-restoring…");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Restore") enabled:YES];
        [self.ringView setProgress:0.0 text:@"—"];
        [self scheduleAutoRestore];
    } else {
        self.statusLabel.text = CyanideLocalized(@"Not Jailbroken");
        self.statusLabel.textColor = CYLabText();
        self.detailLabel.text = CyanideLocalized(@"Tap the button below to start");
        [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreak") enabled:YES];
        [self.ringView setProgress:0.0 text:@"0%"];
    }
}

- (void)refreshPackageManagerDetail
{
    if (!self.packageManagerDetailLabel) return;
    self.packageManagerDetailLabel.hidden = NO;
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
    self.rootHideDetailLabel.hidden = NO;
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
    [self beginRunWithStarter:^{ settings_run_jailbreak(); }];
}

// Called from the Lab tab: replays the last tweak injection while the home
// progress UI is running, so completion refreshes the status card.
- (void)replayLastInjection
{
    if (self.jailbreaking || settings_run_in_flight()) return;
    [self beginRunWithStarter:^{ settings_rerun_last_actions(); }];
}

- (void)beginRunWithStarter:(void (^)(void))starter
{
    self.jailbreaking = YES;
    self.fakeProgress = 0.04;
    self.progressView.hidden = NO;
    self.progressView.progress = self.fakeProgress;
    self.statusLabel.text = CyanideLocalized(@"Jailbreaking…");
    self.statusLabel.textColor = CYLabText();
    self.detailLabel.text = CyanideLocalized(@"Racing kernel allocator for r/w primitives");
    [self setJailbreakButtonTitle:CyanideLocalized(@"Jailbreaking…") enabled:NO];
    [self.ringView setProgress:0.04 text:@"…"];

    [self.progressTimer invalidate];
    self.progressTimer = [NSTimer scheduledTimerWithTimeInterval:0.35
                                                          target:self
                                                        selector:@selector(progressTick)
                                                        userInfo:nil
                                                         repeats:YES];

    if (starter) starter();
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
    [self.ringView setProgress:self.fakeProgress
                           text:[NSString stringWithFormat:@"%.0f%%", self.fakeProgress * 100.0]];
}

- (void)applyStatusDidChange:(NSNotification *)note
{
    if (!self.jailbreaking) return;
    NSString *text = note.userInfo[kSettingsApplyStatusTextKey];
    if (text.length) self.detailLabel.text = text;
}

- (void)actionsDidComplete:(NSNotification *)note
{
    if (!self.jailbreaking) {
        // A run started elsewhere (Packages tab, Lab replay…): just re-read
        // the real state so the status card never stays stale.
        [self refreshStateUI];
        return;
    }
    self.jailbreaking = NO;
    [self.progressTimer invalidate];
    self.progressTimer = nil;

    BOOL success = [note.userInfo[kSettingsActionsDidCompleteSuccessKey] boolValue];
    BOOL partial = [note.userInfo[kSettingsActionsDidCompletePartialKey] boolValue];
    NSString *msg = note.userInfo[kSettingsActionsDidCompleteMessageKey] ?: @"";

    if (success && !partial) {
        self.progressView.progress = 1.0;
        [self.ringView setProgress:1.0 text:@"100%"];
        [self rootHideApplyScrub];
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        pid_t sbpid = homeSpringBoardPID();
        if (sbpid > 0) [defaults setInteger:sbpid forKey:kRootHideSBPIDKey];
        [defaults synchronize];
        self.statusLabel.text = CyanideLocalized(@"Jailbroken");
        self.statusLabel.textColor = CYLabGood();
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
        [self.ringView setProgress:0.0 text:@"0%"];
        self.statusLabel.text = CyanideLocalized(@"Not Jailbroken");
        self.statusLabel.textColor = CYLabText();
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
- (void)openLabTab      { [self openTabNamed:@"Lab"]; }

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
