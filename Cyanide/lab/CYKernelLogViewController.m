//
//  CYKernelLogViewController.m
//  Cyanide
//

#import "CYKernelLogViewController.h"
#import "CYLabTheme.h"
#import "../Localization/CyanideLanguage.h"
#import "../kexploit/terminus_sbx.h"
#import "../LogTextView.h"
#include <sys/sysctl.h>
#include <errno.h>
#include <string.h>
#include <stdlib.h>

@interface CYKernelLogViewController ()
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, assign) BOOL loading;
@end

@implementation CYKernelLogViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = CyanideLocalized(@"Kernel Log");
    self.view.backgroundColor = CYLabBG();

    self.statusLabel = CYLabMakeLabel(@"", 12.0, UIFontWeightMedium, CYLabDim());
    self.statusLabel.numberOfLines = 0;

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.color = CYLabAccent();
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;

    self.textView = [[UITextView alloc] initWithFrame:CGRectZero];
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    self.textView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.04];
    self.textView.layer.cornerRadius = 14.0;
    self.textView.layer.borderColor = CYLabStroke().CGColor;
    self.textView.layer.borderWidth = 1.0;
    self.textView.editable = NO;
    self.textView.selectable = YES;
    self.textView.textContainerInset = UIEdgeInsetsMake(12, 10, 16, 10);
    [self.view addSubview:self.statusLabel];
    [self.view addSubview:self.spinner];
    [self.view addSubview:self.textView];

    UIBarButtonItem *refresh = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(reloadLog)];
    self.navigationItem.rightBarButtonItem = refresh;

    [NSLayoutConstraint activateConstraints:@[
        [self.statusLabel.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18],

        [self.spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],

        [self.textView.topAnchor constraintEqualToAnchor:self.statusLabel.bottomAnchor constant:8],
        [self.textView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:14],
        [self.textView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-14],
        [self.textView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10],
    ]];

    [self reloadLog];
}

static NSData *CYReadKernelBufferByName(const char *name, int *errOut)
{
    size_t len = 0;
    if (sysctlbyname(name, NULL, &len, NULL, 0) != 0) {
        if (errOut) *errOut = errno;
        return nil;
    }
    if (len == 0) {
        if (errOut) *errOut = ENOENT;
        return nil;
    }
    if (len > (8u << 20)) len = (8u << 20);
    void *buf = malloc(len + 1);
    if (!buf) return nil;
    size_t got = len;
    if (sysctlbyname(name, buf, &got, NULL, 0) != 0) {
        if (errOut) *errOut = errno;
        free(buf);
        return nil;
    }
    NSData *data = [NSData dataWithBytes:buf length:got];
    free(buf);
    return data;
}

static NSString *CYStringFromKernelBuffer(NSData *data)
{
    if (data.length == 0) return @"";
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!text) {
        // Kernel buffers are NUL separated and 8-bit clean; decode lossily.
        NSMutableString *out = [NSMutableString stringWithCapacity:data.length];
        const uint8_t *b = data.bytes;
        NSUInteger len = data.length;
        for (NSUInteger i = 0; i < len; ++i) {
            uint8_t c = b[i];
            if (c == 0) { [out appendString:@"\n"]; continue; }
            if (c == '\n' || c == '\t' || (c >= 0x20 && c < 0x7f)) {
                [out appendFormat:@"%c", c];
            } else if (c >= 0x80) {
                [out appendString:@"."];
            }
        }
        text = out;
    }
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (void)reloadLog
{
    if (self.loading) return;
    self.loading = YES;
    [self.spinner startAnimating];
    self.statusLabel.text = CyanideLocalized(@"Reading kern.msgbuf…");

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        __block int lastErr = 0;
        NSData *data = CYReadKernelBufferByName("kern.msgbuf", &lastErr);
        if (!data) {
            // A sandbox token may be enough on builds that gate the sysctl.
            NSString *sbxError = nil;
            terminus_sbx_escape(&sbxError);
            data = CYReadKernelBufferByName("kern.msgbuf", &lastErr);
        }
        if (!data) {
            data = CYReadKernelBufferByName("kern.klog", &lastErr);
        }
        __block NSString *text = data ? CYStringFromKernelBuffer(data) : nil;

        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) me = weakSelf;
            if (!me) return;
            me.loading = NO;
            [me.spinner stopAnimating];
            if (!text) {
                me.statusLabel.text = [NSString stringWithFormat:
                    @"kern.msgbuf 读取失败（errno %d: %s）。iOS 27 的 SPTM 内核把 klog 做了访问限制；可以试试先到「沙盒令牌」页解锁。",
                    lastErr, strerror(lastErr)];
                me.textView.attributedText = CYLabMonoString(@"没有可显示的内核日志。", CYLabDim(), 13.0);
                return;
            }
            me.statusLabel.text = [NSString stringWithFormat:
                @"kern.msgbuf · %lu 字节 · 刷新可重新读取", (unsigned long)data.length];
            if (text.length == 0) text = @"（缓冲区为空）";
            me.textView.attributedText = CYLabMonoString(text, CYLabText(), 11.0);
            log_user("[LAB] kernel log read: %lu bytes\n", (unsigned long)data.length);
        });
    });
}

@end
