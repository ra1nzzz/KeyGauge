#import "Power.h"
#import <IOKit/IOKitLib.h>

@implementation Reading
@end

static id value(io_service_t device, CFStringRef key) {
    return CFBridgingRelease(IORegistryEntryCreateCFProperty(device,key,kCFAllocatorDefault,0));
}

// Read only device metadata. No device open, key events or input monitoring.
static NSArray<NSString *> *keyboards(void) {
    io_iterator_t iterator;
    if (IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("IOHIDDevice"),&iterator)
        != KERN_SUCCESS) return nil;
    NSMutableArray *names = [NSMutableArray array];
    io_service_t device;
    while ((device = IOIteratorNext(iterator))) {
        NSString *transport = value(device,CFSTR("Transport"));
        if ([transport hasPrefix:@"Bluetooth"] &&
            [value(device,CFSTR("PrimaryUsagePage")) isEqual:@1] &&
            [value(device,CFSTR("PrimaryUsage")) isEqual:@6]) {
            NSString *product = value(device,CFSTR("Product"));
            if (product.length) [names addObject:product];
        }
        IOObjectRelease(device);
    }
    IOObjectRelease(iterator);
    return names;
}

static NSString *powerReport(void) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/pmset"];
    task.arguments = @[@"-g",@"accps"];
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = [NSFileHandle fileHandleWithNullDevice];
    if (![task launchAndReturnError:nil]) return nil;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,5*NSEC_PER_SEC),
                   dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        if (task.running) [task terminate];
    });
    NSData *data = [pipe.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    if (task.terminationStatus != 0) return nil;
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

Reading *resolve(NSArray<NSString *> *names, NSString *report) {
    Reading *result = [Reading new];
    result.name = @"蓝牙键盘";
    if (!names) { result.detail = @"无法读取设备列表"; return result; }
    if (!names.count) { result.detail = @"未连接"; return result; }
    result.name = names.firstObject;
    if (!report.length) { result.detail = @"读取电量失败"; return result; }
    result.detail = @"已连接 · 暂无电量数据";
    NSRegularExpression *row = [NSRegularExpression regularExpressionWithPattern:
        @"^\\s*-(.+?)\\s+\\(id=[^)]+\\)\\s+([0-9]{1,3})%(?:;|\\s|$)" options:0 error:nil];
    NSMutableDictionary<NSString *, NSMutableArray<NSNumber *> *> *levels = [NSMutableDictionary dictionary];
    for (NSString *line in [report componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSTextCheckingResult *match = [row firstMatchInString:line options:0 range:NSMakeRange(0,line.length)];
        if (!match) continue;
        NSString *name = [line substringWithRange:[match rangeAtIndex:1]];
        if (![names containsObject:name]) continue;
        NSInteger percent = [line substringWithRange:[match rangeAtIndex:2]].integerValue;
        if (percent > 100) continue;
        if (!levels[name]) levels[name] = [NSMutableArray array];
        [levels[name] addObject:@(percent)];
    }
    // Use the first connected keyboard with a unique power reading.
    NSCountedSet *counts = [[NSCountedSet alloc] initWithArray:names];
    for (NSString *name in names) {
        if (levels[name].count > 1 || [counts countForObject:name] > 1) {
            result.name = name;
            result.detail = @"存在同名设备，无法区分";
            continue;
        }
        if (levels[name].count == 1) {
            result.name = name;
            result.percent = levels[name].firstObject;
            result.detail = result.percent.integerValue <= 20 ? @"电量偏低" : @"已连接";
            break;
        }
    }
    return result;
}

Reading *readBattery(void) {
    NSArray *names = keyboards();
    return resolve(names, names.count ? powerReport() : nil);
}
