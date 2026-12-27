## D6e-R5. Compare small corrections through the actual Sport curve.
## Each sign starts at the aircraft's own calm 15 m/s trim. See README.md.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Native := preload("res://sim/native_stage.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const PULSE := 90
const RELEASE := 120


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	var args := OS.get_cmdline_user_args()
	var backend := Native.BACKEND_NATIVE if "--require-native" in args else Native.BACKEND_REFERENCE
	var path := "res://data/aircraft/battery/stik_electric_6s_pack.json"
	for arg in args:
		if arg.begins_with("--data="):
			path = arg.trim_prefix("--data=")
	var session := Flight.new()
	var ok := _measure(session, path, backend)
	if not ok:
		printerr("Roll comparison failed: ", session.start_error, " ", session.stage_backend_status())
	session.free()
	quit(0 if ok else 1)


func _measure(session: Node, path: String, backend: String) -> bool:
	session.input_enabled = false
	session.crash_auto_restart = false
	if not session.setup_stage_backend(backend):
		return false
	session.setup(path)
	var field := Field.load_from()
	if not field.ok or not session.is_flyable() or not session.set_field(field.field) \
			or not is_equal_approx(session.start.V, 15.0):
		return false
	print("Sport roll ", path, " ", FileAccess.get_sha256(path), " ", backend)
	session.start_choice = Flight.START_AIRBORNE
	for amplitude in [0.10, 0.25, 0.50, 0.75, 1.0]:
		var right := _pulse(session, amplitude, backend)
		var left := _pulse(session, -amplitude, backend)
		if right.is_empty() or left.is_empty():
			return false
		print(JSON.stringify({stick = amplitude, right = right, left = left,
			bank_deg = (right.bank_deg - left.bank_deg) / 2.0}))
	return true


func _pulse(session: Node, stick: float, backend: String) -> Dictionary:
	session.reset()
	if not session.select_rate_profile("sport") or session.effective_rate_profile() != "sport" \
			or session.stage_backend_identity().get("backend") != backend:
		return {}
	var kernel: Object = session._native_stage._native if backend == Native.BACKEND_NATIVE else null
	var before := int(kernel.tick_stats().answers) if kernel else 0
	var result := {}
	for tick in PULSE + RELEASE:
		session.commands.roll = stick if tick < PULSE else 0.0
		session.sim.inputs = session._inputs()
		session.sim.step()
		if session.sim.tick != tick + 1 or not session.sim.fault_reason.is_empty() or not session.crash.is_empty():
			return {}
		if tick + 1 in [PULSE, PULSE + RELEASE]:
			var state: PackedFloat64Array = session.sim.state
			var bank := rad_to_deg(M.q_to_euler(state.slice(RB.ATT, RB.RATE))[2])
			if tick + 1 == PULSE:
				result.at_release_deg = bank
				result.roll_dps = rad_to_deg(state[RB.RATE])
			else:
				result.bank_deg = bank
	if kernel and int(kernel.tick_stats().answers) - before != PULSE + RELEASE:
		return {}
	return result
