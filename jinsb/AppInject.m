//  AppInject.m - see AppInject.h. The minimal part of the engine's AppInject.m: the three app engines and the app list.
#import "AppInject.h"
#include <signal.h>
#import "Bridge.h"
#import "Kernel.h"
#import "Script.h"
#include <mach-o/fat.h>
#include <mach-o/loader.h>
#include <objc/message.h>
#include <unistd.h>

extern void app_log(const char *line);
@implementation TargetApp
@end

// ---------------- the engines ----------------
#define ENGINE(n) \
    extern void ae##n##_inject_set_target(NSString *, NSString *, NSString *, int); extern int ae##n##_inject_bootstrap(void), ae##n##_inject_app_channel(void), ae##n##_rl_start(void), ae##n##_g_rl_ready, ae##n##_g_inj_armed; \
    extern NSString *ae##n##_script_eval(NSString *); extern int ae##n##_inj_target_alive(void);
ENGINE(1) ENGINE(2) ENGINE(3)
typedef struct {
    void (*set_target)(NSString *, NSString *, NSString *, int); int (*bootstrap)(void), (*channel)(void), (*start)(void), *ready, *armed;
    NSString *(*eval)(NSString *); int (*alive)(void);
    __unsafe_unretained NSString *bundle; int used;
} engine;
#define E(n) { ae##n##_inject_set_target, ae##n##_inject_bootstrap, ae##n##_inject_app_channel, ae##n##_rl_start, &ae##n##_g_rl_ready, &ae##n##_g_inj_armed, ae##n##_script_eval, ae##n##_inj_target_alive, nil, 0 }
static engine gE[] = { E(1), E(2), E(3) };
enum { NE = sizeof gE / sizeof *gE };
static engine *gNow; static BOOL gBusy;
static engine *engine_of(NSString *bundle) { for (int i = 0; i < NE; i++) if (gE[i].bundle && *gE[i].ready && [gE[i].bundle isEqualToString:bundle] && gE[i].alive()) return &gE[i]; return NULL; }

// ---------------- what SpringBoard knows about the apps ----------------
@interface NSObject (AppInjectRemote)
+ (id)defaultWorkspace; - (NSArray *)allInstalledApplications; + (id)applicationProxyForIdentifier:(NSString *)i;
- (NSString *)applicationIdentifier; - (NSString *)localizedName; - (NSString *)bundleExecutable; - (NSURL *)bundleURL; - (NSURL *)dataContainerURL; - (NSString *)applicationType;
+ (id)sharedInstance; - (id)applicationWithBundleIdentifier:(NSString *)i; - (id)processState; - (int)pid;
- (BOOL)launchApplicationWithIdentifier:(NSString *)i suspended:(BOOL)s;
@end
static TargetApp *describe(id proxy) {
    NSString *bundle = [proxy applicationIdentifier], *exe = [proxy bundleExecutable]; if (!bundle.length || !exe.length) return nil;
    TargetApp *a = [TargetApp new]; a.bundle = bundle; a.executable = exe; a.name = [proxy localizedName] ?: bundle; return a;
}
static void locations(TargetApp *a) {       // the two paths, asked for only when they are needed
    id proxy = [(id)rl_getClass("LSApplicationProxy") applicationProxyForIdentifier:a.bundle];
    NSString *(^path)(id) = ^NSString *(id url) { NSString *p = url ? ((NSString *(*)(id, SEL))objc_msgSend)(url, @selector(path)) : nil; return p.length && ![p hasPrefix:@"/private"] ? [@"/private" stringByAppendingString:p] : p; };
    a.path = path([proxy bundleURL]); a.container = path([proxy dataContainerURL]);
}
NSArray<TargetApp *> *app_list(void) {
    if (!g_rl_ready) return @[]; NSMutableArray *out = [NSMutableArray array];
    @try { for (id p in [[(id)rl_getClass("LSApplicationWorkspace") defaultWorkspace] allInstalledApplications]) {
            if (![[p applicationType] isEqualToString:@"User"]) continue;
            TargetApp *a = describe(p); if (a && ![a.bundle isEqualToString:NSBundle.mainBundle.bundleIdentifier]) [out addObject:a]; }
    } @catch (id e) { rl_log(@"[APPS] list of apps: %@", e); }
    return [out sortedArrayUsingComparator:^NSComparisonResult(TargetApp *x, TargetApp *y) { return [x.name localizedCaseInsensitiveCompare:y.name]; }];
}
static int pid_of(NSString *bundle) {
    @try { id state = [[[(id)rl_getClass("SBApplicationController") sharedInstance] applicationWithBundleIdentifier:bundle] processState]; return state ? [state pid] : 0; } @catch (id e) { return 0; }
}
int app_pid(NSString *bundle) { return pid_of(bundle); }
static void open_app(NSString *bundle, BOOL behind) {
    @try { [(id)[(id)rl_getClass("UIApplication") sharedApplication] launchApplicationWithIdentifier:bundle suspended:behind]; } @catch (id e) { rl_log(@"[APPS] opening %@: %@", bundle, e); }
}
static int is_arm64e(NSString *file) {      // apps from the App Store are arm64: their pointers carry no signatures
    NSFileHandle *h = [NSFileHandle fileHandleForReadingAtPath:file]; NSData *d = [h readDataUpToLength:4096 error:nil]; if (d.length < 32) return 0;
    const struct mach_header_64 *m = d.bytes; if (m->magic == MH_MAGIC_64) return (m->cpusubtype & ~CPU_SUBTYPE_MASK) == CPU_SUBTYPE_ARM64E;
    const struct fat_header *f = d.bytes; if (OSSwapBigToHostInt32(f->magic) != FAT_MAGIC) return 0;
    const struct fat_arch *a = (const void *)(f + 1); for (uint32_t i = 0; i < OSSwapBigToHostInt32(f->nfat_arch) && i < 8; i++)
        if (OSSwapBigToHostInt32(a[i].cputype) == CPU_TYPE_ARM64 && (OSSwapBigToHostInt32(a[i].cpusubtype) & ~CPU_SUBTYPE_MASK) == CPU_SUBTYPE_ARM64E) return 1;
    return 0;
}

