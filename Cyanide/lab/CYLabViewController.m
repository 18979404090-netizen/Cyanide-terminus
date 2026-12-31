//
//  CYLabViewController.m
//  Cyanide
//

#import "CYLabViewController.h"
#import "CYLabTheme.h"
#import "CYRootAccessViewController.h"
#import "CYKernelLogViewController.h"
#import "CYKernelMemoryViewController.h"
#import "CYMonitorViewController.h"
#import "CYJetsamViewController.h"
#import "CYStealthViewController.h"
#import "CYAnimSpeedViewController.h"
#import "CYWQViewController.h"
#import "../SettingsViewController.h"
#import "../FileBrowserViewController.h"
#import "../TendiesViewController.h"
#import "../MobileGestaltViewController.h"
#import "../LogTextView.h"
#import "../Localization/CyanideLanguage.h"
#import "../installer/HomeViewController.h"

@interface CYLabRow : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *symbol;
@property (nonatomic, strong, nullable) UIColor *tint;
@property (nonatomic, copy) void (^action)(UIViewController *host);
@end
@implementation CYLabRow
@end

@interface CYLabViewController ()
@property (nonatomic, strong) NSArray<NSArray<CYLabRow *> *> *sections;
@property (nonatomic, weak) CAGradientLayer *backdropLayer;
@end

@implementation CYLabViewController

