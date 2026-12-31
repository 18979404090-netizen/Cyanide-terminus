//
//  CYRootAccessViewController.m
//  Cyanide
//

#import "CYRootAccessViewController.h"
#import "CYLabTheme.h"
#import "CYFileListViewController.h"
#import "../SettingsViewController.h"
#import "../LogTextView.h"
#import "../Localization/CyanideLanguage.h"
#import "../kexploit/terminus_sbx.h"
#import "../kexploit/kexploit_opa334.h"
#import "../utils/process.h"
#import "../utils/sandbox.h"
#include <unistd.h>

typedef NS_ENUM(NSInteger, CYRootRow) {
    CYRootRowUID = 0,
    CYRootRowSandbox,
    CYRootRowKRW,
    CYRootRowUnlock,
    CYRootRowEscalate,
    CYRootRowDeescalate,
    CYRootRowDiagnostics,
    CYRootRowCrash,
    CYRootRowAppContainers,
    CYRootRowBundleContainers,
};

@interface CYRootAccessViewController ()
@property (nonatomic, copy) NSString *actionStatus;
@property (nonatomic, assign) BOOL working;
@end

@implementation CYRootAccessViewController

- (instancetype)init
{
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        self.title = CyanideLocalized(@"Root & Sandbox");
        _actionStatus = @"";
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    CYLabStyleTableView(self.tableView);
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 64.0;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (NSArray<NSArray<NSNumber *> *> *)sections
{
    return @[
        @[@(CYRootRowUID), @(CYRootRowSandbox), @(CYRootRowKRW)],
        @[@(CYRootRowUnlock), @(CYRootRowEscalate), @(CYRootRowDeescalate)],
        @[@(CYRootRowDiagnostics), @(CYRootRowCrash), @(CYRootRowAppContainers), @(CYRootRowBundleContainers)],
    ];
}

#pragma mark - Actions

- (void)setStatus:(NSString *)status
{
    self.actionStatus = status ?: @"";
    [self.tableView reloadData];
}

- (void)unlockSandbox
{
    if (self.working) return;
    self.working = YES;
    [self setStatus:@"正在获取 Terminus 沙盒令牌…"];

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *error = nil;
        BOOL ok = terminus_sbx_escape(&error);
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) me = weakSelf;
            if (!me) return;
            me.working = NO;
            BOOL rw = (check_sandbox_var_rw() == 0);
            [me setStatus:(ok
                ? [NSString stringWithFormat:@"沙盒令牌已获取 · /private/var 读写：%@", rw ? @"✓" : @"×"]
                : [NSString stringWithFormat:@"沙盒令牌失败：%@", error ?: @"unknown"])];
            log_user("[LAB] sandbox token: %s (var_rw=%d)\n", ok ? "ok" : "failed", rw);
        });
    });
}

- (void)tryEscalate
{
    if (self.working) return;
    // SPTM: proc_ro is read-only. Writing p_ucred on the Terminus KRW triggers
    // a kernel data abort (panic in Zone: proc_ro) and reboots the iPad, so
    // this row is a hard no-op now.
    log_user("[LAB] escalate refused: proc_ro is read-only on SPTM; the write "
             "panics the device (uid=%u)\n", (unsigned)getuid());
    [self setStatus:@"提权已禁用：SPTM 下 proc_ro 只读，强写 ucred 会触发内核 panic 并重启设备。"
                    @"请用「Unlock Sandbox Token」或 kernel R/W（Terminus）。"];
}

- (void)deescalate
{
    procmgr_deescalate();
    [self setStatus:[NSString stringWithFormat:@"已还原凭据 · uid=%u", (unsigned)getuid()]];
}

