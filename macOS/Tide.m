#import "Tide.h"
#include <math.h>

// Rijkswaterstaat WaterWebservices (WADAR), plus Hydro Meteo Centrum.
// https://rijkswaterstaatdata.nl/onze-data/waterdata/
// https://waterberichtgeving.rws.nl/dynamisch/hmc-api/hmc-api.html
static NSString *const waterURL = @"https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen";
static NSString *const hmcURL = @"https://waterberichtgeving.rws.nl/dynamisch/hmc-api/getij.json";

static NSDictionary *dict(id v) { return [v isKindOfClass:NSDictionary.class] ? v : nil; }
static NSArray *array(id v) { return [v isKindOfClass:NSArray.class] ? v : nil; }
static BOOL number(id v) {
    return [v isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)v)!=CFBooleanGetTypeID() && isfinite([v doubleValue]);
}
static BOOL level(id v) {
    // Includes storm surges, excludes numeric missing-value sentinels.
    return number(v) && fabs([v doubleValue]) < 2000;
}
static NSArray *sortedRows(NSDictionary *byTime) {
    NSArray *keys = [byTime.allKeys sortedArrayUsingSelector:@selector(compare:)];
    return [byTime objectsForKeys:keys notFoundMarker:NSNull.null];
}

static NSURLRequest *requestAt(double now) {
    NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
    iso.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
    iso.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:3600]; // RWS maintains fixed MET all year.
    double base = floor(now/600.)*600.;
    NSDictionary *water = @{@"Compartiment":@{@"Code":@"OW"}, @"Eenheid":@{@"Code":@"cm"},
                            @"Grootheid":@{@"Code":@"WATHTE"}, @"Hoedanigheid":@{@"Code":@"NAP"}};
    NSDictionary *query = @{
        @"AquoPlusWaarnemingMetadata":@{@"AquoMetadata":water},
        @"Locatie":@{@"Code":@"scheveningen"},
        @"Periode":@{
            @"Begindatumtijd":[iso stringFromDate:[NSDate dateWithTimeIntervalSince1970:base-12*3600]],
            @"Einddatumtijd":[iso stringFromDate:[NSDate dateWithTimeIntervalSince1970:base+42*3600]]
        }
    };
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:waterURL]];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:query options:0 error:nil];
    return request;
}

// A forecast can include archived predictions. Require actual future coverage
// before preferring it to an astronomical series, and never splice the two.
static BOOL coversDay(NSArray *rows, double now) {
    double previous = now;
    for (NSArray *row in rows) {
        double t = [row[0] doubleValue];
        if (t <= now) continue;
        if (t-previous > 1800) return NO;
        if (t >= now+24*3600) return YES;
        previous = t;
    }
    return NO;
}

