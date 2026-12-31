//
//  CYKernelMemoryViewController.m
//  Cyanide
//

#import "CYKernelMemoryViewController.h"
#import "CYLabTheme.h"
#import "../Localization/CyanideLanguage.h"
#import "../LogTextView.h"
#import "../kexploit/krw.h"
#import "../kexploit/kexploit_opa334.h"
#import "../kexploit/terminus_backend.h"
#include <stdlib.h>
#include <string.h>
#include <errno.h>

@interface CYKernelMemoryViewController ()
@property (nonatomic, strong) UITextField *addressField;
@property (nonatomic, strong) UITextField *writeField;
@property (nonatomic, strong) UITextView *outputView;
@property (nonatomic, strong) UILabel *hintLabel;
@property (nonatomic, assign) uint64_t address;
@end

@implementation CYKernelMemoryViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = CyanideLocalized(@"Kernel Memory");
    self.view.backgroundColor = CYLabBG();

    CGFloat pad = 16.0;

    self.addressField = [self fieldWithPlaceholder:@"0xfffffff00700c000"];
    self.addressField.keyboardType = UIKeyboardTypeASCIICapable;
    self.addressField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.addressField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.addressField.font = CYLabMonoFont(14.0);

    UIButton *readButton = [self buttonWithTitle:CyanideLocalized(@"Read") action:@selector(readTapped)];
    readButton.accessibilityIdentifier = @"read";

    UIStackView *addrRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.addressField, readButton]];
    addrRow.axis = UILayoutConstraintAxisHorizontal;
    addrRow.spacing = 8.0;
    addrRow.translatesAutoresizingMaskIntoConstraints = NO;

    UIButton *baseButton = [self chipWithTitle:@"kernel base" action:@selector(fillKernelBase)];
    UIButton *allprocButton = [self chipWithTitle:@"allproc" action:@selector(fillAllproc)];
    UIButton *jumpButton = [self chipWithTitle:CyanideLocalized(@"Jump") action:@selector(jumpToAddress)];
    UIStackView *chips = [[UIStackView alloc] initWithArrangedSubviews:@[baseButton, allprocButton, jumpButton]];
    chips.axis = UILayoutConstraintAxisHorizontal;
    chips.spacing = 8.0;
    chips.distribution = UIStackViewDistributionFillEqually;
    chips.translatesAutoresizingMaskIntoConstraints = NO;

    self.hintLabel = CYLabMakeLabel(@"", 12.0, UIFontWeightMedium, CYLabDim());
    self.hintLabel.numberOfLines = 0;

    self.outputView = [[UITextView alloc] initWithFrame:CGRectZero];
    self.outputView.translatesAutoresizingMaskIntoConstraints = NO;
    self.outputView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.04];
    self.outputView.layer.cornerRadius = 14.0;
    self.outputView.layer.borderColor = CYLabStroke().CGColor;
    self.outputView.layer.borderWidth = 1.0;
    self.outputView.editable = NO;
    self.outputView.selectable = YES;
    self.outputView.textContainerInset = UIEdgeInsetsMake(10, 8, 12, 8);
    self.outputView.attributedText = CYLabMonoString(@"输入一个内核地址，然后点 Read。\n（默认 64 字节 hex dump）", CYLabDim(), 12.0);

    self.writeField = [self fieldWithPlaceholder:@"写入字节（hex，例如 4142 43）"];
    self.writeField.font = CYLabMonoFont(13.0);
    self.writeField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.writeField.autocorrectionType = UITextAutocorrectionTypeNo;
    UIButton *writeButton = [self buttonWithTitle:CyanideLocalized(@"Write") action:@selector(writeTapped)];
    UIStackView *writeRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.writeField, writeButton]];
    writeRow.axis = UILayoutConstraintAxisHorizontal;
    writeRow.spacing = 8.0;
    writeRow.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[addrRow, chips, self.hintLabel, self.outputView, writeRow]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12],
        [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:pad],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-pad],
        [stack.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-12],
        [self.outputView.heightAnchor constraintGreaterThanOrEqualToConstant:200],
    ]];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissKeyboard)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardFrameWillChange:)
                                                 name:UIKeyboardWillChangeFrameNotification
                                               object:nil];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

