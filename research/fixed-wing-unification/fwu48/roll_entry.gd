# FWU-48: what the nose does when a roll starts. Aileron step with the rudder at trim, flown to both sides through the
# real session at the start speed and 1.4x it. Each number is half of (right - left), which removes the propeller's pull:
# positive yaw follows the roll, positive slip means the nose lags behind it (adverse yaw).
# Run from the repository root:
#   godot --headless --path app --script "$PWD/research/fixed-wing-unification/fwu48/roll_entry.gd" [-- --only=<id>,<id>]
extends SceneTree

const Fleet := preload("res://tests/regime_aircraft.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const Maneuvers := preload("res://sim/maneuvers.gd")

const STEP_AT := 0.2
const SPAN := 1.5 # s of aileron


func _initialize() -> void:
	var only := PackedStringArray()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	print("ENTRY id V_mps stick yaw_dps@0.1s yaw_dps@0.25s slip_deg@0.25s slip_peak_deg roll_peak_dps")
	for entry: Dictionary in Fleet.entries():
		var id: String = entry.id
		if not only.is_empty() and not only.has(id):
			continue
		var session := FlightSession.new()
		session.input_enabled = false
		# Gliders answer to their file name.
		var glider: bool = String(entry.data).contains("/glider/")
		session.soft_hull_contacts = id == "glider-trainer"
		session.setup(entry.data, String(entry.data).get_file().get_basename() if glider else id)
		root.add_child(session)
		if not session.is_flyable():
			session.free()
			continue
		var start: float = session.aircraft.model.start_speed
		for speed: float in [start, 1.4 * start]:
			for stick: float in [0.5, 1.0]:
				var right := _entry(session, speed, stick)
				var left := _entry(session, speed, -stick)
				if right.is_empty() or left.is_empty():
					print("ENTRY %s %.2f %.1f unavailable" % [id, speed, stick])
					continue
				var half := PackedFloat64Array()
				for i in right.size():
					half.append((right[i] - left[i]) / 2.0)
				print("ENTRY %s %.2f %.1f %.2f %.2f %.2f %.2f %.1f" % [id, speed, stick, half[0], half[1], half[2], half[3], half[4]])
		session.free()
	quit(0)


## [yaw rate 0.1 s and 0.25 s after the step, slip at 0.25 s, largest slip against the roll until the bank reaches 90 degrees,
## largest roll rate], in degrees.
func _entry(session: Node, speed: float, stick: float) -> PackedFloat64Array:
	var trace: RefCounted = Maneuvers.fly(session, { mode = Fleet.trim_mode(session.aircraft.model), speed = speed, altitude = 300.0, duration = STEP_AT + SPAN,
		sticks = func(t: float, _s: PackedFloat64Array) -> Dictionary: return Maneuvers._pulse(t, STEP_AT, STEP_AT + SPAN, { roll = stick }) })
	if trace == null or trace.row_count() < 2:
		return PackedFloat64Array()
	var dt: float = session.sim.dt()
	var peak_slip := 0.0
	var peak_roll := 0.0
	var turned := 0.0
	for r in range(int(round(STEP_AT / dt)), trace.row_count()):
		var p: float = trace.value(r, "p_radps")
		if absf(p) > absf(peak_roll):
			peak_roll = p
		turned += p * dt
		var slip := _slip(trace, r)
		if absf(turned) < PI / 2.0 and slip * signf(stick) > peak_slip * signf(stick):
			peak_slip = slip
	var early := int(round((STEP_AT + 0.1) / dt))
	var later := int(round((STEP_AT + 0.25) / dt))
	return PackedFloat64Array([rad_to_deg(trace.value(early, "r_radps")), rad_to_deg(trace.value(later, "r_radps")),
		_slip(trace, later), peak_slip, rad_to_deg(peak_roll)])


func _slip(trace: RefCounted, row: int) -> float:
	var u: float = trace.value(row, "u_mps")
	var w: float = trace.value(row, "w_mps")
	return rad_to_deg(atan2(float(trace.value(row, "v_mps")), sqrt(u * u + w * w)))