static NSDictionary *tideData(NSDictionary *water, NSDictionary *hmc, double now) {
    NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
    NSISO8601DateFormatter *fractional = [NSISO8601DateFormatter new];
    fractional.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
    NSDictionary *bins = @{@"meting":[NSMutableDictionary dictionary],
                           @"verwachting":[NSMutableDictionary dictionary],
                           @"astronomisch":[NSMutableDictionary dictionary]};
    for (id item in array(water[@"WaarnemingenLijst"])) {
        NSDictionary *series = dict(item), *m = dict(series[@"AquoMetadata"]);
        if (![dict(series[@"Locatie"])[@"Code"] isEqual:@"scheveningen"] ||
            ![dict(m[@"Grootheid"])[@"Code"] isEqual:@"WATHTE"] ||
            ![dict(m[@"Compartiment"])[@"Code"] isEqual:@"OW"] ||
            ![dict(m[@"Eenheid"])[@"Code"] isEqual:@"cm"] ||
            ![dict(m[@"Hoedanigheid"])[@"Code"] isEqual:@"NAP"] ||
            ![dict(m[@"Groepering"])[@"Code"] isEqual:@""] ||
            ![dict(m[@"Typering"])[@"Code"] isEqual:@"NVT"] ||
            ![dict(m[@"WaardeBewerkingsMethode"])[@"Code"] isEqual:@"NVT"]) continue;
        NSString *kind = m[@"ProcesType"];
        if (![kind isKindOfClass:NSString.class] || !bins[kind]) continue;
        NSMutableDictionary *bin = bins[kind];
        BOOL actual = [kind isEqual:@"meting"];
        for (id value in array(series[@"MetingenLijst"])) {
            NSDictionary *r = dict(value), *metadata = dict(r[@"WaarnemingMetadata"]);
            NSString *stamp = r[@"Tijdstip"];
            NSNumber *cm = dict(r[@"Meetwaarde"])[@"Waarde_Numeriek"];
            id quality = metadata[@"Kwaliteitswaardecode"];
            if (![stamp isKindOfClass:NSString.class] || !level(cm)) continue;
            // Keep normal and explicitly verified measurements. No interpolated
            // values, unphysical flags, or missing observations.
            if (![quality isEqual:@"00"] && ![quality isEqual:@"06"] && ![quality isEqual:@"07"] &&
                ![quality isEqual:@"90"]) continue;
            NSDate *date = [fractional dateFromString:stamp] ?: [iso dateFromString:stamp];
            double t = date.timeIntervalSince1970;
            if (!date || !isfinite(t) || t < now-13*3600 || t > now+(actual ? 0 : 43*3600)) continue;
            bin[@(t)] = @[@(t),cm];
        }
    }
    NSArray *observed = sortedRows(bins[@"meting"]);
    NSArray *predicted = sortedRows(bins[@"verwachting"]);
    NSArray *astro = sortedRows(bins[@"astronomisch"]);
    BOOL useAstro = !coversDay(predicted, now) && coversDay(astro, now);
    NSArray *forecast = useAstro ? astro : predicted;
    if ([forecast.lastObject[0] doubleValue] <= now) forecast = @[];
    NSMutableDictionary *result = [@{@"station":@"Scheveningen", @"observed":observed,
                                     @"forecast":forecast, @"model":useAstro?@"astronomisch":@"verwachting"} mutableCopy];

    NSDictionary *site = dict(dict(hmc[@"locaties"])[@"SCHE"]);
    NSString *stamp = hmc[@"timestamp"];
    NSDate *issued = [stamp isKindOfClass:NSString.class] ? [iso dateFromString:stamp] ?: [fractional dateFromString:stamp] : nil;
    double created = issued.timeIntervalSince1970;
    NSMutableDictionary *extremes = [NSMutableDictionary dictionary];
    // Do not mix stale HMC files with fresh measurement series.
    if (site && issued && created >= now-2*3600 && created <= now+300) {
        result[@"issued"] = @(created);
        NSDictionary *latest = dict(site[@"actueel"]);
        if (level(latest[@"opzet_cm"])) result[@"surge"] = latest[@"opzet_cm"];
        if (level(latest[@"waterstand_cm_nap"])) result[@"latest"] = latest[@"waterstand_cm_nap"];
        // prev_* and next_* keys can cross "now" in partially filled files.
        // Sort by actual epoch and keep the high/low labels assigned by HMC.
        for (id item in dict(site[@"extremen"]).allValues) {
            NSDictionary *extreme = dict(item);
            NSString *type = extreme[@"type"];
            if (![type isEqual:@"HW"] && ![type isEqual:@"LW"]) continue;
            NSDictionary *event = dict(extreme[useAstro ? @"astro":@"hmc"]);
            NSNumber *t = event[@"epoch"], *cm = event[@"waterstand_cm_nap"];
            if (!number(t) || !level(cm) || t.doubleValue < created-4*86400 ||
                t.doubleValue > created+6*86400) continue;
            extremes[t] = @[t,cm,type];
        }
    }
    result[@"extremes"] = sortedRows(extremes);
    if (!forecast.count) result[@"model"] = extremes.count || result[@"latest"] ? @"hmc" : @"meting";
    if (!observed.count && !forecast.count && !extremes.count && !result[@"latest"]) return nil;
    return result.copy;
}

void FetchTide(void (^done)(NSDictionary *data)) {
    if (!done) return;
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForRequest = 6;
    config.timeoutIntervalForResource = 8;
    config.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    config.HTTPAdditionalHeaders = @{@"Accept":@"application/json"};
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];
    dispatch_group_t group = dispatch_group_create();
    __block NSDictionary *water = nil, *hmc = nil;
    NSArray *requests = @[requestAt(NSDate.date.timeIntervalSince1970),
                          [NSURLRequest requestWithURL:[NSURL URLWithString:hmcURL]]];
    for (NSURLRequest *request in requests) {
        dispatch_group_enter(group);
        [[session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            if (!error && [response isKindOfClass:NSHTTPURLResponse.class] &&
                [(NSHTTPURLResponse *)response statusCode]==200 && data.length && data.length < 5000000) {
                NSDictionary *parsed = dict([NSJSONSerialization JSONObjectWithData:data options:0 error:nil]);
                if ([request.HTTPMethod isEqual:@"POST"]) water = parsed;
                else hmc = parsed;
            }
            dispatch_group_leave(group);
        }] resume];
    }
    [session finishTasksAndInvalidate];
    dispatch_group_notify(group,dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSDictionary *result = tideData(water, hmc, NSDate.date.timeIntervalSince1970);
        dispatch_async(dispatch_get_main_queue(),^{done(result);});
    });
}
