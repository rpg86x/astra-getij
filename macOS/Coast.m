#import "Coast.h"

NSString *KZTime(double stamp, NSString *pattern, BOOL nl) {
    if (!isfinite(stamp) || stamp<=0) return @"—";
    static NSMutableDictionary *formats;
    if (!formats) formats=[NSMutableDictionary dictionary];
    NSString *key=[pattern stringByAppendingString:nl?@"NL":@"EN"];
    NSDateFormatter *fmt=formats[key];
    if (!fmt) {
        fmt=[NSDateFormatter new];
        fmt.locale=[NSLocale localeWithLocaleIdentifier:nl?@"nl_NL":@"en_GB"];
        fmt.timeZone=[NSTimeZone timeZoneWithName:@"Europe/Amsterdam"];
        fmt.dateFormat=pattern;
        formats[key]=fmt;
    }
    return [fmt stringFromDate:[NSDate dateWithTimeIntervalSince1970:stamp]];
}

// Approximate apparent track used only for the colour of the sky at Kijkduin.
double KZSun(double stamp) {
    const double r=M_PI/180, lat=52.07*r;
    double day=stamp/86400.-10957.5, mean=(357.529+.98560028*day)*r;
    double lon=(280.459+.98564736*day+1.915*sin(mean)+.020*sin(2*mean))*r;
    double e=(23.439-.00000036*day)*r;
    double dec=asin(sin(e)*sin(lon)), ra=atan2(cos(e)*sin(lon),cos(lon));
    double hour=(280.46061837+360.98564736629*day+4.22)*r-ra;
    return asin(sin(lat)*sin(dec)+cos(lat)*cos(dec)*cos(hour))/r;
}

double KZHeight(NSArray *series,double stamp) {
    double prev=NAN,val=NAN;
    for(NSArray *p in series) {
        double t=[p[0] doubleValue],v=[p[1] doubleValue];
        if (stamp==t) return v;
        if (t>stamp) {
            if (!isfinite(prev)||t-prev>1500) return NAN;
            return val+(v-val)*(stamp-prev)/(t-prev);
        }
        prev=t;val=v;
    }
    return NAN;
}

static NSArray *good(NSArray *series,BOOL extremes) {
    NSMutableArray *out=[NSMutableArray array];
    double last=0;
    for (NSArray *p in series) {
        if (![p isKindOfClass:NSArray.class] || p.count<(extremes?3:2) ||
            ![p[0] isKindOfClass:NSNumber.class] || ![p[1] isKindOfClass:NSNumber.class]) continue;
        double t=[p[0] doubleValue],v=[p[1] doubleValue];
        if (!isfinite(t)||t<=last||!isfinite(v)||fabs(v)>1000) continue;
        if (extremes && !([p[2] isEqual:@"HW"]||[p[2] isEqual:@"LW"])) continue;
        [out addObject:p];
        last=t;
    }
    return out;
}

// Only needed when HMC's official turn table is unavailable. Ignore
// short reversals near a double low by selecting the strongest turn.
static NSArray *approximate(NSArray *series) {
    NSMutableArray *out=[NSMutableArray array];
    for (NSInteger i=1;i<(NSInteger)series.count-1;i++) {
        NSArray *p=series[i];
        double t=[p[0] doubleValue],v=[p[1] doubleValue];
        BOOL high=YES,low=YES;
        double lo=v,hi=v;
        if (!isfinite(KZHeight(series,t-3600)) || !isfinite(KZHeight(series,t+3600))) continue;
        for (NSArray *q in series) {
            if (fabs([q[0] doubleValue]-t)>4500) continue;
            double y=[q[1] doubleValue];
            if (y>v) high=NO;
            if (y<v) low=NO;
            lo=MIN(lo,y);hi=MAX(hi,y);
        }
        if (high==low || hi-lo<6) continue;
        NSArray *last=out.lastObject;
        NSString *kind=high?@"HW":@"LW";
        if (last && [last[2] isEqual:kind]) {
            if (high?v<=[last[1] doubleValue]:v>=[last[1] doubleValue]) continue;
            [out removeLastObject];
        }
        [out addObject:@[p[0],p[1],kind]];
    }
    return out;
}

