## Per-airplane input preferences. Only edited axis pairs override aircraft and device defaults.
extends RefCounted

const Profile := preload("res://input/controller_profile.gd")
const AXES := ["roll", "pitch", "yaw"]
const SURFACES := ["aileron", "elevator", "rudder"]
const LEVELS := Profile.RATE_LEVELS
const KINDS := ["keyboard", "gamepad", "radio", "joystick"]
var path := "user://airplane-rates.cfg"
var aircraft_id := ""
var overrides := {}


static func input_kind(radio: Object) -> String:
	return str(radio.profile.get("kind", "radio")) if radio.connected else "keyboard"


static func pad_travel(low: float, middle: bool) -> float:
	var short := minf(low, 0.8)
	return (short + 1.0) * 0.5 if middle else short


static func defaults(controls: Dictionary, radio: Object) -> Dictionary:
	var pad: bool = radio.connected and radio.is_gamepad()
	var normal: Dictionary = controls.rates.normal
	var gains: Dictionary = controls.get("gamepad", {})
	var scales := [1.0, float(gains.get("pitch_scale", 1.0)), float(gains.get("yaw_scale", 1.0))]
	var result := {}
	for level: String in LEVELS:
		var row := {}
		for i in AXES.size():
			var axis: String = AXES[i]
			var surface: String = SURFACES[i]
			if surface == "rudder" and controls.throw_deg.get("rudder", 0.0) <= 0.0:
				continue
			var travel := float(normal[surface])
			var expo := float(normal[surface + "_expo"])
			if level == "full":
				travel = 1.0
				expo = 0.0
			elif pad:
				travel = pad_travel(travel * scales[i], level == "sport")
			elif level == "sport" and axis == "roll":
				travel = 1.0
				expo = controls.rates.get("sport", normal).aileron_expo
			row[axis] = travel
			row[axis + "_expo"] = Profile.axis_expo(radio.profile[axis], level) if pad else expo
		result[level] = row
	return result


static func valid(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for level in data:
		if level not in LEVELS or not data[level] is Dictionary:
			return false
		for axis: String in AXES:
			if data[level].has(axis) != data[level].has(axis + "_expo"):
				return false
		for field in data[level]:
			var value: Variant = data[level][field]
			if not field is String or field.trim_suffix("_expo") not in AXES or typeof(value) not in [TYPE_FLOAT, TYPE_INT]:
				return false
			if not is_finite(value) or value > 1.0 or value < (0.0 if field.ends_with("_expo") else 0.01):
				return false
	return true


func load_aircraft(id: String) -> void:
	aircraft_id = id
	overrides.clear()
	var file := ConfigFile.new()
	if id.is_empty() or file.load(path) != OK:
		return
	for kind: String in KINDS:
		var data: Variant = file.get_value(id, kind, {})
		if valid(data) and not data.is_empty():
			overrides[kind] = data


func save(kind: String, data: Dictionary) -> Error:
	if aircraft_id.is_empty() or kind not in KINDS or not valid(data):
		return ERR_INVALID_PARAMETER
	var file := ConfigFile.new()
	var err := file.load(path)
	if err not in [OK, ERR_FILE_NOT_FOUND]:
		return err
	file.set_value(aircraft_id, kind, data)
	err = file.save(path + ".tmp")
	if err == OK:
		err = DirAccess.rename_absolute(path + ".tmp", path)
	if err == OK:
		overrides[kind] = data.duplicate(true)
	return err
