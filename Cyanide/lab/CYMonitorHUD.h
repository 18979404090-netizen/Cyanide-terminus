//
//  CYMonitorHUD.h
//  Cyanide
//
//  系统监视浮窗 — an in-app always-on-top window showing CPU, memory, process
//  count, battery level and battery temperature.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CYMonitorHUD : NSObject

+ (instancetype)sharedHUD;

@property (nonatomic, readonly, getter=isEnabled) BOOL enabled;
- (void)setEnabled:(BOOL)enabled;

/// Re-creates the floating window when the HUD was left enabled at last launch.
- (void)restoreIfEnabled;

/// Snapshot dictionary: cpu (0-100), memUsed, memTotal (bytes), procs,
/// battery (0-100, -1 unknown), tempC (degrees, -1 unknown), thermal (string),
/// uptime (seconds).
+ (NSDictionary<NSString *, id> *)statsSnapshot;

/// One-line summary, e.g. "CPU 12% · 1.2/4.0 GB · 98 proc · 34.2°C · 82%".
+ (NSString *)summaryLine;

@end

NS_ASSUME_NONNULL_END