@implementation KZReport
- (instancetype)initTide:(NSDictionary *)tide weather:(NSDictionary *)weather stamp:(double)now {
    if (!(self=[super init])) return nil;
    _now=now;
    _height=_measured=_surge=_normalized=NAN;
    _fetched=[tide[@"fetched"] doubleValue]; _issue=[tide[@"issued"] doubleValue];
    _astronomical=[tide[@"model"] isEqual:@"astronomisch"];
    _archive=(now-_fetched>1200);
    NSMutableDictionary *current=[NSMutableDictionary dictionary];
    for (NSString *key in @[@"wave",@"wind",@"sea",@"direction",@"rain",@"cloud",@"air"]) {
        NSDictionary *v=weather[key];
        if (![v isKindOfClass:NSDictionary.class] || ![v[@"value"] isKindOfClass:NSNumber.class]) continue;
        double age=now-[v[@"time"] doubleValue];
        if (age>=-120 && age<=([v[@"model"] boolValue]?3000:5400) && isfinite([v[@"value"] doubleValue]))
            current[key]=v;
    }
    _weather=current;
    if (now-_fetched>21600 || _fetched-now>120) return self;
    _levels=good(tide[@"observed"],NO);
    _prediction=good(tide[@"forecast"],NO);
    BOOL hmc=(_issue>0 && now-_issue<=6*3600 && now>=_issue-120);
    NSArray *events=hmc?good(tide[@"extremes"],YES):nil;
    if (events.count<2) events=approximate(_prediction);
    if (hmc && now-_issue<=1800 && [tide[@"surge"] isKindOfClass:NSNumber.class])
        _surge=[tide[@"surge"] doubleValue];
    for (NSArray *turn in events) {
        if ([turn[0] doubleValue]<=now) { _last=turn; continue; }
        if (!_next) _next=turn;
        if (!_high && [turn[2] isEqual:@"HW"]) _high=turn;
        if (!_low && [turn[2] isEqual:@"LW"]) _low=turn;
    }
    if (_next && [_next[0] doubleValue]-now<=10*3600) {
        _flow=[_next[2] isEqual:@"HW"]?1:-1;
        double after=_last?now-[_last[0] doubleValue]:INFINITY;
        double until=[_next[0] doubleValue]-now;
        _turning=(after<=8*60||until<=8*60);
        if (_last && after+until<11*3600) {
            double progress=.5-.5*cos(M_PI*after/(until+after));
            _normalized=_flow==1 ? progress : 1-progress;
        }
    }
    double v=KZHeight(_prediction,now);
    NSArray *obs=nil;
    for (NSArray *p in _levels) if ([p[0] doubleValue]<=now+30) obs=p;
    if (obs && now-[obs[0] doubleValue]<=2400) {
        _measured=[obs[0] doubleValue];
        _height=[obs[1] doubleValue];
    } else {
        _height=v; _forecastOnly=YES;
    }
    // Compare the observed direction with the scheduled phase independently.
    // Water levels are ten-minute samples and sometimes trail a recent turn.
    double before=KZHeight(_levels,_measured-1800);
    _insufficient=!isfinite(_measured) || !isfinite(before);
    if (!_insufficient) {
        double change=_height-before;
        _steady=fabs(change)<3;
        if (!_flow && !_steady && now-_measured<=1200) _flow=change>0?1:-1;
        if (_flow && !_steady && change*_flow<0) _conflict=YES;
    }
    if (!_flow) {
        double dv=KZHeight(_prediction,now+1200)-KZHeight(_prediction,now-1200);
        if (isfinite(dv) && fabs(dv)>=3) _flow=dv>0?1:-1;
    }
    return self;
}
- (double)reading:(NSString *)key {
    NSNumber *n=_weather[key][@"value"];
    return n ? n.doubleValue : NAN;
}
@end