// ---------------- entering an app ----------------
static void kernel_part(void) { int r = gNow->bootstrap(); app_log(r == 2 ? "[APPS] the app's threads are prepared" : "[APPS] the app could not be prepared"); }
static NSString *enter(NSString *bundle) {
    if (!g_rl_ready) return @"Tap Initialize first.";
    engine *ex = engine_of(bundle);
    if (ex) { gNow = ex; open_app(bundle, NO); return nil; }
    engine *e = NULL; for (int i = 0; i < NE && !e; i++) if (!gE[i].used) e = &gE[i];
    if (!e) return @"This run has used all 3 app slots. Close and open Wipe again.";
    TargetApp *a = nil; @try { a = describe([(id)rl_getClass("LSApplicationProxy") applicationProxyForIdentifier:bundle]); if (a) locations(a); } @catch (id x) { rl_log(@"[APPS] %@: %@", bundle, x); }
    if (!a.path.length) return @"This app is not installed.";
    if (!a.container.length) return @"Apps that come with iOS are not supported.";
    if (!pid_of(bundle)) {          // it has to run, asleep behind this app
        rl_log(@"[APPS] starting %@ in the background", a.name); open_app(bundle, YES);
        for (int i = 0; i < 40 && !pid_of(bundle); i++) usleep(250000);
        if (!pid_of(bundle)) return @"The app could not be started. Open it once, come back and try again.";
        sleep(4);
    }
    int e64 = is_arm64e([a.path stringByAppendingPathComponent:a.executable]);
    rl_log(@"[APPS] entering %@ (%@, pid %d, %s)", a.name, bundle, pid_of(bundle), e64 ? "arm64e" : "arm64");
    e->used = 1; gNow = e; e->bundle = CFBridgingRelease(CFRetain((__bridge CFTypeRef)[bundle copy])); static NSMutableArray *kept; if (!kept) kept = [NSMutableArray array]; [kept addObject:e->bundle];
    e->set_target(a.executable, bundle, a.container, e64); *e->armed = 0;
    // The app stands still while its threads are looked at: a thread that ends in that time leaves freed memory behind, and
    // reading that is a kernel panic.
    int pid = pid_of(bundle); if (!pid || (int)rl_c("kill", 2, (uint64_t)pid, (uint64_t)SIGSTOP)) { e->used = 0; e->bundle = nil; return @"The app could not be prepared. Close it, open it again and try once more."; }
    usleep(300000); kernel_run(kernel_part);
    if ((int)rl_c("kill", 2, (uint64_t)pid, (uint64_t)SIGCONT)) rl_log(@"[APPS] %@ could not be woken again: close it", a.name);
    if (!*e->armed) { e->used = 0; e->bundle = nil; return @"The app could not be prepared. Close it, open it again and try once more."; }
    open_app(bundle, NO);           // its threads run again and one of them calls in
    if (e->channel() || e->start()) return @"No connection to the app. Close the app and try again.";
    rl_log(@"[APPS] === engine runs in %@ ===", a.name); return nil;
}
void app_inject(NSString *bundle, void (^done)(NSString *)) {
    if (gBusy) { if (done) done(@"Another app is being prepared right now."); return; } gBusy = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ @autoreleasepool {
        NSString *error = enter(bundle); if (error) rl_log(@"[APPS] %@: %@", bundle, error);
        dispatch_async(dispatch_get_main_queue(), ^{ gBusy = NO; if (done) done(error); }); } });
}
NSString *app_eval(NSString *code) { return gNow && *gNow->ready ? gNow->eval(code) : @"no app entered"; }
