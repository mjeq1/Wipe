//  Wipe.h - the two steps outside the target app: start the SpringBoard channel, clean files on disk.
#import <UIKit/UIKit.h>

int wipe_bootstrap(void);                     // 0 = SpringBoard call channel ready
NSString *wipe_clean_files(NSString *bundle); // delete the app's data containers and known leftovers; returns a report

@interface WipeViewController : UITableViewController
@end
