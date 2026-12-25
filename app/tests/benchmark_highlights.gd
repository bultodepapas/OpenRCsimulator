## LGT-44 · Does a small aircraft sparkle? A slow roll through the pilot's view at 50 and 100 m, one frame per step.
## Each step is drawn once per way of calming highlights, and once with a lens eight times longer. The long picture,
## averaged back to the normal size, is what the eye would see with no pixel grid. tools/graphics/highlights.py compares.
## Rendered runs only; the flight is paused, so nothing here changes the simulation.
##
##   godot --path app --rendering-method forward_plus --script res://tests/benchmark_highlights.gd -- \
##       --out=/abs/new-dir [--aircraft=<id>] [--livery=<id>] [--ranges=50,100,fence,cars] [--scene=day] [--steps=60] [--arms=off,engine]
##
## `fence` and `cars` stand still against the sun, while the camera pans by a third of a pixel per step.
extends "res://tests/capture_lighting.gd"

const CROP := Vector2i(240, 135)
const LENS := 8
const ROLL_DEG := 3.0 # per step: half a turn a second at 60 Hz
## [on, amount, limit] of the engine's roughness limiter (High and Mobile). `engine` is what Godot starts with.
const ARMS := {off = [false, 0.25, 0.18], engine = [true, 0.25, 0.18], wide = [true, 0.5, 0.35], strong = [true, 1.0, 0.5]}

