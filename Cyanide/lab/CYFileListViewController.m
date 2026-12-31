//
//  CYFileListViewController.m
//  Cyanide
//

#import "CYFileListViewController.h"
#import "CYLabTheme.h"
#import "../SettingsViewController.h"
#import "../LogTextView.h"

@interface CYFileListViewController ()
@property (nonatomic, copy) NSString *dirPath;
@property (nonatomic, strong) NSArray<NSDictionary *> *entries;
@property (nonatomic, copy, nullable) NSString *errorText;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) BOOL loaded;
@property (nonatomic, assign) BOOL incomplete;
@end

@implementation CYFileListViewController

- (instancetype)initWithPath:(NSString *)path
{
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _dirPath = [path copy];
        _entries = @[];
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = self.dirPath.lastPathComponent.length ? self.dirPath.lastPathComponent : self.dirPath;
    CYLabStyleTableView(self.tableView);
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 56.0;

    UIRefreshControl *refresh = [[UIRefreshControl alloc] init];
    [refresh addTarget:self action:@selector(reloadEntries) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = refresh;

    [self reloadEntries];
}

- (void)reloadEntries
{
    if (self.loading) return;
    self.loading = YES;

    if (!settings_root_browser_available()) {
        __weak typeof(self) weakSelf = self;
        settings_ensure_root_browser_async(self, ^(BOOL ready) {
            typeof(self) me = weakSelf;
            if (!me) return;
            me.loading = NO;
            if (ready) {
                [me reloadEntries];
            } else {
                [me finishWithEntries:@[] error:@"沙盒令牌不可用 — 先在上一页点「解锁沙盒令牌」"];
                [me.refreshControl endRefreshing];
            }
        });
        return;
    }

    NSString *path = self.dirPath;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL incomplete = NO;
        NSString *error = nil;
        NSArray<NSDictionary *> *raw = settings_root_list_directory(path, &incomplete, &error);
        NSArray<NSDictionary *> *sorted = [raw sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            BOOL da = [a[@"isDirectory"] boolValue];
            BOOL db = [b[@"isDirectory"] boolValue];
            if (da != db) return da ? NSOrderedAscending : NSOrderedDescending;
            return [(a[@"name"] ?: @"") localizedStandardCompare:(b[@"name"] ?: @"")];
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) me = weakSelf;
            if (!me) return;
            me.loading = NO;
            [me finishWithEntries:sorted error:(sorted.count == 0 ? error : nil)];
            me.incomplete = incomplete;
            [me.refreshControl endRefreshing];
        });
    });
}

- (void)finishWithEntries:(NSArray<NSDictionary *> *)entries error:(nullable NSString *)error
{
    self.entries = entries ?: @[];
    self.errorText = error;
    self.loaded = YES;
    [self.tableView reloadData];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return self.entries.count ?: 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section
{
    if (self.errorText.length) return self.errorText;
    if (!self.loaded) return @"读取中…";
    if (self.entries.count == 0) return @"空目录";
    return [NSString stringWithFormat:@"%lu 项 · %@", (unsigned long)self.entries.count, self.dirPath];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *cellID = @"CYFileListCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cellID];
    }
    if (self.entries.count == 0) {
        CYLabConfigureCell(cell, self.errorText.length ? @"无法读取" : @"…",
                           self.errorText ?: @"", @"exclamationmark.triangle.fill", CYLabWarn());
        cell.accessoryView = nil;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    NSDictionary *entry = self.entries[(NSUInteger)indexPath.row];
    NSString *name = entry[@"name"] ?: @"?";
    BOOL isDir = [entry[@"isDirectory"] boolValue];
    long long size = [entry[@"size"] longLongValue];
    NSDate *mtime = [NSDate dateWithTimeIntervalSince1970:[entry[@"mtime"] doubleValue]];

    NSMutableString *sub = [NSMutableString string];
    if (isDir) {
        [sub appendString:@"文件夹"];
    } else {
        [sub appendString:[NSByteCountFormatter stringFromByteCount:size countStyle:NSByteCountFormatterCountStyleFile]];
    }
    if (mtime.timeIntervalSince1970 > 0) {
        [sub appendFormat:@" · %@", [NSDateFormatter localizedStringFromDate:mtime dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle]];
    }
    if (entry[@"statFailed"]) [sub appendString:@" · stat 失败"];

    CYLabConfigureCell(cell, name, sub,
                       isDir ? @"folder.fill" : @"doc.text.fill",
                       isDir ? CYLabAccent() : CYLabDim());
    cell.accessoryView = isDir ? [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]] : nil;
    ((UIImageView *)cell.accessoryView).tintColor = [CYLabDim() colorWithAlphaComponent:0.5];
    [((UIImageView *)cell.accessoryView) sizeToFit];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.entries.count == 0) return;
    NSDictionary *entry = self.entries[(NSUInteger)indexPath.row];
    NSString *name = entry[@"name"] ?: @"";
    NSString *child = [self.dirPath stringByAppendingPathComponent:name];
    if ([entry[@"isDirectory"] boolValue]) {
        CYFileListViewController *next = [[CYFileListViewController alloc] initWithPath:child];
        [self.navigationController pushViewController:next animated:YES];
    } else {
        CYFilePreviewViewController *preview = [[CYFilePreviewViewController alloc] initWithPath:child];
        [self.navigationController pushViewController:preview animated:YES];
    }
}

