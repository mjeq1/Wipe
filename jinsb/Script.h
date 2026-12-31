//  Script.h - script entry points of the injection engines (Script.m).
//
//  Wipe has no script tweaks. In an app engine (RL_APP_ENGINE) script_eval runs the wipe inside the target
//  app and returns a short report. The SpringBoard engine and the Wipe app itself have nothing to run.
#import <Foundation/Foundation.h>

void script_start_all(void);                                // called when the bridge is ready (nothing to start here)
BOOL script_start(NSString *identifier);                    // no script tweaks
void script_set_active(NSString *identifier, BOOL active);  // no script tweaks
BOOL script_is_running(NSString *identifier);               // NO
NSString *script_eval(NSString *code);                      // app engine: wipe the target app; otherwise a message
