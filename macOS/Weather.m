#import "Weather.h"
#include <math.h>

// Rijkswaterstaat Waterinfo observations and Open-Meteo grid estimates.
// Fixed public locations. No device coordinates or credentials required.
static NSString *const water = @"https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenLaatsteWaarnemingen";
static NSString *const weather = @"https://api.open-meteo.com/v1/forecast?latitude=52.07&longitude=4.22&current=temperature_2m,wind_speed_10m,wind_direction_10m,precipitation,cloud_cover&timeformat=unixtime&wind_speed_unit=ms";
static NSString *const marine = @"https://marine-api.open-meteo.com/v1/marine?latitude=52.09&longitude=4.18&current=wave_height,sea_surface_temperature&timeformat=unixtime&cell_selection=sea";

static NSDictionary *dict(id v) { return [v isKindOfClass:NSDictionary.class] ? v : nil; }
static NSArray *array(id v) { return [v isKindOfClass:NSArray.class] ? v : nil; }
static NSString *string(id v) { return [v isKindOfClass:NSString.class] ? v : nil; }
static double number(id v) {
    if (![v isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)v)==CFBooleanGetTypeID()) return NAN;
    return [v doubleValue];
}

static void record(NSMutableDictionary *out, NSString *field, NSString *station, BOOL model,
                   double when, double value, double minimum, double maximum) {
    if (!isfinite(when) || !isfinite(value) || value<minimum || value>maximum) return;
    // The RWS latest endpoint returns the final observation from each retired
    // series too. Reject those before they can supersede an active model.
    double age=NSDate.date.timeIntervalSince1970-when;
    if (age < -120 || age > 90*60) return;
    out[field]=@{@"value":@(value),@"time":@(when),@"station":station,@"model":@(model)};
}

static NSDictionary *rwsBody(void) {
    NSMutableArray *codes=[NSMutableArray array];
    for (NSString *code in @[@"WINDSHD",@"WINDRTG",@"Hm0",@"T"]) {
        [codes addObject:@{@"AquoMetadata":@{@"Grootheid":@{@"Code":code},@"ProcesType":@"meting"}}];
    }
    return @{@"LocatieLijst":@[@{@"Code":@"hoekvanholland.lagelicht"},
                               @{@"Code":@"hollandsekust.zuid.alpha"},
                               @{@"Code":@"hollandsekust.zuid.windparkzuid"}],
             @"AquoPlusWaarnemingMetadataLijst":codes};
}

static NSDictionary *observations(NSDictionary *data) {
    if (![data[@"Succesvol"] isEqual:@YES]) return @{};
    NSISO8601DateFormatter *iso=[NSISO8601DateFormatter new];
    NSISO8601DateFormatter *ms=[NSISO8601DateFormatter new];
    ms.formatOptions=NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
    NSMutableDictionary *out=[NSMutableDictionary dictionary];
    NSMutableSet *preferred=[NSMutableSet set];
    for (id item in array(data[@"WaarnemingenLijst"])) {
        NSDictionary *row=dict(item);
        NSDictionary *meta=dict(row[@"AquoMetadata"]);
        if (![meta[@"ProcesType"] isEqual:@"meting"]) continue;
        NSString *code=string(dict(row[@"Locatie"])[@"Code"]);
        NSString *quantity=string(dict(meta[@"Grootheid"])[@"Code"]);
        NSString *unit=string(dict(meta[@"Eenheid"])[@"Code"]);
        NSString *medium=string(dict(meta[@"Compartiment"])[@"Code"]);
        NSString *method=string(dict(meta[@"WaardeBepalingsMethode"])[@"Code"]);
        BOOL coast=[code isEqual:@"hoekvanholland.lagelicht"];
        BOOL alpha=[code isEqual:@"hollandsekust.zuid.alpha"];
        NSString *station=nil, *field=nil;
        double scale=1, min=0, max=0;
        if (coast && [medium isEqual:@"LT"]) {
            station=@"Hoek van Holland · Lage Licht";
            // WINDSHD also includes gusts. Only use the height-corrected
            // ten-minute mean and ten-minute direction relative to true north.
            if ([quantity isEqual:@"WINDSHD"] && [method isEqual:@"other:F136"] && [unit isEqual:@"m/s"]) {
                field=@"wind"; max=80;
            } else if ([quantity isEqual:@"WINDRTG"] && [method isEqual:@"other:F034"] &&
                       [unit isEqual:@"graad"] && [dict(meta[@"Hoedanigheid"])[@"Code"] isEqual:@"WARNDN"]) {
                field=@"direction"; max=360;
            }
        } else if ((alpha || [code isEqual:@"hollandsekust.zuid.windparkzuid"]) && [medium isEqual:@"OW"]) {
            station=alpha ? @"Hollandse Kust Zuid · Alpha" : @"Hollandse Kust Zuid · Windpark Zuid";
            if ([quantity isEqual:@"Hm0"] && [unit isEqual:@"cm"]) {
                field=@"wave"; scale=.01; max=35;
            } else if ([quantity isEqual:@"T"] && [unit isEqual:@"oC"]) {
                field=@"sea"; min=-3; max=40;
            }
        }
        if (!field) continue;
        for (id entry in array(row[@"MetingenLijst"])) {
            NSDictionary *reading=dict(entry);
            NSDictionary *quality=dict(reading[@"WaarnemingMetadata"]);
            NSString *stamp=string(reading[@"Tijdstip"]);
            if (![quality[@"Kwaliteitswaardecode"] isEqual:@"00"] || !stamp.length) continue;
            NSDate *date=[ms dateFromString:stamp] ?: [iso dateFromString:stamp];
            if (!date) continue;
            double t=date.timeIntervalSince1970;
            double previous=[out[field][@"time"] doubleValue];
            BOOL firstChoice=coast ? [quality[@"Bemonsteringshoogte"] isEqual:@"0"] : alpha;
            if (t<previous || (t==previous && [preferred containsObject:field])) continue;
            double n=number(dict(reading[@"Meetwaarde"])[@"Waarde_Numeriek"]);
            id before=out[field];
            record(out,field,station,NO,t,n*scale,min,max);
            if (before!=out[field]) {
                if (firstChoice) [preferred addObject:field]; else [preferred removeObject:field];
            }
        }
    }
    return out;
}

