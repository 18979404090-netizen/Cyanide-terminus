//
//  CYLabTheme.h
//  Cyanide
//
//  "Aurora" — palette and small drawing helpers shared by the Lab screens
//  (v10 UI refresh). Pure UIKit; no dependencies on the rest of the app.
//

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

NS_ASSUME_NONNULL_BEGIN

// 0xRRGGBB + alpha
UIColor *CYLabColor(uint32_t rgb, CGFloat alpha);

UIColor *CYLabBG(void);        // #070A14
UIColor *CYLabBG2(void);       // #0E1324
UIColor *CYLabCard(void);      // white 6 %
UIColor *CYLabCardHi(void);    // white 10 %
UIColor *CYLabStroke(void);    // white 10 %
UIColor *CYLabAccent(void);    // #5EE1FF
UIColor *CYLabAccent2(void);   // #9B8CFF
UIColor *CYLabText(void);      // #EAF0FF
UIColor *CYLabDim(void);       // text 55 %
UIColor *CYLabGood(void);      // #5BF08E
UIColor *CYLabWarn(void);      // #FFD166
UIColor *CYLabBad(void);       // #FF6B7A

UIFont *CYLabFont(CGFloat size, UIFontWeight weight);
UIFont *CYLabMonoFont(CGFloat size);

// Full-screen gradient used by the home screen and the Lab pages.
CAGradientLayer *CYLabMakeBackdrop(UIView *view);

UILabel *CYLabMakeLabel(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color);
NSAttributedString *CYLabMonoString(NSString *text, UIColor *color, CGFloat size);

// Applies the shared list styling to a table view (dark bg, no separators,
// inset-grouped cards).
void CYLabStyleTableView(UITableView *tableView);

// Populates a cell with the shared card look.
void CYLabConfigureCell(UITableViewCell *cell, NSString *title, NSString *subtitle,
                        NSString *symbol, UIColor *tint);

// A small pill label (e.g. "KRW READY").
UILabel *CYLabMakePill(NSString *text, UIColor *tint);

NS_ASSUME_NONNULL_END
