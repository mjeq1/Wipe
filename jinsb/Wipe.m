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

// ---------------- SpringBoard helpers ----------------
@interface NSObject (WipeRemote)
+ (id)defaultWorkspace;
+ (id)applicationProxyForIdentifier:(NSString *)bundle;
- (NSString *)applicationIdentifier;
- (id)entitlements;
- (id)groupIdentifiers;
- (BOOL)uninstallApplication:(NSString *)bundle withOptions:(NSDictionary *)options;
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

static NSArray<NSString *> *wipe_app_groups(NSString *bundle) {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    @try {
        id proxy = [(id)rl_getClass("LSApplicationProxy") applicationProxyForIdentifier:bundle];
        if (!proxy) return out;
        id ents = [proxy entitlements];
        if ([ents isKindOfClass:NSDictionary.class]) {
            id g = ((NSDictionary *)ents)[@"com.apple.security.application-groups"];
            if ([g isKindOfClass:NSArray.class]) for (id x in (NSArray *)g)
                if ([x isKindOfClass:NSString.class] && [x length] && ![out containsObject:x]) [out addObject:x];
        }
        id ids = [proxy groupIdentifiers];
        if ([ids isKindOfClass:NSArray.class]) for (id x in (NSArray *)ids)
            if ([x isKindOfClass:NSString.class] && [x length] && ![out containsObject:x]) [out addObject:x];
    } @catch (id e) {
        app_log("[WIPE] could not read App Group ids");
    }
    return out;
}

static BOOL wipe_app_exists(NSString *bundle) {
    @try {
        id proxy = [(id)rl_getClass("LSApplicationProxy") applicationProxyForIdentifier:bundle];
        if (!proxy) return NO;
        NSString *ident = [proxy applicationIdentifier];
        return ident.length > 0;
    } @catch (id e) {
        return YES;
    }
}

NSString *wipe_uninstall_app(NSString *bundle) {
    if (!bundle.length) return @"App: no bundle id.";
    BOOL requested = NO;
    @try {
        id ws = [(id)rl_getClass("LSApplicationWorkspace") defaultWorkspace];
        if (ws) requested = [ws uninstallApplication:bundle withOptions:@{ @"LSApplicationQuitWhenFinished": @YES }];
    } @catch (id e) {
        rl_log(@"[WIPE] deleting %@ failed: %@", bundle, e);
        return @"App: could NOT be deleted automatically. Delete it by hand to reset its permissions and notifications.";
    }
    if (!requested) return @"App: could NOT be deleted automatically. Delete it by hand to reset its permissions and notifications.";
    for (int i = 0; i < 20; i++) {
        usleep(250000);
        if (!wipe_app_exists(bundle)) return @"App: deleted automatically. Install it again to get a fresh copy.";
    }
    return @"App: automatic deletion was requested. Check the Home Screen; if the app is still there, delete it by hand.";
}

// ---------------- files ----------------
static NSString *const kWipeMeta = @".com.apple.mobile_container_manager.metadata.plist";

static NSString *wipe_container_ident(NSString *dir) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:[dir stringByAppendingPathComponent:kWipeMeta]];
    id ident = d[@"MCMMetadataIdentifier"];
    return [ident isKindOfClass:NSString.class] ? ident : nil;
}

static BOOL wipe_container_is_for(NSString *dir, NSString *bundle) {
    NSString *ident = wipe_container_ident(dir);
    if (!ident) return NO;
    if ([ident isEqualToString:bundle]) return YES;
    return [ident hasPrefix:[bundle stringByAppendingString:@"."]];      // extensions that belong to the app
}

// Remove every entry of a directory that matches one of the app's identifiers; keep the metadata file.
static void wipe_empty_container(NSString *dir, unsigned long *removed, unsigned long *failed, NSString **firstError) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *e = nil;
    NSArray *items = [fm contentsOfDirectoryAtPath:dir error:&e];
    if (!items) { (*failed)++; if (!*firstError) *firstError = e.localizedDescription; return; }
    for (NSString *it in items) {
        if ([it isEqualToString:kWipeMeta]) continue;
        if ([fm removeItemAtPath:[dir stringByAppendingPathComponent:it] error:&e]) (*removed)++;
        else { (*failed)++; if (!*firstError) *firstError = e.localizedDescription; }
    }
}

// Remove entries named after the app (or its extensions) inside a system directory.
static void wipe_remove_named(NSString *root, NSSet<NSString *> *names, NSString *suffix,
                              unsigned long *removed, unsigned long *failed, NSString **firstError) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *e = nil;
    NSArray *items = [fm contentsOfDirectoryAtPath:root error:&e];
    if (!items) return;
    for (NSString *it in items) {
        NSString *base = it;
        if (suffix.length) {
            if (![it hasSuffix:suffix]) continue;
            base = [it substringToIndex:it.length - suffix.length];
        }
        if (![names containsObject:base]) continue;
        NSString *p = [root stringByAppendingPathComponent:it];
        if ([fm removeItemAtPath:p error:&e]) (*removed)++;
        else { (*failed)++; if (!*firstError) *firstError = e.localizedDescription; }
    }
}

