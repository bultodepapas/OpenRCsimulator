## LU-27 / R2-PERF-01. CPU callback costs after the stock lake splash expires.
## Run both source variants with the same pinned engine, private profile and Engine.max_fps 60.
extends SceneTree

const Flight = preload("res://main.gd")
const LakeEntry = preload("res://tests/capture_lake_entry.gd")
const Body = preload("res://physics/rigid_body.gd")
const Commands = preload("res://input/commands.gd")
const Effects = preload("res://render/lake/water_effects.gd")
const FRAME_S := 1.0 / 60.0


func _initialize() -> void:
	Engine.max_fps = 60
	_run.call_deferred()


func _run() -> void:
	var flight := Flight.new()
	flight.interactive_start = true
	root.add_child(flight)
	flight.set_process(false)
	if flight.session == null or flight._crash_director == null:
		printerr("The flight did not prepare a crash director.")
		quit(1)
		return
	flight.session.set_physics_process(false)
	flight.session.sim.set_physics_process(false)
	flight.session.input_enabled = false
	var backend: Dictionary = flight.session.stage_backend_identity()
	if backend.get("backend") != "native" or flight.session.lake_context().get("id") != "near_runway":
		printerr("A native aircraft session at the stock lake is required.")
		quit(1)
		return

	flight.session.commands = Commands.neutral_commands()
	flight.session.raw = Commands.neutral_raw()
	flight.session.sim.inputs = flight.session._inputs()
	var start_state := Body.make_state(PackedFloat64Array(LakeEntry.START_NED),
		PackedFloat64Array(LakeEntry.START_VELOCITY_BODY), PackedFloat64Array([1.0, 0.0, 0.0, 0.0]),
		PackedFloat64Array([0.0, 0.0, 0.0]))
	if not flight.session.sim.reset(start_state):
		printerr("The lake-entry state was rejected.")
		quit(1)
		return
	flight.session.sim.set_paused(false)
	for tick: int in LakeEntry.MAX_FLIGHT_TICKS:
		flight.session.sim.step()
		if not flight.session.crash.is_empty():
			break
	var impact: Variant = flight.session.crash.get("impact")
	if impact == null or impact.trigger != "water" or not flight.session.sim.paused \
			or flight.session.engine_running or not flight.session.holds.is_empty():
		printerr("The flight did not reach a terminal water impact.")
		quit(1)
		return
	var impact_tick: int = flight.session.sim.tick
	var director := flight._crash_director
	for frame: int in ceili(Effects.MAX_EFFECT_DURATION_S / FRAME_S) + 1:
		flight._process(FRAME_S)
	var expired := director.water_effects.checkpoint()
	if not director._water_active or expired.elapsed_s != Effects.MAX_EFFECT_DURATION_S:
		printerr("The ordinary water aftermath did not reach expiry.")
		quit(1)
		return

	var main_us := PackedInt64Array()
	var director_us := PackedInt64Array()
	var start := Time.get_ticks_usec()
	var measure_from := start + 10_000_000
	while Time.get_ticks_usec() < measure_from + 60_000_000:
		await process_frame
		var began := Time.get_ticks_usec()
		flight._process(FRAME_S)
		var elapsed := Time.get_ticks_usec() - began
		if began >= measure_from:
			main_us.append(elapsed)
			director_us.append(director.last_update_usec)
	var passed := director._water_active and not director._water_checkpoint_latched \
		and director.water_effects.checkpoint() == expired and not main_us.is_empty() and Engine.max_fps == 60
	passed = passed and flight.session.stage_backend_identity() == backend and flight.session.sim.tick == impact_tick
	if passed:
		print("WATER_AFTERMATH ", JSON.stringify({"aircraft": flight.aircraft_id, "backend": backend,
			"impact_tick": impact_tick, "frames": main_us.size(), "max_fps": Engine.max_fps,
			"main_us": _summary(main_us), "director_us": _summary(director_us)}))
	flight.free()
	await process_frame
	quit(0 if passed else 1)


func _summary(samples: PackedInt64Array) -> Dictionary:
	samples.sort()
	var result := {}
	for percentile: int in [50, 95, 99, 100]:
		result["p%d" % percentile] = samples[ceili(samples.size() * percentile / 100.0) - 1]
	return result
