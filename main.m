#import <AppKit/AppKit.h>
#import <ServiceManagement/ServiceManagement.h>
#import <IOKit/IOKitLib.h>
#import "Power.h"

@interface Gauge : NSObject <NSApplicationDelegate, NSMenuDelegate>
@property(nonatomic,strong) NSStatusItem *item;
@property(nonatomic,strong) NSMenuItem *name, *detail, *checked, *login;
@property(nonatomic,strong) NSDateFormatter *clock;
@property(nonatomic) BOOL busy, pending;
@property(nonatomic) IONotificationPortRef port;
@property(nonatomic) io_iterator_t added, removed;
@end

static void devicesChanged(void *context, io_iterator_t iterator) {
    io_object_t device;
    while ((device = IOIteratorNext(iterator))) IOObjectRelease(device);
    Gauge *gauge = (__bridge Gauge *)context;
    [NSObject cancelPreviousPerformRequestsWithTarget:gauge selector:@selector(refresh:) object:nil];
    [gauge performSelector:@selector(refresh:) withObject:nil afterDelay:1.5];
}

@implementation Gauge
- (NSMenuItem *)add:(NSString *)title action:(SEL)action icon:(NSString *)icon {
    NSMenuItem *entry = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:@""];
    if (icon) entry.image = [NSImage imageWithSystemSymbolName:icon accessibilityDescription:nil];
    entry.enabled = action != NULL;
    entry.target = self;
    [self.item.menu addItem:entry];
    return entry;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    self.clock = [NSDateFormatter new];
    self.clock.dateFormat = @"HH:mm:ss";
    // Seed only our status item's first position. Leave subsequent user moves to macOS.
    NSString *name = @"KeyboardLevel";
    NSString *positionKey = [@"NSStatusItem Preferred Position " stringByAppendingString:name];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (![defaults objectForKey:positionKey]) {
        [defaults setDouble:210.0 forKey:positionKey];
    }
    self.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.item.autosaveName = name;
    NSStatusBarButton *button = self.item.button;
    button.image = [NSImage imageWithSystemSymbolName:@"keyboard" accessibilityDescription:@"键盘电量"];
    button.imagePosition = NSImageLeading;
    button.font = [NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightRegular];
    button.title = @" …";
    self.item.menu = [NSMenu new];
    self.item.menu.autoenablesItems = NO;
    self.item.menu.delegate = self;
    self.name = [self add:@"蓝牙键盘" action:NULL icon:nil];
    self.detail = [self add:@"正在读取…" action:NULL icon:nil];
    self.checked = [self add:@" " action:NULL icon:nil];
    [self.item.menu addItem:NSMenuItem.separatorItem];
    [self add:@"立即刷新" action:@selector(refresh:) icon:@"arrow.clockwise"].keyEquivalent = @"r";
    self.login = [self add:@"登录时启动" action:@selector(toggleLogin:) icon:nil];
    [self.item.menu addItem:NSMenuItem.separatorItem];
    [self add:@"退出键盘电量" action:@selector(quit:) icon:nil].keyEquivalent = @"q";
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(refresh:)
        name:NSWorkspaceDidWakeNotification object:nil];
    NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:60 target:self selector:@selector(refresh:) userInfo:nil repeats:YES];
    timer.tolerance = 5;
    [self watchDevices];
    [self refresh:nil];
}

- (void)watchDevices {
    _port = IONotificationPortCreate(kIOMainPortDefault);
    if (!_port) return;
    IONotificationPortSetDispatchQueue(_port,dispatch_get_main_queue());
    io_iterator_t *iterators[] = {&_added, &_removed};
    const char *events[] = {kIOFirstMatchNotification,kIOTerminatedNotification};
    for (int i=0; i<2; i++) {
        if (IOServiceAddMatchingNotification(_port,events[i],IOServiceMatching("IOHIDDevice"),
            devicesChanged,(__bridge void *)self,iterators[i]) == KERN_SUCCESS) {
            io_object_t initial;
            while ((initial = IOIteratorNext(*iterators[i]))) IOObjectRelease(initial);
        }
    }
}

- (void)refresh:(id)sender {
    if (self.busy) { self.pending = YES; return; }
    self.busy = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        @autoreleasepool {
            Reading *result = readBattery();
            dispatch_async(dispatch_get_main_queue(),^{
                self.busy = NO;
                [self display:result];
                if (self.pending) { self.pending = NO; [self refresh:nil]; }
            });
        }
    });
}

- (void)display:(Reading *)result {
    NSStatusBarButton *button = self.item.button;
    NSString *level = result.percent ? [NSString stringWithFormat:@"%@%%",result.percent] : @"—";
    BOOL low = result.percent && result.percent.integerValue <= 20;
    button.title = [@" " stringByAppendingString:level];
    button.contentTintColor = low ? NSColor.systemOrangeColor : nil;
    self.name.attributedTitle = [[NSAttributedString alloc] initWithString:result.name
        attributes:@{NSFontAttributeName:[NSFont boldSystemFontOfSize:13],
                     NSForegroundColorAttributeName:NSColor.labelColor}];
    self.detail.title = result.percent ? [NSString stringWithFormat:@"电量 %@ · %@",level,result.detail] : result.detail;
    NSString *symbol = @"battery.0percent";
    if (result.percent) {
        NSInteger p = result.percent.integerValue;
        symbol = [NSString stringWithFormat:@"battery.%ldpercent",(long)(p>=88?100:p>=63?75:p>=38?50:p>=13?25:0)];
    }
    self.detail.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
    self.checked.title = [NSString stringWithFormat:@"上次检查 %@",[self.clock stringFromDate:NSDate.date]];
    button.toolTip = [NSString stringWithFormat:@"%@ · %@",result.name,self.detail.title];
    [button setAccessibilityLabel:button.toolTip];
}

- (void)menuWillOpen:(NSMenu *)menu {
    SMAppServiceStatus status = SMAppService.mainAppService.status;
    self.login.state = status == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.login.title = status == SMAppServiceStatusRequiresApproval ? @"在系统设置中允许登录时启动…" : @"登录时启动";
    [self refresh:nil];
}

- (void)toggleLogin:(id)sender {
    SMAppService *service = SMAppService.mainAppService;
    if (service.status == SMAppServiceStatusRequiresApproval) {
        [SMAppService openSystemSettingsLoginItems];
        return;
    }
    NSError *error = nil;
    BOOL ok = service.status == SMAppServiceStatusEnabled ?
        [service unregisterAndReturnError:&error] : [service registerAndReturnError:&error];
    if (!ok) {
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"未能更改登录项";
        alert.informativeText = error.localizedDescription ?: @"请在系统设置的「登录项与扩展」中管理。";
        [alert runModal];
    } else if (service.status == SMAppServiceStatusRequiresApproval) {
        [SMAppService openSystemSettingsLoginItems];
    }
}

- (void)quit:(id)sender { [NSApp terminate:nil]; }
- (void)applicationWillTerminate:(NSNotification *)note {
    if (_added) IOObjectRelease(_added);
    if (_removed) IOObjectRelease(_removed);
    if (_port) IONotificationPortDestroy(_port);
}
@end

int main(void) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        Gauge *delegate = [Gauge new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
