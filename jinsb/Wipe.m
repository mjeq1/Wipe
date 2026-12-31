//  Wipe.m - see Wipe.h.
#import "Wipe.h"
#import "Bridge.h"
#import "Inject.h"
#import "Kernel.h"
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

// ---------------- log ----------------
void app_log(const char *line) {
    if (!line) return;
    static int fd = -2; static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
    pthread_mutex_lock(&lock);
    if (fd == -2) {
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        NSString *p = [docs stringByAppendingPathComponent:@"wipe_log.txt"];
        [[NSFileManager defaultManager] removeItemAtPath:p error:nil];
        fd = open(p.fileSystemRepresentation, O_WRONLY | O_CREAT | O_APPEND, 0644);
    }
    if (fd >= 0) { dprintf(fd, "%s\n", line); fsync(fd); }
    pthread_mutex_unlock(&lock);
    NSLog(@"[wipe] %s", line);
}

// ---------------- SpringBoard channel ----------------
static void wipe_inject_hook(void) {
    int r = inject_bootstrap();
    app_log(r == 2 ? "[WIPE] SpringBoard threads armed" : r ? "[WIPE] bootstrap failed" : "[WIPE] SpringBoard channel ready");
}
int wipe_bootstrap(void) {
    static NSObject *lock; static dispatch_once_t once; dispatch_once(&once, ^{ lock = [NSObject new]; });
    @synchronized (lock) {
        if (g_rl_ready) return 0;
        app_log("[WIPE] starting SpringBoard channel");
        kernel_run(wipe_inject_hook);
        { extern int g_inj_armed, inject_target_phase2(void); if (g_inj_armed) inject_target_phase2(); }       // target mode (an ordinary app), see Inject.m
        if (!g_inj_ready) { app_log("[WIPE] bootstrap failed"); return -1; }
        if (rl_start()) { app_log("[WIPE] hooks could not start"); return -1; }
        rl_keepalive();
        app_log(g_rl_keepalive ? "[WIPE] ready (keep-alive held)" : "[WIPE] ready (no keep-alive: keep this app open)");
        return 0;
    }
}

// ---------------- back to Wipe ----------------
@interface NSObject (WipeLaunch)
+ (id)sharedApplication;
- (BOOL)launchApplicationWithIdentifier:(NSString *)identifier suspended:(BOOL)suspended;
@end

void wipe_bring_to_front(void) {
    NSString *me = NSBundle.mainBundle.bundleIdentifier;
    if (!me.length) return;
    @try {
        [(id)[(id)rl_getClass("UIApplication") sharedApplication] launchApplicationWithIdentifier:me suspended:NO];
        app_log("[WIPE] Wipe brought back to the foreground");
    } @catch (id e) {
        rl_log(@"[WIPE] could not bring Wipe back: %@", e);
    }
}

// ---------------- files ----------------
static NSString *const kWipeMeta = @".com.apple.mobile_container_manager.metadata.plist";

static BOOL wipe_container_is_for(NSString *dir, NSString *bundle) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:[dir stringByAppendingPathComponent:kWipeMeta]];
    NSString *ident = [d[@"MCMMetadataIdentifier"] isKindOfClass:NSString.class] ? d[@"MCMMetadataIdentifier"] : nil;
    if (!ident) return NO;
    if ([ident isEqualToString:bundle]) return YES;
    return [ident hasPrefix:[bundle stringByAppendingString:@"."]];      // extensions that belong to the app
}

NSString *wipe_clean_files(NSString *bundle) {
    if (!bundle.length) return @"Files: no bundle id";
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *e = nil;
    unsigned long removed = 0, failed = 0, containers = 0;
    NSString *firstError = nil;
    NSString *root = @"/private/var/mobile/Containers/Data/Application";
    NSArray *dirs = [fm contentsOfDirectoryAtPath:root error:&e];
    if (!dirs) return [NSString stringWithFormat:@"Files: cannot list app containers (%@)", e.localizedDescription ?: @"error"];
    for (NSString *u in dirs) {
        NSString *c = [root stringByAppendingPathComponent:u];
        if (!wipe_container_is_for(c, bundle)) continue;
        containers++;
        NSArray *items = [fm contentsOfDirectoryAtPath:c error:&e];
        if (!items) { failed++; if (!firstError) firstError = e.localizedDescription; continue; }
        for (NSString *it in items) {
            if ([it isEqualToString:kWipeMeta]) continue;
            if ([fm removeItemAtPath:[c stringByAppendingPathComponent:it] error:&e]) removed++;
            else { failed++; if (!firstError) firstError = e.localizedDescription; }
        }
        // keep the container usable until the app is deleted
        for (NSString *sub in @[ @"Documents", @"Library", @"Library/Caches", @"Library/Preferences", @"tmp" ])
            [fm createDirectoryAtPath:[c stringByAppendingPathComponent:sub] withIntermediateDirectories:YES attributes:nil error:nil];
    }
    NSArray *extra = @[ [@"/private/var/mobile/Library/Caches/" stringByAppendingString:bundle],
                        [@"/private/var/mobile/Library/Preferences/" stringByAppendingString:[bundle stringByAppendingString:@".plist"]],
                        [@"/private/var/mobile/Library/HTTPStorages/" stringByAppendingString:bundle],
                        [@"/private/var/mobile/Library/SplashBoard/Snapshots/" stringByAppendingString:bundle] ];
    for (NSString *p in extra) {
        if (![fm fileExistsAtPath:p]) continue;
        if ([fm removeItemAtPath:p error:&e]) removed++;
        else { failed++; if (!firstError) firstError = e.localizedDescription; }
    }
    NSMutableString *out = [NSMutableString stringWithFormat:@"Files: %lu container(s), %lu item(s) removed", containers, removed];
    if (failed) [out appendFormat:@", %lu failed", failed];
    if (firstError) [out appendFormat:@" (%@)", firstError];
    return out;
}
