//
//  CYKernelLogViewController.h
//  Cyanide
//
//  内核日志查看器 — reads the kernel message buffer (kern.msgbuf) through the
//  sysctl interface. Falls back to a Terminus sandbox token and reports
//  honestly when the platform refuses the read.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CYKernelLogViewController : UIViewController
@end

NS_ASSUME_NONNULL_END
