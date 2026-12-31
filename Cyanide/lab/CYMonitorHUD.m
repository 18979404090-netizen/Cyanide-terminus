//
//  CYMonitorHUD.m
//  Cyanide
//

#import "CYMonitorHUD.h"
#import "CYLabTheme.h"
#import <mach/mach.h>
#import <mach/mach_host.h>
#import <mach/processor_info.h>
#import <sys/sysctl.h>
#import <sys/proc.h>
#import <dlfcn.h>
#import <unistd.h>

static NSString *const kCYMonitorHUDEnabledKey = @"CYLabMonitorHUDEnabled";

@class CYMonitorHUDController;
static UIWindow *gCYHUDWindow = nil;

#pragma mark - Stats

static double CYCPUPercent(void)
{
    static uint64_t prevTotal = 0, prevIdle = 0;
    host_cpu_load_info_data_t info;
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
    if (host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO,
                        (host_info_t)&info, &count) != KERN_SUCCESS) {
        return -1.0;
    }
    uint64_t user = info.cpu_ticks[CPU_STATE_USER];
    uint64_t system = info.cpu_ticks[CPU_STATE_SYSTEM];
    uint64_t idle = info.cpu_ticks[CPU_STATE_IDLE];
    uint64_t nice = info.cpu_ticks[CPU_STATE_NICE];
    uint64_t total = user + system + idle + nice;
    if (prevTotal == 0) {
        prevTotal = total;
        prevIdle = idle;
        return 0.0;
    }
    uint64_t dTotal = total - prevTotal;
    uint64_t dIdle = idle - prevIdle;
    prevTotal = total;
    prevIdle = idle;
    if (dTotal == 0) return 0.0;
    double pct = 100.0 * (double)(dTotal - dIdle) / (double)dTotal;
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    return pct;
}

static uint64_t CYMemTotal(void)
{
    uint64_t value = 0;
    size_t len = sizeof(value);
    sysctlbyname("hw.memsize", &value, &len, NULL, 0);
    return value;
}

static uint64_t CYMemUsed(void)
{
    vm_statistics64_data_t vmstat;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(mach_host_self(), HOST_VM_INFO64,
                          (host_info_t)&vmstat, &count) != KERN_SUCCESS) {
        return 0;
    }
    uint64_t page = (uint64_t)sysconf(_SC_PAGESIZE);
    uint64_t pages = (uint64_t)vmstat.active_count + (uint64_t)vmstat.inactive_count +
                     (uint64_t)vmstat.wire_count + (uint64_t)vmstat.compressor_page_count;
    return pages * page;
}

static int CYProcessCount(void)
{
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0};
    size_t size = 0;
    if (sysctl(mib, 4, NULL, &size, NULL, 0) != 0) return -1;
    return (int)(size / sizeof(struct kinfo_proc));
}

static double CYBatteryTempC(void)
{
    static dispatch_once_t once;
    static void *iokit;
    static CFMutableDictionaryRef (*pMatching)(const char *);
    static mach_port_t (*pGetService)(mach_port_t, CFDictionaryRef);
    static CFTypeRef (*pCreateProp)(mach_port_t, CFStringRef, CFAllocatorRef, uint32_t);
    static kern_return_t (*pRelease)(mach_port_t);
    dispatch_once(&once, ^{
        iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY | RTLD_GLOBAL);
        if (!iokit) return;
        pMatching = dlsym(iokit, "IOServiceMatching");
        pGetService = dlsym(iokit, "IOServiceGetMatchingService");
        pCreateProp = dlsym(iokit, "IORegistryEntryCreateCFProperty");
        pRelease = dlsym(iokit, "IOObjectRelease");
    });
    if (!pMatching || !pGetService || !pCreateProp) return -1.0;
    mach_port_t svc = pGetService(MACH_PORT_NULL, pMatching("AppleSmartBattery"));
    if (!svc) return -1.0;
    double tempC = -1.0;
    CFNumberRef prop = (CFNumberRef)pCreateProp(svc, CFSTR("Temperature"), kCFAllocatorDefault, 0);
    if (prop) {
        int64_t raw = 0;
        if (CFNumberGetValue(prop, kCFNumberSInt64Type, &raw)) tempC = (double)raw / 100.0;
        CFRelease(prop);
    }
    if (pRelease) pRelease(svc);
    return tempC;
}

static NSString *CYThermalName(NSProcessInfoThermalState state)
{
    switch (state) {
        case NSProcessInfoThermalStateNominal: return @"nominal";
        case NSProcessInfoThermalStateFair: return @"fair";
        case NSProcessInfoThermalStateSerious: return @"serious";
        case NSProcessInfoThermalStateCritical: return @"critical";
        default: return @"?";
    }
}

@interface CYMonitorHUDController : UIViewController
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) NSTimer *timer;
@end

@implementation CYMonitorHUD
{
    BOOL _waitingForScene;
}

+ (instancetype)sharedHUD
{
    static CYMonitorHUD *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[CYMonitorHUD alloc] init]; });
    return shared;
}

- (BOOL)isEnabled
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:kCYMonitorHUDEnabledKey];
}

- (void)setEnabled:(BOOL)enabled
{
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:kCYMonitorHUDEnabledKey];
    if (enabled) {
        [self showHUD];
    } else {
        [self hideHUD];
    }
}

- (void)restoreIfEnabled
{
    if (self.isEnabled) [self showHUD];
}

