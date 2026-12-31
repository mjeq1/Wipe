//  AppInject.h - the app engines (AppInject.m): list of installed apps, entering one app, eval in it.
#import <UIKit/UIKit.h>

@interface TargetApp : NSObject
@property (nonatomic, copy) NSString *bundle, *name, *executable, *path, *container;
@end

NSArray<TargetApp *> *app_list(void);                                  // installed user apps, by name (asks SpringBoard; empty before Initialize)
void app_inject(NSString *bundle, void (^done)(NSString *error));       // done on the main queue; nil error = the engine runs in the app
NSString *app_eval(NSString *code);                                    // runs script_eval in the app entered last
int app_pid(NSString *bundle);                                         // current pid of the app (0 = not running)