// Lift the stack above the keyboard so the write field stays visible.
- (void)keyboardFrameWillChange:(NSNotification *)note
{
    CGRect end = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect local = [self.view convertRect:end fromView:nil];
    CGFloat overlap = MAX(0.0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(local));
    UIEdgeInsets insets = self.additionalSafeAreaInsets;
    insets.bottom = overlap;
    self.additionalSafeAreaInsets = insets;
}

- (UITextField *)fieldWithPlaceholder:(NSString *)placeholder
{
    UITextField *field = [[UITextField alloc] init];
    field.placeholder = placeholder;
    field.textColor = CYLabText();
    field.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    field.layer.cornerRadius = 10.0;
    field.layer.borderColor = CYLabStroke().CGColor;
    field.layer.borderWidth = 1.0;
    field.font = CYLabMonoFont(13.0);
    field.translatesAutoresizingMaskIntoConstraints = NO;
    [field.heightAnchor constraintEqualToConstant:40].active = YES;
    UIView *inset = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 40)];
    field.leftView = inset;
    field.leftViewMode = UITextFieldViewModeAlways;
    return field;
}

- (UIButton *)buttonWithTitle:(NSString *)title action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:CYLabBG() forState:UIControlStateNormal];
    button.titleLabel.font = CYLabFont(14.0, UIFontWeightBold);
    button.backgroundColor = CYLabAccent();
    button.layer.cornerRadius = 10.0;
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button.widthAnchor constraintGreaterThanOrEqualToConstant:72].active = YES;
    [button.heightAnchor constraintEqualToConstant:40].active = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIButton *)chipWithTitle:(NSString *)title action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:CYLabAccent() forState:UIControlStateNormal];
    button.titleLabel.font = CYLabFont(12.0, UIFontWeightSemibold);
    button.backgroundColor = [CYLabAccent() colorWithAlphaComponent:0.12];
    button.layer.cornerRadius = 9.0;
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button.heightAnchor constraintEqualToConstant:32].active = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)dismissKeyboard
{
    [self.view endEditing:YES];
}

- (nullable NSString *)parseAddress
{
    NSString *raw = [self.addressField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (raw.length == 0) return nil;
    const char *s = raw.UTF8String;
    char *end = NULL;
    errno = 0;
    unsigned long long value = strtoull(s, &end, 16);
    if (errno != 0 || end == s || *end != '\0') return nil;
    self.address = (uint64_t)value;
    return [NSString stringWithFormat:@"0x%016llx", value];
}

- (void)fillKernelBase
{
    uint64_t base = terminus_backend_kernel_base();
    self.addressField.text = [NSString stringWithFormat:@"0x%llx", (unsigned long long)base];
    [self jumpToAddress];
}

- (void)fillAllproc
{
    uint64_t allproc = terminus_backend_allproc();
    self.addressField.text = [NSString stringWithFormat:@"0x%llx", (unsigned long long)allproc];
    [self jumpToAddress];
}

- (void)jumpToAddress
{
    if (![self parseAddress]) {
        self.hintLabel.text = CyanideLocalized(@"地址格式不对 — 需要十六进制，例如 0xfffffff00700c000");
        return;
    }
    [self readTapped];
}

- (void)readTapped
{
    [self dismissKeyboard];
    if (![self parseAddress]) {
        self.hintLabel.text = CyanideLocalized(@"地址格式不对 — 需要十六进制，例如 0xfffffff00700c000");
        return;
    }
    if (!kexploit_krw_ready()) {
        self.hintLabel.text = CyanideLocalized(@"KRW 未就绪 — 先回首页运行一次 Terminus 越狱");
        return;
    }
    uint64_t addr = self.address;
    if (!is_kaddr_valid(addr)) {
        self.hintLabel.text = [NSString stringWithFormat:@"0x%llx 看起来不是内核地址", (unsigned long long)addr];
        return;
    }

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        uint8_t *buf = calloc(64, sizeof(uint8_t));
        if (!buf) return;
        kreadbuf(addr, buf, 64);
        NSMutableString *dump = [NSMutableString string];
        for (int i = 0; i < 64; i += 16) {
            [dump appendFormat:@"%016llx  ", (unsigned long long)(addr + (uint64_t)i)];
            for (int j = 0; j < 16; ++j) [dump appendFormat:@"%02x ", buf[i + j]];
            [dump appendString:@" "];
            for (int j = 0; j < 16; ++j) {
                uint8_t c = buf[i + j];
                [dump appendFormat:@"%c", (c >= 0x20 && c < 0x7f) ? c : '.'];
            }
            [dump appendString:@"\n"];
        }
        BOOL ready = kexploit_krw_ready();
        free(buf);
        NSString *text = [dump copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) me = weakSelf;
            if (!me) return;
            me.outputView.attributedText = CYLabMonoString(text, CYLabText(), 12.0);
            me.hintLabel.text = [NSString stringWithFormat:@"0x%016llx · 64 字节 · krw %@",
                (unsigned long long)addr, ready ? @"ready" : @"lost"];
        });
    });
}

