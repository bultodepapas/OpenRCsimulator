## Matched desktop Club measurements. Reuses the flight check for the UI and launch.
extends "res://tests/check_runway_grass_flight.gd"

const SkySettings := preload("res://environment/sky_appearance_config.gd")
const TimingLease := preload("res://render/render_timing_lease.gd")
const FRAMES := 160
const WARM := 45
const RELEASE_TICK := 240


## Default isolates the grass cost on Ultra. --grass-bundle compares the
## previous Full default with the complete Ultra + grass recommendation.
func _configure_arm(config: Dictionary, arm: int) -> void:
	config.interactive_grass = arm == 1
	config.ground_detail = "full" if arm == 0 and "--grass-bundle" in OS.get_cmdline_user_args() else "ultra"
	Detail.apply(self, config)


func _enable() -> void:
	await super._enable()
	app.preferences.sky_config = SkySettings.for_preset("clear")


func _flight(id: String, start: String) -> void:
	var departures := "--grass-takeoff" in OS.get_cmdline_user_args()
	if id != Aircraft.STIK_ID or (departures and start != "runway"):
		return
	if not _check("stock Stik", app.set_aircraft(id)):
		return
	await ui.settle()
	if not _check("requested start", app.set_start_choice(start)):
		return
	app.start_flight()
	if not _check("flight ready", await ui.wait_until(func():
		return app.flight != null and app.flight.startup_complete and not app._loading_active, 90000)):
		return
	var flight: Node = app.flight
	if not _check("requested flight", flight.aircraft_id == id and flight.start_choice == start and flight.session != null):
		return
	var sim: Node = flight.session.sim
	var tick: int = sim.tick
	_check("simulation advances", await ui.wait_until(func(): return sim.tick >= tick + 50, 12000))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(1920, 1080)
	await ui.settle()
	var lease := TimingLease.acquire(root, "runway grass benchmark")
	print("SETUP ", start, " ", flight.session.stage_backend_status(), " ", root.size, " ", root.scaling_3d_scale,
		" vsync=", DisplayServer.window_get_vsync_mode(), " sky=", flight.sky_config)
	if "--grass-require-native" in OS.get_cmdline_user_args():
		_check("native simulation", flight.session.stage_backend_status().identity.backend == "native")
	_check("fixed resolution", root.size == Vector2i(1920, 1080) and root.scaling_3d_scale == 1.0)
	if start == "runway":
		for i in 240:
			await RenderingServer.frame_post_draw
	if departures:
		await _departures(flight)
	else:
		await _views(flight, start)
	TimingLease.release(lease)
	Detail.apply(self, app.display_preferences.config)
	app.end_flight()
	await ui.settle()
	_check("return home", await ui.wait_until(_home_ready, 60000))


func _views(flight: Node, start: String) -> void:
	var sim: Node = flight.session.sim
	if start == "runway":
		await _pair(flight, "pilot")
	sim.set_paused(true)
	flight.set_process(false)
	if start == "airborne":
		_check("airborne", -sim.state[2] > 1.0)
		await _pair(flight, "airborne")
	else:
		var cam: Camera3D = flight._camera
		var wheel: Node3D = flight._airplane.gear.left
		cam.near = 0.02
		cam.fov = 50.0
		cam.global_position = wheel.global_position + Vector3(-0.32, 0.055, 0.075)
		cam.look_at(wheel.global_position - Vector3(0, 0.025, 0))
		await _pair(flight, "wheel")
		cam.global_position = Vector3(12, 0.22, -8.42)
		cam.look_at(Vector3(12.65, 0.0, -8.63))
		await _pair(flight, "verge")
		if "--grass-motion" in OS.get_cmdline_user_args():
			await _pair(flight, "traverse")