@end

#pragma mark - Preview

@interface CYFilePreviewViewController ()
@property (nonatomic, copy) NSString *filePath;
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation CYFilePreviewViewController

- (instancetype)initWithPath:(NSString *)path
{
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _filePath = [path copy];
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = self.filePath.lastPathComponent;
    self.view.backgroundColor = CYLabBG();

    self.textView = [[UITextView alloc] initWithFrame:CGRectZero];
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    self.textView.backgroundColor = [UIColor clearColor];
    self.textView.editable = NO;
    self.textView.selectable = YES;
    self.textView.textContainerInset = UIEdgeInsetsMake(14, 12, 24, 12);
    self.textView.alwaysBounceVertical = YES;
    [self.view addSubview:self.textView];

    [NSLayoutConstraint activateConstraints:@[
        [self.textView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.textView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.textView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.textView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.color = CYLabAccent();
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.spinner];
    [NSLayoutConstraint activateConstraints:@[
        [self.spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
    ]];
    [self.spinner startAnimating];

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction
                                                      target:self
                                                      action:@selector(shareTapped)];
    [self load];
}

- (void)shareTapped
{
    if (self.textView.text.length == 0) return;
    UIActivityViewController *av = [[UIActivityViewController alloc]
        initWithActivityItems:@[self.textView.text ?: @""] applicationActivities:nil];
    av.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:av animated:YES completion:nil];
}

static NSString *CYHexDump(NSData *data, NSUInteger maxBytes)
{
    const uint8_t *bytes = data.bytes;
    NSUInteger len = MIN(data.length, maxBytes);
    NSMutableString *out = [NSMutableString stringWithCapacity:len * 4];
    for (NSUInteger i = 0; i < len; i += 16) {
        [out appendFormat:@"%08lx  ", (unsigned long)i];
        for (NSUInteger j = 0; j < 16; ++j) {
            if (i + j < len) [out appendFormat:@"%02x ", bytes[i + j]];
            else [out appendString:@"   "];
        }
        [out appendString:@" "];
        for (NSUInteger j = 0; j < 16 && i + j < len; ++j) {
            uint8_t c = bytes[i + j];
            [out appendFormat:@"%c", (c >= 0x20 && c < 0x7f) ? c : '.'];
        }
        [out appendString:@"\n"];
    }
    return out;
}

- (void)load
{
    NSString *path = self.filePath;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL truncated = NO;
        NSString *error = nil;
        NSData *data = settings_root_read_file(path, 256 * 1024, &truncated, &error);
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) me = weakSelf;
            if (!me) return;
            [me.spinner stopAnimating];
            if (!data) {
                me.textView.attributedText = CYLabMonoString(
                    [NSString stringWithFormat:@"读取失败：%@", error ?: @"unknown"], CYLabBad(), 13.0);
                return;
            }

            NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            BOOL looksBinary = NO;
            if (!text) {
                looksBinary = YES;
            } else {
                NSUInteger check = MIN(data.length, (NSUInteger)512);
                NSUInteger bad = 0;
                const uint8_t *b = data.bytes;
                for (NSUInteger i = 0; i < check; ++i) {
                    if (b[i] == 0) { bad++; }
                }
                if (check > 0 && bad > 0) looksBinary = YES;
            }

            NSString *body = looksBinary ? CYHexDump(data, 4096) : text;
            if (truncated) {
                body = [body stringByAppendingString:@"\n\n…（已截断，只显示前 256 KB）"];
            }
            if (looksBinary) {
                body = [@"（二进制，显示前 4 KB）\n" stringByAppendingString:body];
            }
            me.textView.attributedText = CYLabMonoString(body, CYLabText(), 12.0);
        });
    });
}

@end
