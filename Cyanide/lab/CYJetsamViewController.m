//
//  CYJetsamViewController.m
//  Cyanide
//

#import "CYJetsamViewController.h"
#import "CYLabTheme.h"
#import "../Localization/CyanideLanguage.h"
#include <errno.h>
#include <string.h>
#include <unistd.h>
#include <sys/syscall.h>

// XNU bsd/sys/kern_memorystatus.h
#define CY_MEMSTATUS_CMD_GET_MEMLIMIT_PROPERTIES   8
#define CY_MEMSTATUS_CMD_SET_JETSAM_HIGH_WATER_MARK 5
#define CY_MEMSTATUS_CMD_SET_JETSAM_TASK_LIMIT     6

typedef struct {
    int32_t  memlimit_active;
    uint32_t memlimit_active_attr;
    int32_t  memlimit_inactive;
    uint32_t memlimit_inactive_attr;
} CYMemlimitProps;

static int cy_memorystatus_control(uint32_t command, int32_t pid, uint32_t flags,
                                   void *buffer, size_t buffersize)
{
    return (int)syscall(SYS_memorystatus_control, command, pid, flags, buffer, buffersize);
}

@interface CYJetsamViewController ()
@property (nonatomic, strong) UITextField *limitField;
@property (nonatomic, strong) UITextView *outputView;
@property (nonatomic, strong) UILabel *statusLabel;
@end

@implementation CYJetsamViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = CyanideLocalized(@"Jetsam");
    self.view.backgroundColor = CYLabBG();

    UILabel *explain = CYLabMakeLabel(
        CyanideLocalized(@"memorystatus_control 是 XNU 的 jetsam 接口：给进程设内存上限、提升 jetsam 优先级可以降低被后台杀掉的概率。它要求 root 或 com.apple.private.memorystatus —— 在 SPTM 设备上拿不到 root 时，调用会返回 EPERM，下面会如实显示 errno。"),
        12.0, UIFontWeightRegular, CYLabDim());
    explain.numberOfLines = 0;

    UILabel *limitTitle = CYLabMakeLabel(CyanideLocalized(@"Per-process memory limit (MB)"), 14.0, UIFontWeightSemibold, CYLabText());

    self.limitField = [[UITextField alloc] init];
    self.limitField.text = @"2048";
    self.limitField.textColor = CYLabText();
    self.limitField.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    self.limitField.layer.cornerRadius = 10.0;
    self.limitField.layer.borderColor = CYLabStroke().CGColor;
    self.limitField.layer.borderWidth = 1.0;
    self.limitField.font = CYLabMonoFont(14.0);
    self.limitField.keyboardType = UIKeyboardTypeNumberPad;
    self.limitField.translatesAutoresizingMaskIntoConstraints = NO;
    [self.limitField.heightAnchor constraintEqualToConstant:40].active = YES;

    UIButton *applyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [applyButton setTitle:CyanideLocalized(@"Apply Limit") forState:UIControlStateNormal];
    [applyButton setTitleColor:CYLabBG() forState:UIControlStateNormal];
    applyButton.titleLabel.font = CYLabFont(14.0, UIFontWeightBold);
    applyButton.backgroundColor = CYLabAccent();
    applyButton.layer.cornerRadius = 10.0;
    applyButton.translatesAutoresizingMaskIntoConstraints = NO;
    [applyButton.heightAnchor constraintEqualToConstant:40].active = YES;
    [applyButton addTarget:self action:@selector(applyLimit) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[self.limitField, applyButton]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8.0;

    UIButton *query = [UIButton buttonWithType:UIButtonTypeSystem];
    [query setTitle:CyanideLocalized(@"Read current memlimit properties") forState:UIControlStateNormal];
    [query setTitleColor:CYLabAccent() forState:UIControlStateNormal];
    query.titleLabel.font = CYLabFont(14.0, UIFontWeightSemibold);
    query.backgroundColor = [CYLabAccent() colorWithAlphaComponent:0.12];
    query.layer.cornerRadius = 10.0;
    query.translatesAutoresizingMaskIntoConstraints = NO;
    [query.heightAnchor constraintEqualToConstant:40].active = YES;
    [query addTarget:self action:@selector(queryProps) forControlEvents:UIControlEventTouchUpInside];

    self.statusLabel = CYLabMakeLabel(@"", 12.0, UIFontWeightMedium, CYLabDim());
    self.statusLabel.numberOfLines = 0;

    self.outputView = [[UITextView alloc] initWithFrame:CGRectZero];
    self.outputView.translatesAutoresizingMaskIntoConstraints = NO;
    self.outputView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.04];
    self.outputView.layer.cornerRadius = 14.0;
    self.outputView.layer.borderColor = CYLabStroke().CGColor;
    self.outputView.layer.borderWidth = 1.0;
    self.outputView.editable = NO;
    self.outputView.selectable = YES;
    self.outputView.textContainerInset = UIEdgeInsetsMake(10, 8, 12, 8);
    self.outputView.attributedText = CYLabMonoString(@"", CYLabText(), 12.0);

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[explain, limitTitle, row, query, self.statusLabel, self.outputView]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:14],
        [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [stack.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-12],
    ]];
}

- (void)appendLine:(NSString *)line
{
    NSString *current = self.outputView.text ?: @"";
    self.outputView.text = [current stringByAppendingFormat:@"%@\n", line];
}

- (void)applyLimit
{
    [self.view endEditing:YES];
    long long mb = self.limitField.text.longLongValue;
    if (mb <= 0) {
        self.statusLabel.text = CyanideLocalized(@"请输入 MB 数（> 0）");
        return;
    }
    if (mb > INT32_MAX) mb = INT32_MAX;
    errno = 0;
    // XNU feeds args->flags straight into the high-water mark, in MB.
    int rc = cy_memorystatus_control(CY_MEMSTATUS_CMD_SET_JETSAM_TASK_LIMIT, getpid(), (uint32_t)mb, NULL, 0);
    int err = errno;
    self.statusLabel.text = [NSString stringWithFormat:
        @"SET_JETSAM_TASK_LIMIT(%lld MB): rc=%d errno=%d (%s)", mb, rc, err, strerror(err)];
    [self appendLine:self.statusLabel.text];
}

- (void)queryProps
{
    [self.view endEditing:YES];
    CYMemlimitProps props;
    memset(&props, 0, sizeof(props));
    errno = 0;
    int rc = cy_memorystatus_control(CY_MEMSTATUS_CMD_GET_MEMLIMIT_PROPERTIES, getpid(), 0, &props, sizeof(props));
    int err = errno;
    self.statusLabel.text = [NSString stringWithFormat:
        @"GET_MEMLIMIT_PROPERTIES: rc=%d errno=%d (%s)", rc, err, strerror(err)];
    if (rc == 0) {
        [self appendLine:[NSString stringWithFormat:
            @"active=%d MB (attr=0x%x)  inactive=%d MB (attr=0x%x)",
            props.memlimit_active, props.memlimit_active_attr,
            props.memlimit_inactive, props.memlimit_inactive_attr]];
    } else {
        [self appendLine:self.statusLabel.text];
    }
}

@end
