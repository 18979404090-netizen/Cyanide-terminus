//
//  CYLabTheme.m
//  Cyanide
//

#import "CYLabTheme.h"

UIColor *CYLabColor(uint32_t rgb, CGFloat alpha)
{
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:alpha];
}

UIColor *CYLabBG(void)      { return CYLabColor(0x070A14, 1.0); }
UIColor *CYLabBG2(void)     { return CYLabColor(0x0E1324, 1.0); }
UIColor *CYLabCard(void)    { return [UIColor colorWithWhite:1.0 alpha:0.06]; }
UIColor *CYLabCardHi(void)  { return [UIColor colorWithWhite:1.0 alpha:0.10]; }
UIColor *CYLabStroke(void)  { return [UIColor colorWithWhite:1.0 alpha:0.10]; }
UIColor *CYLabAccent(void)  { return CYLabColor(0x5EE1FF, 1.0); }
UIColor *CYLabAccent2(void) { return CYLabColor(0x9B8CFF, 1.0); }
UIColor *CYLabText(void)    { return CYLabColor(0xEAF0FF, 1.0); }
UIColor *CYLabDim(void)     { return [CYLabColor(0xEAF0FF, 1.0) colorWithAlphaComponent:0.55]; }
UIColor *CYLabGood(void)    { return CYLabColor(0x5BF08E, 1.0); }
UIColor *CYLabWarn(void)    { return CYLabColor(0xFFD166, 1.0); }
UIColor *CYLabBad(void)     { return CYLabColor(0xFF6B7A, 1.0); }

UIFont *CYLabFont(CGFloat size, UIFontWeight weight)
{
    return [UIFont systemFontOfSize:size weight:weight];
}

UIFont *CYLabMonoFont(CGFloat size)
{
    UIFont *font = [UIFont monospacedSystemFontOfSize:size weight:UIFontWeightRegular];
    return font ?: [UIFont systemFontOfSize:size];
}

CAGradientLayer *CYLabMakeBackdrop(UIView *view)
{
    CAGradientLayer *layer = [CAGradientLayer layer];
    layer.colors = @[
        (id)CYLabColor(0x0B1022, 1.0).CGColor,
        (id)CYLabColor(0x141B3C, 1.0).CGColor,
        (id)CYLabColor(0x080C18, 1.0).CGColor,
    ];
    layer.locations = @[@0.0, @0.45, @1.0];
    layer.startPoint = CGPointMake(0.0, 0.0);
    layer.endPoint = CGPointMake(1.0, 1.0);
    [view.layer insertSublayer:layer atIndex:0];
    return layer;
}

UILabel *CYLabMakeLabel(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color)
{
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = CYLabFont(size, weight);
    label.textColor = color;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    return label;
}

NSAttributedString *CYLabMonoString(NSString *text, UIColor *color, CGFloat size)
{
    if (!text) text = @"";
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.lineSpacing = 1.5;
    style.lineBreakMode = NSLineBreakByCharWrapping;
    return [[NSAttributedString alloc] initWithString:text attributes:@{
        NSFontAttributeName: CYLabMonoFont(size),
        NSForegroundColorAttributeName: color ?: CYLabText(),
        NSParagraphStyleAttributeName: style,
    }];
}

void CYLabStyleTableView(UITableView *tableView)
{
    tableView.backgroundColor = CYLabBG();
    tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    if (@available(iOS 13.0, *)) {
        tableView.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }
    tableView.sectionHeaderTopPadding = 14.0;
}

void CYLabConfigureCell(UITableViewCell *cell, NSString *title, NSString *subtitle,
                        NSString *symbol, UIColor *tint)
{
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = title;
    content.textProperties.font = CYLabFont(16.0, UIFontWeightSemibold);
    content.textProperties.color = CYLabText();
    content.textProperties.numberOfLines = 1;
    if (subtitle.length > 0) {
        content.secondaryText = subtitle;
        content.secondaryTextProperties.font = CYLabFont(12.0, UIFontWeightRegular);
        content.secondaryTextProperties.color = CYLabDim();
        content.secondaryTextProperties.numberOfLines = 0;
    } else {
        content.secondaryText = nil;
    }
    if (symbol.length > 0) {
        UIImageSymbolConfiguration *cfg =
            [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightMedium];
        content.image = [UIImage systemImageNamed:symbol withConfiguration:cfg];
        content.imageProperties.tintColor = tint ?: CYLabAccent();
        content.imageToTextPadding = 14.0;
    } else {
        content.image = nil;
    }
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(12.0, 16.0, 12.0, 16.0);
    cell.contentConfiguration = content;

    UIBackgroundConfiguration *bg = [UIBackgroundConfiguration listGroupedCellConfiguration];
    bg.backgroundColor = CYLabCard();
    bg.cornerRadius = 14.0;
    bg.strokeColor = CYLabStroke();
    bg.strokeWidth = 1.0;
    cell.backgroundConfiguration = bg;

    cell.backgroundColor = [UIColor clearColor];
    cell.accessoryView = nil;
}

UILabel *CYLabMakePill(NSString *text, UIColor *tint)
{
    UILabel *label = [[UILabel alloc] init];
    label.text = [NSString stringWithFormat:@"  %@  ", text ?: @""];
    label.font = CYLabFont(11.0, UIFontWeightBold);
    label.textColor = tint ?: CYLabAccent();
    label.backgroundColor = [(tint ?: CYLabAccent()) colorWithAlphaComponent:0.16];
    label.layer.cornerRadius = 11.0;
    label.layer.masksToBounds = YES;
    label.textAlignment = NSTextAlignmentCenter;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [label setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return label;
}