+ (NSDictionary<NSString *, id> *)statsSnapshot
{
    UIDevice *device = UIDevice.currentDevice;
    if (!device.batteryMonitoringEnabled) device.batteryMonitoringEnabled = YES;
    float battery = device.batteryLevel;   // -1 when unknown

    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"cpu"] = @(CYCPUPercent());
    d[@"memUsed"] = @(CYMemUsed());
    d[@"memTotal"] = @(CYMemTotal());
    d[@"procs"] = @(CYProcessCount());
    d[@"battery"] = @(battery >= 0 ? battery * 100.0 : -1.0);
    d[@"tempC"] = @(CYBatteryTempC());
    d[@"thermal"] = CYThermalName(NSProcessInfo.processInfo.thermalState);
    d[@"uptime"] = @(NSProcessInfo.processInfo.systemUptime);
    return d;
}

+ (NSString *)summaryLine
{
    NSDictionary *s = [self statsSnapshot];
    double cpu = [s[@"cpu"] doubleValue];
    double used = [s[@"memUsed"] doubleValue] / 1073741824.0;
    double total = [s[@"memTotal"] doubleValue] / 1073741824.0;
    double temp = [s[@"tempC"] doubleValue];
    double battery = [s[@"battery"] doubleValue];
    int procs = [s[@"procs"] intValue];

    NSMutableString *line = [NSMutableString string];
    if (cpu >= 0) [line appendFormat:@"CPU %.0f%%", cpu];
    [line appendFormat:@" · %.1f/%.1f GB", used, total];
    if (procs > 0) [line appendFormat:@" · %d 进程", procs];
    if (temp > 0) [line appendFormat:@" · %.1f°C", temp];
    if (battery >= 0) [line appendFormat:@" · %.0f%%", battery];
    return line;
}

- (void)showHUD
{
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self showHUD]; });
        return;
    }
    if (gCYHUDWindow) return;

    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        if (s.activationState == UISceneActivationStateForegroundActive) {
            scene = (UIWindowScene *)s;
            break;
        }
        if (!scene) scene = (UIWindowScene *)s;
    }
    if (!scene) {
        // Called from application:didFinishLaunching before any scene is
        // connected: wait for the first active scene, then try again.
        if (_waitingForScene) return;
        _waitingForScene = YES;
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(sceneDidActivate:)
                                                     name:UISceneDidActivateNotification
                                                   object:nil];
        return;
    }

    UIWindow *window = [[UIWindow alloc] initWithWindowScene:scene];
    window.windowLevel = UIWindowLevelAlert + 8;
    window.backgroundColor = [UIColor clearColor];
    window.rootViewController = [[CYMonitorHUDController alloc] init];

    CGRect bounds = scene.coordinateSpace.bounds;
    CGFloat width = MIN(340.0, bounds.size.width - 24.0);
    window.frame = CGRectMake(bounds.size.width - width - 12.0, 64.0, width, 44.0);
    window.hidden = NO;

    gCYHUDWindow = window;
}

- (void)sceneDidActivate:(NSNotification *)note
{
    (void)note;
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self sceneDidActivate:nil]; });
        return;
    }
    [[NSNotificationCenter defaultCenter] removeObserver:self
                                                    name:UISceneDidActivateNotification
                                                  object:nil];
    _waitingForScene = NO;
    if (!self.isEnabled || gCYHUDWindow) return;
    [self showHUD];
}

- (void)hideHUD
{
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self hideHUD]; });
        return;
    }
    if (_waitingForScene) {
        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:UISceneDidActivateNotification
                                                      object:nil];
        _waitingForScene = NO;
    }
    gCYHUDWindow.hidden = YES;
    gCYHUDWindow = nil;
}

@end

#pragma mark - HUD window controller

@implementation CYMonitorHUDController

- (void)loadView
{
    self.view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 44)];
    self.view.backgroundColor = [UIColor clearColor];
}

- (void)viewDidLoad
{
    [super viewDidLoad];

    self.label = [[UILabel alloc] initWithFrame:CGRectZero];
    self.label.translatesAutoresizingMaskIntoConstraints = NO;
    self.label.font = CYLabMonoFont(11.5);
    self.label.textColor = CYLabText();
    self.label.textAlignment = NSTextAlignmentCenter;
    self.label.adjustsFontSizeToFitWidth = YES;
    self.label.minimumScaleFactor = 0.65;
    self.label.backgroundColor = [CYLabBG() colorWithAlphaComponent:0.90];
    self.label.layer.cornerRadius = 12.0;
    self.label.layer.masksToBounds = YES;
    self.label.layer.borderColor = [CYLabAccent() colorWithAlphaComponent:0.55].CGColor;
    self.label.layer.borderWidth = 1.0;
    self.label.text = [CYMonitorHUD summaryLine];
    [self.view addSubview:self.label];

    [NSLayoutConstraint activateConstraints:@[
        [self.label.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:4],
        [self.label.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:-4],
        [self.label.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.label.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    [self.view addGestureRecognizer:pan];

    __weak typeof(self) weakSelf = self;
    NSTimer *timer = [NSTimer timerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
        typeof(self) me = weakSelf;
        if (!me) { [t invalidate]; return; }
        me.label.text = [CYMonitorHUD summaryLine];
    }];
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    self.timer = timer;
}

- (void)panned:(UIPanGestureRecognizer *)pan
{
    UIWindow *window = self.view.window;
    if (!window) return;
    CGPoint translation = [pan translationInView:window.superview ?: window];
    CGRect frame = window.frame;
    frame.origin.x += translation.x;
    frame.origin.y += translation.y;
    window.frame = frame;
    [pan setTranslation:CGPointZero inView:window.superview ?: window];
}

- (void)dealloc
{
    [_timer invalidate];
}

@end
