## L11a-R5. Exercise real activities and their posed wheels and FPV camera.
## Headless supplies only the flat field binding. Forward+ builds the whole Club.
extends SceneTree

const Drive := preload("res://vehicles/ground/ground_scene.gd")
const Catalog := preload("res://vehicles/ground/vehicle_catalog.gd")
const Quad := preload("res://vehicles/multirotor/multirotor_scene.gd")
const FC := preload("res://physics/multirotor/flight_controller.gd")
const Detail := preload("res://render/field_detail_preferences.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Dynamics := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Frames := preload("res://render/frames.gd")
const Clock := preload("res://render/shader_clock.gd")

var checks := 0
var failures := 0
var rendered := false
var mud_pass := false
var measure_tracks := false
var measure_bundle := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok


func _run() -> void:
	rendered = DisplayServer.get_name() != "headless"
	measure_tracks = "--grass-track-cost" in OS.get_cmdline_user_args()
	measure_bundle = "--grass-bundle" in OS.get_cmdline_user_args()
	mud_pass = measure_tracks or "--grass-mud" in OS.get_cmdline_user_args()
	if measure_bundle and mud_pass:
		printerr("Run bundle and mud comparisons separately")
		quit(2)
		return
	if measure_tracks or measure_bundle:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		if not _check(rendered and root.size == Vector2i(1920, 1080) and root.scaling_3d_scale == 1.0,
				"grass comparison requires a 1920 x 1080 desktop window at 100% scale"):
			quit(1)
			return
	if not rendered:
		root.size = Vector2i(1920, 1080)
	if not rendered or _check(RenderingServer.get_current_rendering_method() == "forward_plus", "Forward+ required"):
		Detail.apply(self, {ground_detail = "ultra", interactive_grass = "high"})
		if not mud_pass:
			await _quad(true)
			await _quad(false)
		for vehicle: String in Catalog.IDS:
			var entry := Catalog.entry(vehicle)
			if mud_pass and not (entry.get("crawler", false) or entry.get("tracked", false)):
				continue
			await _drive(vehicle)
		if rendered and not mud_pass:
			await _helicopter()
		Detail.apply(self, {})
	print("Vehicle grass: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _bind(scene: Node) -> bool:
	scene.set_process(false)
	scene.set_physics_process(false)
	if not _check(scene.startup_error.is_empty(), scene.name + " " + str(scene.startup_error)):
		return false
	if not rendered:
		var field := Node3D.new()
		field.set_meta("lighting_materials", [Atmosphere.ground_material(null)])
		field.set_meta("surfaces_consolidated", true)
		scene.add_child(field)
		scene._field_node = field
		scene.add_to_group(Detail.GRASS_HOSTS)
		scene.refresh_runway_grass()
	scene.camera.make_current()
	return _check(is_instance_valid(scene._grass), scene.name + " installed")


func _check_levels(grass: Node, label: String) -> void:
	var material: ShaderMaterial = grass._material
	var previous := 0
	for level: String in ["low", "medium", "high"]:
		Detail.apply(self, {ground_detail = "ultra", interactive_grass = level, vehicle_dirt = Detail.vehicle_dirt})
		if not _check(is_instance_valid(grass) and grass._material == material, label + " retains bindings at " + level):
			return
		var count: int = grass.snapshot().visible_tufts
		_check(count > previous, label + " increases nearby density at " + level)
		previous = count


func _compare(scene: Node, label: String) -> void:
	_check_levels(scene._grass, label)
	if not rendered:
		return
	if measure_bundle:
		await _bundle_cost(scene, label)
	var captures := OS.get_environment("OPENRC_GRASS_CAPTURES")
	var first: Image
	for enabled in [false, true]:
		scene._grass.visible = enabled
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if not captures.is_empty():
			var path := captures.path_join(label + ("-on.png" if enabled else "-off.png"))
			_check(not FileAccess.file_exists(path) and image.save_png(path) == OK, path)
		if not enabled:
			first = image
		else:
			_check(first.get_data() != image.get_data(), label + " visible geometry")


func _quad(racing: bool) -> void:
	var scene := Quad.new()
	scene.enable_world = rendered
	scene.enable_audio = false
	if not racing:
		scene.race_track = ""
	root.add_child(scene)
	if not _bind(scene):
		scene.free()
		return
	var grass: Node3D = scene._grass
	for i in 4:
		if scene.session.options.throttle_limit == 1.0:
			break
		scene.handle_action("throttle_limit")
	scene.scripted_pilot = func(tick: int) -> PackedFloat64Array:
		var frame := FC.neutral_input(0, true)
		frame[FC.IN_ARM] = 1.0 if tick >= 24 else 0.0
		frame[FC.IN_THROTTLE] = 1.0 if tick >= 48 else -1.0
		return frame
	scene.handle_action("resume")
	scene._process(0.0)
	_check(grass._patches.size() == 2 and grass._wheels.is_empty(), "rotorcraft skips wheel grids")
	_check(grass._active and grass.snapshot().visible_batches > 0, "parked FPV grass")
	var pos: Vector3 = scene.visual.root.position
	_check(grass._pad.has_point(Vector2(pos.x, pos.z)) == racing, "race pad bound only on course")
	if racing:
		_check(not grass._patches[0].visible and grass._patches[1].visible, "skip painted pad and draw its edge")
		_check(not grass._pad.has_point(Vector2(grass._windows[1].x, grass._windows[1].y)), "FPV patch beyond pad")
	print("Quad racing=", racing, " spawn=", pos, " lens=", scene.camera.position, " fov=", scene.camera.fov, " size=", root.size, " tilt=", scene.view.tilt_deg, " patches=", grass.snapshot())
	await _compare(scene, "race" if racing else "free")
	grass = scene._grass
	var lifted := false
	var peak := 0.0
	for i in 240:
		scene._physics_process(1.0 / 240.0)
		if i % 4 == 3:
			scene._process(1.0 / 60.0)
			if rendered:
				peak = maxf(peak, Clock.last_wash.w)
				if i == 59 and not racing:
					await _compare(scene, "liftoff")
					grass = scene._grass
			if scene.visual.root.position.y > 1.1:
				lifted = true
				break
	_check(lifted and not grass._armed and not grass._active and grass.snapshot().visible_batches == 0, "powered climb disarms above one metre")
	if rendered:
		_check(peak > 0.0 and Clock.last_wash.w == 0.0, "downwash grows and clears with lift")
	print("Quad tick=", scene.session.sim.tick, " height=", scene.visual.root.position.y, " batches=", grass.snapshot().visible_batches)
	_check(scene.restart_on_pad(), "return to pad")
	scene._process(0.0)
	_check(grass._active, "restart restores parked blades")
	scene.free()
	await process_frame


func _drive(id: String) -> void:
	var scene := Drive.new()
	scene.vehicle_id = id
	scene.enable_audio = false
	scene.enable_course_visual = rendered
	var entry := Catalog.entry(id)
	var belts := bool(entry.get("tracked", false))
	var tracks := belts or bool(entry.get("crawler", false))
	scene.enable_vehicle_effects = tracks
	root.add_child(scene)
	if not _bind(scene):
		scene.free()
		return
	_check(not scene._grass._active, id + " garage sleeps")
	scene.handle_action("resume")
	if tracks:
		Detail.apply(self, {ground_detail = "ultra", interactive_grass = "high", vehicle_dirt = "medium"})
		scene._process(0.0)
	var sample := {throttle = 0.0, steering = 0.0, brake = 0.0, reverse = false, armed = true}
	var valid := true
	# Slow belts need enough travel for the soil renderer's 28 mm stroke threshold.
	for i in (264 if belts else 180):
		if i == 144:
			sample.steering = 0.35
			sample.throttle = 0.55 if belts else 0.22
		valid = valid and scene.session.tick_once(sample)
	_check(valid, id + " settles")
	scene.session.pause()
	var state: PackedFloat64Array = scene.session.state_snapshot()
	scene._process(0.0)
	var grass: Node3D = scene._grass
	_check(grass._active and grass._patches.size() == 6 and grass._wheels.size() == 4, id + " four support windows")
	_check(grass._material.get_shader_parameter("belt_contact") == belts, id + " catalog contact type")
	_check(grass.snapshot().visible_tufts <= 5528, id + " shared tuft budget")
	var pose := Transform3D(Frames.quat_to_render(state.slice(6, 10)), Vector3(state[1], -state[2], -state[0]))
	var geometry := Dynamics._corner_geometry(state, scene._model, state[Dynamics.STEER],
		state[Dynamics.STEER_RATE], 0.0, Dynamics.CornerDetail.WATER)
	var worst := 0.0
	var alignment := 1.0
	for i in 4:
		var centre: Vector3 = pose * Frames.ned_to_render(geometry.hub_position_body[i])
		var axis: Vector3 = pose.basis * Frames.ned_to_render(geometry.spin_axis_body[i])
		var tyre: Vector4 = grass._tyres[i]
		var axle: Vector4 = grass._axles[i]
		if belts:
			# Compare the two outer rollers per side to the live visual assembly.
			# The physics model places its equivalent hubs at a different height.
			var station := ("L" if i % 2 == 0 else "R") + ("_front" if i < 2 else "_rear")
			var a: Node3D = scene.visual.nodes["Roller_" + station + "_A"]
			var b: Node3D = scene.visual.nodes["Roller_" + station + "_B"]
			centre = a.global_position if (a.position.z < b.position.z) == (i < 2) else b.global_position
			axis = pose.basis.x
			_check(is_equal_approx(tyre.w, 0.034) and absf(axle.w - 0.044) < 0.0001, id + " tread dimensions")
		worst = maxf(worst, centre.distance_to(Vector3(tyre.x, tyre.y, tyre.z)))
		alignment = minf(alignment, absf(axis.dot(Vector3(axle.x, axle.y, axle.z))))
		_check(tyre.w > 0.0 and axle.w > 0.0, id + " tyre dimensions " + str(i))
	print("Drive ", id, " hub error m=", worst, " alignment=", alignment, " patches=", grass.snapshot())
	_check(worst < (0.0001 if belts else 0.005) and alignment > 0.98, id + " aligned supports")
	var rear: Vector3 = grass._hub(3)
	scene.camera.global_position = rear + scene.visual.root.basis * Vector3(0.34, 0.05, 0.18)
	scene.camera.look_at(rear - Vector3.UP * grass._tyres[3].w * 0.7)
	grass.present_drive(pose.origin)
	if mud_pass:
		await _mud_trail(scene, id, sample)
		state = scene.session.state_snapshot()
	else:
		await _compare(scene, id)
		grass = scene._grass
	var tier := "medium" if tracks else "off"
	if tracks:
		_check(scene._dirt.tracks._soil.region.z > 0.0 and grass._material.get_shader_parameter("wheel_region") == scene._dirt.tracks._soil.region,
			id + " grass and ground share a live track map")
	Detail.apply(self, {ground_detail = "full", interactive_grass = "high", vehicle_dirt = tier})
	_check(not is_instance_valid(grass), id + " lower ground tier frees grass")
	Detail.apply(self, {ground_detail = "ultra", interactive_grass = "high", vehicle_dirt = tier})
	_check(is_instance_valid(scene._grass), id + " Ultra reinstalls grass")
	if tracks:
		_check(scene._dirt.tracks._soil.viewport != null and
			scene._grass._material.get_shader_parameter("wheel_marks") == scene._dirt.tracks._soil.viewport.get_texture(),
			"reinstalled grass binds the existing map")
		Detail.apply(self, {ground_detail = "ultra", interactive_grass = "high"})
		scene._process(0.0)
		_check(scene._grass._material.get_shader_parameter("wheel_marks") == null, "dirt off clears the map independently")
	_check(scene.session.state_snapshot() == state, id + " presentation leaves state intact")
	scene._grass.present_drive(Vector3(0.0, 0.0, -39.6))
	_check(not scene._grass._active, id + " no flat overlay on the figure eight")
	scene.free()
	await process_frame


## Test-only muddy approach to dry turf. The override feeds the cosmetic
## observer alone. Actual accepted loads, directions and transfer drive the map.
func _mud_trail(scene: Node, id: String, sample: Dictionary) -> void:
	var dirt: Node = scene._dirt
	var road: Callable = dirt._road
	dirt._road = func(north: float, east: float) -> Dictionary:
		var surface: Dictionary = road.call(north, east).duplicate()
		surface.mud_fraction = 1.0
		return surface
	sample.steering = 0.0
	sample.throttle = 0.0
	var valid: bool = scene.session.tick_once(sample) and scene.session.resume()
	_check(valid, id + " resumes from neutral")
	sample.throttle = 0.45
	for tick in 144:
		valid = valid and scene.session.tick_once(sample)
	dirt._road = road
	var loaded: float = dirt.transport.stocks[0]
	for tick in 64:
		valid = valid and scene.session.tick_once(sample)
	scene.session.pause()
	scene._process(0.0)
	_check(valid and loaded > 0.1 and dirt.transport.stocks[0] < loaded, id + " picks up then sheds mud")
	var grass: Node3D = scene._grass
	var rear: Vector3 = grass._hub(3)
	var basis: Basis = scene.visual.root.global_basis
	scene.camera.global_position = rear + basis * Vector3(0.16, 0.22, 0.46)
	scene.camera.look_at(rear + basis * Vector3(-0.08, -grass._tyres[3].w, 0.13))
	grass.present_drive(scene.visual.root.global_position)
	var saved: PackedFloat64Array = scene.session.state_snapshot()
	var stocks: PackedFloat64Array = dirt.transport.stocks.duplicate()
	var marks: Node3D = dirt.tracks
	print("Mud ", id, " pickup=", loaded, " remaining=", stocks[0], " stamps=", marks._soil.writes,
		" native transfer steps=", dirt.transport.native_steps)
	_check(grass._active and marks._soil.writes > 0, id + " visible marked turf")
	if measure_tracks:
		await _sample_cost(id, "recovering", 180, marks)
		marks.draw(7.0)
		await _sample_cost(id, "settled", 360, marks)
	elif rendered:
		await _trail_frame(id + "-fresh")
		# Same frame without the map on either ground or blades. Preserve
		# current wheel pressure, vehicle coating and the actual history.
		for receiver: ShaderMaterial in marks._soil.materials:
			receiver.set_shader_parameter("wheel_region", Vector4.ZERO)
		await _trail_frame(id + "-clear")
		for receiver: ShaderMaterial in marks._soil.materials:
			receiver.set_shader_parameter("wheel_region", marks._soil.region)
		# Age only the map. Hold the actual vehicle, camera and lighting still.
		marks.draw(7.0)
		await _trail_frame(id + "-standing")
	_check(scene.session.state_snapshot() == saved and dirt.transport.stocks == stocks, id + " visual aging is isolated")


## Use the real quality switch with a fixed lens and pose. Rebinding the
## presenter invalidates old references. Leave it active for the pixel check.
func _bundle_cost(scene: Node, label: String) -> void:
	var config := {vehicle_dirt = Detail.vehicle_dirt}
	for enabled in [true, false, false, true]:
		config.interactive_grass = "high" if enabled else "off"
		config.ground_detail = "ultra" if enabled else "full"
		Detail.apply(self, config)
		if not _check(is_instance_valid(scene._grass) == enabled, label + " effective grass setting"):
			return
		if enabled:
			if scene is Quad:
				scene._grass.present_rotor(scene.visual.root.global_position, scene.session.data.start.rest_height_m)
			else:
				scene._grass.present_drive(scene.visual.root.global_position)
			_check(scene._grass.snapshot().visible_batches > 0, label + " submits grass")
		await _sample_cost(label, config.ground_detail, 160)


## The separate track comparison advances only the impression map by four
## accepted ticks per frame and counts actual redraw requests.
func _sample_cost(id: String, phase: String, frames: int, marks: Node3D = null) -> void:
	var timing := preload("res://render/render_timing_lease.gd")
	var lease := timing.acquire(root, "Vehicle grass comparison")
	var rid := root.get_viewport_rid()
	for i in 45:
		await RenderingServer.frame_post_draw
	var wall := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	wall.resize(frames)
	gpu.resize(frames)
	var updates := 0
	var before := Time.get_ticks_usec()
	var last := before
	for i in frames:
		if marks != null:
			var drawn: float = marks._soil.last_draw
			marks.draw(1.0 / 60.0)
			if marks._soil.last_draw > drawn:
				updates += 1
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		wall[i] = (now - last) * 0.001
		last = now
		gpu[i] = RenderingServer.viewport_get_measured_render_time_gpu(rid)
	timing.release(lease)
	wall.sort()
	gpu.sort()
	_check(gpu[0] > 0.0 and gpu[-1] > gpu[0] and is_finite(gpu[-1]), "valid GPU timing")
	_check(DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED, "uncapped presentation")
	var result := {id=id, phase=phase, frames=frames, fps=frames * 1e6 / (last - before),
		wall95=wall[ceili(0.95 * frames) - 1], wall99=wall[ceili(0.99 * frames) - 1], worst=wall[-1],
		gpu=gpu[frames >> 1], gpu95=gpu[ceili(0.95 * frames) - 1]}
	if marks != null:
		result.updates = updates
		result.width = marks._soil.viewport.size.x
	print("TRACK_SAMPLE " if marks != null else "BUNDLE_SAMPLE ", JSON.stringify(result))


func _trail_frame(label: String) -> void:
	for frame in 3:
		await RenderingServer.frame_post_draw
	var captures := OS.get_environment("OPENRC_GRASS_CAPTURES")
	if not captures.is_empty():
		var path := captures.path_join(label + ".png")
		_check(not FileAccess.file_exists(path) and root.get_texture().get_image().save_png(path) == OK, path)


func _helicopter() -> void:
	var flight := preload("res://helicopter_main.gd").new()
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	flight.external_controller_selection = true
	flight.set_user_args(PackedStringArray(["--start=ground", "--soundscape=off", "--physics-backend=gdscript_reference"]))
	root.add_child(flight)
	while not flight.startup_complete:
		await process_frame
	if _check(is_instance_valid(flight._grass), "helicopter grass presenter installed"):
		flight._present(0.0, 1.0)
		var grass: Node3D = flight._grass
		_check(grass._wheels.is_empty() and not grass._patches[0].visible, "skid pad stays clear")
		flight._camera.look_at_from_position(Vector3(0, 0.5, -14), Vector3(0, 0, -15))
		grass.present_skids(Vector3(0, 0.3, -15), Basis.IDENTITY, flight.session.aircraft.skids)
		_check(grass._active, "low runway pass uses skid height")
		_check_levels(grass, "helicopter")
		grass.present_skids(Vector3(0, 2, -15), Basis.IDENTITY, flight.session.aircraft.skids)
		_check(not grass._active, "high skid pass sleeps")
	flight.free()
	await process_frame
