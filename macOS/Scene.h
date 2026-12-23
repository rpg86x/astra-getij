#import "Coast.h"
@interface KZScene : NSView
@property(nonatomic,readonly) BOOL dutch;
@property(nonatomic,readonly) BOOL info;
@property(nonatomic,readonly) BOOL busy;
@property(nonatomic,readonly) KZReport *report;
@property(nonatomic,readonly) NSDictionary *tide,*weather;
- (instancetype)initWithFrame:(NSRect)frame defaults:(NSUserDefaults *)prefs;
- (void)start;
- (void)stop;
- (void)toggleLanguage;
- (void)toggleInfo;
- (void)refresh;
- (void)showAt:(double)now tide:(NSDictionary *)tide weather:(NSDictionary *)weather;
@end
