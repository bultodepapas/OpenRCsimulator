# CAM-17: the player's camera preferences, stored as optional keys of display.cfg [camera] (app_state/
# display_preferences.gd). Presentation only. Home flights receive them through main.gd/helicopter_main.gd
# `camera_preferences`; direct and automation routes never read them, so captures and traces keep their pictures.
extends RefCounted

const OsdProfiles := preload("res://render/fpv/osd/osd_profiles.gd")
const VEHICLE_GIMBAL_MODES := ["inherit", "fixed", "manual", "stabilized_follow", "stabilized_lock"]
const GIMBAL_MODES := ["manual", "fixed"]
const AXIS_MODES := ["angle", "rate"]
const AXIS_INVERSION := ["none", "yaw", "pitch", "both"]
const GLASS_STRENGTHS := [0, 25, 50, 75, 100]
## Zero selects the HFOV authored by the installed mount.
const ONBOARD_FOVS := [0, 65, 75, 90, 105, 120, 135, 150]
const GLASS_MODES := ["clear", "realistic"]
const PilotCamera := preload("res://render/pilot_camera.gd")

## The view a Home flight starts in (D1: the pilot view stays the default).
const VIEWS: Array[String] = ["pilot", "chase", "flyby", "orbit", "fpv"]
## The pilot view's widest vertical FOV (deg), which the auto-zoom narrows from. 50° stays the default until CAM-22;
## about 31° is orthoscopic on a 27-inch 16:9 screen seen from 60 cm (CAM-AUD-2026-10-24).
const FOVS: Array[int] = [30, 35, 40, 45, 50, 55, 60, 70]
## Multipliers of the orbit's mouse and stick turn rate, and of the chase boom.
const SENSITIVITIES: Array[float] = [0.5, 0.75, 1.0, 1.5, 2.0]
const CHASE_DISTANCES: Array[float] = [0.6, 0.8, 1.0, 1.25, 1.5]
const CREATOR_ADVANCE := "creator_front_advance_mm"
const MAX_CREATOR_ADVANCE_MM := 100
const MOUNT_CHOICES := {
	"camera_onboard_hfov": ONBOARD_FOVS, "camera_gimbal_mode": GIMBAL_MODES,
	"camera_gimbal_axis_mode": AXIS_MODES, "camera_gimbal_inversion": AXIS_INVERSION,
	"camera_gimbal_sensitivity": SENSITIVITIES, "camera_cockpit_glass": GLASS_MODES,
	"camera_glass_strength": GLASS_STRENGTHS,
}
## CAM-18 magnifier inset modes (mirrors render/camera/magnifier.gd MODES).
const MAGNIFIER_MODES: Array[String] = ["off", "auto", "on"]
## CAM-06/06b/28 pilot aids: off (today's picture) until the pilot chooses them in CAM-22.
const DEFAULTS := {
	"camera_view": "pilot",
	"camera_fpv_mounts": {},
	"camera_fpv_mount_settings": {},
	"camera_osd_profile": "off",
	"camera_osd_layouts": {},
	"camera_world_guides": false,
	"camera_osd_screen": 1,
	"camera_osd_units": "metric",
	"camera_cockpit_glass": "clear",
	"camera_glass_strength": 50,
	"camera_onboard_hfov": 0,
	"camera_gimbal_mode": "manual",
	"camera_vehicle_gimbal_mode": "inherit",
	"camera_gimbal_axis_mode": "angle",
	"camera_gimbal_inversion": "none",
	"camera_gimbal_sensitivity": 1.0,
	"camera_gimbal_devices": {},
	"camera_fov": 50,
	"camera_auto_zoom": true,
	"camera_zoom_law": "constant",
	"camera_horizon_bias": false,
	"camera_overhead_smoothing": false,
	"camera_magnifier": "off",
	"camera_chase_distance": 1.0,
	"camera_sensitivity": 1.0,
	"camera_invert_y": false,
}


