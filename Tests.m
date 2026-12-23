#import "Power.h"
int main(void) {
    @autoreleasepool {
        NSArray *devices = @[@"Example-Keys"];
        NSString *report = @"Now drawing from 'AC Power'\n -InternalBattery-0 (id=12)\t86%; discharging;\n -Mouse (id=1)\t47%;\n -Example-Keys (id=2)\t100%; ";
        NSCAssert([resolve(devices,report).percent isEqual:@100],@"select correct device");
        NSCAssert(!resolve(@[],report).percent,@"discard stale value");
        NSCAssert(!resolve(devices,nil).percent,@"failed command");
        NSCAssert(!resolve(@[@"Example"],report).percent,@"avoid partial matches");
        NSCAssert(!resolve(devices,[report stringByAppendingFormat:@"\n%@",report]).percent,@"ambiguous names");
        NSCAssert(!resolve(devices,@" -Example-Keys (id=2) 101%;").percent,@"invalid percentage");
        NSCAssert([resolve(@[@"K (2)"],@" -K (2) (id=3) 0%;").percent isEqual:@0],@"empty battery");
        NSCAssert([resolve((@[@"Other keyboard",@"Example-Keys"]),report).percent isEqual:@100],@"skip missing readings");
        NSCAssert([resolve(devices,@" -Example-Keys (id=3) 20%;").detail isEqual:@"电量偏低"],@"low battery");
        NSCAssert(!resolve((@[@"Example-Keys",@"Example-Keys"]),report).percent,@"ambiguous keyboards");
        NSCAssert(!resolve(@[@"Missing"],report).percent,@"ignore Mac and other accessories");
        puts("11 tests passed");
        Reading *r = readBattery();
        printf("Live: %s %s %s\n",r.name.UTF8String,r.percent.stringValue.UTF8String ?: "—",r.detail.UTF8String);
    }
}
