#import "Scene.h"
#import "Tide.h"
#import "Weather.h"
#import "Overlay.h"
#import "Seascape.h"

static NSString *const storage=@"GetijBuffer1";
static NSString *const language=@"GetijLanguage";
static double epoch(void){return NSDate.date.timeIntervalSince1970;}

@implementation KZScene {
    Seascape *_sea;
    CALayer *_labels;
    NSUserDefaults *_prefs;
    NSTimer *_timer;
    double _attempt,_retryAt,_drawn;
    BOOL _active,_offline,_waitingTide;
    int _pending;
    NSUInteger _generation;
    NSSize _canvas;
    CGFloat _scale;
}
- (instancetype)initWithFrame:(NSRect)frame defaults:(NSUserDefaults *)prefs {
    if ((self=[super initWithFrame:frame])) {
        _prefs=prefs;
        _dutch=![[prefs stringForKey:language] isEqual:@"en"];
        _tide=[prefs dictionaryForKey:storage][@"tide"];
        _weather=[prefs dictionaryForKey:storage][@"weather"];
        _waitingTide=YES;
        self.layer=CALayer.layer;
        self.wantsLayer=YES;
        self.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
        self.layer.backgroundColor=NSColor.blackColor.CGColor;
        self.layer.masksToBounds=YES;
        _sea=[[Seascape alloc] initWithFrame:self.bounds];
        _sea.layer.frame=self.bounds;
        [self.layer addSublayer:_sea.layer];
        _labels=CALayer.layer;
        _labels.frame=self.bounds;
        [self.layer addSublayer:_labels];
        [self showAt:epoch() tide:_tide weather:_weather];
    }
    return self;
}
- (BOOL)isOpaque {return YES;}
- (BOOL)busy {return _pending!=0;}
- (void)drawLabels {
    if (!_report || !_labels || NSIsEmptyRect(self.bounds)) return;
    _canvas=self.bounds.size;
    _scale=self.window.backingScaleFactor ?: 1.;
    id art=KZOverlay(_canvas,_scale,_report,_dutch,_info,_waitingTide,_offline);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _labels.contentsScale=_scale;
    _labels.contents=art;
    [CATransaction commit];
}
- (void)layout {
    [super layout];
    if (!NSEqualSizes(_canvas,self.bounds.size) || _scale!=(self.window.backingScaleFactor ?: 1.)) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _sea.layer.frame=self.bounds;
        [_sea layout];
        _labels.frame=self.bounds;
        [CATransaction commit];
        [self drawLabels];
    }
}
- (void)viewDidChangeBackingProperties { [super viewDidChangeBackingProperties]; [self drawLabels]; }
- (void)toggleLanguage {
    _dutch=!_dutch;
    [_prefs setObject:_dutch?@"nl":@"en" forKey:language];
    [self drawLabels];
}
- (void)toggleInfo { _info=!_info; [self drawLabels]; }
- (void)showAt:(double)now tide:(NSDictionary *)tide weather:(NSDictionary *)weather {
    _report=[[KZReport alloc] initTide:tide weather:weather stamp:now];
    _drawn=floor(now/60);
    if(tide.count && _report.flow) _waitingTide=NO;
    [self drawLabels];
    [_sea updateSun:KZSun(now) cloud:[_report reading:@"cloud"] rain:[_report reading:@"rain"]
               wind:[_report reading:@"wind"] wave:[_report reading:@"wave"] tide:_report.normalized];
}
- (void)arrived {
    _pending--;
    if (!_pending) {
        [_prefs setObject:@{@"tide":_tide?:@{},@"weather":_weather?:@{}} forKey:storage];
        _retryAt=_attempt+(_offline||!_weather.count?60:300);
    }
    [self showAt:epoch() tide:_tide weather:_weather];
}
- (void)refresh {
    double now=epoch();
    if (_pending || (now>=_attempt && now-_attempt<20)) return;
    _attempt=now;
    NSUInteger token=++_generation;
    _pending=2;
    __weak KZScene *weak=self;
    FetchTide(^(NSDictionary *t) {
        KZScene *s=weak;
        if(!s || token!=s->_generation)return;
        s->_waitingTide=NO;
        s->_offline=!t.count;
        if (t.count) {
            NSMutableDictionary *d=[t mutableCopy];
            d[@"fetched"]=@(epoch());
            s->_tide=d.copy;
        }
        [s arrived];
    });
    FetchWeather(^(NSDictionary *weather) {
        KZScene *s=weak;
        if(!s || token!=s->_generation)return;
        NSMutableDictionary *items=[s->_weather mutableCopy] ?: [NSMutableDictionary dictionary];
        [items addEntriesFromDictionary:weather?:@{}];
        s->_weather=items.copy;
        [s arrived];
    });
}
- (void)tick {
    double now=epoch();
    if (now>=_retryAt || now<_attempt) [self refresh];
    if (floor(now/60)!=_drawn) [self showAt:now tide:_tide weather:_weather];
}
- (void)start {
    if (_active)return;
    _active=YES;
    [_sea start];
    [self tick];
    __weak KZScene *weak=self;
    _timer=[NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
        KZScene *s=weak;
        if(s) [s tick]; else [timer invalidate];
    }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}
- (void)stop {
    [_timer invalidate];_timer=nil;
    [_sea stop]; _active=NO;
    if (_pending){ _generation++; _pending=0; _attempt=0;_retryAt=0; }
}
- (void)dealloc { [_timer invalidate]; }
@end
