#import <Cocoa/Cocoa.h>

@interface Seascape : NSObject
@property(nonatomic,readonly) CALayer *layer;
- (void)layout;
- (instancetype)initWithFrame:(NSRect)frame;
- (void)updateSun:(double)altitude cloud:(double)cloud rain:(double)rain
             wind:(double)wind wave:(double)wave tide:(double)tide;
- (void)start;
- (void)stop;
@end
