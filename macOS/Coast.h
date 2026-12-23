#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>

extern NSString *KZTime(double stamp, NSString *pattern, BOOL nl);
extern double KZSun(double stamp);
extern double KZHeight(NSArray *series,double stamp);

@interface KZReport : NSObject
@property double now, measured, height, surge, normalized, fetched, issue;
@property BOOL forecastOnly, archive, insufficient, steady, turning, conflict, astronomical;
@property NSInteger flow;
@property(copy) NSArray *high,*low,*next,*last,*levels,*prediction;
@property(copy) NSDictionary *weather;
- (instancetype)initTide:(NSDictionary *)tide weather:(NSDictionary *)weather stamp:(double)now;
- (double)reading:(NSString *)key;
@end
