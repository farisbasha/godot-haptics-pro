@tool
extends EditorPlugin

const C := preload("res://addons/haptics_pro/constants.gd")
const AndroidExport := preload("res://addons/haptics_pro/export/android_export_plugin.gd")

var _android_export: EditorExportPlugin


func _enter_tree() -> void:
	_android_export = AndroidExport.new()
	add_export_plugin(_android_export)


func _exit_tree() -> void:
	if _android_export:
		remove_export_plugin(_android_export)
		_android_export = null


func _enable_plugin() -> void:
	add_autoload_singleton(C.AUTOLOAD_NAME, C.ADDON_DIR + "/haptics_pro.gd")


func _disable_plugin() -> void:
	remove_autoload_singleton(C.AUTOLOAD_NAME)
