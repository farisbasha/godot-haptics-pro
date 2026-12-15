// Haptics Pro for Godot: plain-C facade over the iOS haptics bridge (UIKit feedback generators + Core Haptics).
//
// The Godot class (haptics_pro_ios.cpp) only calls these functions, so it stays plain C++; all Objective-C lives in
// hp_bridge.m / hp_patterns.m (built with -fobjc-arc -fmodules, which auto-links UIKit and CoreHaptics).
// On non-iOS targets (the macOS editor stub) every function is a no-op and the queries return false.
//
// Threading: every function may be called from any thread and never blocks. UIKit generators and the CHHapticEngine are
// touched on the main thread only (calls from other threads are dispatched there asynchronously).
#pragma once

#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
	HP_SIGNAL_ERROR = 0, // message = human readable error
	HP_SIGNAL_ENGINE_RESET = 1, // message = ""
};

// Signal sink (haptics_error / engine_reset). Always invoked on the main thread. Pass NULL to detach (on deinit).
typedef void (*hp_signal_fn)(int kind, const char *message_utf8, void *context);
void hp_set_signal_handler(hp_signal_fn fn, void *context);

bool hp_is_supported(void); // Core Haptics hardware OR iPhone idiom (API.md 4.1)
bool hp_has_core_haptics(void); // CHHapticEngine.capabilitiesForHardware.supportsHaptics
bool hp_is_simulator(void);
// UTF-8 strings, written into buf (always NUL-terminated); returns the full length.
size_t hp_os_version(char *buf, size_t size);
size_t hp_info(char *buf, size_t size);

void hp_prepare(void);
void hp_impact(int style, float intensity);
void hp_selection(void);
void hp_notify(int type);
void hp_transient(float intensity, float sharpness);
void hp_continuous(float duration, float intensity, float sharpness);
// Flat (time_s, intensity, sharpness, duration_s) quadruples; copied before returning.
void hp_play_pattern(const float *values, int count);
// AHAP JSON text (UTF-8, need not be NUL-terminated). false on parse error / no Core Haptics / engine or player error
// (errors also go to the signal sink). Off the main thread only parse errors are reported synchronously.
bool hp_play_ahap(const char *json_utf8, size_t length);
void hp_stop(void);

#ifdef __cplusplus
}
#endif
