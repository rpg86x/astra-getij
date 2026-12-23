#pragma once
#import <Foundation/Foundation.h>

/// Returns once on the main queue. Missing or invalid fields are omitted.
/// Each value is a dictionary with time (Unix seconds), value, station and model.
/// wind m/s, direction from true north in degrees, wave significant height in m,
/// sea and air °C, cloud %, rain precipitation rate in mm/h.
FOUNDATION_EXPORT void FetchWeather(void (^done)(NSDictionary *data));
