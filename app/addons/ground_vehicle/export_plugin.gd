@tool
extends EditorExportPlugin

const STAGING_ENV := "OPENRC_GROUND_MACOS_EXPORT"
const RECEIPT_DIRECTORY := "res://native/ground_vehicle/macos/"


func _get_name() -> String:
	return "ground_vehicle_export"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform.get_os_name() == "macOS"


func _get_export_options_overrides(platform: EditorExportPlatform) -> Dictionary:
	var staging := OS.get_environment(STAGING_ENV)
	if not _supports_platform(platform) or staging.is_empty():
		return {}
	return {"custom_template/release": staging.path_join("macos.zip")}


func _export_begin(features: PackedStringArray, is_debug: bool, _path: String, _flags: int) -> void:
	var staging := OS.get_environment(STAGING_ENV)
	if not features.has("macos") or is_debug or staging.is_empty():
		return
	for name: String in ["build-receipt.json", "LICENSE.godot-cpp.md"]:
		var bytes := FileAccess.get_file_as_bytes(staging.path_join(name))
		if bytes.is_empty():
			push_error("Missing Mac ground export input: " + name)
			return
		add_file(RECEIPT_DIRECTORY + name, bytes, false)
	print("OPENRC_MACOS_GROUND_PACKAGE_STAGED")
