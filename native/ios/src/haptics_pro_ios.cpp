// Haptics Pro for Godot: HapticsProIOS implementation. All platform work is in hp_bridge.m (C facade hp_bridge.h).
#include "haptics_pro_ios.h"

#include "hp_bridge.h"

using namespace godot;

HapticsProIOS::HapticsProIOS() {}

HapticsProIOS::~HapticsProIOS() {
	if (signal_target == this) {
		detach_signals();
	}
}

HapticsProIOS *HapticsProIOS::signal_target = nullptr;

// Only the engine singleton receives native signals (a script may still instantiate extra objects of the class).
void HapticsProIOS::attach_signals() {
	signal_target = this;
	hp_set_signal_handler(&HapticsProIOS::_on_native_signal, this);
}

void HapticsProIOS::detach_signals() {
	hp_set_signal_handler(nullptr, nullptr);
	signal_target = nullptr;
}

// Called on the main thread by the bridge; emission is deferred so it never re-enters a running GDScript call.
void HapticsProIOS::_on_native_signal(int p_kind, const char *p_message, void *p_context) {
	HapticsProIOS *self = static_cast<HapticsProIOS *>(p_context);
	if (self == nullptr) {
		return;
	}
	if (p_kind == HP_SIGNAL_ENGINE_RESET) {
		self->call_deferred("emit_signal", "engine_reset");
	} else {
		self->call_deferred("emit_signal", "haptics_error", String::utf8(p_message ? p_message : ""));
	}
}

void HapticsProIOS::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bridge_version"), &HapticsProIOS::bridge_version);
	ClassDB::bind_method(D_METHOD("get_info"), &HapticsProIOS::get_info);
	ClassDB::bind_method(D_METHOD("is_supported"), &HapticsProIOS::is_supported);
	ClassDB::bind_method(D_METHOD("get_capabilities"), &HapticsProIOS::get_capabilities);
	ClassDB::bind_method(D_METHOD("prepare"), &HapticsProIOS::prepare);
	ClassDB::bind_method(D_METHOD("impact", "style", "intensity"), &HapticsProIOS::impact);
	ClassDB::bind_method(D_METHOD("selection"), &HapticsProIOS::selection);
	ClassDB::bind_method(D_METHOD("notify", "type"), &HapticsProIOS::notify);
	ClassDB::bind_method(D_METHOD("transient", "intensity", "sharpness"), &HapticsProIOS::transient);
	ClassDB::bind_method(D_METHOD("continuous", "duration", "intensity", "sharpness"), &HapticsProIOS::continuous);
	ClassDB::bind_method(D_METHOD("stop"), &HapticsProIOS::stop);
	ClassDB::bind_method(D_METHOD("play_pattern", "events"), &HapticsProIOS::play_pattern);
	ClassDB::bind_method(D_METHOD("play_ahap", "json"), &HapticsProIOS::play_ahap);
	ClassDB::bind_method(D_METHOD("has_core_haptics"), &HapticsProIOS::has_core_haptics);

	ADD_SIGNAL(MethodInfo("haptics_error", PropertyInfo(Variant::STRING, "message")));
	ADD_SIGNAL(MethodInfo("engine_reset"));
}

int HapticsProIOS::bridge_version() const {
	return BRIDGE_VERSION;
}

String HapticsProIOS::get_info() const {
	char buf[256];
	hp_info(buf, sizeof(buf));
	return String::utf8(buf);
}

bool HapticsProIOS::is_supported() const {
	return hp_is_supported();
}

Dictionary HapticsProIOS::get_capabilities() const {
	// API.md 4.4 iOS keys; GDScript merges them into the full capabilities() dictionary.
	const bool core = hp_has_core_haptics();
	const bool supported = hp_is_supported();
	char os[48];
	hp_os_version(os, sizeof(os));
	Dictionary d;
	d["core_haptics"] = core;
	d["has_vibrator"] = supported;
	// iOS 13+ impactOccurredWithIntensity is real intensity control on any Taptic iPhone (the library needs iOS 13).
	d["amplitude_control"] = supported;
	d["sharpness"] = core;
	d["ahap"] = core;
	d["native_patterns"] = core;
	d["os_version"] = String::utf8(os);
	return d;
}

void HapticsProIOS::prepare() {
	hp_prepare();
}

void HapticsProIOS::impact(int p_style, float p_intensity) {
	hp_impact(p_style, p_intensity);
}

void HapticsProIOS::selection() {
	hp_selection();
}

void HapticsProIOS::notify(int p_type) {
	hp_notify(p_type);
}

void HapticsProIOS::transient(float p_intensity, float p_sharpness) {
	hp_transient(p_intensity, p_sharpness);
}

void HapticsProIOS::continuous(float p_duration, float p_intensity, float p_sharpness) {
	hp_continuous(p_duration, p_intensity, p_sharpness);
}

void HapticsProIOS::stop() {
	hp_stop();
}

void HapticsProIOS::play_pattern(const PackedFloat32Array &p_events) {
	hp_play_pattern(p_events.ptr(), (int)p_events.size());
}

bool HapticsProIOS::play_ahap(const String &p_json) {
	const CharString utf8 = p_json.utf8();
	return hp_play_ahap(utf8.get_data(), (size_t)utf8.length());
}

bool HapticsProIOS::has_core_haptics() const {
	return hp_has_core_haptics();
}
