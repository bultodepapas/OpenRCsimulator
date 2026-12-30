## X-PERC-9.3a. Use the editor with --main-pack and this external script.
## The paired test and its raw keyboard input stay outside the game ZIP.
extends "../../app/tests/test_vr_flight.gd"

const Build := preload("res://app_state/build_info.gd")


func _initialize() -> void:
	var settings := {
		"application/config/name": "OpenRC Simulator VR",
		"application/config/use_custom_user_dir": true,
		"application/config/custom_user_dir_name": "OpenRC Simulator VR",
		"rendering/renderer/rendering_method": "mobile",
		"rendering/rendering_device/driver.windows": "vulkan",
		"xr/openxr/enabled": true,
		"xr/shaders/enabled": true,
		"xr/openxr/startup_alert": false,
		"xr/openxr/reference_space": 1,
	}
	for key in settings:
		if ProjectSettings.get_setting(key) != settings[key]:
			push_error("Unexpected VR edition setting: " + key)
			quit(1)
			return
	if not OS.has_feature("openrc_vr_experimental") or Build.current().get("variant") != "openrc_vr_experimental" \
			or not OS.get_user_data_dir().ends_with("/OpenRC Simulator VR") \
			or ProjectSettings.get_setting("application/config/project_settings_override.template") == "user://renderer.cfg" \
			or Build.launch_args(PackedStringArray()) != PackedStringArray(["--vr-pilot"]) \
			or not Build.launch_args(PackedStringArray(["--vr-setup"])).is_empty() \
			or FileAccess.file_exists("res://telemetry_release.json"):
		push_error("Expected the private VR edition and its separate profile")
		quit(1)
		return
	print("VR_EDITION verified pack settings and launch modes")
	super._initialize()
