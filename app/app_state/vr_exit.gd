## X-PERC-9. Only an explicitly prepared debug pack may load the optional
## session bridge beside the executable. Source runs use the local build.
extends RefCounted

const DIRECTORY := "res://native/vr_exit/"
const DESCRIPTOR := DIRECTORY + "vr_exit.gdextension"
const LIBRARIES := {"linux": "libopenrc_vr_exit.so", "windows": "openrc_vr_exit.dll"}
const LICENSE := DIRECTORY + "LICENSE.godot-cpp.md"
const EXIT_CLASS := &"OpenRCSessionExit"


static func matches_pin(path: String, digest: String) -> bool:
	return digest.length() == 64 and FileAccess.file_exists(path) and FileAccess.get_sha256(path) == digest


static func load_bridge() -> RefCounted:
	if not FileAccess.file_exists(DESCRIPTOR):
		return null
	if OS.has_feature("template"):
		var library: String = LIBRARIES.get(OS.get_name().to_lower(), "")
		var pin := DIRECTORY + library + ".sha256"
		if not OS.is_debug_build() or library.is_empty() or not FileAccess.file_exists(pin):
			return null
		var path := OS.get_executable_path().get_base_dir().path_join(library)
		if not matches_pin(path, FileAccess.get_file_as_string(pin)):
			return null
	if not ClassDB.class_exists(EXIT_CLASS):
		GDExtensionManager.load_extension(DESCRIPTOR)
	return ClassDB.instantiate(EXIT_CLASS) if ClassDB.class_exists(EXIT_CLASS) else null