- (void)writeTapped
{
    [self dismissKeyboard];
    if (![self parseAddress]) {
        self.hintLabel.text = CyanideLocalized(@"地址格式不对 — 需要十六进制");
        return;
    }
    NSString *hex = [self.writeField.text stringByReplacingOccurrencesOfString:@" " withString:@""];
    hex = [hex stringByReplacingOccurrencesOfString:@"0x" withString:@""];
    if (hex.length == 0 || (hex.length % 2) != 0) {
        self.hintLabel.text = CyanideLocalized(@"写入字节需要偶数个 hex 字符");
        return;
    }
    NSMutableData *data = [NSMutableData data];
    for (NSUInteger i = 0; i + 1 < hex.length; i += 2) {
        NSString *pair = [hex substringWithRange:NSMakeRange(i, 2)];
        unsigned int byte = 0;
        if (![[NSScanner scannerWithString:pair] scanHexInt:&byte]) {
            self.hintLabel.text = CyanideLocalized(@"hex 解析失败");
            return;
        }
        uint8_t b = (uint8_t)byte;
        [data appendBytes:&b length:1];
    }

    uint64_t addr = self.address;
    if (!is_kaddr_valid(addr)) {
        self.hintLabel.text = [NSString stringWithFormat:@"0x%llx 看起来不是内核地址", (unsigned long long)addr];
        return;
    }

    __weak typeof(self) weakSelf = self;
    UIAlertController *ac = [UIAlertController
        alertControllerWithTitle:CyanideLocalized(@"Write kernel memory?")
                         message:[NSString stringWithFormat:
                             @"把 %lu 字节写到 0x%016llx。写错内核地址可能直接 panic。",
                             (unsigned long)data.length, (unsigned long long)addr]
                  preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:CyanideLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:CyanideLocalized(@"Write") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        typeof(self) me = weakSelf;
        if (!me) return;
        if (!kexploit_krw_ready()) {
            me.hintLabel.text = CyanideLocalized(@"KRW 未就绪");
            return;
        }
        NSData *bytes = [data copy];
        uint64_t a = addr;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            kwritebuf(a, bytes.bytes, bytes.length);
            dispatch_async(dispatch_get_main_queue(), ^{
                me.hintLabel.text = [NSString stringWithFormat:@"已写入 %lu 字节 → 0x%016llx",
                    (unsigned long)bytes.length, (unsigned long long)a];
                [me readTapped];
            });
        });
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end
