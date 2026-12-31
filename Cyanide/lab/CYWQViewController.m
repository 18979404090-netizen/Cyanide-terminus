//
//  CYWQViewController.m
//  Cyanide
//

#import "CYWQViewController.h"
#import "CYLabTheme.h"
#import "../Localization/CyanideLanguage.h"
#import "../SettingsViewController.h"
#import "../utils/WQHotdog.h"
#import <Security/Security.h>

// SecTask is not in the public iOS SDK headers; declare the two symbols we use.
typedef struct __SecTask *SecTaskRef;
extern SecTaskRef SecTaskCreateFromSelf(CFAllocatorRef allocator);
extern CFTypeRef SecTaskCopyValueForEntitlement(SecTaskRef task, CFTypeRef entitlement, CFErrorRef *error);

@interface CYWQViewController ()
@property (nonatomic, strong) UITextView *textView;
@end

@implementation CYWQViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = CyanideLocalized(@"App Group / WQ");
    self.view.backgroundColor = CYLabBG();

    self.textView = [[UITextView alloc] initWithFrame:CGRectZero];
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    self.textView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.04];
    self.textView.layer.cornerRadius = 14.0;
    self.textView.layer.borderColor = CYLabStroke().CGColor;
    self.textView.layer.borderWidth = 1.0;
    self.textView.editable = NO;
    self.textView.selectable = YES;
    self.textView.textContainerInset = UIEdgeInsetsMake(14, 12, 16, 12);
    [self.view addSubview:self.textView];
    [NSLayoutConstraint activateConstraints:@[
        [self.textView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12],
        [self.textView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:14],
        [self.textView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-14],
        [self.textView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-12],
    ]];

    [self render];
}

- (void)render
{
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *report = [self buildReport];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.textView.attributedText = CYLabMonoString(report ?: @"", CYLabText(), 12.5);
        });
    });
}

- (NSString *)buildReport
{
    NSMutableString *out = [NSMutableString string];
    [out appendString:@"【App Group entitlement】\n"];

    NSArray<NSString *> *groups = nil;
    SecTaskRef task = SecTaskCreateFromSelf(kCFAllocatorDefault);
    if (task) {
        CFTypeRef value = SecTaskCopyValueForEntitlement(task, CFSTR("com.apple.security.application-groups"), NULL);
        if (value) {
            if (CFGetTypeID(value) == CFArrayGetTypeID()) {
                groups = (__bridge_transfer NSArray<NSString *> *)value;
            } else {
                CFRelease(value);
            }
        }
        CFRelease(task);
    }

    if (groups.count > 0) {
        [out appendFormat:@"✓ 已签名 App Group：\n"];
        for (NSString *g in groups) [out appendFormat:@"   %@\n", g];
        [out appendString:@"   可配合 worse_query 读取 /var 下的共享容器。\n"];
    } else {
        [out appendString:@"✗ 当前签名没有 App Group entitlement。\n"];
        [out appendString:@"   用 AltStore / SideStore 的 App Group 签名（或带 application-groups 的证书）重新签名后才会出现。\n"];
    }

    [out appendString:@"\n【worse_query 路线 · 功能表】\n"];
    [out appendString:@"✓ MobileGestalt 全套     → 本页返回 → MobileGestalt\n"];
    [out appendString:@"✓ App 数据管理（备份/清缓存/替换） → 本页返回 → App Data Manager\n"];
    [out appendString:@"✓ 壁纸 / 锁屏（.tendies） → 本页返回 → Wallpaper & Lock Screen\n"];
    [out appendString:@"· App 多开（容器克隆 + 换 bundle id 重签） — 需要重签 IPA，本 App 内无法完成\n"];
    [out appendString:@"· 开屏广告缓存锁死 / 隐藏 App 图标 — worse_query（App Group）下才可用\n"];
    [out appendString:@"· 监管模式体检 — 在 设置 → Supervision 中\n"];

    [out appendString:@"\n【当前可用的文件访问】\n"];
    NSUInteger hotdogCount = 0;
    WQHotdogCheckResult hotdog = wq_hotdog_check(&hotdogCount);
    NSString *hotdogText = @"未检测";
    switch (hotdog) {
        case WQHotdogCheckWorks: hotdogText = [NSString stringWithFormat:@"可用（%lu 个目录）", (unsigned long)hotdogCount]; break;
        case WQHotdogCheckNoConnection: hotdogText = @"服务无响应"; break;
        case WQHotdogCheckNoAccess: hotdogText = @"无访问权限"; break;
        default: hotdogText = @"未检测"; break;
    }
    [out appendFormat:@"· hotd0g 文件访问：%@\n", hotdogText];
    [out appendFormat:@"· Terminus 沙盒令牌：%@\n", settings_root_browser_available() ? @"可用" : @"未就绪（先到 Root & Sandbox 解锁）"];

    return out;
}

@end
