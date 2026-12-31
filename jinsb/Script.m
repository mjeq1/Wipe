//  Script.m - see Script.h.
//
//  In the engine that runs inside a target app (RL_APP_ENGINE), script_eval deletes the app's Keychain items
//  and its NSUbiquitousKeyValueStore keys with remote calls (Bridge.h), so every deletion runs inside the app
//  with the app's own identity and entitlements. Nothing else is done here.
#import "Script.h"
#import "Bridge.h"
#ifdef RL_APP_ENGINE
#import <Security/Security.h>
#import <dispatch/dispatch.h>
#endif

void script_start_all(void) {
}

BOOL script_start(NSString *identifier) {
    (void)identifier;
    return NO;
}

void script_set_active(NSString *identifier, BOOL active) {
    (void)identifier;
    (void)active;
}

BOOL script_is_running(NSString *identifier) {
    (void)identifier;
    return NO;
}

#ifdef RL_APP_ENGINE
static NSString *wipe_status(int32_t st) {
    if (st == errSecSuccess) return @"ok";
    if (st == errSecItemNotFound) return @"none";
    return [NSString stringWithFormat:@"error %d", st];
}

// The Keychain access groups the app is entitled to: its own and any shared ones.
static NSArray<NSString *> *wipe_keychain_groups(void) {
    rl_c("dlopen", 2, rl_cstr("/System/Library/Frameworks/Security.framework/Security"), 2ull);
    NSMutableArray *groups = [NSMutableArray array];
    uint64_t task = rl_c("SecTaskCreateFromSelf", 1, 0ull);
    if (task) {
        NSMutableArray *owned = [NSMutableArray array];
        uint64_t name = rl_export(@"keychain-access-groups", owned);
        uint64_t arr = name ? rl_c("SecTaskCopyValueForEntitlement", 3, task, name, 0ull) : 0;
        rl_release_owned(owned);
        if (arr) {
            id obj = rl_import(arr, 0, 1);
            if ([obj isKindOfClass:NSArray.class]) for (id g in (NSArray *)obj)
                if ([g isKindOfClass:NSString.class] && [g length]) [groups addObject:g];
        }
        rl_c("CFRelease", 1, task);
    }
    if (!groups.count) {
        uint64_t task2 = rl_c("SecTaskCreateFromSelf", 1, 0ull);
        if (task2) {
            NSMutableArray *owned = [NSMutableArray array];
            uint64_t name = rl_export(@"application-identifier", owned);
            uint64_t val = name ? rl_c("SecTaskCopyValueForEntitlement", 3, task2, name, 0ull) : 0;
            rl_release_owned(owned);
            if (val) {
                id obj = rl_import(val, 0, 1);
                if ([obj isKindOfClass:NSString.class] && [(NSString *)obj length]) [groups addObject:obj];
            }
            rl_c("CFRelease", 1, task2);
        }
    }
    return groups;
}

static NSString *wipe_keychain(void) {
    NSArray<NSString *> *groups = wipe_keychain_groups();
    NSArray *classes = @[ @[ @"generic", (__bridge id)kSecClassGenericPassword ],
                          @[ @"internet", (__bridge id)kSecClassInternetPassword ],
                          @[ @"certificate", (__bridge id)kSecClassCertificate ],
                          @[ @"key", (__bridge id)kSecClassKey ],
                          @[ @"identity", (__bridge id)kSecClassIdentity ] ];
    NSMutableString *errors = [NSMutableString string];
    unsigned long ok = 0, empty = 0, errorsN = 0, queries = 0;
    for (int gi = -1; gi < (int)groups.count; gi++) {
        NSString *group = gi < 0 ? nil : groups[gi];
        for (NSArray *pair in classes) {
            for (int sync = 0; sync < 2; sync++) {
                NSMutableDictionary *q = [NSMutableDictionary dictionaryWithCapacity:3];
                q[(__bridge NSString *)kSecClass] = pair[1];
                if (group) q[(__bridge NSString *)kSecAttrAccessGroup] = group;
                q[(__bridge NSString *)kSecAttrSynchronizable] = sync ? @YES : @NO;
                NSMutableArray *owned = [NSMutableArray array];
                uint64_t rq = rl_export(q, owned);
                int32_t st = errSecParam;
                if (rq) st = (int32_t)rl_c("SecItemDelete", 1, rq);
                rl_release_owned(owned);
                queries++;
                if (st == errSecSuccess) ok++;
                else if (st == errSecItemNotFound) empty++;
                else { errorsN++; if (errorsN <= 4) [errors appendFormat:@"%@ %@;", pair[0], wipe_status(st)]; }
            }
        }
    }
    NSMutableString *out = [NSMutableString stringWithFormat:@"Keychain: %lu of %lu queries removed items, %lu empty, %lu errors", ok, queries, empty, errorsN];
    if (groups.count) [out appendFormat:@" (%lu group(s))", (unsigned long)groups.count];
    if (errors.length) [out appendFormat:@" [%@]", errors];
    return out;
}

static NSString *wipe_icloud(void) {
    uint64_t cls = rl_class("NSUbiquitousKeyValueStore");
    uint64_t store = cls ? rl_m_retained(cls, "defaultStore", 0) : 0;
    if (!store) return @"iCloud key-value store: unavailable";
    uint64_t dict = rl_m_retained(store, "dictionaryRepresentation", 0);
    uint64_t rkeys = dict ? rl_m_retained(dict, "allKeys", 0) : 0;
    NSArray *keys = rkeys ? rl_import(rkeys, 0, 0) : nil;
    if (rkeys) rl_release_later(rkeys);
    if (dict) rl_release_later(dict);
    unsigned long removed = 0, failed = 0;
    if ([keys isKindOfClass:NSArray.class]) for (id k in keys) {
        if (![k isKindOfClass:NSString.class] || ![k length]) continue;
        NSMutableArray *owned = [NSMutableArray array];
        uint64_t rk = rl_export(k, owned);
        if (rk) { rl_m(store, "removeObjectForKey:", 1, rk); removed++; } else failed++;
        rl_release_owned(owned);
    }
    if (removed) rl_m(store, "synchronize", 0);
    rl_release_later(store);
    return [NSString stringWithFormat:@"iCloud key-value: %lu key(s) removed, %lu failed", removed, failed];
}

static NSString *wipe_target(void) {
    return [NSString stringWithFormat:@"%@. %@.", wipe_keychain(), wipe_icloud()];
}
#endif

NSString *script_eval(NSString *code) {
    (void)code;
#ifdef RL_APP_ENGINE
    if (!g_rl_ready) return @"no app entered";
    __block NSString *report = nil;
    dispatch_block_t run = ^{
        @autoreleasepool {
            @try { report = wipe_target(); }
            @catch (id e) { report = [NSString stringWithFormat:@"Wipe error: %@", e]; }
        }
    };
    if (rl_on_tweak_thread()) run(); else dispatch_sync(rl_tweak_queue(), run);
    if (!report) report = @"Wipe error: no report";
    rl_log(@"[WIPE] %@", report);
    return report;
#else
    return @"no script engine";
#endif
}
