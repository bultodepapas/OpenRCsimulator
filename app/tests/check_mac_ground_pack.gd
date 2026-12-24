## Run from an empty project with the exported Mac PCK and release staging directory.
extends SceneTree


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not ProjectSettings.load_resource_pack(args[0], true):
		printerr("Could not mount Mac ground vehicle pack")
		quit(1)
		return
	var directory := "res://native/ground_vehicle/macos/"
	for name: String in ["openrc_ground_vehicle.gdextension", "build-receipt.json", "LICENSE.godot-cpp.md"]:
		var expected := FileAccess.get_sha256(args[1].path_join(name))
		if expected.is_empty() or FileAccess.get_sha256(directory + name) != expected:
			printerr("Missing or different Mac ground release file ", name)
			quit(1)
			return
	if FileAccess.file_exists(directory + "libopenrc_ground_vehicle.dylib"):
		printerr("Pack shadows the signed Mac ground library")
		quit(1)
		return
	print("Mac ground release resources verified")
	quit(0)
