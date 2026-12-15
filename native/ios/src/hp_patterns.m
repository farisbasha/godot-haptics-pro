// Haptics Pro for Godot: pure Core Haptics conversions. See hp_patterns.h.
#import "hp_patterns.h"

#include <math.h>

NSErrorDomain const HPErrorDomain = @"HapticsPro";

static NSError *hp_error(NSInteger code, NSString *message) {
	return [NSError errorWithDomain:HPErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : message}];
}

float HPClamp01(float v) {
	if (isnan(v)) {
		return 0.0f;
	}
	return v < 0.0f ? 0.0f : (v > 1.0f ? 1.0f : v);
}

float HPSanitizeTime(float t) {
	if (!isfinite(t) || t < 0.0f) {
		return 0.0f;
	}
	return t;
}

float HPClampContinuousDuration(float d) {
	if (isnan(d) || d < HP_CONTINUOUS_MIN) {
		return HP_CONTINUOUS_MIN;
	}
	return d > HP_CONTINUOUS_MAX ? HP_CONTINUOUS_MAX : d;
}

int HPClampImpactStyle(int style) {
	return style < 0 ? 0 : (style > 4 ? 4 : style);
}

int HPFallbackImpactStyle(float sharpness) {
	float s = HPClamp01(sharpness);
	if (s < 0.3f) {
		return 3; // SOFT
	}
	if (s < 0.7f) {
		return 1; // MEDIUM
	}
	return 4; // RIGID
}

