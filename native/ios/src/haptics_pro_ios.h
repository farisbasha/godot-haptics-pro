// Haptics Pro for Godot: the HapticsProIOS GDExtension class (native bridge v1, API.md sections 4.1, 4.2, 4.4).
//
// iOS: registered as the engine singleton "HapticsProIOS"; GDScript reaches it only through
// Engine.get_singleton("HapticsProIOS") (addons/haptics_pro/backends/ios_backend.gd).
// Other platforms (the macOS editor stub): the class is registered but NOT the singleton, so HapticsPro's detection
// falls through to the desktop / gamepad backend; every method is a no-op there.
#pragma once

#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/string.hpp>

namespace godot {

class HapticsProIOS : public Object {
	GDCLASS(HapticsProIOS, Object);

	static HapticsProIOS *signal_target;
	static void _on_native_signal(int p_kind, const char *p_message, void *p_context);

protected:
	static void _bind_methods();

public:
	static constexpr int BRIDGE_VERSION = 1;

	HapticsProIOS();
	~HapticsProIOS();

	// Routes the bridge's haptics_error / engine_reset to this object (the registered singleton).
	void attach_signals();
	void detach_signals();

	// 4.1 shared core (same names / argument order as HapticsProAndroid).
	int bridge_version() const;
	String get_info() const;
	bool is_supported() const;
	Dictionary get_capabilities() const;
	void prepare();
	void impact(int p_style, float p_intensity);
	void selection();
	void notify(int p_type);
	void transient(float p_intensity, float p_sharpness);
	void continuous(float p_duration, float p_intensity, float p_sharpness);
	void stop();

	// 4.2 iOS extras.
	void play_pattern(const PackedFloat32Array &p_events);
	bool play_ahap(const String &p_json);
	bool has_core_haptics() const;
};

} // namespace godot