- (void)openDirectory:(NSString *)path
{
    CYFileListViewController *vc = [[CYFileListViewController alloc] initWithPath:path];
    [self.navigationController pushViewController:vc animated:YES];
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
        case 0: return CyanideLocalized(@"Current Identity");
        case 1: return CyanideLocalized(@"Actions");
        default: return CyanideLocalized(@"Quick Access (token required)");
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section
{
    if (section == 1 && self.actionStatus.length) return self.actionStatus;
    if (section == 1) {
        return CyanideLocalized(@"On SPTM devices (iOS 17+ A15+, iOS 27 A13+) proc_ro is read-only: the ucred write is disabled because on this kernel it panics the device instead of failing. The Terminus sandbox extension is the working path to /var.");
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *cellID = @"CYRootCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cellID];
    }
    cell.accessoryView = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;

    CYRootRow row = (CYRootRow)[self.sections[(NSUInteger)indexPath.section][(NSUInteger)indexPath.row] integerValue];
    NSString *title = @"";
    NSString *subtitle = @"";
    NSString *symbol = @"circle.fill";
    UIColor *tint = CYLabAccent();

    switch (row) {
        case CYRootRowUID: {
            uid_t uid = getuid();
            uid_t euid = geteuid();
            title = CyanideLocalized(@"UID / EUID");
            subtitle = [NSString stringWithFormat:@"%u / %u · %@", (unsigned)uid, (unsigned)euid,
                uid == 0 ? @"root" : @"mobile（非 root）"];
            symbol = @"person.fill";
            tint = (uid == 0) ? CYLabGood() : CYLabAccent();
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            break;
        }
        case CYRootRowSandbox: {
            BOOL rw = (check_sandbox_var_rw() == 0);
            title = CyanideLocalized(@"Sandbox /private/var");
            subtitle = rw ? CyanideLocalized(@"Read + write allowed (token active)")
                          : CyanideLocalized(@"Blocked — unlock the Terminus token below");
            symbol = rw ? @"lock.open.fill" : @"lock.fill";
            tint = rw ? CYLabGood() : CYLabWarn();
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            break;
        }
        case CYRootRowKRW: {
            BOOL ready = kexploit_krw_ready();
            title = CyanideLocalized(@"Kernel R/W (Terminus)");
            subtitle = ready ? CyanideLocalized(@"KRW session active")
                             : CyanideLocalized(@"Not armed — run the jailbreak on the home tab first");
            symbol = ready ? @"checkmark.seal.fill" : @"xmark.seal";
            tint = ready ? CYLabGood() : CYLabBad();
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            break;
        }
        case CYRootRowUnlock:
            title = CyanideLocalized(@"Unlock Sandbox Token (Terminus)");
            subtitle = CyanideLocalized(@"Issue + consume a sandbox extension for / and /private/var.");
            symbol = @"key.fill";
            break;
        case CYRootRowEscalate:
            title = CyanideLocalized(@"Try uid=0 (borrow launchd ucred)");
            subtitle = CyanideLocalized(@"Disabled: proc_ro is read-only on SPTM — the write panics the device.");
            symbol = @"arrow.up.shield.fill";
            tint = CYLabWarn();
            break;
        case CYRootRowDeescalate:
            title = CyanideLocalized(@"Restore Credentials");
            subtitle = CyanideLocalized(@"Put the original ucred back (no-op when not elevated).");
            symbol = @"arrow.uturn.backward.circle.fill";
            tint = CYLabDim();
            break;
        case CYRootRowDiagnostics:
            title = @"/var/db/diagnostics";
            subtitle = CyanideLocalized(@"Unified log (tracev3) — read after the token is active.");
            symbol = @"doc.text.magnifyingglass";
            break;
        case CYRootRowCrash:
            title = @"/var/mobile/Library/Logs/CrashReporter";
            subtitle = CyanideLocalized(@"Crash reports for every app.");
            symbol = @"exclamationmark.bubble.fill";
            tint = CYLabWarn();
            break;
        case CYRootRowAppContainers:
            title = @"/var/mobile/Containers/Data/Application";
            subtitle = CyanideLocalized(@"Every app's data container.");
            symbol = @"folder.fill";
            break;
        case CYRootRowBundleContainers:
            title = @"/var/containers/Bundle/Application";
            subtitle = CyanideLocalized(@"Installed .app bundles.");
            symbol = @"shippingbox.fill";
            break;
    }

    CYLabConfigureCell(cell, title, subtitle, symbol, tint);
    if (row == CYRootRowUnlock || row == CYRootRowEscalate || row == CYRootRowDeescalate ||
        row == CYRootRowDiagnostics || row == CYRootRowCrash ||
        row == CYRootRowAppContainers || row == CYRootRowBundleContainers) {
        cell.accessoryView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
        ((UIImageView *)cell.accessoryView).tintColor = [CYLabDim() colorWithAlphaComponent:0.5];
        [((UIImageView *)cell.accessoryView) sizeToFit];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    CYRootRow row = (CYRootRow)[self.sections[(NSUInteger)indexPath.section][(NSUInteger)indexPath.row] integerValue];
    switch (row) {
        case CYRootRowUnlock:      [self unlockSandbox]; break;
        case CYRootRowEscalate:    [self tryEscalate]; break;
        case CYRootRowDeescalate:  [self deescalate]; break;
        case CYRootRowDiagnostics: [self openDirectory:@"/var/db/diagnostics"]; break;
        case CYRootRowCrash:       [self openDirectory:@"/var/mobile/Library/Logs/CrashReporter"]; break;
        case CYRootRowAppContainers: [self openDirectory:@"/var/mobile/Containers/Data/Application"]; break;
        case CYRootRowBundleContainers: [self openDirectory:@"/var/containers/Bundle/Application"]; break;
        default: break;
    }
}

@end
