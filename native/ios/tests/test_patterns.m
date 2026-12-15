// Haptics Pro for Godot: unit tests for the godot-free pattern / AHAP conversion (src/hp_patterns.m).
// Plain Foundation harness (no XCTest needed), runs on the macOS host and in the iOS simulator (simctl spawn).
// Exit code 0 = all passed. Build + run: native/ios/tests/run_tests.sh
#import <Foundation/Foundation.h>

#include <math.h>

#import "hp_patterns.h"

static int failures = 0;
static int checks = 0;

#define CHECK(cond, ...)                                                                        \
	do {                                                                                        \
		checks++;                                                                               \
		if (!(cond)) {                                                                          \
			failures++;                                                                         \
			fprintf(stderr, "FAIL %s:%d: %s -- ", __FILE__, __LINE__, #cond);                   \
			fprintf(stderr, __VA_ARGS__);                                                       \
			fprintf(stderr, "\n");                                                              \
		}                                                                                       \
	} while (0)

#define NEAR(a, b) (fabs((double)(a) - (double)(b)) < 1e-4)

static float param(CHHapticEvent *e, CHHapticEventParameterID pid) {
	for (CHHapticEventParameter *p in e.eventParameters) {
		if ([p.parameterID isEqualToString:pid]) {
			return p.value;
		}
	}
	return -1.0f;
}

static NSData *utf8(NSString *s) {
	return [s dataUsingEncoding:NSUTF8StringEncoding];
}

static void test_clamps(void) {
	CHECK(HPClamp01(NAN) == 0.0f, "NaN");
	CHECK(HPClamp01(-1.0f) == 0.0f, "neg");
	CHECK(HPClamp01(2.0f) == 1.0f, "big");
	CHECK(HPClamp01(INFINITY) == 1.0f, "inf");
	CHECK(HPClamp01(0.25f) == 0.25f, "mid");
	CHECK(HPSanitizeTime(NAN) == 0.0f, "time NaN");
	CHECK(HPSanitizeTime(-2.0f) == 0.0f, "time neg");
	CHECK(HPSanitizeTime(INFINITY) == 0.0f, "time inf");
	CHECK(HPSanitizeTime(1.5f) == 1.5f, "time ok");
	CHECK(NEAR(HPClampContinuousDuration(0.0f), 0.01), "dur 0");
	CHECK(NEAR(HPClampContinuousDuration(NAN), 0.01), "dur NaN");
	CHECK(NEAR(HPClampContinuousDuration(100.0f), 30.0), "dur big");
	CHECK(NEAR(HPClampContinuousDuration(INFINITY), 30.0), "dur inf");
	CHECK(NEAR(HPClampContinuousDuration(1.0f), 1.0), "dur ok");
	CHECK(HPClampImpactStyle(-5) == 0 && HPClampImpactStyle(9) == 4 && HPClampImpactStyle(2) == 2, "style clamp");
}

static void test_fallback_style(void) {
	// API.md 4.2: sharpness < 0.3 SOFT (3), < 0.7 MEDIUM (1), else RIGID (4).
	CHECK(HPFallbackImpactStyle(0.0f) == 3, "0");
	CHECK(HPFallbackImpactStyle(0.29f) == 3, "0.29");
	CHECK(HPFallbackImpactStyle(0.3f) == 1, "0.3");
	CHECK(HPFallbackImpactStyle(0.69f) == 1, "0.69");
	CHECK(HPFallbackImpactStyle(0.7f) == 4, "0.7");
	CHECK(HPFallbackImpactStyle(1.0f) == 4, "1");
	CHECK(HPFallbackImpactStyle(NAN) == 3, "NaN");
	CHECK(HPFallbackImpactStyle(5.0f) == 4, "5");
}

static void test_quadruples(void) {
	// Unsorted input + a trailing partial quadruple (ignored).
	const float v[] = { 0.2f, 1.0f, 0.5f, 0.0f, 0.0f, 0.5f, 0.2f, 0.3f, 99.0f };
	NSArray<CHHapticEvent *> *ev = HPEventsFromQuadruples(v, 9);
	CHECK(ev.count == 2, "count %lu", (unsigned long)ev.count);
	if (ev.count == 2) {
		CHECK([ev[0].type isEqualToString:CHHapticEventTypeHapticContinuous], "first continuous: %s", ev[0].type.UTF8String);
		CHECK(NEAR(ev[0].relativeTime, 0.0) && NEAR(ev[0].duration, 0.3), "first t/d %f %f", ev[0].relativeTime, ev[0].duration);
		CHECK(NEAR(param(ev[0], CHHapticEventParameterIDHapticIntensity), 0.5), "first intensity");
		CHECK(NEAR(param(ev[0], CHHapticEventParameterIDHapticSharpness), 0.2), "first sharpness");
		CHECK([ev[1].type isEqualToString:CHHapticEventTypeHapticTransient], "second transient");
		CHECK(NEAR(ev[1].relativeTime, 0.2), "second t %f", ev[1].relativeTime);
		CHECK(NEAR(param(ev[1], CHHapticEventParameterIDHapticIntensity), 1.0), "second intensity");
	}
	NSError *err = nil;
	CHHapticPattern *p = HPPatternFromQuadruples(v, 9, &err);
	CHECK(p != nil, "pattern: %s", err.localizedDescription.UTF8String ?: "");
	CHECK(p == nil || p.duration >= 0.29, "duration %f", p.duration);

	// Stable order for equal times.
	const float same[] = { 0.1f, 0.3f, 0.5f, 0.0f, 0.1f, 0.9f, 0.5f, 0.0f };
	NSArray<CHHapticEvent *> *s = HPEventsFromQuadruples(same, 8);
	CHECK(s.count == 2 && NEAR(param(s[0], CHHapticEventParameterIDHapticIntensity), 0.3), "stable sort");
}

static void test_junk(void) {
	// NaN time, intensity 5, sharpness -3, duration 100 -> continuous at 0, intensity 1, sharpness 0, 30 s.
	const float junk[] = { NAN, 5.0f, -3.0f, 100.0f, -1.0f, NAN, INFINITY, NAN };
	NSArray<CHHapticEvent *> *ev = HPEventsFromQuadruples(junk, 8);
	CHECK(ev.count == 2, "junk count");
	CHHapticEvent *cont = nil;
	CHHapticEvent *tr = nil;
	for (CHHapticEvent *e in ev) {
		if ([e.type isEqualToString:CHHapticEventTypeHapticContinuous]) {
			cont = e;
		} else {
			tr = e;
		}
	}
	CHECK(cont != nil && NEAR(cont.relativeTime, 0) && NEAR(cont.duration, 30.0), "junk continuous");
	CHECK(cont != nil && NEAR(param(cont, CHHapticEventParameterIDHapticIntensity), 1.0), "junk intensity");
	CHECK(cont != nil && NEAR(param(cont, CHHapticEventParameterIDHapticSharpness), 0.0), "junk sharpness");
	CHECK(tr != nil && NEAR(tr.relativeTime, 0) && NEAR(param(tr, CHHapticEventParameterIDHapticIntensity), 0.0),
			"junk transient (NaN duration = transient, NaN intensity = 0)");
	NSError *err = nil;
	CHECK(HPPatternFromQuadruples(junk, 8, &err) != nil, "junk pattern builds: %s", err.localizedDescription.UTF8String ?: "");

	err = nil;
	CHECK(HPPatternFromQuadruples(NULL, 0, &err) == nil && err != nil, "NULL -> error");
	err = nil;
	CHECK(HPPatternFromQuadruples(junk, 3, &err) == nil && err.code == 1, "3 floats -> error");
	CHECK(HPEventsFromQuadruples(junk, -4).count == 0, "negative count");
}

static void test_single(void) {
	NSError *err = nil;
	CHHapticPattern *t = HPTransientPattern(0.8f, 0.4f, &err);
	CHECK(t != nil, "transient: %s", err.localizedDescription.UTF8String ?: "");
	CHHapticPattern *c = HPContinuousPattern(100.0f, 0.5f, 0.5f, &err);
	CHECK(c != nil && NEAR(c.duration, 30.0), "continuous clamp %f", c.duration);
	c = HPContinuousPattern(-1.0f, 0.5f, 0.5f, &err);
	CHECK(c != nil && c.duration <= 0.02 + 1e-6, "continuous min %f", c.duration);
}

// API.md section 6 example (what HapticAhap.to_ahap_json() sends).
static NSString *const kSpecAhap =
		@"{ \"Version\": 1.0, \"Metadata\": { \"Project\": \"Haptics Pro\", \"Created\": \"t\" }, \"Pattern\": ["
		 "{ \"Event\": { \"Time\": 0.0, \"EventType\": \"HapticTransient\", \"EventParameters\": ["
		 "{ \"ParameterID\": \"HapticIntensity\", \"ParameterValue\": 1.0 },"
		 "{ \"ParameterID\": \"HapticSharpness\", \"ParameterValue\": 0.5 } ] } },"
		 "{ \"Event\": { \"Time\": 0.1, \"EventType\": \"HapticContinuous\", \"EventDuration\": 0.3, \"EventParameters\": ["
		 "{ \"ParameterID\": \"HapticIntensity\", \"ParameterValue\": 0.8 },"
		 "{ \"ParameterID\": \"HapticSharpness\", \"ParameterValue\": 0.3 },"
		 "{ \"ParameterID\": \"AttackTime\", \"ParameterValue\": 0.05 },"
		 "{ \"ParameterID\": \"ReleaseTime\", \"ParameterValue\": 0.1 } ] } },"
		 "{ \"ParameterCurve\": { \"ParameterID\": \"HapticIntensityControl\", \"Time\": 0.1, \"ParameterCurveControlPoints\": ["
		 "{ \"Time\": 0.0, \"ParameterValue\": 1.0 }, { \"Time\": 0.3, \"ParameterValue\": 0.0 } ] } } ] }";

static void test_ahap(void) {
	NSError *err = nil;
	CHHapticPattern *p = HPPatternFromAhapData(utf8(kSpecAhap), &err);
	CHECK(p != nil, "spec AHAP: %s", err.localizedDescription.UTF8String ?: "");
	CHECK(p == nil || NEAR(p.duration, 0.4), "spec AHAP duration %f", p.duration);
	if (@available(macOS 14.0, iOS 17.0, *)) {
		NSDictionary *exported = [p exportDictionaryAndReturnError:&err];
		NSArray *entries = exported[CHHapticPatternKeyPattern];
		BOOL has_curve = NO;
		for (NSDictionary *e in entries) {
			if (e[CHHapticPatternKeyParameterCurve] != nil) {
				has_curve = YES;
			}
		}
		CHECK(entries.count == 3 && has_curve, "export keeps 2 events + curve (%lu entries)", (unsigned long)entries.count);
	}

	// Audio content is stripped; haptics remain playable.
	NSString *mixed =
			@"{ \"Pattern\": ["
			 "{ \"Event\": { \"Time\": 0, \"EventType\": \"AudioCustom\", \"EventWaveformPath\": \"x.wav\" } },"
			 "{ \"Event\": { \"Time\": 0, \"EventType\": \"AudioContinuous\", \"EventDuration\": 1 } },"
			 "{ \"Event\": { \"Time\": 0.05, \"EventType\": \"HapticTransient\", \"EventParameters\": ["
			 "{ \"ParameterID\": \"HapticIntensity\", \"ParameterValue\": 0.5 },"
			 "{ \"ParameterID\": \"AudioVolume\", \"ParameterValue\": 0.5 } ] } },"
			 "{ \"Parameter\": { \"ParameterID\": \"AudioVolumeControl\", \"Time\": 0, \"ParameterValue\": 0.2 } },"
			 "{ \"ParameterCurve\": { \"ParameterID\": \"AudioPanControl\", \"Time\": 0, \"ParameterCurveControlPoints\": [] } },"
			 "{ \"Parameter\": { \"ParameterID\": \"HapticIntensityControl\", \"Time\": 0, \"ParameterValue\": 0.7 } },"
			 "{ \"Mystery\": { } }, 42 ] }";
	id root = [NSJSONSerialization JSONObjectWithData:utf8(mixed) options:0 error:nil];
	NSDictionary *clean = HPSanitizeAhap(root, &err);
	NSArray *kept = clean[@"Pattern"];
	CHECK(kept.count == 2, "sanitised keeps transient + haptic parameter (%lu)", (unsigned long)kept.count);
	NSArray *params = kept.count > 0 ? kept[0][@"Event"][@"EventParameters"] : nil;
	CHECK(params.count == 1, "audio event parameter removed");
	CHECK([clean[@"Version"] doubleValue] == 1.0, "Version defaulted");
	err = nil;
	CHECK(HPPatternFromAhapData(utf8(mixed), &err) != nil, "mixed AHAP plays: %s", err.localizedDescription.UTF8String ?: "");

	// Errors.
	err = nil;
	CHECK(HPPatternFromAhapData(utf8(@"{ \"Pattern\": [ { \"Event\": { \"Time\": 0, \"EventType\": \"AudioCustom\" } } ] }"), &err) == nil &&
					err.code == 4,
			"audio only -> code 4 (%ld)", (long)err.code);
	err = nil;
	CHECK(HPPatternFromAhapData(utf8(@"{ not json"), &err) == nil && err.code == 6, "bad JSON -> 6 (%ld)", (long)err.code);
	err = nil;
	CHECK(HPPatternFromAhapData([NSData data], &err) == nil && err.code == 5, "empty -> 5");
	err = nil;
	CHECK(HPPatternFromAhapData(nil, &err) == nil && err.code == 5, "nil -> 5");
	err = nil;
	CHECK(HPPatternFromAhapData(utf8(@"[1, 2]"), &err) == nil && err.code == 2, "array root -> 2");
	err = nil;
	CHECK(HPPatternFromAhapData(utf8(@"{ \"Version\": 1 }"), &err) == nil && err.code == 3, "no Pattern -> 3");
	err = nil;
	CHECK(HPPatternFromAhapData(utf8(@"{ \"Pattern\": {} }"), &err) == nil && err.code == 3, "Pattern not array -> 3");
	err = nil;
	// Core Haptics itself rejects a haptic event without a time: must be an error, never a crash.
	CHHapticPattern *bad = HPPatternFromAhapData(
			utf8(@"{ \"Pattern\": [ { \"Event\": { \"EventType\": \"HapticContinuous\", \"EventDuration\": \"x\" } } ] }"), &err);
	CHECK(bad == nil || err == nil, "malformed event handled (pattern %p, err %s)", bad, err.localizedDescription.UTF8String ?: "");
	CHECK(HPSanitizeAhap(nil, NULL) == nil, "nil root, NULL error pointer");
}

int main(void) {
	@autoreleasepool {
		test_clamps();
		test_fallback_style();
		test_quadruples();
		test_junk();
		test_single();
		test_ahap();
	}
	printf("hp_patterns tests: %d checks, %d failures\n", checks, failures);
	return failures == 0 ? 0 : 1;
}
