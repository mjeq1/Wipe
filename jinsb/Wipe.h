//  Wipe.h - steps outside the target app: start the SpringBoard channel, clean files on disk, delete the app.
#import <UIKit/UIKit.h>

int wipe_bootstrap(void);                        // 0 = SpringBoard call channel ready
NSString *wipe_clean_files(NSString *bundle);    // delete containers, shared groups, caches and leftovers; returns a report
NSString *wipe_uninstall_app(NSString *bundle);  // ask SpringBoard to delete the app; returns a report
void wipe_bring_to_front(void);                  // ask SpringBoard to show Wipe again after the target app is closed

@interface WipeViewController : UITableViewController
@end
