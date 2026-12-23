#pragma once
#import <Foundation/Foundation.h>

// Called once on the main queue. nil indicates no usable data.
// station = Scheveningen. observed and forecast contain UTC epoch seconds
// and cm relative to NAP as [time,height]. Only observed contains measurements.
// model = verwachting (weather-adjusted), astronomisch (fallback), hmc
// (official extrema only), or meting (only a measured series).
// Optional HMC fields: issued = epoch of file generation, latest = level in cm
// without its own sample timestamp, surge = difference from astronomical cm.
// extremes contains [time,height,"HW"/"LW"] or is empty when unavailable.
FOUNDATION_EXPORT void FetchTide(void (^done)(NSDictionary *data));
