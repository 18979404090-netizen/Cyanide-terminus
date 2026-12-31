//
//  CYFileListViewController.h
//  Cyanide
//
//  Minimal read-only directory list backed by the same root browser helper
//  the File Browser uses (settings_root_list_directory / _read_file).
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CYFileListViewController : UITableViewController
- (instancetype)initWithPath:(NSString *)path;

/// Optional note shown under the title (e.g. "unified log 目录").
@property (nonatomic, copy, nullable) NSString *note;
@end

/// Simple text/hex preview for one file.
@interface CYFilePreviewViewController : UIViewController
- (instancetype)initWithPath:(NSString *)path;
@end

NS_ASSUME_NONNULL_END
