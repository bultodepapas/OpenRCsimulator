## Installs the optional onboard readout beneath the activity's menus and warnings.
extends RefCounted

const FlightOsd := preload("res://render/fpv/osd/flight_osd.gd")
const HEADING_MIN_HORIZONTAL := 1.0e-6
const COURSE_MIN_MPS := 1.0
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
static func body_readings(body: PackedFloat64Array, wind_ned := PackedFloat64Array(), fields: Array = []) -> Dictionary:
	if body.size() < 10:
		return {}
	var orientation := body.slice(6, 10)
	var velocity := Math3D.q_rotate(orientation, body.slice(3, 6))
	var readings := {local_alt_m = -body[2], groundspeed_mps = sqrt(velocity[0] ** 2 + velocity[1] ** 2)}
	if "heading_deg" in fields:
		var forward := Math3D.q_rotate(orientation, PackedFloat64Array([1.0, 0.0, 0.0]))
		if forward[0] ** 2 + forward[1] ** 2 > HEADING_MIN_HORIZONTAL ** 2:
			readings.heading_deg = fposmod(rad_to_deg(atan2(forward[1], forward[0])), 360.0)
	if "course_deg" in fields and readings.groundspeed_mps >= COURSE_MIN_MPS:
		readings.course_deg = fposmod(rad_to_deg(atan2(velocity[1], velocity[0])), 360.0)
	if "climb_mps" in fields:
		readings.climb_mps = -velocity[2]
	if wind_ned.size() == 3:
		readings.tas_mps = Math3D.norm(Math3D.sub(velocity, wind_ned))
	return readings


## An electrical bus publishes terminal voltage and current. Only their product
## is terminal power; charge used must be supplied by its owning observer.
static func add_bus_readings(readings: Dictionary, bus: Dictionary, used: Variant, fields: Array) -> void:
	var amps: Variant = bus.get("pack_current_a")
	var volts: Variant = bus.get("bus_voltage_v")
	var watts: Variant = null
	if "pack_power_w" in fields and (amps is float or amps is int) and (volts is float or volts is int):
		watts = float(amps) * float(volts)
	add_pack_readings(readings, amps, watts, used, readings.get("groundspeed_mps"), fields)


## All values come from one pack observation. Use its contemporaneous horizontal
## speed for mAh/km. Hover and vertical flight have no charge-per-distance reading.
static func add_pack_readings(readings: Dictionary, current: Variant, power: Variant, used: Variant,
		ground_mps: Variant, fields: Array) -> void:
	if "pack_current_a" in fields:
		readings.pack_current_a = current
	if "pack_power_w" in fields:
		readings.pack_power_w = power
	if "used_mah" in fields:
		readings.used_mah = used
	if "instant_mah_km" in fields and (current is float or current is int) and is_finite(current) \
			and (ground_mps is float or ground_mps is int) and is_finite(ground_mps) \
			and ground_mps >= FlightOsd.Profiles.QuadOsd.EFFICIENCY_MIN_MPS:
		readings.instant_mah_km = float(current) * 1000.0 / (3.6 * float(ground_mps))
