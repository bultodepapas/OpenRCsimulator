# HUD-18: compare presentation against a detached fixed-wing command tape, tick by tick.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Manager := preload("res://render/overlays/overlay_manager.gd")
const Faces := preload("res://render/overlays/transmitter_faces.gd")
const AIRCRAFT := "stik-electric-6s"
const TICKS := 240
var baseline: Array[PackedByteArray] = []
var baseline_controls := PackedByteArray()
var baseline_backend := {}
var errors := 0
var comparisons := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _sample(tick: int) -> Dictionary:
	return {roll = ((tick % 41) - 20) / 150.0, pitch = ((tick % 67) - 33) / 240.0,
		yaw = ((tick % 23) - 11) / 125.0, throttle = 0.51 + (tick % 73) / 600.0}


func _state(session: Node) -> PackedByteArray:
	var sim: Node = session.sim
	var data := PackedFloat64Array([float(sim.tick), sim.time()]).to_byte_array()
	for field: String in ["state", "previous", "aux", "inputs", "last_loads", "continuous", "modes"]:
		data.append_array(sim.get(field).to_byte_array())
	return data


func _sha(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()


func _fail(message: String) -> void:
	errors += 1
	printerr("FAIL ", message)


func _exercise(face: String) -> void:
	var session := Flight.new()
	session.input_enabled = false
	session.setup_stage_backend("native")
	session.setup(Catalog.data_for(AIRCRAFT, "pack"), AIRCRAFT)
	if not session.is_flyable() or not session.configure_external_driver():
		_fail("setup " + face + " " + session.start_error)
		session.free()
		return
	var backend := session.stage_backend_identity()
	if baseline_backend.is_empty():
		baseline_backend = backend
		print("BACKEND ", JSON.stringify(session.stage_backend_status()))
	elif baseline_backend != backend:
		_fail("backend differs " + face)
	var manager := Manager.new({preset = "off", radio_model = Faces.IDS[0] if face == "off" else face})
	root.add_child(manager)
	if face != "off":
		manager.set_overlay_visible("transmitter", true)
		manager.set_radio_model(face)
		var deadline := Time.get_ticks_msec() + 5000
		while not manager._radio_loading.is_empty() and Time.get_ticks_msec() < deadline:
			await process_frame
		var radio: Control = manager.frames.transmitter
		if radio.active_texture == null or radio.active_texture.resource_path != Faces.texture_path(face) \
				or not manager.needs_radio_controls():
			_fail("face not ready " + face)
	else:
		manager.hide()
		if manager.needs_radio_controls():
			_fail("off still samples sticks")
	var tape := PackedByteArray()
	var trajectory := PackedByteArray()
	var frames := 0
	var samples := 0
	for i in range(TICKS):
		var command := _sample(i)
		if not session.prepare_external_tick(command).ok or not session.step_external_tick() or session.sim.tick != i + 1:
			_fail("rejected tick %s %d" % [face, i + 1])
			break
		if face != "off" and (i == 80 or i == 160):
			manager.set_radio_page("flight" if i == 80 else "power")
		if face != "off" and i % 4 == 0:
			if manager.tick(1.0 / 60.0):
				manager.refresh_numbers(Manager.snapshot(session, {}, 1.58, false, 0.0))
				samples += 1
			manager.refresh_sticks(Manager.sticks(session))
			frames += 1
		if session.commands != command:
			_fail("mutated command " + face)
			break
		tape.append_array(PackedFloat64Array([session.commands.roll, session.commands.pitch,
			session.commands.yaw, session.commands.throttle]).to_byte_array())
		var data := _state(session)
		if face == "off":
			baseline.append(data)
		elif i >= baseline.size() or data != baseline[i]:
			_fail("state mismatch %s %d" % [face, i + 1])
			break
		else:
			comparisons += 1
		trajectory.append_array(data)
	if face == "off":
		baseline_controls = tape
	elif tape != baseline_controls:
		_fail("control tape mismatch " + face)
	print("FACE ", face, " ticks=", session.sim.tick, " controls_bytes=", tape.size(), " trajectory_bytes=", trajectory.size(),
		" controls_sha=", _sha(tape), " trajectory_sha=", _sha(trajectory), " final_sha=", _sha(_state(session)),
		" stick_frames=", frames, " telemetry_frames=", samples)
	manager.free()
	session.free()


func _run() -> void:
	await _exercise("off")
	for id: String in Faces.IDS:
		await _exercise(id)
	if comparisons != TICKS * Faces.IDS.size():
		_fail("comparison count")
	print("FACE_TICK_RESULT comparisons=", comparisons, " errors=", errors)
	quit(1 if errors else 0)