CHHapticEvent *HPMakeEvent(float time, float intensity, float sharpness, float duration) {
	NSArray<CHHapticEventParameter *> *params = @[
		[[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticIntensity
													  value:HPClamp01(intensity)],
		[[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticSharpness
													  value:HPClamp01(sharpness)],
	];
	NSTimeInterval t = HPSanitizeTime(time);
	if (!isnan(duration) && duration > 0.0f) {
		return [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticContinuous
											 parameters:params
										   relativeTime:t
											   duration:HPClampContinuousDuration(duration)];
	}
	return [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticTransient parameters:params relativeTime:t];
}

NSArray<CHHapticEvent *> *HPEventsFromQuadruples(const float *values, NSInteger count) {
	if (values == NULL || count < 4) {
		return @[];
	}
	NSMutableArray<CHHapticEvent *> *events = [NSMutableArray arrayWithCapacity:(NSUInteger)(count / 4)];
	for (NSInteger i = 0; i + 3 < count; i += 4) {
		[events addObject:HPMakeEvent(values[i], values[i + 1], values[i + 2], values[i + 3])];
	}
	// Stable sort keeps the caller's order for events at the same time.
	[events sortWithOptions:NSSortStable
			usingComparator:^NSComparisonResult(CHHapticEvent *a, CHHapticEvent *b) {
				if (a.relativeTime < b.relativeTime) {
					return NSOrderedAscending;
				}
				return a.relativeTime > b.relativeTime ? NSOrderedDescending : NSOrderedSame;
			}];
	return events;
}

static CHHapticPattern *hp_pattern(NSArray<CHHapticEvent *> *events, NSError **error) {
	if (events.count == 0) {
		if (error) {
			*error = hp_error(1, @"pattern has no events");
		}
		return nil;
	}
	return [[CHHapticPattern alloc] initWithEvents:events parameters:@[] error:error];
}

CHHapticPattern *HPPatternFromQuadruples(const float *values, NSInteger count, NSError **error) {
	return hp_pattern(HPEventsFromQuadruples(values, count), error);
}

CHHapticPattern *HPTransientPattern(float intensity, float sharpness, NSError **error) {
	return hp_pattern(@[ HPMakeEvent(0.0f, intensity, sharpness, 0.0f) ], error);
}

CHHapticPattern *HPContinuousPattern(float duration, float intensity, float sharpness, NSError **error) {
	return hp_pattern(@[ HPMakeEvent(0.0f, intensity, sharpness, HPClampContinuousDuration(duration)) ], error);
}

// ------------------------------------------------------------------------------------------------------------- AHAP

static BOOL hp_is_audio_id(id value) {
	return [value isKindOfClass:[NSString class]] && [(NSString *)value hasPrefix:@"Audio"];
}

// A haptics-only copy of one "Pattern" entry, or nil to drop it.
static NSDictionary *hp_sanitize_entry(NSDictionary *entry, BOOL *is_haptic_event) {
	NSDictionary *event = entry[@"Event"];
	if ([event isKindOfClass:[NSDictionary class]]) {
		NSString *type = event[@"EventType"];
		if (![type isKindOfClass:[NSString class]] || hp_is_audio_id(type)) {
			return nil; // AudioCustom / AudioContinuous / malformed
		}
		NSMutableDictionary *ev = [event mutableCopy];
		NSArray *params = event[@"EventParameters"];
		if ([params isKindOfClass:[NSArray class]]) {
			NSMutableArray *kept = [NSMutableArray arrayWithCapacity:params.count];
			for (id p in params) {
				if ([p isKindOfClass:[NSDictionary class]] && !hp_is_audio_id(((NSDictionary *)p)[@"ParameterID"])) {
					[kept addObject:p];
				}
			}
			ev[@"EventParameters"] = kept;
		}
		*is_haptic_event = YES;
		return @{@"Event" : ev};
	}
	NSDictionary *param = entry[@"Parameter"];
	if ([param isKindOfClass:[NSDictionary class]]) {
		return hp_is_audio_id(param[@"ParameterID"]) ? nil : entry;
	}
	NSDictionary *curve = entry[@"ParameterCurve"];
	if ([curve isKindOfClass:[NSDictionary class]]) {
		return hp_is_audio_id(curve[@"ParameterID"]) ? nil : entry;
	}
	return nil; // unknown entry kind: drop (Core Haptics would reject it)
}

NSDictionary *HPSanitizeAhap(id root, NSError **error) {
	if (![root isKindOfClass:[NSDictionary class]]) {
		if (error) {
			*error = hp_error(2, @"AHAP root is not a JSON object");
		}
		return nil;
	}
	NSArray *pattern = ((NSDictionary *)root)[@"Pattern"];
	if (![pattern isKindOfClass:[NSArray class]]) {
		if (error) {
			*error = hp_error(3, @"AHAP has no \"Pattern\" array");
		}
		return nil;
	}
	NSMutableArray *kept = [NSMutableArray arrayWithCapacity:pattern.count];
	BOOL has_event = NO;
	for (id entry in pattern) {
		if (![entry isKindOfClass:[NSDictionary class]]) {
			continue;
		}
		NSDictionary *clean = hp_sanitize_entry(entry, &has_event);
		if (clean != nil) {
			[kept addObject:clean];
		}
	}
	if (!has_event) {
		if (error) {
			*error = hp_error(4, @"AHAP has no haptic events");
		}
		return nil;
	}
	NSMutableDictionary *out = [(NSDictionary *)root mutableCopy];
	out[@"Pattern"] = kept;
	if (out[@"Version"] == nil) {
		out[@"Version"] = @1.0;
	}
	return out;
}

CHHapticPattern *HPPatternFromAhapData(NSData *json, NSError **error) {
	if (json.length == 0) {
		if (error) {
			*error = hp_error(5, @"AHAP text is empty");
		}
		return nil;
	}
	NSError *parse_error = nil;
	id root = [NSJSONSerialization JSONObjectWithData:json options:0 error:&parse_error];
	if (root == nil) {
		if (error) {
			*error = hp_error(6, [NSString stringWithFormat:@"AHAP JSON parse error: %@",
										   parse_error.localizedDescription ?: @"unknown"]);
		}
		return nil;
	}
	NSDictionary *clean = HPSanitizeAhap(root, error);
	if (clean == nil) {
		return nil;
	}
	return [[CHHapticPattern alloc] initWithDictionary:clean error:error];
}
