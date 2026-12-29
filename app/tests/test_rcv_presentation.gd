extends SceneTree
const Activity := preload("res://vehicles/ground/ground_scene.gd")
const Model = preload("res://vehicles/ground/mt8_model.gd")
const CourseView = preload("res://vehicles/ground/course_view.gd")
const Course = preload("res://physics/ground_vehicle/course.gd")
const Dashboard = preload("res://vehicles/ground/ground_dashboard.gd")
const CameraRig = preload("res://vehicles/ground/ground_camera.gd")
const Frames = preload("res://render/frames.gd")
const Atmosphere = preload("res://render/atmosphere.gd")
const ShaderClock = preload("res://render/shader_clock.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + message)

func _test_track_lighting(car: Activity, id: String) -> void:
	var track := Node3D.new()
	Activity.TrackView.TRACK_FURNITURE.add(track, {access = {}},
		func(_north, _east): return {height_m = 0.0})
	var board := track.get_node("TrackFurniture/JumpsSign/ReusedBracedFrame") as MeshInstance3D
	var labels := track.find_children("*", "Label3D", true, false)
	var lights: Array[Node] = car.visual.root.find_children("*", "SpotLight3D", true, false)
	car._configure_track_lighting(track)
	var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var visible := labels.size() == 8
	var lit := not lights.is_empty()
	for label: Label3D in labels:
		visible = visible and (label.layers & car.camera.cull_mask) != 0
		for light: SpotLight3D in lights:
			lit = lit and (board.layers & light.light_cull_mask) != 0 \
				and ((label.layers & light.light_cull_mask) == 0) == compatibility
	check(visible, id + " camera sees both lines on all circuit signs")
	check(lit, id + " car beams light boards and skip unshaded text on Compatibility")
	track.free()


func _test_drive_entry(id: String) -> void:
	var car := Activity.new()
	car.vehicle_id = id
	var afterimage := id == "monster-car-2"
	if afterimage:
		car.camera_preferences = {camera_sun_afterimage = true}
	car.use_practice_fixture = true
	car.enable_audio = false
	car.enable_course_visual = false
	car.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(car)
	check(car.startup_error.is_empty(), id + " covered launch")
	if not car.startup_error.is_empty():
		car.free()
		return
	check(car.camera.get_meta(Activity.CameraSettings.SUN_AFTERIMAGE_META) == afterimage, id + " pilot afterimage preference")
	_test_track_lighting(car, id)
	var state: PackedByteArray = car.session.state_snapshot().to_byte_array()
	var inspection := car.camera.global_transform
	var fov := car.camera.fov
	var chassis: Node3D = car.visual.root
	var pose := chassis.transform
	var count := chassis.get_child_count()
	var wheel := car.visual.nodes.FL_WheelMesh as MeshInstance3D
	var primed: Array[bool] = []
	var views: Array[Transform3D] = []
	var observe := func() -> bool:
		views.append(car.camera.global_transform)
		primed.append(wheel.material_overlay != null)
		return true
	var cancel := Button.new()
	root.add_child(cancel)
	cancel.grab_focus()
	var result := await car.prepare_drive_view(observe)
	check(cancel.has_focus(), id + " loading keeps focus")
	cancel.free()
	await process_frame
	check(car.dashboard.resume_button.has_focus(), id + " Drive gets focus after loading")
	check(result.has("draws") and views.any(func(pose): return not pose.is_equal_approx(inspection)),
		id + " drive camera shown under cover")
	check(car.camera.global_transform.is_equal_approx(inspection) and car.camera.fov == fov,
		id + " garage pose and optics restored")
	check(primed.has(true) and wheel.material_overlay == null and chassis.get_child_count() == count
		and chassis.transform == pose, id + " covered dirt draw restores clean chassis")
	var stop := func() -> bool: return car.camera.global_transform.is_equal_approx(inspection)
	var cancelled := await car.prepare_drive_view(stop)
	check(cancelled.is_empty() and car.camera.global_transform.is_equal_approx(inspection) and car.camera.fov == fov,
		id + " loss of focus restores inspection")
	check(wheel.material_overlay == null and chassis.get_child_count() == count and chassis.transform == pose,
		id + " interruption removes temporary surface draws")
	# The small fixture has no airfield. Exercise a cut during the optional
	# circuit view against the render copy without changing the session.
	car._course.track = {}
	car._course.spawns = [
		{id = "track_start", north_m = 12.0, east_m = 4.0, heading_rad = 1.0},
		{id = "track_rollers", north_m = 33.3, east_m = 8.4, heading_rad = -0.9273},
	]
	var stop_on_track := func() -> bool: return chassis.transform == pose
	var interrupted := await car.prepare_drive_view(stop_on_track)
	check(interrupted.is_empty() and chassis.transform == pose
		and car.camera.global_transform.is_equal_approx(inspection), id + " interrupted track draw restores pose")
	var covered_positions: Array[Vector3] = []
	var bridge_poses: Array[Transform3D] = []
	var on_track := func() -> bool:
		if chassis.position.z < -30.0:
			if not bridge_poses.has(chassis.transform):
				bridge_poses.append(chassis.transform)
		elif chassis.transform != pose and not covered_positions.has(chassis.position):
			covered_positions.append(chassis.position)
		return true
	var tracked := await car.prepare_drive_view(on_track)
	var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var expected := 4 if compatibility else 1
	var bridge := compatibility and id == "neve-360"
	check(bridge_poses.size() == (4 if bridge else 0), id + " only tracked Compatibility covers the bridge pivot")
	check(tracked.has("draws") and covered_positions.size() == expected and chassis.transform == pose
		and wheel.material_overlay == null and chassis.get_child_count() == count,
		id + " circuit approach is bounded and restores the garage")
	if bridge:
		var stop_on_bridge := func() -> bool: return chassis.position.z >= -30.0
		var stopped := await car.prepare_drive_view(stop_on_bridge)
		check(stopped.is_empty() and chassis.transform == pose and chassis.get_child_count() == count
			and not car.dashboard.track_meter.visible and is_equal_approx(car.camera.fov, fov)
			and car.camera.global_transform.is_equal_approx(inspection), id + " cancelling a pivot restores inspection")
	check(car.session.tick == 0 and car.session.paused and car.dashboard.menu_visible
		and car.session.state_snapshot().to_byte_array() == state, id + " entry leaves car paused and unchanged")
	car.free()


func _run() -> void:
	for id in Activity.VehicleCatalog.IDS:
		await _test_drive_entry(id)
	root.size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = Vector2i.ZERO
	TranslationServer.set_locale("es" if OS.get_cmdline_user_args().has("--es") else "en")
	var world := Node3D.new()
	root.add_child(world)
	var loaded := Course.load_default()
	check(loaded.ok, "course loads")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	ShaderClock.register()
	Atmosphere.state = {}
	var environment := WorldEnvironment.new()
	environment.environment = Atmosphere.environment()
	world.add_child(environment)
	Atmosphere.create_sun(world)
	CourseView.build(world, loaded.course)
	var visual := Model.build()
	check(visual.ok, "packaged model imports")
	if not visual.ok:
		printerr(visual.error)
		quit(1)
		return
	world.add_child(visual.root)
	var state := PackedFloat64Array()
	state.resize(31)
	state[2] = -0.205
	state[6] = 1.0
	check(Model.draw(visual, state, 0.09), "neutral visual pose")
	check(not visual.nodes.Collision.visible, "proxy meshes hidden by default")
	var before := state.duplicate()
	state[13] = 0.018
	state[29] = 0.2
	state[25] = 0.5
	check(Model.draw(visual, state, 0.09), "physical travel/steer/spin adapter")
	check(is_equal_approx(visual.root.get("steer"), -0.2), "positive right steer maps to negative author steer")
	check(is_equal_approx(visual.root.get("spin").FL, -0.5), "forward spin maps to author local minus X")
	check(is_equal_approx(visual.root.get("travel").FL, 0.018), "compression remains metres")
	check(state[13] == 0.018, "drawing cannot mutate physical state")
	var transform_before: Transform3D = visual.root.transform
	var invalid := state.duplicate()
	invalid[2] = NAN
	check(not Model.draw(visual, invalid, 0.09) and visual.root.transform == transform_before, "invalid render packet is atomic")
	Model.draw(visual, before, 0.09)
	var dashboard := Dashboard.new()
	world.add_child(dashboard)
	var camera := Camera3D.new()
	camera.near = 0.01
	world.add_child(camera)
	camera.make_current()
	var rig := CameraRig.new()
	var ground := func(x: float, z: float) -> float: return Course.sample(loaded.course, -z, x).height_m
	rig.update(camera, Vector3(0, 0.205, 0), Basis.IDENTITY, 0.016, true, ground)
	check(camera.position.y > 0.1, "garage camera clears terrain")
	check(camera.get_meta(&"openrc_optics", "") == "lens", "garage uses lens optics")
	for mode in 3:
		rig.mode = mode
		rig.update(camera, Vector3(0, 0.205, 0), Basis.IDENTITY, 0.016, false, ground)
		check(camera.get_meta(&"openrc_optics", "") == ("eye" if mode == 1 else "lens"),
			"only the stationary pilot uses eye optics in mode %d" % mode)
		check(camera.transform.is_finite() and camera.basis.determinant() > 0.9, "camera mode %d valid" % mode)
	rig.update(camera, Vector3(0, 0.205, 0), Basis.IDENTITY, 0.016, true, ground)
	for i in 8: await process_frame
	var viewport_size := root.get_visible_rect().size
	check(dashboard.panel.size.x <= 360 and dashboard.panel.get_global_rect().end.x <= viewport_size.x, "garage fits viewport")
	check(dashboard.resume_button.is_visible_in_tree(), "primary drive action visible")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			await RenderingServer.frame_post_draw
			var error := root.get_texture().get_image().save_png(arg.trim_prefix("--capture="))
			check(error == OK, "capture saved")
	print("RCV presentation: %d checks, %d failures" % [checks, failures])
	world.free()
	quit(0 if failures == 0 else 1)
