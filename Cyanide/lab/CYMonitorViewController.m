//
//  CYMonitorViewController.m
//  Cyanide
//

#import "CYMonitorViewController.h"
#import "CYLabTheme.h"
#import "CYMonitorHUD.h"
#import "../Localization/CyanideLanguage.h"

@interface CYMonitorViewController ()
@property (nonatomic, strong) UILabel *statsLabel;
@property (nonatomic, strong) UISwitch *hudSwitch;
@property (nonatomic, strong) NSTimer *timer;
@end

@implementation CYMonitorViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = CyanideLocalized(@"System Monitor");
    self.view.backgroundColor = CYLabBG();

    self.statsLabel = CYLabMakeLabel(@"", 14.0, UIFontWeightMedium, CYLabText());
    self.statsLabel.numberOfLines = 0;
    self.statsLabel.font = CYLabMonoFont(14.0);

    self.hudSwitch = [[UISwitch alloc] init];
    self.hudSwitch.onTintColor = CYLabAccent();
    self.hudSwitch.on = CYMonitorHUD.sharedHUD.isEnabled;
    [self.hudSwitch addTarget:self action:@selector(hudSwitchChanged:) forControlEvents:UIControlEventValueChanged];

    UILabel *hudTitle = CYLabMakeLabel(CyanideLocalized(@"Floating Monitor HUD"), 16.0, UIFontWeightSemibold, CYLabText());
    UILabel *hudHint = CYLabMakeLabel(CyanideLocalized(@"A draggable always-on-top window: CPU, memory, process count, battery temperature."), 12.0, UIFontWeightRegular, CYLabDim());
    hudHint.numberOfLines = 0;

    UIStackView *hudRow = [[UIStackView alloc] initWithArrangedSubviews:@[hudTitle, self.hudSwitch]];
    hudRow.axis = UILayoutConstraintAxisHorizontal;
    hudRow.alignment = UIStackViewAlignmentCenter;
    hudRow.spacing = 12.0;

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = CYLabCard();
    card.layer.cornerRadius = 16.0;
    card.layer.borderColor = CYLabStroke().CGColor;
    card.layer.borderWidth = 1.0;
    [card addSubview:hudRow];
    [card addSubview:hudHint];
    hudRow.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [hudRow.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [hudRow.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [hudRow.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [hudHint.topAnchor constraintEqualToAnchor:hudRow.bottomAnchor constant:8],
        [hudHint.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [hudHint.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [hudHint.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],
    ]];

    UIView *statsCard = [[UIView alloc] init];
    statsCard.translatesAutoresizingMaskIntoConstraints = NO;
    statsCard.backgroundColor = CYLabCard();
    statsCard.layer.cornerRadius = 16.0;
    statsCard.layer.borderColor = CYLabStroke().CGColor;
    statsCard.layer.borderWidth = 1.0;
    [statsCard addSubview:self.statsLabel];
    [NSLayoutConstraint activateConstraints:@[
        [self.statsLabel.topAnchor constraintEqualToAnchor:statsCard.topAnchor constant:14],
        [self.statsLabel.leadingAnchor constraintEqualToAnchor:statsCard.leadingAnchor constant:16],
        [self.statsLabel.trailingAnchor constraintEqualToAnchor:statsCard.trailingAnchor constant:-16],
        [self.statsLabel.bottomAnchor constraintEqualToAnchor:statsCard.bottomAnchor constant:-14],
    ]];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[statsCard, card]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:14],
        [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
    ]];

    [self refreshStats];

    __weak typeof(self) weakSelf = self;
    NSTimer *timer = [NSTimer timerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
        [weakSelf refreshStats];
    }];
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    self.timer = timer;
}

- (void)dealloc
{
    [_timer invalidate];
}

- (void)refreshStats
{
    NSDictionary<NSString *, id> *s = [CYMonitorHUD statsSnapshot];
    double cpu = [s[@"cpu"] doubleValue];
    double memUsed = [s[@"memUsed"] doubleValue];
    double memTotal = [s[@"memTotal"] doubleValue];
    int procs = [s[@"procs"] intValue];
    double battery = [s[@"battery"] doubleValue];
    double temp = [s[@"tempC"] doubleValue];
    double uptime = [s[@"uptime"] doubleValue];

    long long uptimeSec = (long long)uptime;
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"CPU        %.1f%%\n", cpu];
    [out appendFormat:@"内存       %.2f / %.2f GB (%.0f%%)\n",
        memUsed / 1073741824.0, memTotal / 1073741824.0,
        memTotal > 0 ? memUsed / memTotal * 100.0 : 0];
    [out appendFormat:@"进程       %d\n", procs];
    [out appendFormat:@"电量       %@\n", battery >= 0 ? [NSString stringWithFormat:@"%.0f%%", battery] : @"—"];
    [out appendFormat:@"电池温度   %@\n", temp > 0 ? [NSString stringWithFormat:@"%.1f°C", temp] : @"—"];
    [out appendFormat:@"热状态     %@\n", s[@"thermal"] ?: @"—"];
    [out appendFormat:@"开机       %lldh %lldm", uptimeSec / 3600, (uptimeSec % 3600) / 60];
    self.statsLabel.text = out;
}

- (void)hudSwitchChanged:(UISwitch *)sender
{
    [CYMonitorHUD.sharedHUD setEnabled:sender.isOn];
}

@end
