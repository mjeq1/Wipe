//  Wipe.h - the two steps outside the target app: start the SpringBoard channel, clean files on disk.
#import <UIKit/UIKit.h>

int wipe_bootstrap(void);                     // 0 = SpringBoard call channel ready
NSString *wipe_clean_files(NSString *bundle); // delete the app's data containers and known leftovers; returns a report
void wipe_bring_to_front(void);                // ask SpringBoard to show Wipe again after the target app is closed

@interface WipeViewController : UITableViewController
@end
