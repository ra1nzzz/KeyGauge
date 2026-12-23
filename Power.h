#import <Foundation/Foundation.h>

@interface Reading : NSObject
@property(nonatomic,copy) NSString *name;
@property(nonatomic,strong) NSNumber *percent;
@property(nonatomic,copy) NSString *detail;
@end

Reading *resolve(NSArray<NSString *> *keyboards, NSString *report);
Reading *readBattery(void);
