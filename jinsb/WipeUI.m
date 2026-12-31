//  WipeUI.m - the only screen: a list of installed apps; tap one to wipe it.
#import "Wipe.h"
#import "AppInject.h"
#import "Bridge.h"
#include <signal.h>
#include <unistd.h>

@interface WipeViewController ()
@property (nonatomic, copy) NSArray<TargetApp *> *apps;
@property (nonatomic) BOOL busy;
@property (nonatomic, copy) NSString *status;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UIBarButtonItem *refreshItem;
@end

@implementation WipeViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) _status = @"Tap Initialize to start.";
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
    [self refresh];
}

- (void)setWorking:(BOOL)working status:(NSString *)status {
    self.busy = working;
    if (status) self.status = status;
    if (working) [self.spinner startAnimating]; else [self.spinner stopAnimating];
    self.refreshItem.enabled = !working;
    self.tableView.userInteractionEnabled = !working;
    [self.tableView reloadData];
}

- (void)refresh {
    if (self.busy) return;
    if (!g_rl_ready) { self.apps = @[]; self.status = @"Tap Initialize to start."; [self setWorking:NO status:nil]; return; }
    [self setWorking:YES status:@"Loading apps..."];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<TargetApp *> *list = app_list();
        dispatch_async(dispatch_get_main_queue(), ^{
            self.apps = list;
            [self setWorking:NO status:(list.count ? @"Tap an app to wipe its data." : @"No apps found. Tap Refresh to try again.")];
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
            self.busy = NO;
            [self.spinner stopAnimating];
            self.refreshItem.enabled = YES;
            self.tableView.userInteractionEnabled = YES;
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
    return @"Wipe deletes the app's Keychain items, its iCloud key-value keys and its local files, then closes the app. After a wipe, delete the app and install it again. Data on the developer's servers, iCloud Drive/CloudKit and shared App Group containers are not removed. Up to 3 apps per launch of Wipe. Items in shared Keychain access groups the app is entitled to are removed too.";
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
        c.accessoryType = self.busy ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;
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
    UIAlertController *al = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Wipe %@?", a.name]
        message:@"This deletes the app's Keychain items, iCloud key-value keys and local files, and closes the app. It cannot be undone." preferredStyle:UIAlertControllerStyleAlert];
    [al addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [al addAction:[UIAlertAction actionWithTitle:@"Wipe" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [self wipe:a]; }]];
    [self presentViewController:al animated:YES completion:nil];
}

- (void)wipe:(TargetApp *)a {
    if (self.busy || !g_rl_ready) return;
    [self setWorking:YES status:[NSString stringWithFormat:@"Preparing %@...", a.name]];
    app_inject(a.bundle, ^(NSString *error) {
        if (error) {
            [self setWorking:NO status:error];
            [self showMessage:@"Could not wipe" text:error];
            return;
        }
        [self setWorking:YES status:[NSString stringWithFormat:@"Wiping Keychain, iCloud and files of %@...", a.name]];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSString *report = app_eval(@"wipeAppData");
            int pid = app_pid(a.bundle);
            if (pid > 0) rl_c("kill", 2, (uint64_t)pid, (uint64_t)SIGKILL);
            wipe_bring_to_front();
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!self.busy) return;
                self.status = [NSString stringWithFormat:@"Closing %@ and cleaning files...", a.name];
                [self.tableView reloadData];
            });
            usleep(300000);
            for (int i = 0; i < 30 && pid > 0 && kill(pid, 0) == 0; i++) usleep(100000);
            NSString *files = wipe_clean_files(a.bundle);
            NSString *full = [NSString stringWithFormat:@"%@\n%@", report ?: @"No report from the app.", files ?: @"Files: not cleaned."];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self setWorking:NO status:[NSString stringWithFormat:@"%@ wiped.", a.name]];
                [self showMessage:[NSString stringWithFormat:@"%@ wiped", a.name]
                             text:[NSString stringWithFormat:@"%@\n\nNow delete %@ from the Home Screen (Remove App > Delete App) and install it again. Do not open it before deleting.", full, a.name]];
            });
        });
    });
}

- (void)showMessage:(NSString *)title text:(NSString *)text {
    UIAlertController *al = [UIAlertController alertControllerWithTitle:title message:text preferredStyle:UIAlertControllerStyleAlert];
    [al addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:al animated:YES completion:nil];
}

@end
