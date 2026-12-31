//  WipeUI.m - the only screen: select one or more installed apps; wipe and delete them.
#import "Wipe.h"
#import "AppInject.h"
#import "Bridge.h"
#include <signal.h>
#include <unistd.h>

@interface WipeViewController ()
@property (nonatomic, copy) NSArray<TargetApp *> *apps;
@property (nonatomic, strong) NSMutableSet<NSString *> *selected;
@property (nonatomic) BOOL busy;
@property (nonatomic, copy) NSString *status;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UIBarButtonItem *refreshItem;
@property (nonatomic, strong) UIBarButtonItem *wipeItem;
@property (nonatomic, copy) NSArray<TargetApp *> *queue;
@property (nonatomic, strong) NSMutableArray<NSString *> *summary;
@property (nonatomic) NSUInteger total;
@end

@implementation WipeViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _status = @"Tap Initialize to start.";
        _selected = [NSMutableSet set];
        _summary = [NSMutableArray array];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Wipe";
    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.hidesWhenStopped = YES;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:self.spinner];
    self.refreshItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refresh)];
    self.navigationItem.rightBarButtonItem = self.refreshItem;
    self.wipeItem = [[UIBarButtonItem alloc] initWithTitle:@"Wipe selected" style:UIBarButtonItemStyleDone target:self action:@selector(wipeSelected)];
    self.navigationController.toolbarHidden = NO;
    self.toolbarItems = @[
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],
        self.wipeItem,
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil]
    ];
    [self updateSelectionUI];
    [self refresh];
}

- (NSUInteger)selectedCount {
    NSUInteger n = 0;
    for (TargetApp *a in self.apps) if ([self.selected containsObject:a.bundle]) n++;
    return n;
}

- (void)updateSelectionUI {
    if (!self.wipeItem) return;
    NSUInteger n = [self selectedCount];
    self.wipeItem.title = n ? [NSString stringWithFormat:@"Wipe selected (%lu)", (unsigned long)n] : @"Wipe selected";
    self.wipeItem.enabled = !self.busy && g_rl_ready && n > 0;
}

- (void)setWorking:(BOOL)working status:(NSString *)status {
    self.busy = working;
    if (status) self.status = status;
    if (working) [self.spinner startAnimating]; else [self.spinner stopAnimating];
    self.refreshItem.enabled = !working;
    self.tableView.userInteractionEnabled = !working;
    [self updateSelectionUI];
    [self.tableView reloadData];
}

- (void)refresh {
    if (self.busy) return;
    if (!g_rl_ready) {
        self.apps = @[];
        [self.selected removeAllObjects];
        [self setWorking:NO status:@"Tap Initialize to start."];
        return;
    }
    [self setWorking:YES status:@"Loading apps..."];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<TargetApp *> *list = app_list();
        dispatch_async(dispatch_get_main_queue(), ^{
            self.apps = list;
            NSMutableSet<NSString *> *keep = [NSMutableSet set];
            for (TargetApp *a in list) if ([self.selected containsObject:a.bundle]) [keep addObject:a.bundle];
            self.selected = keep;
            [self setWorking:NO status:(list.count ? @"Tap apps to select them, then Wipe selected." : @"No apps found. Tap Refresh to try again.")];
        });
    });
}

- (void)initialize:(id)sender {
    if (self.busy) return;
    [self setWorking:YES status:@"Initializing... Keep Wipe in the foreground."];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        int r = wipe_bootstrap();
        dispatch_async(dispatch_get_main_queue(), ^{
            if (r != 0) {
                [self setWorking:NO status:@"Initialization failed. See Documents/wipe_log.txt and try again."];
                return;
            }
            [self setWorking:NO status:@"Ready."];
            [self refresh];
        });
    });
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 1; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (!g_rl_ready) return 1;
    return self.apps.count ?: 1;
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if (self.busy) return self.status;
    return g_rl_ready ? @"Installed apps" : @"Setup";
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return @"Select one or more apps, then tap Wipe selected. Wipe deletes the Keychain items (including shared access groups), iCloud key-value keys, app files, App Group data, WebKit data, notifications and caches, closes each app and tries to delete it automatically. Deleting an app resets its permissions too. Data on the developer's servers, iCloud Drive/CloudKit and App Store receipts are not removed. Up to 3 apps per launch of Wipe.";
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    if (!g_rl_ready) {
        c.textLabel.text = @"Initialize";
        c.detailTextLabel.text = self.busy ? @"Starting the call channel..." : @"Starts the SpringBoard call channel. Keep Wipe in the foreground.";
        c.textLabel.textColor = self.busy ? UIColor.secondaryLabelColor : self.view.tintColor;
        if (self.busy) {
            c.selectionStyle = UITableViewCellSelectionStyleNone;
            UIActivityIndicatorView *sp = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
            [sp startAnimating];
            c.accessoryView = sp;
        }
    } else if (!self.apps.count) {
        c.textLabel.text = self.busy ? @"Working..." : @"No apps";
        c.detailTextLabel.text = self.busy ? self.status : @"Tap Refresh to load the installed apps.";
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        if (self.busy) {
            UIActivityIndicatorView *sp = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
            [sp startAnimating];
            c.accessoryView = sp;
        }
    } else {
        TargetApp *a = self.apps[ip.row];
        c.textLabel.text = a.name;
        c.detailTextLabel.text = a.bundle;
        c.detailTextLabel.numberOfLines = 2;
        BOOL selected = [self.selected containsObject:a.bundle];
        c.accessoryType = self.busy ? UITableViewCellAccessoryNone : (selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone);
        c.selectionStyle = self.busy ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleDefault;
    }
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (self.busy) return;
    if (!g_rl_ready) { [self initialize:nil]; return; }
    if (!self.apps.count) { [self refresh]; return; }
    TargetApp *a = self.apps[ip.row];
    if ([self.selected containsObject:a.bundle]) [self.selected removeObject:a.bundle];
    else [self.selected addObject:a.bundle];
    [self updateSelectionUI];
    [tv reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
}

