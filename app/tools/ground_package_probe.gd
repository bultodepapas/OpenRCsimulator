extends RefCounted
## Exercise both production car sessions in the launched package, including accepted inputs and restore.
const Session := preload("res://sim/ground_vehicle/session.gd")
const Field := preload("res://data/field_loader.gd")
const Lake := preload("res://data/lake_loader.gd")
const Body := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const WARMUP := 240
const SAMPLES := 480


static func run() -> bool:
	var field := Field.load_from()
	var lake := Lake.load_from()
	if not field.ok or not lake.ok:
		return false
	for vehicle: String in ["mt8-bisonte", "monster-car-2"]:
		var session := Session.new()
		var ok := _drive(session, field, lake.lake, vehicle)
		session.free()
		if not ok: return false
	return true


static func _drive(session: Node, field: Dictionary, lake: Dictionary, vehicle: String) -> bool:
	var controls := {armed = true, reverse = false, throttle = 0.0, steering = 0.0, brake = 0.0}
	if not session.prepare_airfield(field, {}, lake, vehicle) or not session.reset("runway_end") \
			or not session.tick_once(controls) or not session.resume():
		printerr("Car package session refused ", vehicle, ": ", session.load_error)
		return false
	controls.throttle = 0.40
	var durations := PackedInt64Array()
	var total_usec := 0
	for i in WARMUP + SAMPLES:
		var begin := Time.get_ticks_usec()
		if not session.tick_once(controls) or session.tick != i + 1:
			return false
		var elapsed := Time.get_ticks_usec() - begin
		if i >= WARMUP:
			durations.append(elapsed)
			total_usec += elapsed
	var checkpoint: Dictionary = session.checkpoint()
	if checkpoint.is_empty(): return false
	var state: PackedFloat64Array = session.state_snapshot()
	if not session.tick_once(controls): return false
	session.pause("package check")
	if not session.restore_checkpoint(checkpoint) or session.tick != WARMUP + SAMPLES \
			or session.state_snapshot().to_byte_array() != state.to_byte_array():
		return false
	var identity := Body.backend_identity()
	var solver: Dictionary = checkpoint.solver_identity.backend_identity
	if identity.backend != solver.backend: return false
	durations.sort()
	print("GROUND_PACKAGE ", JSON.stringify({vehicle = vehicle, backend = identity.backend,
		binary_sha256 = identity.binary_sha256, tick = session.tick, state_sha256 = checkpoint.state_sha256,
		timed_ticks = SAMPLES, mean_usec = float(total_usec) / SAMPLES, p95_usec = durations[ceili(SAMPLES * 0.95) - 1]}))
	return true
