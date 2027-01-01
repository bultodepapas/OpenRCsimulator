## X-PERC-9. The exported game must pin the optional session bridge.
## Source runs use the local build.
extends RefCounted

const DIRECTORY := "res://native/vr_exit/"
const DESCRIPTOR := DIRECTORY + "vr_exit.gdextension"
const LIBRARIES := {"linux": "libopenrc_vr_exit.so", "windows": "openrc_vr_exit.dll"}
const LICENSE := DIRECTORY + "LICENSE.godot-cpp.md"
const EXIT_CLASS := &"OpenRCSessionExit"
const BuildInfo := preload("res://app_state/build_info.gd")


static func matches_pin(path: String, digest: String) -> bool:
	return digest.length() == 64 and FileAccess.file_exists(path) and FileAccess.get_sha256(path) == digest


static func descriptor(platform: String) -> String:
	return '[configuration]\nentry_symbol = "openrc_vr_exit_init"\ncompatibility_minimum = "4.8"\n' \
		+ '\n[libraries]\n%s.x86_64 = "res://%s"\n' % [platform, LIBRARIES[platform]]


static func load_bridge() -> RefCounted:
	if not FileAccess.file_exists(DESCRIPTOR):
		return null
	if OS.has_feature("template"):
		var platform := OS.get_name().to_lower()
		var library: String = LIBRARIES.get(platform, "")
		if library.is_empty():
			return null
		var digest := ""
		if OS.is_debug_build():
			var pin := DIRECTORY + library + ".sha256"
			if FileAccess.file_exists(pin):
				digest = FileAccess.get_file_as_string(pin)
		elif OS.has_feature(BuildInfo.VR_VARIANT) and FileAccess.get_file_as_string(DESCRIPTOR) == descriptor(platform):
			digest = BuildInfo.current().get("vr_bridge_sha256", "")
		else:
			return null
		var path := OS.get_executable_path().get_base_dir().path_join(library)
		if not matches_pin(path, digest):
			return null
	if not ClassDB.class_exists(EXIT_CLASS):
		GDExtensionManager.load_extension(DESCRIPTOR)
	return ClassDB.instantiate(EXIT_CLASS) if ClassDB.class_exists(EXIT_CLASS) else null