## Fly the normal keyboard command path. Trigger the stick ramp by physics tick,
## independent of how many frames each GPU manages to draw during the roll.
func _departures(flight: Node) -> void:
	var session: Node = flight.session
	var sim: Node = session.sim
	if not _check("keyboard available", not session.radio.connected and session.input_enabled):
		return
	var reader: Callable = session.read_raw
	var config: Dictionary = app.display_preferences.config.duplicate(true)
	for arm: int in [0, 1, 1, 0]:
		_configure_arm(config, arm)
		session.reset()
		session.read_raw = func() -> Dictionary:
			var go: bool = sim.tick >= RELEASE_TICK
			return {roll = 0.0, pitch = 0.35 if go else 0.0, yaw = 0.0, throttle = 1.0 if go else 0.0}
		sim.set_paused(false)
		if not _check("warm start", await ui.wait_until(func(): return sim.tick >= RELEASE_TICK, 8000)):
			break
		var grass := flight._field_node.get_node_or_null("InteractiveRunwayGrass") as Node
		if not _check("roll configuration", (grass != null) == config.interactive_grass
				and Detail.ground_detail() == config.ground_detail and (grass == null or grass.snapshot().height_weight > 0.99)):
			break
		var east: float = sim.state[1]
		var active := 0
		var start: int = sim.tick
		var first := Time.get_ticks_usec()
		var last := first
		var wall := PackedFloat64Array()
		while -sim.state[2] < 1.5 and sim.tick < RELEASE_TICK + 2400 and last - first < 20000000:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			wall.append((now - last) * 0.001)
			last = now
			if grass != null and grass._active:
				active += 1
			if not session.crash.is_empty() or sim.paused:
				break
		wall.sort()
		var distance := absf(sim.state[1] - east)
		if not _check("climbed through the gate", not wall.is_empty() and distance > 2.0 and -sim.state[2] >= 1.5
				and session.crash.is_empty() and (grass == null or (active > 0 and not grass.snapshot().armed))):
			printerr("Roll ended at ", sim.tick, " height ", -sim.state[2], " travel ", distance)
			break
		print("ROLL ", JSON.stringify({enabled=arm, frames=wall.size(), active=active, first_tick=start, end_tick=sim.tick,
			ground=config.ground_detail, travel_m=distance, fps=wall.size() * 1e6 / (last - first),
			p95=wall[ceili(0.95 * wall.size()) - 1], p99=wall[ceili(0.99 * wall.size()) - 1], worst=wall[-1]}))
	session.read_raw = reader


func _pair(flight: Node, view: String) -> void:
	var config: Dictionary = app.display_preferences.config.duplicate(true)
	var rid := root.get_viewport_rid()
	for arm: int in [0, 1, 1, 0]:
		_configure_arm(config, arm)
		if view == "traverse":
			_traverse(flight, 0.0)
		for i in WARM:
			await RenderingServer.frame_post_draw
		var grass: Node = flight._field_node.get_node_or_null("InteractiveRunwayGrass")
		_check("effective option", (grass != null) == config.interactive_grass
			and Detail.ground_detail() == config.ground_detail and Detail.interactive_grass == config.interactive_grass)
		var state: Dictionary = grass.snapshot() if grass != null else {}
		if grass != null:
			_check("height gate", state.armed == (view != "airborne"))
			if view == "airborne":
				_check("no airborne submission", state.visible_batches == 0 and state.height_weight == 0.0)
			else:
				_check("visible patch", state.visible_tufts > 0 and state.height_weight > 0.99)
		var wall := PackedFloat64Array()
		var gpu := PackedFloat64Array()
		wall.resize(FRAMES)
		gpu.resize(FRAMES)
		var start: int = flight.session.sim.tick
		var before := Time.get_ticks_usec()
		var last := before
		for i in FRAMES:
			if view == "traverse":
				_traverse(flight, float(i) / (FRAMES - 1))
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			wall[i] = (now - last) * 0.001
			last = now
			gpu[i] = RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var ticks: int = flight.session.sim.tick - start
		wall.sort()
		gpu.sort()
		_check("live pilot only", (ticks > 0) == (view == "pilot"))
		_check("uncapped", Engine.max_fps == 0 and DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED)
		_check("GPU measurements", gpu[0] > 0.0 and gpu[0] < gpu[-1] and is_finite(gpu[-1]))
		print("SAMPLE ", JSON.stringify({view=view, enabled=arm, ground=config.ground_detail, frames=FRAMES, ticks=ticks, state=state,
			fps=FRAMES * 1e6 / (last - before), wall=wall[FRAMES / 2], p95=wall[ceili(FRAMES * 0.95) - 1],
			p99=wall[ceili(FRAMES * 0.99) - 1], worst=wall[-1], gpu99=gpu[ceili(FRAMES * 0.99) - 1],
			gpu=gpu[FRAMES / 2], gpu95=gpu[ceili(FRAMES * 0.95) - 1], limit=Engine.max_fps,
			calls=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}))
		if arm == 1 and not output.is_empty() and not FileAccess.file_exists(output.path_join(view + ".png")):
			await _sample(view)


## Move through an entire foreground window at a fixed step per rendered
## frame. Keep the paused aircraft and lighting identical across arms.
func _traverse(flight: Node, fraction: float) -> void:
	var eye := Vector3(7.22 + 1.25 * fraction, 0.14, -8.25)
	flight._camera.look_at_from_position(eye, eye + Vector3(0.21, -0.094, 0.08))
	flight._airplane.root.get_node("GroundGearMotion").present_at(1.0)