- (instancetype)init
{
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        self.title = CyanideLocalized(@"Lab");
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    CYLabStyleTableView(self.tableView);
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 78.0;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    if (@available(iOS 15.0, *)) {
        self.tableView.sectionHeaderTopPadding = 18.0;
    }
    [self buildSections];

    // Warm the "Aurora" backdrop behind the table so the inset-grouped cards
    // sit on the same gradient as the home screen. It lives in backgroundView
    // (not the scroll view's layer) so it does not scroll away with the cells.
    UIView *bg = [[UIView alloc] init];
    bg.backgroundColor = CYLabBG();
    CAGradientLayer *backdrop = CYLabMakeBackdrop(bg);
    self.tableView.backgroundView = bg;
    self.backdropLayer = backdrop;
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    self.backdropLayer.frame = self.tableView.bounds;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (CYLabRow *)rowWithTitle:(NSString *)title
                  subtitle:(NSString *)subtitle
                    symbol:(NSString *)symbol
                      tint:(UIColor *)tint
                     block:(void (^)(UIViewController *host))block
{
    CYLabRow *row = [[CYLabRow alloc] init];
    row.title = title;
    row.subtitle = subtitle;
    row.symbol = symbol;
    row.tint = tint;
    row.action = block;
    return row;
}

- (void)buildSections
{
    __weak typeof(self) weakSelf = self;
    void (^push)(UIViewController *) = nil;
    __block void (^pushBlock)(UIViewController *) = nil;
    pushBlock = ^(UIViewController *vc) {
        CYLabViewController *me = weakSelf;
        if (!me || !vc) return;
        [me.navigationController pushViewController:vc animated:YES];
    };
    (void)push;

    CYLabRow *rootAccess = [self rowWithTitle:CyanideLocalized(@"Sandbox Token · File Access")
                                     subtitle:CyanideLocalized(@"Terminus sandbox extension — read /var, unified logs and every app container.")
                                       symbol:@"lock.open.fill"
                                         tint:CYLabAccent()
                                        block:^(UIViewController *host) {
        pushBlock([[CYRootAccessViewController alloc] init]);
    }];

    CYLabRow *kernelLog = [self rowWithTitle:CyanideLocalized(@"Kernel Log (klog)")
                                    subtitle:CyanideLocalized(@"kern.msgbuf — the kernel ring buffer, including boot-stage printk.")
                                      symbol:@"text.alignleft"
                                        tint:CYLabAccent()
                                       block:^(UIViewController *host) {
        pushBlock([[CYKernelLogViewController alloc] init]);
    }];

    CYLabRow *kernelMemory = [self rowWithTitle:CyanideLocalized(@"Kernel Memory Editor")
                                       subtitle:CyanideLocalized(@"kread / kwrite — hex dump and patch kernel memory.")
                                         symbol:@"memorychip.fill"
                                           tint:CYLabAccent2()
                                          block:^(UIViewController *host) {
        pushBlock([[CYKernelMemoryViewController alloc] init]);
    }];

    CYLabRow *monitor = [self rowWithTitle:CyanideLocalized(@"System Monitor HUD")
                                  subtitle:CyanideLocalized(@"Floating window: CPU, memory, process count, battery temperature.")
                                    symbol:@"waveform.path.ecg.rectangle"
                                      tint:CYLabAccent2()
                                     block:^(UIViewController *host) {
        pushBlock([[CYMonitorViewController alloc] init]);
    }];

    CYLabRow *jetsam = [self rowWithTitle:CyanideLocalized(@"Jetsam · Keep-Alive Tuning")
                                 subtitle:CyanideLocalized(@"memorystatus_control — task limit and jetsam priority.")
                                   symbol:@"bolt.heart.fill"
                                     tint:CYLabWarn()
                                    block:^(UIViewController *host) {
        pushBlock([[CYJetsamViewController alloc] init]);
    }];

    CYLabRow *stealth = [self rowWithTitle:CyanideLocalized(@"Hide Injection Traces")
                                   subtitle:CyanideLocalized(@"RootHide status, detection scan and environment scrub.")
                                     symbol:@"eye.slash.fill"
                                       tint:CYLabGood()
                                      block:^(UIViewController *host) {
        pushBlock([[CYStealthViewController alloc] init]);
    }];

    CYLabRow *anim = [self rowWithTitle:CyanideLocalized(@"Animation Speed")
                               subtitle:CyanideLocalized(@"UIAnimationDragCoefficient — 0.1× to 1.0× respring-free.")
                                 symbol:@"speedometer"
                                   tint:CYLabAccent()
                                  block:^(UIViewController *host) {
        pushBlock([[CYAnimSpeedViewController alloc] init]);
    }];

    CYLabRow *respring = [self rowWithTitle:CyanideLocalized(@"Respring")
                                   subtitle:CyanideLocalized(@"Clears memory-only tweaks until the next jailbreak.")
                                     symbol:@"arrow.clockwise.circle.fill"
                                       tint:CYLabAccent2()
                                      block:^(UIViewController *host) {
        settings_present_respring_prompt(host,
            CyanideLocalized(@"Respring?"),
            CyanideLocalized(@"Respring clears the memory-only tweaks until the next jailbreak."));
    }];

    CYLabRow *reapply = [self rowWithTitle:CyanideLocalized(@"Replay Last Injection")
                                  subtitle:CyanideLocalized(@"Re-run the tweaks applied last time.")
                                    symbol:@"arrow.triangle.2.circlepath"
                                      tint:CYLabAccent2()
                                     block:^(UIViewController *host) {
        if (!settings_has_reappliable_tweaks()) {
            UIAlertController *ac = [UIAlertController
                alertControllerWithTitle:CyanideLocalized(@"Replay Last Injection")
                                 message:CyanideLocalized(@"Nothing to replay yet — apply a tweak first.")
                          preferredStyle:UIAlertControllerStyleAlert];
            [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [host presentViewController:ac animated:YES completion:nil];
            return;
        }
        UIAlertController *confirm = [UIAlertController
            alertControllerWithTitle:CyanideLocalized(@"Replay Last Injection")
                             message:CyanideLocalized(@"Re-run the tweaks applied last time. Progress is shown on the Jailbreak tab.")
                      preferredStyle:UIAlertControllerStyleAlert];
        [confirm addAction:[UIAlertAction actionWithTitle:CyanideLocalized(@"Cancel")
                                                    style:UIAlertActionStyleCancel
                                                  handler:nil]];
        [confirm addAction:[UIAlertAction actionWithTitle:CyanideLocalized(@"Replay")
                                                    style:UIAlertActionStyleDefault
                                                  handler:^(UIAlertAction *a) {
            (void)a;
            UITabBarController *tabs = host.tabBarController;
            for (UIViewController *vc in tabs.viewControllers) {
                UIViewController *root = vc;
                if ([vc isKindOfClass:[UINavigationController class]]) {
                    root = ((UINavigationController *)vc).viewControllers.firstObject;
                }
                if (![root isKindOfClass:[HomeViewController class]]) continue;
                tabs.selectedViewController = vc;
                [(HomeViewController *)root replayLastInjection];
                break;
            }
        }]];
        [host presentViewController:confirm animated:YES completion:nil];
    }];

    CYLabRow *wq = [self rowWithTitle:CyanideLocalized(@"WQ · App Group Status")
                              subtitle:CyanideLocalized(@"App Group entitlement check and the worse_query feature map.")
                                symbol:@"square.stack.3d.up.fill"
                                  tint:CYLabAccent2()
                                 block:^(UIViewController *host) {
        pushBlock([[CYWQViewController alloc] init]);
    }];

    CYLabRow *appData = [self rowWithTitle:CyanideLocalized(@"App Data Manager")
                                  subtitle:CyanideLocalized(@"Browse every app container: backup, cache, replace files.")
                                    symbol:@"folder.fill"
                                      tint:CYLabAccent()
                                     block:^(UIViewController *host) {
        UIViewController *vc = [[FileBrowserViewController alloc]
            initWithPath:@"/var/mobile/Containers/Data/Application"];
        pushBlock(vc);
    }];

    CYLabRow *tendies = [self rowWithTitle:CyanideLocalized(@"Wallpaper & Lock Screen")
                                  subtitle:CyanideLocalized(@"Tendies wallpapers for the Lock Screen gallery.")
                                    symbol:@"photo.on.rectangle.angled"
                                      tint:CYLabAccent()
                                     block:^(UIViewController *host) {
        pushBlock([[TendiesViewController alloc] init]);
    }];

    CYLabRow *gestalt = [self rowWithTitle:CyanideLocalized(@"MobileGestalt")
                                  subtitle:CyanideLocalized(@"Region code, Apple Intelligence, Stage Manager, Dynamic Island layout.")
                                    symbol:@"switch.2"
                                      tint:CYLabAccent()
                                     block:^(UIViewController *host) {
        pushBlock([[MobileGestaltViewController alloc] init]);
    }];

    CYLabRow *cleaner = [self rowWithTitle:CyanideLocalized(@"System Cleanup")
                                  subtitle:CyanideLocalized(@"Clear caches, logs and leftovers.")
                                    symbol:@"sparkles"
                                      tint:CYLabAccent()
                                     block:^(UIViewController *host) {
        UIViewController *vc = settings_make_cleaner_viewer();
        if (vc) pushBlock(vc);
    }];

    self.sections = @[
        @[rootAccess, kernelLog, kernelMemory, monitor, jetsam, stealth, anim],
        @[respring, reapply],
        @[wq, appData, tendies, gestalt, cleaner],
    ];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return (NSInteger)self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return (NSInteger)self.sections[(NSUInteger)section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section
{
    switch (section) {
        case 0: return CyanideLocalized(@"Kernel & Privilege");
        case 1: return CyanideLocalized(@"One-Tap Actions");
        default: return CyanideLocalized(@"App Group · Data & Appearance");
    }
}

- (void)tableView:(UITableView *)tableView willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section
{
    if ([view isKindOfClass:[UITableViewHeaderFooterView class]]) {
        UITableViewHeaderFooterView *header = (UITableViewHeaderFooterView *)view;
        header.textLabel.font = CYLabFont(12.0, UIFontWeightBold);
        header.textLabel.textColor = CYLabDim();
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *cellID = @"CYLabCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cellID];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    CYLabRow *row = self.sections[(NSUInteger)indexPath.section][(NSUInteger)indexPath.row];
    CYLabConfigureCell(cell, row.title, row.subtitle, row.symbol, row.tint);
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.accessoryView = [[UIImageView alloc]
        initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    ((UIImageView *)cell.accessoryView).tintColor = [CYLabDim() colorWithAlphaComponent:0.5];
    ((UIImageView *)cell.accessoryView).contentMode = UIViewContentModeScaleAspectFit;
    [((UIImageView *)cell.accessoryView) sizeToFit];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    CYLabRow *row = self.sections[(NSUInteger)indexPath.section][(NSUInteger)indexPath.row];
    if (row.action) row.action(self);
}

@end
