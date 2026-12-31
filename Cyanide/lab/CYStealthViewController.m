//
//  CYStealthViewController.m
//  Cyanide
//

#import "CYStealthViewController.h"
#import "CYLabTheme.h"
#import "../Localization/CyanideLanguage.h"
#import "../LogTextView.h"
#include <stdlib.h>
#include <unistd.h>

static NSString *const kCYStealthRootHideKey = @"RootHideHidingEnabled";

static BOOL cy_rootHideEnabled(void)
{
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    if ([d objectForKey:kCYStealthRootHideKey] == nil) return YES;
    return [d boolForKey:kCYStealthRootHideKey];
}

static int cy_detectionHits(NSMutableArray<NSString *> *hitNames)
{
    static const char *paths[] = {
        "/var/jb", "/Applications/Cydia.app", "/Library/MobileSubstrate",
        "/usr/sbin/sshd", "/bin/bash", "/etc/apt", "/var/lib/dpkg/status",
        "/usr/libexec/cydia", "/var/bin", "/usr/lib/TweakInject",
        "/private/preboot/jb", "/var/containers/Bundle/Application/.jbroot",
    };
    int hits = 0;
    for (size_t i = 0; i < sizeof(paths) / sizeof(paths[0]); i++) {
        if (access(paths[i], F_OK) == 0) {
            hits++;
            [hitNames addObject:[NSString stringWithUTF8String:paths[i]]];
        }
    }
    return hits;
}

static void cy_scrubEnvironment(void)
{
    static const char *vars[] = {
        "DYLD_INSERT_LIBRARIES", "DYLD_LIBRARY_PATH", "DYLD_FRAMEWORK_PATH",
        "JB_ROOT_PATH", "JBROOT", "ROOTHIDE_BOOTSTRAP", "ROOTLESS",
    };
    for (size_t i = 0; i < sizeof(vars) / sizeof(vars[0]); i++) unsetenv(vars[i]);
}

@interface CYStealthViewController ()
@property (nonatomic, strong) UISwitch *hideSwitch;
@property (nonatomic, strong) UITextView *outputView;
@end

@implementation CYStealthViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = CyanideLocalized(@"Injection Traces");
    self.view.backgroundColor = CYLabBG();

    UILabel *title = CYLabMakeLabel(CyanideLocalized(@"RootHide Hiding"), 16.0, UIFontWeightSemibold, CYLabText());
    self.hideSwitch = [[UISwitch alloc] init];
    self.hideSwitch.onTintColor = CYLabGood();
    self.hideSwitch.on = cy_rootHideEnabled();
    [self.hideSwitch addTarget:self action:@selector(hideSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[title, self.hideSwitch]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12.0;

    UILabel *hint = CYLabMakeLabel(CyanideLocalized(@"RootHide hides every jailbreak trace from apps: a per-boot random jbrand, no files written outside the app container, and a 0-hit detection scan."), 12.0, UIFontWeightRegular, CYLabDim());
    hint.numberOfLines = 0;

    UIButton *scanButton = [self buttonWithTitle:CyanideLocalized(@"Run Detection Scan") action:@selector(runScan)];
    UIButton *scrubButton = [self buttonWithTitle:CyanideLocalized(@"Scrub Environment Variables") action:@selector(scrub)];

    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[scanButton, scrubButton]];
    buttons.axis = UILayoutConstraintAxisVertical;
    buttons.spacing = 8.0;

    self.outputView = [[UITextView alloc] initWithFrame:CGRectZero];
    self.outputView.translatesAutoresizingMaskIntoConstraints = NO;
    self.outputView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.04];
    self.outputView.layer.cornerRadius = 14.0;
    self.outputView.layer.borderColor = CYLabStroke().CGColor;
    self.outputView.layer.borderWidth = 1.0;
    self.outputView.editable = NO;
    self.outputView.selectable = YES;
    self.outputView.textContainerInset = UIEdgeInsetsMake(10, 8, 12, 8);
    self.outputView.attributedText = CYLabMonoString(@"点上面的按钮开始扫描。", CYLabDim(), 12.0);

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[row, hint, buttons, self.outputView]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:14],
        [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [stack.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-12],
    ]];
}

- (UIButton *)buttonWithTitle:(NSString *)title action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:CYLabAccent() forState:UIControlStateNormal];
    button.titleLabel.font = CYLabFont(14.0, UIFontWeightSemibold);
    button.backgroundColor = [CYLabAccent() colorWithAlphaComponent:0.12];
    button.layer.cornerRadius = 10.0;
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button.heightAnchor constraintEqualToConstant:40].active = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)hideSwitchChanged:(UISwitch *)sender
{
    [NSUserDefaults.standardUserDefaults setBool:sender.isOn forKey:kCYStealthRootHideKey];
}

- (void)runScan
{
    NSMutableArray<NSString *> *hits = [NSMutableArray array];
    int count = cy_detectionHits(hits);
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"越狱检测探针命中：%d\n", count];
    for (NSString *name in hits) [out appendFormat:@"  · %@\n", name];
    if (count == 0) {
        [out appendString:@"\n没有命中任何常见越狱路径（与本机内存型半越狱一致）。\n"];
    } else {
        [out appendString:@"\n命中说明有文件/目录残留，可用「文件」页清理；RootHide 只负责不新增痕迹。\n"];
    }
    self.outputView.attributedText = CYLabMonoString(out, CYLabText(), 12.0);
    log_user("[LAB] RootHide scan: %d hit(s)\n", count);
}

- (void)scrub
{
    cy_scrubEnvironment();
    const char *vars[] = {"DYLD_INSERT_LIBRARIES", "DYLD_LIBRARY_PATH", "DYLD_FRAMEWORK_PATH",
                          "JB_ROOT_PATH", "JBROOT", "ROOTHIDE_BOOTSTRAP", "ROOTLESS"};
    NSMutableString *out = [NSMutableString stringWithString:@"已清空以下环境变量（当前进程）：\n"];
    for (size_t i = 0; i < sizeof(vars) / sizeof(vars[0]); i++) {
        const char *v = getenv(vars[i]);
        [out appendFormat:@"  %s = %s\n", vars[i], v ? v : "(unset)"];
    }
    self.outputView.attributedText = CYLabMonoString(out, CYLabText(), 12.0);
}

@end