var _livery := ""
var _ranges := PackedStringArray(["50", "100"])
var _time := "day"
var _steps := 60
var _arms: Array = ["off", "engine"]


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			match kv[0]:
				"out": _out = kv[1]
				"aircraft": _aircraft = kv[1]
				"livery": _livery = kv[1]
				"ranges": _ranges = kv[1].split(",")
				"scene": _time = kv[1] # the game itself reads --time=
				"steps": _steps = maxi(int(kv[1]), 3)
				"arms": _arms = Array(kv[1].split(","))
	if DisplayServer.get_name() == "headless" or not _out.is_absolute_path() or DirAccess.dir_exists_absolute(_out) \
			or _scene(_time).is_empty() or not _arms.all(func(arm: String) -> bool: return ARMS.has(arm)) \
			or DirAccess.make_dir_recursive_absolute(_out) != OK:
		printerr("Needs a display, a known --scene and --arms, and a fresh absolute --out directory.")
		quit(2)
		return
	root.size = _size
	root.msaa_3d = Viewport.MSAA_4X
	root.scaling_3d_scale = 1.0
	_select(_time)
	var flight := Flight.new()
	flight.interactive_start = true
	flight.user_args = PackedStringArray(["--soundscape=off"])
	if not _aircraft.is_empty():
		flight.aircraft_id = _aircraft
	if not _livery.is_empty():
		flight.livery = _livery
	flight.start_choice = Flight.FlightSession.START_RUNWAY
	flight.sky_config = SkyConfig.for_preset(_scene(_time)[1])
	root.add_child(flight)
	if not flight.startup_error.is_empty() or flight.session == null:
		printerr("Flight: ", flight.startup_error)
		quit(2)
		return
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	_keep_running(flight)
	flight.recorder.detach()
	flight.set_overlays_visible(false)
	for layer: Node in flight.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	flight.session.sim.set_paused(true)
	var parked := flight._pose_of(flight.session.sim.state)
	flight._render_pose(parked, flight.session.surfaces(), 0.0)
	for i in 30:
		await RenderingServer.frame_post_draw
	var report := {format = "openrc-highlights v1", renderer = RenderingServer.get_current_rendering_method(),
		device = RenderingServer.get_video_adapter_name(), aircraft = flight.aircraft_id, livery = flight.livery, time = _time,
		steps = _steps, crop = [CROP.x, CROP.y], lens = LENS, linear = root.use_hdr_2d, arms = _arms, ranges = {}}
	var eye := flight._camera.global_position
	for distance: String in _ranges:
		var still := Vector3.INF
		if not distance.is_valid_float():
			still = _still(flight, distance)
			if still == Vector3.INF:
				_errors.append("no " + distance)
				continue
		var files := {}
		for arm: String in _arms + ["truth"]:
			files[arm] = FileAccess.open(_out.path_join("%s-%s.raw" % [distance, arm]), FileAccess.WRITE)
		var row := {}
		for step in _steps:
			if still != Vector3.INF:
				_aim(flight._camera, _stand(flight, distance, still), still, 45.0)
				flight._camera.rotate_object_local(Vector3.UP, deg_to_rad(45.0 / _size.y) * 0.29 * step)
			# Along the runway, 20 degrees up, 20 m/s, with a third of a pixel of drift so that edges cross the grid.
			var bearing := deg_to_rad(-6.0 + 12.0 * step / _steps)
			var ahead := Vector3(sin(bearing) * cos(0.35), sin(0.35), -cos(bearing) * cos(0.35))
			var pose := parked.duplicate()
			if still == Vector3.INF:
				pose.pos = eye + ahead * float(distance)
				pose.vel = Vector3(20.0, 0.0, 0.0)
				pose.basis = Basis(Vector3.UP, -bearing - PI / 2.0) * Basis(Vector3.FORWARD, deg_to_rad(ROLL_DEG * step))
				flight._render_pose(pose, flight.session.surfaces(), 0.4)
			var camera := flight._camera
			if step == 0:
				_settle(camera, flight._env, pose.pos if still == Vector3.INF else still)
			var fov := camera.fov
			camera.rotate_object_local(Vector3.RIGHT, deg_to_rad(fov) / _size.y * 0.37 * step)
			for arm: String in _arms:
				RenderingServer.screen_space_roughness_limiter_set_active(ARMS[arm][0], ARMS[arm][1], ARMS[arm][2])
				var image := await _next()
				image = image.get_region(Rect2i((_size - CROP) / 2, CROP))
				row.format = image.get_format()
				files[arm].store_buffer(image.get_data())
			RenderingServer.screen_space_roughness_limiter_set_active(false, 0.25, 0.18)
			camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) / 2.0) / LENS))
			var threshold := root.mesh_lod_threshold
			root.mesh_lod_threshold = threshold * LENS # the same model, not a finer one
			files.truth.store_buffer((await _next()).get_data())
			root.mesh_lod_threshold = threshold
			camera.fov = fov
			row.fov = fov
		row.span_px = Flight.PilotCamera.projected_px(flight._extent.x, float(distance), row.fov, _size.y) if still == Vector3.INF else 0.0
		report.ranges[distance] = row
		for file: FileAccess in files.values():
			file.close()
	var out := FileAccess.open(_out.path_join("report.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(report, "  ", true, true))
	out.close()
	print("Highlights: ", report.aircraft, " ", report.renderer, " ", report.ranges)
	flight.free()
	quit(0)


## A post of the flight-line fence, or the parked car nearest to the pilot.
func _still(flight: Flight, what: String) -> Vector3:
	if what == "fence":
		return _sunward(flight).rotated(Vector3.UP, deg_to_rad(-4.4)) * 8.1 + Vector3(0.0, 0.5, 0.0)
	var best := Vector3.INF
	var population := flight.find_child("Population", true, false)
	for batch: Node in population.get_children() if population != null and what == "cars" else []:
		if str(batch.get_meta("source_asset", "")) not in ContactPatch.Population.HUMAN_POSES:
			for placement: Dictionary in batch.get_meta("placements", []):
				if (placement.transform as Transform3D).origin.length() < best.length():
					best = (placement.transform as Transform3D).origin + Vector3(0.0, 0.7, 0.0)
	return best


func _stand(flight: Flight, what: String, at: Vector3) -> Vector3:
	return Vector3(0.0, 1.7, 0.0) if what == "fence" else at - _sunward(flight) * 14.0 + Vector3(0.0, 1.0, 0.0)


func _sunward(flight: Flight) -> Vector3:
	var toward := flight._sun.global_transform.basis.z
	return Vector3(toward.x, 0.0, toward.z).normalized()


func _next() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
