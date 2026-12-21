@tool
class_name HapticsProConstants
extends RefCounted
## Every brand-specific name lives here. Renaming the package = edit this file, rename the addon folder,
## plugin.cfg and the native class names (see docs/API.md).

const DISPLAY_NAME := "Haptics Pro for Godot"
const PLUGIN_NAME := "Haptics Pro"
const VERSION := "0.1.0"
const ADDON_DIR := "res://addons/haptics_pro"
const AUTOLOAD_NAME := "HapticsPro"
const IOS_SINGLETON := "HapticsProIOS"
const ANDROID_SINGLETON := "HapticsProAndroid"
const PATTERN_FORMAT := "haptics_pro.pattern"
const PATTERN_FORMAT_VERSION := 1
const BRIDGE_VERSION := 1
const ANDROID_AAR_DEBUG := "haptics_pro/android/bin/haptics_pro-debug.aar"
const ANDROID_AAR_RELEASE := "haptics_pro/android/bin/haptics_pro-release.aar"