## Fixed lenses admit cropping up to their authored horizontal field. Variable lenses supply their travel.
static func onboard_hfov(preference: int, authored: float, minimum := 0.0, maximum := 0.0) -> float:
	if preference == 0 or preference not in ONBOARD_FOVS:
		return authored
	return clampf(float(preference), minimum, maximum if maximum > 0.0 else authored)


## Errors for the camera keys present in `raw` (absent keys take their defaults).
static func errors(raw: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for spec: Array in [["camera_osd_profile", OsdProfiles.PROFILES], ["camera_osd_units", OsdProfiles.UNIT_SYSTEMS],
			["camera_cockpit_glass", GLASS_MODES], ["camera_gimbal_mode", GIMBAL_MODES], ["camera_vehicle_gimbal_mode", VEHICLE_GIMBAL_MODES],
			["camera_gimbal_axis_mode", AXIS_MODES], ["camera_gimbal_inversion", AXIS_INVERSION]]:
		var choice: Variant = raw.get(spec[0], DEFAULTS[spec[0]])
		if typeof(choice) != TYPE_STRING or choice not in spec[1]:
			out.append("Invalid %s" % spec[0])
	for spec: Array in [["camera_glass_strength", GLASS_STRENGTHS], ["camera_onboard_hfov", ONBOARD_FOVS]]:
		var level: Variant = raw.get(spec[0], DEFAULTS[spec[0]])
		if typeof(level) != TYPE_INT or level not in spec[1]:
			out.append("Invalid %s" % spec[0])
	if not OsdProfiles.valid_layouts(raw.get("camera_osd_layouts", {})):
		out.append("Invalid FPV instrument layout")
	var screen: Variant = raw.get("camera_osd_screen", DEFAULTS.camera_osd_screen)
	if typeof(screen) != TYPE_INT or screen < 1 or screen > OsdProfiles.SCREEN_COUNT:
		out.append("Invalid FPV OSD screen")
	if not _valid_device_axes(raw.get("camera_gimbal_devices", {})):
		out.append("Invalid device or conflicting FPV controller axes")
	var mount_settings: Variant = raw.get("camera_fpv_mount_settings", {})
	if not mount_settings is Dictionary or mount_settings != recover_mount_settings(mount_settings):
		out.append("Invalid aircraft camera mount settings")
	if not _valid_saved_mounts(raw.get("camera_fpv_mounts", {})):
		out.append("camera_fpv_mounts contains an invalid aircraft, model revision or mount")
	if typeof(raw.get("camera_view", DEFAULTS.camera_view)) != TYPE_STRING or raw.get("camera_view", DEFAULTS.camera_view) not in VIEWS:
		out.append("camera_view must be one of %s" % ", ".join(VIEWS))
	if typeof(raw.get("camera_fov", DEFAULTS.camera_fov)) != TYPE_INT or raw.get("camera_fov", DEFAULTS.camera_fov) not in FOVS:
		out.append("camera_fov must be one of the offered fields of view")
	if typeof(raw.get("camera_magnifier", DEFAULTS.camera_magnifier)) != TYPE_STRING or raw.get("camera_magnifier", DEFAULTS.camera_magnifier) not in MAGNIFIER_MODES:
		out.append("camera_magnifier must be off, auto or on")
	if typeof(raw.get("camera_zoom_law", DEFAULTS.camera_zoom_law)) != TYPE_STRING or raw.get("camera_zoom_law", DEFAULTS.camera_zoom_law) not in PilotCamera.ZOOM_LAWS:
		out.append("camera_zoom_law must be constant, partial or gentle")
	for key: String in ["camera_world_guides", "camera_auto_zoom", "camera_invert_y", "camera_horizon_bias", "camera_overhead_smoothing"]:
		if typeof(raw.get(key, DEFAULTS[key])) != TYPE_BOOL:
			out.append("%s must be a boolean" % key)
	for pair: Array in [["camera_chase_distance", CHASE_DISTANCES], ["camera_sensitivity", SENSITIVITIES], ["camera_gimbal_sensitivity", SENSITIVITIES]]:
		var value: Variant = raw.get(pair[0], DEFAULTS[pair[0]])
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not (pair[1] as Array).any(func(v: float) -> bool: return is_equal_approx(v, float(value))):
			out.append("%s must be one of the offered values" % pair[0])
	return out


## The camera keys of `raw`, normalized; call after errors() is empty.
static func normalized(raw: Dictionary) -> Dictionary:
	return {
		"camera_view": str(raw.get("camera_view", DEFAULTS.camera_view)),
		"camera_fpv_mount_settings": (raw.get("camera_fpv_mount_settings", {}) as Dictionary).duplicate(true),
		"camera_fpv_mounts": (raw.get("camera_fpv_mounts", {}) as Dictionary).duplicate(true),
		"camera_glass_strength": int(raw.get("camera_glass_strength", DEFAULTS.camera_glass_strength)),
		"camera_onboard_hfov": int(raw.get("camera_onboard_hfov", DEFAULTS.camera_onboard_hfov)),
		"camera_world_guides": bool(raw.get("camera_world_guides", false)),
		"camera_osd_layouts": (raw.get("camera_osd_layouts", {}) as Dictionary).duplicate(true),
		"camera_osd_profile": str(raw.get("camera_osd_profile", DEFAULTS.camera_osd_profile)),
		"camera_osd_screen": int(raw.get("camera_osd_screen", DEFAULTS.camera_osd_screen)),
		"camera_osd_units": str(raw.get("camera_osd_units", DEFAULTS.camera_osd_units)),
		"camera_cockpit_glass": str(raw.get("camera_cockpit_glass", DEFAULTS.camera_cockpit_glass)),
		"camera_vehicle_gimbal_mode": str(raw.get("camera_vehicle_gimbal_mode", DEFAULTS.camera_vehicle_gimbal_mode)),
		"camera_gimbal_mode": str(raw.get("camera_gimbal_mode", DEFAULTS.camera_gimbal_mode)),
		"camera_gimbal_axis_mode": str(raw.get("camera_gimbal_axis_mode", DEFAULTS.camera_gimbal_axis_mode)),
		"camera_gimbal_inversion": str(raw.get("camera_gimbal_inversion", DEFAULTS.camera_gimbal_inversion)),
		"camera_gimbal_sensitivity": float(raw.get("camera_gimbal_sensitivity", DEFAULTS.camera_gimbal_sensitivity)),
		"camera_gimbal_devices": (raw.get("camera_gimbal_devices", {}) as Dictionary).duplicate(true),
		"camera_fov": int(raw.get("camera_fov", DEFAULTS.camera_fov)),
		"camera_auto_zoom": bool(raw.get("camera_auto_zoom", DEFAULTS.camera_auto_zoom)),
		"camera_zoom_law": str(raw.get("camera_zoom_law", DEFAULTS.camera_zoom_law)),
		"camera_horizon_bias": bool(raw.get("camera_horizon_bias", DEFAULTS.camera_horizon_bias)),
		"camera_overhead_smoothing": bool(raw.get("camera_overhead_smoothing", DEFAULTS.camera_overhead_smoothing)),
		"camera_magnifier": str(raw.get("camera_magnifier", DEFAULTS.camera_magnifier)),
		"camera_chase_distance": float(raw.get("camera_chase_distance", DEFAULTS.camera_chase_distance)),
		"camera_sensitivity": float(raw.get("camera_sensitivity", DEFAULTS.camera_sensitivity)),
		"camera_invert_y": bool(raw.get("camera_invert_y", DEFAULTS.camera_invert_y)),
	}


## A changed model revision must be admitted again before a saved position is reused.
static func saved_fpv_mount(config: Dictionary, aircraft: String, revision: String) -> String:
	var entry: Dictionary = config.get("camera_fpv_mounts", {}).get(aircraft, {})
	return str(entry.mount) if entry.get("revision", "") == revision and entry.has("mount") else "front"


## Mount overrides are sparse. Fields absent from a revision inherit the current global value.
static func mount_overrides(config: Dictionary, aircraft: String, revision: String, mount: String) -> Dictionary:
	return config.get("camera_fpv_mount_settings", {}).get(aircraft, {}).get(revision, {}).get(mount, {})


static func mount_controls(config: Dictionary, aircraft: String, revision: String, mount: String) -> Dictionary:
	var controls := mount_overrides(config, aircraft, revision, mount).duplicate()
	for key: String in MOUNT_CHOICES:
		if not controls.has(key):
			controls[key] = config.get(key, DEFAULTS[key])
	return controls


## NULL restores inheritance, including after the player changes the Home defaults.
static func set_mount_option(config: Dictionary, aircraft: String, revision: String, mount: String, key: String, value: Variant) -> bool:
	if aircraft.is_empty() or not _valid_revision(revision) or not _supports_saved_option(aircraft, mount, key):
		return false
	if key == CREATOR_ADVANCE and is_same(value, 0):
		value = null
	if value != null and not _valid_mount_value(key, value):
		return false
	var saved: Dictionary = config.get("camera_fpv_mount_settings", {}).duplicate(true)
	var revisions: Dictionary = saved.get(aircraft, {})
	var positions: Dictionary = revisions.get(revision, {})
	var settings: Dictionary = positions.get(mount, {})
	if value == null:
		settings.erase(key)
	else:
		settings[key] = value
	if settings.is_empty(): positions.erase(mount)
	else: positions[mount] = settings
	if positions.is_empty(): revisions.erase(revision)
	else: revisions[revision] = positions
	if revisions.is_empty(): saved.erase(aircraft)
	else: saved[aircraft] = revisions
	config.camera_fpv_mount_settings = saved
	return true


static func mount_supports_option(mount: String, key: String) -> bool:
	if mount not in ["front", "cockpit", "tail"] or not MOUNT_CHOICES.has(key):
		return false
	if key == "camera_onboard_hfov":
		return true
	if key in ["camera_cockpit_glass", "camera_glass_strength"]:
		return mount == "cockpit"
	return mount != "tail"


static func _supports_saved_option(aircraft: String, mount: String, key: String) -> bool:
	if key == CREATOR_ADVANCE:
		return mount == "front" and aircraft.begins_with("creator:") and _valid_revision(aircraft.trim_prefix("creator:"))
	return mount_supports_option(mount, key)


static func _valid_mount_value(key: String, value: Variant) -> bool:
	if key == CREATOR_ADVANCE:
		return value is int and value > 0 and value <= MAX_CREATOR_ADVANCE_MM
	var choices: Array = MOUNT_CHOICES[key]
	var correct_type := typeof(value) == typeof(choices[0]) or (key == "camera_gimbal_sensitivity" and typeof(value) == TYPE_INT)
	return correct_type and (float(value) in choices if key == "camera_gimbal_sensitivity" else value in choices)


## A bad field in an older file cannot erase the valid overrides in its sibling installations.
static func recover_mount_settings(value: Variant, allow_creator_advance := true) -> Dictionary:
	var saved := {}
	if not value is Dictionary:
		return saved
	for aircraft: Variant in value:
		if not aircraft is String or aircraft.is_empty() or not value[aircraft] is Dictionary:
			continue
		var revisions := {}
		for revision: Variant in value[aircraft]:
			var stored: Variant = value[aircraft][revision]
			if not _valid_revision(revision) or not stored is Dictionary:
				continue
			var positions := {}
			for mount: Variant in stored:
				if not mount is String or not stored[mount] is Dictionary:
					continue
				var settings := {}
				for key: Variant in stored[mount]:
					if key is String and (key != CREATOR_ADVANCE or allow_creator_advance) \
							and _supports_saved_option(aircraft, mount, key) and _valid_mount_value(key, stored[mount][key]):
						settings[key] = stored[mount][key]
				if not settings.is_empty():
					positions[mount] = settings
			if not positions.is_empty():
				revisions[revision] = positions
		if not revisions.is_empty():
			saved[aircraft] = revisions
	return saved


## The v1 reader discards unknown mount fields. Emit v2 only while a Creator advance is stored,
## so older supported preferences remain writable by older builds and newer ones remain protected.
static func mount_settings_schema(settings: Dictionary) -> int:
	for aircraft: String in settings:
		if aircraft.begins_with("creator:"):
			for positions: Dictionary in settings[aircraft].values():
				if positions.get("front", {}).has(CREATOR_ADVANCE):
					return 2
	return 1


static func _valid_device_axes(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	for device: Variant in value:
		if typeof(device) != TYPE_STRING or device.is_empty():
			return false
		var entry: Variant = value[device]
		if typeof(entry) != TYPE_DICTIONARY or entry.size() != 2:
			return false
		for joint: String in ["yaw", "pitch"]:
			var axis: Variant = entry.get(joint)
			if typeof(axis) != TYPE_INT or axis < -1 or axis >= 10:
				return false
		if entry.yaw >= 0 and entry.yaw == entry.pitch:
			return false
	return true


static func _valid_saved_mounts(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	for aircraft: Variant in value:
		if typeof(aircraft) != TYPE_STRING or aircraft.is_empty():
			return false
		var entry: Variant = value[aircraft]
		if typeof(entry) != TYPE_DICTIONARY or entry.size() != 2 or entry.get("mount") not in ["front", "cockpit", "tail"]:
			return false
		if not _valid_revision(entry.get("revision")):
			return false
	return true


static func _valid_revision(revision: Variant) -> bool:
	if typeof(revision) != TYPE_STRING or revision.length() != 64:
		return false
	for digit: String in revision:
		if digit not in "0123456789abcdef":
			return false
	return true


## A flight's start: every preference, including the first view and the chase boom.
static func apply_at_start(rig: RefCounted, preferences: Dictionary) -> void:
	var config := normalized(preferences)
	rig.set_view(config.camera_view)
	rig.auto_zoom = config.camera_auto_zoom
	rig.chase.zoom = config.camera_chase_distance
	apply_live(rig, config)


## A change made in Settings during a flight: the field of view and the orbit controls apply at once; the first view,
## auto-zoom and chase distance only when they changed, so a key the pilot pressed in flight is not undone.
static func apply_changes(rig: RefCounted, before: Dictionary, after: Dictionary) -> void:
	var old := normalized(before)
	var config := normalized(after)
	if config.camera_auto_zoom != old.camera_auto_zoom and rig.auto_zoom != config.camera_auto_zoom:
		rig.toggle_auto_zoom()
	if not is_equal_approx(config.camera_chase_distance, old.camera_chase_distance):
		rig.chase.zoom = config.camera_chase_distance
	apply_live(rig, config)


static func effective_gimbal_mode(preferences: Dictionary, three_axis: bool) -> String:
	var override_mode: String = preferences.get("camera_vehicle_gimbal_mode", "inherit")
	if three_axis and override_mode != "inherit":
		return override_mode
	return preferences.get("camera_gimbal_mode", DEFAULTS.camera_gimbal_mode)


static func apply_gimbal(rig: RefCounted, preferences: Dictionary, three_axis := false) -> void:
	var inversion: String = preferences.get("camera_gimbal_inversion", DEFAULTS.camera_gimbal_inversion)
	rig.set_fpv_gimbal_controls(effective_gimbal_mode(preferences, three_axis),
		preferences.get("camera_gimbal_axis_mode", DEFAULTS.camera_gimbal_axis_mode),
		preferences.get("camera_gimbal_sensitivity", DEFAULTS.camera_gimbal_sensitivity),
		inversion in ["yaw", "both"], inversion in ["pitch", "both"])


static func apply_live(rig: RefCounted, config: Dictionary) -> void:
	rig.set_base_fov(float(config.camera_fov))
	rig.set_zoom_law(str(config.camera_zoom_law))
	rig.horizon_bias = bool(config.camera_horizon_bias)
	rig.overhead_smoothing = bool(config.camera_overhead_smoothing)
	rig.magnifier = str(config.camera_magnifier)
	rig.orbit.sensitivity = float(config.camera_sensitivity)
	rig.orbit.invert_y = bool(config.camera_invert_y)
