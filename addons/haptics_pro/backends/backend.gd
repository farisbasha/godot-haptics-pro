@tool
class_name HapticBackend
extends RefCounted
## Base class for every output backend. All values arriving here are already scaled, clamped and rate-limited
## by the HapticsPro singleton. Each play method returns true when the effect was handed to the hardware/API.

signal error(message: String)

## Node used for timers (scheduled backends). Set by the HapticsPro singleton.
var host: Node
## Global intensity scale, set by HapticsPro. Native semantic calls without an intensity argument
## (selection, notify) ignore it; scheduled backends apply it to their own fixed-strength effects.
var intensity_scale := 1.0


func get_name() -> String:
	return "none"


## Partial capabilities; HapticsPro merges them over defaults (docs/API.md section 1).
func get_capabilities() -> Dictionary:
	return {}


func is_supported() -> bool:
	return false


## True if this backend has a native semantic call for a preset hint: "selection", "notify", "impact".
func has_semantic(kind: String) -> bool:
	return false


func prepare() -> void:
	pass


func impact(style: int, intensity: float) -> bool:
	return false


func selection() -> bool:
	return false


func notify(type: int) -> bool:
	return false


func transient(intensity: float, sharpness: float) -> bool:
	return false


func continuous(duration: float, intensity: float, sharpness: float) -> bool:
	return false


func play_pattern(pattern: HapticPattern) -> bool:
	return false


## `data` = AHAP dictionary already intensity-scaled and audio-stripped; `pattern` = the same as a HapticPattern
## (already scaled) for backends without native AHAP.
func play_ahap(data: Dictionary, pattern: HapticPattern) -> bool:
	return play_pattern(pattern)


func stop() -> void:
	pass
