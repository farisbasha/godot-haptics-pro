// Haptics Pro for Godot: pure Core Haptics conversions (no Godot, no UIKit).
//
// Everything here only builds CHHaptic* objects from plain values, so it compiles for iOS (the extension) and for the
// macOS host (the unit-test harness in native/ios/tests). Inputs are treated as hostile: NaN / inf / negative values are
// sanitised, never trusted (API.md section 4: natives clamp defensively and never crash on out-of-range values).
#pragma once

#import <CoreHaptics/CoreHaptics.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

extern NSErrorDomain const HPErrorDomain;

// Shortest / longest continuous event (API.md: continuous duration clamped 0.01..30 s).
#define HP_CONTINUOUS_MIN 0.01f
#define HP_CONTINUOUS_MAX 30.0f

// 0..1; NaN -> 0, +inf -> 1.
float HPClamp01(float v);
// Event start time in seconds: >= 0 and finite (NaN / -inf / negative -> 0, +inf -> 0).
float HPSanitizeTime(float t);
// Continuous duration in seconds: 0.01..30 (NaN / <= 0 -> 0.01).
float HPClampContinuousDuration(float d);

// UIImpactFeedbackStyle (0 LIGHT, 1 MEDIUM, 2 HEAVY, 3 SOFT, 4 RIGID) clamped to 0..4 (NaN-free ints only).
int HPClampImpactStyle(int style);
// Transient fallback without Core Haptics (API.md 4.2): sharpness < 0.3 SOFT, < 0.7 MEDIUM, else RIGID.
int HPFallbackImpactStyle(float sharpness);

// One CHHapticEvent. duration <= 0 (or NaN) = transient, > 0 = continuous of HPClampContinuousDuration(duration).
CHHapticEvent *HPMakeEvent(float time, float intensity, float sharpness, float duration);

// Flat (time_s, intensity, sharpness, duration_s) quadruples -> events, sorted by time. Trailing values that do not
// make a full quadruple are ignored.
NSArray<CHHapticEvent *> *HPEventsFromQuadruples(const float *_Nullable values, NSInteger count);
// Same, as one pattern. nil + error for an empty event list or a Core Haptics rejection.
CHHapticPattern *_Nullable HPPatternFromQuadruples(const float *_Nullable values, NSInteger count,
		NSError *_Nullable *_Nullable error);

CHHapticPattern *_Nullable HPTransientPattern(float intensity, float sharpness, NSError *_Nullable *_Nullable error);
CHHapticPattern *_Nullable HPContinuousPattern(float duration, float intensity, float sharpness,
		NSError *_Nullable *_Nullable error);

// Validates an AHAP document (already JSON-decoded) and returns a haptics-only deep copy: AudioCustom /
// AudioContinuous events and Audio* parameters / curves are removed (the engine runs playsHapticsOnly).
// nil + error when the root is not an object, "Pattern" is missing / not an array, or no haptic event remains.
NSDictionary *_Nullable HPSanitizeAhap(id _Nullable root, NSError *_Nullable *_Nullable error);
// UTF-8 AHAP JSON -> sanitised CHHapticPattern. nil + error on a parse / validation / Core Haptics error.
CHHapticPattern *_Nullable HPPatternFromAhapData(NSData *_Nullable json, NSError *_Nullable *_Nullable error);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
