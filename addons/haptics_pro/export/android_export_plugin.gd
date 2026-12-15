@tool
extends EditorExportPlugin
## Android plugin v2 packaging: hands the HapticsProAndroid AAR (built by the Android lane) to the Gradle
## build and adds the VIBRATE permission. Does nothing when the AARs are not present.

const C := preload("res://addons/haptics_pro/constants.gd")


func _get_name() -> String:
	return C.ANDROID_SINGLETON


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


func _get_android_libraries(platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
	var rel: String = C.ANDROID_AAR_DEBUG if debug else C.ANDROID_AAR_RELEASE
	if not FileAccess.file_exists("res://addons/" + rel):
		return PackedStringArray()
	return PackedStringArray([rel])


func _get_android_manifest_element_contents(platform: EditorExportPlatform, debug: bool) -> String:
	return "<uses-permission android:name=\"android.permission.VIBRATE\" />\n"