static NSDictionary *estimates(NSDictionary *data, BOOL offshore) {
    NSDictionary *now=dict(data[@"current"]), *unit=dict(data[@"current_units"]);
    if (![unit[@"time"] isEqual:@"unixtime"] || number(data[@"utc_offset_seconds"])!=0) return @{};
    double t=number(now[@"time"]);
    NSString *place=offshore ? @"Open-Meteo · Noordzee" : @"Open-Meteo · Kijkduin";
    NSMutableDictionary *out=[NSMutableDictionary dictionary];
    void (^read)(NSString *,NSString *,NSString *,double,double,double) =
    ^(NSString *source, NSString *key, NSString *expected, double factor, double lo, double hi) {
        if ([unit[source] isEqual:expected])
            record(out,key,place,YES,t,number(now[source])*factor,lo,hi);
    };
    if (offshore) {
        read(@"wave_height",@"wave",@"m",1,0,35);
        read(@"sea_surface_temperature",@"sea",@"°C",1,-3,40);
    } else {
        read(@"temperature_2m",@"air",@"°C",1,-50,60);
        read(@"wind_speed_10m",@"wind",@"m/s",1,0,80);
        read(@"wind_direction_10m",@"direction",@"°",1,0,360);
        read(@"cloud_cover",@"cloud",@"%",1,0,100);
        double interval=number(now[@"interval"]);
        if ([unit[@"interval"] isEqual:@"seconds"] && interval>0 && interval<=3600)
            read(@"precipitation",@"rain",@"mm",3600./interval,0,500);
    }
    return out;
}

void FetchWeather(void (^done)(NSDictionary *data)) {
    if (!done) return;
    NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForRequest=9;
    config.timeoutIntervalForResource=12;
    config.HTTPCookieStorage=nil;
    config.URLCache=nil;
    config.URLCredentialStorage=nil;
    NSURLSession *session=[NSURLSession sessionWithConfiguration:config];
    dispatch_group_t group=dispatch_group_create();
    NSMutableDictionary *actual=[NSMutableDictionary dictionary], *model=[NSMutableDictionary dictionary];
    for (NSString *url in @[water, weather, marine]) {
        BOOL rws=[url isEqual:water], offshore=[url isEqual:marine];
        NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
        [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
        if (rws) {
            request.HTTPMethod=@"POST";
            [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
            request.HTTPBody=[NSJSONSerialization dataWithJSONObject:rwsBody() options:0 error:nil];
        }
        dispatch_group_enter(group);
        [[session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *res, NSError *error) {
            NSDictionary *values=@{};
            if (!error && [res isKindOfClass:NSHTTPURLResponse.class] &&
                [(NSHTTPURLResponse *)res statusCode]==200 && data.length && data.length<4000000) {
                NSDictionary *obj=dict([NSJSONSerialization JSONObjectWithData:data options:0 error:nil]);
                if (obj) values=rws ? observations(obj) : estimates(obj,offshore);
            }
            dispatch_async(dispatch_get_main_queue(),^{
                [(rws ? actual : model) addEntriesFromDictionary:values];
                dispatch_group_leave(group);
            });
        }] resume];
    }
    [session finishTasksAndInvalidate];
    dispatch_group_notify(group,dispatch_get_main_queue(),^{
        [model addEntriesFromDictionary:actual];
        done([model copy]);
    });
}
