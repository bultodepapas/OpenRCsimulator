extends SceneTree

## Independent passive oracle. No state or calibration is sent to the candidate.
const Flight := preload("res://sim/flight_session.gd")


func _record(flight, output: FileAccess) -> bool:
	var state: Dictionary = flight.sim.checkpoint()
	for field in ["inputs", "previous", "state", "aux", "continuous", "last_loads"]:
		if not output.store_buffer(state[field].to_byte_array()):
			return false
	var d: Dictionary = flight.surface_angles_deg()
	return output.store_buffer(PackedFloat64Array([d.aileron_right, d.aileron_left,
		d.elevator, d.rudder]).to_byte_array())


func _run(flight, output: FileAccess) -> bool:
	flight.input_enabled = false
	if not flight.setup_stage_backend("native"):
		return false
	flight.setup()
	if flight.stage_backend_identity().get("backend") != "native" or not flight.configure_external_driver():
		return false
	if not flight.external_spawn_airborne(0.0, 0.0, 45.0, 0.0) or not _record(flight, output):
		return false
	var kernel: Object = flight._native_stage._native
	var answers: int = kernel.tick_stats().answers
	var checkpoint := {}
	for i in 960:
		var pilot := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = flight.start.throttle}
		if i >= 240:
			pilot = {roll = 0.13 * sin(i * 0.04), pitch = -0.08 * cos(i * 0.07),
				yaw = 0.11 * sin(i * 0.05), throttle = 0.4 + 0.23 * cos(i * 0.03)}
		if i == 480:
			checkpoint = flight.checkpoint()
		if i == 720:
			pilot = {roll = 1.0, pitch = 1.0, yaw = 1.0, throttle = 1.0}
		if not output.store_buffer(PackedFloat64Array([pilot.roll, pilot.pitch, pilot.yaw, pilot.throttle]).to_byte_array()):
			return false
		if not flight.prepare_external_tick(pilot).get("ok", false) or not flight.step_external_tick():
			return false
		var sim = flight.sim
		if sim.tick != i + 1 or kernel.tick_stats().answers != answers + sim.tick or not sim.fault_reason.is_empty():
			return false
		if not _record(flight, output):
			return false
	flight.reset()
	if flight.sim.tick != 0 or not _record(flight, output):
		return false
	if not flight.restore_checkpoint(checkpoint) or not flight.sim.paused or flight.sim.tick != 480:
		return false
	return _record(flight, output)


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	var args := OS.get_cmdline_user_args()
	var output := FileAccess.open(args[0], FileAccess.WRITE) if args.size() == 1 else null
	var flight := Flight.new()
	var success := output != null and _run(flight, output)
	if output:
		output.close()
	flight.free()
	quit(0 if success else 1)