static unsigned long wipe_remove_plist_entries(NSString *path, NSString *bundle) {
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data.length) return 0;
    NSError *err = nil;
    id plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListMutableContainersAndLeaves format:NULL error:&err];
    if (![plist isKindOfClass:NSDictionary.class]) return 0;
    if (![plist respondsToSelector:@selector(removeObjectForKey:)]) return 0;
    NSMutableDictionary *d = (NSMutableDictionary *)plist;
    NSMutableArray *victims = [NSMutableArray array];
    for (id k in d.allKeys) {
        if (![k isKindOfClass:NSString.class]) continue;
        NSString *ks = k;
        if ([ks isEqualToString:bundle] || [ks hasPrefix:[bundle stringByAppendingString:@"."]] || [ks hasPrefix:[bundle stringByAppendingString:@":"]]) [victims addObject:k];
    }
    if (!victims.count) return 0;
    for (id k in victims) [d removeObjectForKey:k];
    NSData *out = [NSPropertyListSerialization dataWithPropertyList:d format:NSPropertyListBinaryFormat_v1_0 options:0 error:&err];
    if (!out) return 0;
    return [out writeToFile:path atomically:YES] ? victims.count : 0;
}

static NSString *wipe_clean_notifications(NSString *bundle) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *dir = @"/private/var/mobile/Library/BulletinBoard";
    NSArray *files = [fm contentsOfDirectoryAtPath:dir error:nil];
    if (!files) return @"Notifications: no access";
    unsigned long entries = 0, changed = 0;
    for (NSString *f in files) {
        if (![f hasSuffix:@".plist"]) continue;
        unsigned long n = wipe_remove_plist_entries([dir stringByAppendingPathComponent:f], bundle);
        if (n) { entries += n; changed++; }
    }
    return [NSString stringWithFormat:@"Notifications: %lu entry(ies) removed from %lu file(s)", entries, changed];
}

NSString *wipe_clean_files(NSString *bundle) {
    if (!bundle.length) return @"Files: no bundle id";
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *e = nil;
    unsigned long removed = 0, failed = 0, containers = 0;
    NSString *firstError = nil;
    NSMutableSet<NSString *> *names = [NSMutableSet setWithObject:bundle];
    NSString *root = @"/private/var/mobile/Containers/Data/Application";
    NSArray *dirs = [fm contentsOfDirectoryAtPath:root error:&e];
    if (!dirs) return [NSString stringWithFormat:@"Files: cannot list app containers (%@)", e.localizedDescription ?: @"error"];
    for (NSString *u in dirs) {
        NSString *c = [root stringByAppendingPathComponent:u];
        if (!wipe_container_is_for(c, bundle)) continue;
        NSString *ident = wipe_container_ident(c);
        if (ident.length) [names addObject:ident];
        containers++;
        wipe_empty_container(c, &removed, &failed, &firstError);
        // keep the container usable until the app is deleted
        for (NSString *sub in @[ @"Documents", @"Library", @"Library/Caches", @"Library/Preferences", @"tmp" ])
            [fm createDirectoryAtPath:[c stringByAppendingPathComponent:sub] withIntermediateDirectories:YES attributes:nil error:nil];
    }
    // Shared App Group containers that belong to the app
    NSArray<NSString *> *groups = wipe_app_groups(bundle);
    unsigned long gContainers = 0, gRemoved = 0;
    if (groups.count) {
        NSString *groot = @"/private/var/mobile/Containers/Shared/AppGroup";
        NSArray *gdirs = [fm contentsOfDirectoryAtPath:groot error:&e];
        for (NSString *u in gdirs) {
            NSString *c = [groot stringByAppendingPathComponent:u];
            NSString *ident = wipe_container_ident(c);
            if (!ident) continue;
            BOOL match = NO;
            for (NSString *g in groups) {
                if ([ident isEqualToString:g] || [ident hasPrefix:[g stringByAppendingString:@"."]]) { match = YES; break; }
            }
            if (!match) continue;
            gContainers++;
            wipe_empty_container(c, &gRemoved, &failed, &firstError);
        }
    }
    // System caches, WebKit, cookies and saved state of the app and its extensions
    wipe_remove_named(@"/private/var/mobile/Library/Caches", names, nil, &removed, &failed, &firstError);
    wipe_remove_named(@"/private/var/mobile/Library/Caches/WebKit", names, nil, &removed, &failed, &firstError);
    wipe_remove_named(@"/private/var/mobile/Library/HTTPStorages", names, nil, &removed, &failed, &firstError);
    wipe_remove_named(@"/private/var/mobile/Library/SplashBoard/Snapshots", names, nil, &removed, &failed, &firstError);
    wipe_remove_named(@"/private/var/mobile/Library/WebKit", names, nil, &removed, &failed, &firstError);
    wipe_remove_named(@"/private/var/mobile/Library/WebKit/WebsiteData", names, nil, &removed, &failed, &firstError);
    wipe_remove_named(@"/private/var/mobile/Library/Cookies", names, nil, &removed, &failed, &firstError);
    wipe_remove_named(@"/private/var/mobile/Library/Preferences", names, @".plist", &removed, &failed, &firstError);
    wipe_remove_named(@"/private/var/mobile/Library/Saved Application State", names, @".savedState", &removed, &failed, &firstError);
    NSMutableString *out = [NSMutableString stringWithFormat:@"Files: %lu container(s), %lu item(s) removed", containers, removed];
    if (failed) [out appendFormat:@", %lu failed", failed];
    if (firstError) [out appendFormat:@" (%@)", firstError];
    [out appendFormat:@". App Groups: %lu container(s), %lu item(s) removed (%lu group(s))", gContainers, gRemoved, (unsigned long)groups.count];
    [out appendFormat:@". %@", wipe_clean_notifications(bundle)];
    return out;
}
