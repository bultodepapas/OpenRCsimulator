# Adds res://build_info.json to every exported pack (research 21: add_file() needs no file in the tree and no
# include_filter). The values come from export.sh, computed once, so the app, the trace header and the ZIP name
# agree. An export without them (by hand from the editor) is marked "export-manual" with a warning.
@tool
extends EditorExportPlugin

const BuildInfo := preload("res://app_state/build_info.gd")
const TelemetryRelease := preload("res://telemetry/telemetry_release.gd")
const VrExit := preload("res://app_state/vr_exit.gd")


func _get_name() -> String:
	return "build_info"


func _export_begin(_features: PackedStringArray, is_debug: bool, _path: String, _flags: int) -> void:
	var describe := OS.get_environment("OPENRC_BUILD_DESCRIBE")
	if describe == "":
		describe = "export-manual"
		push_warning("build_info: OPENRC_BUILD_* not set (export by hand?): the build says \"export-manual\"")
	var info := {
		format = BuildInfo.FORMAT,
		describe = describe,
		commit = OS.get_environment("OPENRC_BUILD_COMMIT"),
		dirty = OS.get_environment("OPENRC_BUILD_DIRTY") == "1",
		commit_date = OS.get_environment("OPENRC_BUILD_DATE"),
	}
	if _features.has(BuildInfo.RT_VARIANT):
		info.variant = BuildInfo.RT_VARIANT
	elif _features.has(BuildInfo.VR_VARIANT):
		info.variant = BuildInfo.VR_VARIANT
	# The desktop ZIP ships no XR library. Bind the optional companion to
	# this exact export without putting it in Godot's extension list.
	if not is_debug and not info.has("variant") and _features.has("x86_64"):
		for platform: String in VrExit.LIBRARIES:
			if _features.has(platform):
				var pin := OS.get_environment("OPENRC_VR_PIN_" + platform.to_upper())
				if pin.length() == 64 and pin.is_valid_hex_number(false):
					add_file(VrExit.DESCRIPTOR, VrExit.descriptor(platform).to_utf8_buffer(), false)
					info.vr_bridge_sha256 = pin
	add_file(BuildInfo.PATH, (JSON.stringify(info, "  ") + "\n").to_utf8_buffer(), false)
	if is_debug and _features.has("x86_64") and OS.get_environment("OPENRC_VR_PACKAGE_EXIT") == "1" \
			and (not _features.has("windows") or _features.has(BuildInfo.VR_VARIANT)):
		for platform: String in VrExit.LIBRARIES:
			if _features.has(platform):
				_add_vr_exit(VrExit.LIBRARIES[platform])
				break
	var club := OS.get_environment("OPENRC_CLUB_DIRECTORY")
	if not is_debug and not club.is_empty():
		_add_club(_features, club)
	# An editor export must not pick up an operator's environment by accident.
	if not info.has("variant") and not is_debug and not info.dirty and OS.get_environment("GITHUB_ACTIONS") == "true" \
			and OS.get_environment("OPENRC_TELEMETRY_RELEASE_TAG") == describe:
		_add_telemetry_release()


## Legacy debug exports carry their own helper and license.
func _add_vr_exit(library: String) -> void:
	var path := VrExit.DIRECTORY + library
	for file: String in [path, VrExit.DESCRIPTOR, VrExit.LICENSE]:
		if not FileAccess.file_exists(file):
			push_error("Missing VR exit build input: " + file)
			return
	var digest := FileAccess.get_sha256(path)
	var descriptor := FileAccess.get_file_as_string(VrExit.DESCRIPTOR)
	if digest.length() != 64 or not descriptor.contains(path):
		push_error("Invalid VR exit build. Rebuild the helper for this target.")
		return
	add_shared_object(path, PackedStringArray(), "")
	add_file(VrExit.DESCRIPTOR, descriptor.replace(path, "res://" + library).to_utf8_buffer(), false)
	add_file(path + ".sha256", digest.to_utf8_buffer(), false)
	add_file(VrExit.LICENSE, FileAccess.get_file_as_bytes(VrExit.LICENSE), false)


func _add_club(features: PackedStringArray, club: String) -> void:
	var package := preload("res://networking/club_package.gd")
	for platform: String in package.FILES:
		if not features.has(platform.to_lower()):
			continue
		var pins := {}
		for file: String in package.FILES[platform]:
			var digest := FileAccess.get_sha256(club.path_join(file))
			if digest.length() != 64:
				push_error("Missing Club runtime file: " + file)
				return
			pins[file] = digest
		add_file(package.PINS, JSON.stringify(pins).to_utf8_buffer(), false)
		return
	push_error("Unknown Club export platform")


## TELEM-02: the receiving service's HTTPS endpoint, operator name and contact let an approved release offer
## telemetry (telemetry/telemetry_release.gd decides at run time). Without all three nothing is packed and the build
## never offers it; a partial or invalid set is reported and also packs nothing.
func _add_telemetry_release() -> void:
	var endpoint := OS.get_environment("OPENRC_TELEMETRY_ENDPOINT").strip_edges()
	var operator := OS.get_environment("OPENRC_TELEMETRY_OPERATOR").strip_edges()
	var contact := OS.get_environment("OPENRC_TELEMETRY_CONTACT").strip_edges()
	if endpoint == "" and operator == "" and contact == "":
		return
	# The same rules the game applies at run time, so a packed configuration is one the release can actually use
	# (export.sh refuses an invalid set before exporting; this guards exports started another way).
	if not TelemetryRelease.valid_endpoint(endpoint, false) or not TelemetryRelease.valid_text(operator) \
			or not TelemetryRelease.valid_text(contact):
		push_error("telemetry: OPENRC_TELEMETRY_ENDPOINT (https://host/path, not loopback, no query), _OPERATOR and _CONTACT must all be set; this build will not offer telemetry")
		return
	var release := {format = "openrc-telemetry-release v1", endpoint = endpoint, operator = operator, contact = contact}
	add_file("res://telemetry_release.json", (JSON.stringify(release, "  ") + "\n").to_utf8_buffer(), false)
