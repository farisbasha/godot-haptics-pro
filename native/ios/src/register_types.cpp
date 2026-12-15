// Haptics Pro for Godot: GDExtension entry point (entry_symbol haptics_pro_library_init, see
// addons/haptics_pro/ios/haptics_pro.gdextension). On iOS the library is a static .xcframework and Godot's iOS exporter
// registers this symbol in the generated Xcode project.
#include "haptics_pro_ios.h"

#include <gdextension_interface.h>
#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/core/memory.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

static HapticsProIOS *haptics_pro_instance = nullptr;

static void initialize_haptics_pro_module(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(HapticsProIOS);
#if defined(IOS_ENABLED)
	// Only a real iOS build exposes the singleton: HapticsPro picks its backend by Engine.has_singleton(), so a
	// singleton on the macOS editor stub would hide the desktop / gamepad backend.
	haptics_pro_instance = memnew(HapticsProIOS);
	haptics_pro_instance->attach_signals();
	Engine::get_singleton()->register_singleton("HapticsProIOS", haptics_pro_instance);
#endif
}

static void uninitialize_haptics_pro_module(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	if (haptics_pro_instance != nullptr) {
		haptics_pro_instance->detach_signals();
		Engine::get_singleton()->unregister_singleton("HapticsProIOS");
		memdelete(haptics_pro_instance);
		haptics_pro_instance = nullptr;
	}
}

extern "C" {
GDExtensionBool GDE_EXPORT haptics_pro_library_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
		const GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_haptics_pro_module);
	init_obj.register_terminator(uninitialize_haptics_pro_module);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
