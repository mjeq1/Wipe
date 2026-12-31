//  AppDelegate.m

#import "AppDelegate.h"
#include <dispatch/dispatch.h>
#include <signal.h>
#include <stdlib.h>

@interface AppDelegate ()

@end
@implementation AppDelegate


// Hooks point at this app: without it SpringBoard would crash at the next hooked call, so they are removed first.
- (void)applicationWillTerminate:(UIApplication *)application { extern int g_rl_ready; extern void rl_hooks_remove_all(void); if (g_rl_ready) rl_hooks_remove_all(); }

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    signal(SIGTERM, SIG_IGN); static dispatch_source_t term; term = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGTERM, 0, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
    dispatch_source_set_event_handler(term, ^{ extern int g_rl_ready; extern void rl_hooks_remove_all(void); if (g_rl_ready) rl_hooks_remove_all(); exit(0); }); dispatch_resume(term);
    return YES;
}


#pragma mark - UISceneSession lifecycle


- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)connectingSceneSession options:(UISceneConnectionOptions *)options {
    return [[UISceneConfiguration alloc] initWithName:@"Default Configuration" sessionRole:connectingSceneSession.role];
}


@end
