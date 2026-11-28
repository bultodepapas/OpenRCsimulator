## Installs the optional onboard readout beneath the activity's menus and warnings.
extends RefCounted

const FlightOsd := preload("res://render/fpv/osd/flight_osd.gd")
const Math3D := preload("res://physics/math3d.gd")


static func configure(current: Control, parent: Node, preferences: Dictionary, source: Callable,
		gimbal_reader := Callable()) -> Control:
	var profile: String = preferences.get("camera_osd_profile", "off")
	if profile == "off":
		if is_instance_valid(current):
			current.hide()
			current.queue_free()
			if current.get_parent() != null:
				current.get_parent().remove_child(current)
		return null
	var screen: int = preferences.get("camera_osd_screen", 1)
	var units: String = preferences.get("camera_osd_units", "metric")
	var layouts: Variant = preferences.get("camera_osd_layouts", {})
	if parent == null or not FlightOsd.Profiles.valid_config(profile, screen, units) or not FlightOsd.Profiles.valid_layouts(layouts):
		return current
	var osd := current as FlightOsd
	if osd == null:
		osd = FlightOsd.new()
		parent.add_child(osd)
		parent.move_child(osd, 0)
	osd.gimbal_reader = gimbal_reader
	osd.configure(profile, screen, units, layouts)
	osd.set_world_guides(preferences.get("camera_world_guides", false))
	if osd._reader != source:
		osd.set_source(source)
	return osd


## Body slots 3–5 are velocity in FRD. Horizontal ground speed drops the vertical
## component after rotation into NED; TAS uses all three air-relative components.
static func body_readings(body: PackedFloat64Array, wind_ned := PackedFloat64Array()) -> Dictionary:
	if body.size() < 10:
		return {}
	var velocity := Math3D.q_rotate(body.slice(6, 10), body.slice(3, 6))
	var readings := {local_alt_m = -body[2], groundspeed_mps = sqrt(velocity[0] ** 2 + velocity[1] ** 2)}
	if wind_ned.size() == 3:
		readings.tas_mps = Math3D.norm(Math3D.sub(velocity, wind_ned))
	return readings
