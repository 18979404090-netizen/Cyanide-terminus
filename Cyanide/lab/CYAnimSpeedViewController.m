//
//  CYAnimSpeedViewController.m
//  Cyanide
//

#import "CYAnimSpeedViewController.h"
#import "CYLabTheme.h"
#import "../Localization/CyanideLanguage.h"
#import "../SettingsViewController.h"
#import "../tweaks/darksword_drag.h"
#import "../kexploit/kexploit_opa334.h"
#import "../LogTextView.h"

extern NSString * const kSettingsDSDragCoefficientEnabled;
extern NSString * const kSettingsDSDragCoefficientValue;

@interface CYAnimSpeedViewController ()
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UILabel *valueLabel;
@property (nonatomic, strong) UISwitch *enableSwitch;
@property (nonatomic, strong) UILabel *statusLabel;
@end

@implementation CYAnimSpeedViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = CyanideLocalized(@"Animation Speed");
    self.view.backgroundColor = CYLabBG();

    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    id raw = [d objectForKey:kSettingsDSDragCoefficientValue];
    double value = [raw respondsToSelector:@selector(doubleValue)] ? [raw doubleValue] : 0.5;
    if (value <= 0.0) value = 0.5;
    if (value > 2.0) value /= 100.0;
    value = MAX(0.1, MIN(1.0, value));

    UILabel *hint = CYLabMakeLabel(CyanideLocalized(@"UIAnimationDragCoefficient — lower is faster. 0.1× feels near-instant, 1.0× is stock speed. Applied to SpringBoard (needs the jailbreak session)."), 12.0, UIFontWeightRegular, CYLabDim());
    hint.numberOfLines = 0;

    self.valueLabel = CYLabMakeLabel([NSString stringWithFormat:@"%.2f×", value], 34.0, UIFontWeightBold, CYLabAccent());
    self.valueLabel.textAlignment = NSTextAlignmentCenter;

    self.slider = [[UISlider alloc] init];
    self.slider.minimumValue = 0.1f;
    self.slider.maximumValue = 1.0f;
    self.slider.value = (float)value;
    self.slider.minimumTrackTintColor = CYLabAccent();
    self.slider.maximumTrackTintColor = [UIColor colorWithWhite:1.0 alpha:0.15];
    self.slider.translatesAutoresizingMaskIntoConstraints = NO;
    [self.slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];

    UILabel *minLabel = CYLabMakeLabel(@"0.1×", 11.0, UIFontWeightMedium, CYLabDim());
    UILabel *maxLabel = CYLabMakeLabel(@"1.0×", 11.0, UIFontWeightMedium, CYLabDim());
    maxLabel.textAlignment = NSTextAlignmentRight;
    UIStackView *ticks = [[UIStackView alloc] initWithArrangedSubviews:@[minLabel, maxLabel]];
    ticks.axis = UILayoutConstraintAxisHorizontal;
    ticks.distribution = UIStackViewDistributionFillEqually;

    UILabel *swTitle = CYLabMakeLabel(CyanideLocalized(@"Enable Drag Coefficient"), 16.0, UIFontWeightSemibold, CYLabText());
    self.enableSwitch = [[UISwitch alloc] init];
    self.enableSwitch.onTintColor = CYLabAccent();
    self.enableSwitch.on = [d boolForKey:kSettingsDSDragCoefficientEnabled];
    UIStackView *swRow = [[UIStackView alloc] initWithArrangedSubviews:@[swTitle, self.enableSwitch]];
    swRow.axis = UILayoutConstraintAxisHorizontal;
    swRow.alignment = UIStackViewAlignmentCenter;

    UIButton *apply = [UIButton buttonWithType:UIButtonTypeSystem];
    [apply setTitle:CyanideLocalized(@"Apply to SpringBoard") forState:UIControlStateNormal];
    [apply setTitleColor:CYLabBG() forState:UIControlStateNormal];
    apply.titleLabel.font = CYLabFont(15.0, UIFontWeightBold);
    apply.backgroundColor = CYLabAccent();
    apply.layer.cornerRadius = 12.0;
    apply.translatesAutoresizingMaskIntoConstraints = NO;
    [apply.heightAnchor constraintEqualToConstant:46].active = YES;
    [apply addTarget:self action:@selector(applyTapped) forControlEvents:UIControlEventTouchUpInside];

    self.statusLabel = CYLabMakeLabel(@"", 12.0, UIFontWeightMedium, CYLabDim());
    self.statusLabel.numberOfLines = 0;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[hint, self.valueLabel, self.slider, ticks, swRow, apply, self.statusLabel]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:16],
        [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18],
    ]];
}

- (void)sliderChanged:(UISlider *)sender
{
    double value = round(sender.value * 100.0) / 100.0;
    self.valueLabel.text = [NSString stringWithFormat:@"%.2f×", value];
    [NSUserDefaults.standardUserDefaults setDouble:value forKey:kSettingsDSDragCoefficientValue];
}

- (void)applyTapped
{
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    double value = round(self.slider.value * 100.0) / 100.0;
    [d setDouble:value forKey:kSettingsDSDragCoefficientValue];
    [d setBool:self.enableSwitch.isOn forKey:kSettingsDSDragCoefficientEnabled];

    if (!self.enableSwitch.isOn) {
        self.statusLabel.text = CyanideLocalized(@"Drag coefficient is disabled — turn the switch on first.");
        return;
    }
    self.statusLabel.text = CyanideLocalized(@"Applying…");
    __weak typeof(self) weakSelf = self;
    // darksword_drag_coefficient_apply needs an open SpringBoard RemoteCall
    // session; settings_springboard_tool_async opens it (and handles the
    // kernel-access checks) the same way Settings does.
    settings_springboard_tool_async("Animation Speed", ^BOOL{
        return darksword_drag_coefficient_apply(value);
    }, ^(BOOL ok, NSString *message) {
        typeof(self) me = weakSelf;
        if (!me) return;
        if (ok) {
            me.statusLabel.text = [NSString stringWithFormat:@"已应用 %.2f× 到 SpringBoard（立即生效）", value];
        } else {
            me.statusLabel.text = [NSString stringWithFormat:@"应用失败：%@", message ?: @"检查日志"];
        }
        log_user("[LAB] drag coefficient %.2f apply %s (%s)\n", value, ok ? "ok" : "failed",
                 message.UTF8String ?: "");
    });
}

@end