- (void)wipeSelected {
    if (self.busy || !g_rl_ready) return;
    NSMutableArray<TargetApp *> *picked = [NSMutableArray array];
    for (TargetApp *a in self.apps) if ([self.selected containsObject:a.bundle]) [picked addObject:a];
    if (!picked.count) return;
    NSArray<NSString *> *names = [picked valueForKey:@"name"];
    NSString *message = [NSString stringWithFormat:@"This deletes the Keychain items, iCloud key-value keys, app files, App Group data, WebKit data, notifications and caches of: %@. Wipe then closes each app and tries to delete it automatically. It cannot be undone.", [names componentsJoinedByString:@", "]];
    if (picked.count > 3) message = [message stringByAppendingString:@" This launch can wipe at most 3 apps; the rest will need a new launch of Wipe."];
    UIAlertController *al = [UIAlertController alertControllerWithTitle:(picked.count == 1 ? [NSString stringWithFormat:@"Wipe %@?", names.firstObject] : [NSString stringWithFormat:@"Wipe %lu apps?", (unsigned long)picked.count]) message:message preferredStyle:UIAlertControllerStyleAlert];
    [al addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [al addAction:[UIAlertAction actionWithTitle:@"Wipe" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [self startWipe:picked]; }]];
    [self presentViewController:al animated:YES completion:nil];
}

- (void)startWipe:(NSArray<TargetApp *> *)apps {
    if (self.busy || !apps.count) return;
    self.queue = apps;
    self.total = apps.count;
    self.summary = [NSMutableArray array];
    [self setWorking:YES status:[NSString stringWithFormat:@"Preparing %@ (1 of %lu)...", apps[0].name, (unsigned long)apps.count]];
    [self processNext];
}

- (void)processNext {
    if (!self.queue.count) { [self finishWipe]; return; }
    TargetApp *a = self.queue.firstObject;
    NSMutableArray<TargetApp *> *rest = [self.queue mutableCopy];
    [rest removeObjectAtIndex:0];
    self.queue = rest;
    NSUInteger idx = self.total - self.queue.count;
    [self setWorking:YES status:[NSString stringWithFormat:@"Preparing %@ (%lu of %lu)...", a.name, (unsigned long)idx, (unsigned long)self.total]];
    app_inject(a.bundle, ^(NSString *error) {
        if (error) {
            [self.summary addObject:[NSString stringWithFormat:@"%@: not wiped (%@)", a.name, error]];
            [self processNext];
            return;
        }
        [self setWorking:YES status:[NSString stringWithFormat:@"Wiping %@ (%lu of %lu)...", a.name, (unsigned long)idx, (unsigned long)self.total]];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSString *report = app_eval(@"wipeAppData");
            int pid = app_pid(a.bundle);
            if (pid > 0) rl_c("kill", 2, (uint64_t)pid, (uint64_t)SIGKILL);
            wipe_bring_to_front();
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!self.busy) return;
                self.status = [NSString stringWithFormat:@"Cleaning %@ (%lu of %lu)...", a.name, (unsigned long)idx, (unsigned long)self.total];
                [self.tableView reloadData];
            });
            usleep(300000);
            for (int i = 0; i < 30 && pid > 0 && kill(pid, 0) == 0; i++) usleep(100000);
            NSString *files = wipe_clean_files(a.bundle);
            NSString *deleted = wipe_uninstall_app(a.bundle);
            NSString *full = [NSString stringWithFormat:@"%@\n%@\n%@", report ?: @"No report from the app.", files ?: @"Files: not cleaned.", deleted ?: @"App: not removed automatically."];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self.selected removeObject:a.bundle];
                [self.summary addObject:[NSString stringWithFormat:@"%@\n%@", a.name, full]];
                [self processNext];
            });
        });
    });
}

- (void)finishWipe {
    NSString *body = self.summary.count ? [self.summary componentsJoinedByString:@"\n\n"] : @"Nothing to report.";
    NSString *text = [NSString stringWithFormat:@"%@\n\nApps deleted automatically: install them again to get a fresh copy. Apps not deleted automatically: remove them by hand (Remove App > Delete App), then install them again.", body];
    [self setWorking:NO status:@"Done."];
    [self showMessage:[NSString stringWithFormat:@"Wipe finished (%lu app(s))", (unsigned long)self.total] text:text];
}

- (void)showMessage:(NSString *)title text:(NSString *)text {
    UIAlertController *al = [UIAlertController alertControllerWithTitle:title message:text preferredStyle:UIAlertControllerStyleAlert];
    [al addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self refresh]; }]];
    [self presentViewController:al animated:YES completion:nil];
}

@end
