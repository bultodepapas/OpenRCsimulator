## Exercise the activity/session boundary without requiring graphics timing samples.
extends SceneTree

const AppRoot := preload("res://app_root.gd")
const DisplayPrefs := preload("res://app_state/display_preferences.gd")
const PlaneRoute := preload("res://main.gd")
const Helicopter := preload("res://helicopter_main.gd")
const PlaneSession := preload("res://sim/flight_session.gd")
const HelicopterSession := preload("res://sim/helicopter_flight_session.gd")
const Simulation := preload("res://sim/simulation.gd")
const Ground := preload("res://vehicles/ground/ground_scene.gd")
const Airship := preload("res://vehicles/airship/airship_scene.gd")
const Drone := preload("res://vehicles/multirotor/multirotor_scene.gd")


class Shell extends AppRoot:
	var drawable := true
	var lose_focus_during_draw := false
	var covered_scale := 0.0
	func _ready() -> void:
		set_process(false)
	func _dynamic_resolution_window_ready() -> bool:
		return drawable
	func _flight_loading_draw() -> void:
		_tick_flight_dynamic_resolution()
		covered_scale = get_viewport().scaling_3d_scale
		if lose_focus_during_draw:
			_loading_focus_lost = true


class TickRecorder extends RefCounted:
	var session_id := -1
	var active := false
	var stops := 0
	func stop(_viewport: Viewport) -> void:
		stops += 1
	func tick(_viewport: Viewport, identity: int, enabled: bool, _config: Dictionary) -> void:
		session_id = identity
		active = enabled


class ActivityMenu extends CanvasLayer:
	var menu_visible := false


class ExhaustFlight extends Node3D:
	func _smoke_shadow() -> Dictionary:
		return {}


var shell := Shell.new()
var recorder := TickRecorder.new()
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.add_child(shell)
	shell.has_home = true
	shell.display_preferences = DisplayPrefs.new("user://dynamic-resolution-route-fixture.cfg")
	shell.display_preferences.config.dynamic_resolution_fps = 30
	shell._flight_dynamic_resolution = recorder

	var plane := PlaneRoute.new()
	var plane_session := PlaneSession.new()
	plane_session.sim = Simulation.new()
	plane_session.add_child(plane_session.sim)
	test_flight(plane, plane_session, "fixed-wing")
	test_flight(Helicopter.new(), HelicopterSession.new(), "helicopter")

	test_activity(Ground.new(), Ground.Session.new(), "dashboard", "car")
	test_activity(Airship.new(), Airship.Session.new(), "hud", "airship")
	test_activity(Drone.new(), Drone.Session.new(), "hud", "drone")

	shell.display_preferences.config.dynamic_resolution_fps = 0
	shell._tick_flight_dynamic_resolution()
	shell._tick_flight_dynamic_resolution()
	if shell._flight_dynamic_resolution != null or recorder.stops != 1:
		printerr("Off must release exactly once")
		failures += 1
	await test_covered_entry()
	shell.free()
	print("Activity dynamic resolution: %d failed" % failures)
	quit(failures)


func test_covered_entry() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1920, 1080)
	root.add_child(view)
	var launch := Shell.new()
	view.add_child(launch)
	launch.display_preferences = shell.display_preferences
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.make_current()
	view.set_meta(AppRoot.Reconstruction.POLICY_META, {provider = "native", scale = 1.0})
	var controller := AppRoot.FlightCompatibilityResolution.new()
	launch._flight_dynamic_resolution = controller
	launch.display_preferences.config.dynamic_resolution_fps = 30
	launch._loading_active = true
	launch.lose_focus_during_draw = true
	var previous_cap := Engine.max_fps
	Engine.max_fps = 0
	var session := Node.new()
	await launch._prepare_scaled_entry(session)
	if not is_equal_approx(launch.covered_scale, 0.92) or view.scaling_3d_scale != 1.0 \
			or controller.entry_prepared() or view.has_meta(controller.STATUS_META):
		printerr("Focus loss during a covered draw must restore the scale without sampling")
		failures += 1
	launch.lose_focus_during_draw = false
	launch._loading_focus_lost = false
	Engine.max_fps = 30
	await launch._prepare_scaled_entry(session)
	if not launch.last_flight_loading.get("scaled_draw", {}).has("restore_usec") \
			or launch.covered_scale != 1.0 or controller.entry_prepared():
		printerr("The loading cover must remain through the capped native draw")
		failures += 1
	Engine.max_fps = previous_cap
	await test_field_warmup(view, launch, camera)
	await test_exhaust_warmup(view, launch, camera)
	session.free()
	view.free()


func test_field_warmup(view: SubViewport, launch: Shell, camera: Camera3D) -> void:
	var budgets := {0: 20000, 30: 40000, 60: 20000, 90: 13334, 120: 10000, 240: 10000}
	for cap: int in budgets:
		if AppRoot.FlightDrawWarmup._reflection_frame_budget_usec(cap) != budgets[cap]:
			printerr("Unexpected covered reflection frame budget at ", cap, " FPS")
			failures += 1
	var candidate := Node3D.new()
	candidate.process_mode = Node.PROCESS_MODE_DISABLED
	view.add_child(candidate)
	var smoke := Node3D.new()
	smoke.name = "Smoke"
	candidate.add_child(smoke)
	var pool := GPUParticles3D.new()
	pool.emitting = false
	pool.process_material = ParticleProcessMaterial.new()
	pool.draw_pass_1 = QuadMesh.new()
	smoke.add_child(pool)
	var original_hdr := view.use_hdr_2d
	view.use_hdr_2d = true
	process_frame.connect(func() -> void:
		var preview := candidate.get_child(-1) as SubViewport
		if preview == null or preview.use_hdr_2d != view.use_hdr_2d or preview.msaa_3d != view.msaa_3d:
			printerr("Horizon warmup must use the pilot target format and sample count")
			failures += 1, CONNECT_ONE_SHOT)
	var horizon := await AppRoot.FlightDrawWarmup._draw_horizon(candidate, launch._covered_view_ready)
	view.use_hdr_2d = original_hdr
	if horizon != 3 or candidate.get_child_count() != 1 or view.get_camera_3d() != camera or pool.emitting:
		printerr("The Metal horizon passes must leave the pilot camera and live pool alone")
		failures += 1
	var fixed := await AppRoot.FlightDrawWarmup._prepare(candidate, launch._warmup_ready, false)
	if fixed.passes != 3 or pool.emitting or candidate.get_child_count() != 1:
		printerr("A lake-free field must warm its own smoke without touching the live pool")
		failures += 1
	# An electric airplane away from the lake has neither smoke nor a reflection to prime.
	var smoke_node := candidate.get_node("Smoke")
	candidate.remove_child(smoke_node)
	var electric := await AppRoot.FlightDrawWarmup._prepare(candidate, launch._warmup_ready, false)
	if electric.get("passes", 0) != 3 or candidate.get_child_count() != 0:
		printerr("An airplane without smoke must still draw its horizon under cover")
		failures += 1
	candidate.add_child(smoke_node)
	var adaptive := await AppRoot.FlightDrawWarmup._prepare(candidate, launch._warmup_ready, true)
	if adaptive.passes != 6 or view.get_camera_3d() != camera or view.scaling_3d_scale != 1.0:
		printerr("Covered native and scaled draws must preserve the pilot viewport")
		failures += 1
	process_frame.connect(func() -> void: launch._loading_focus_lost = true, CONNECT_ONE_SHOT)
	var stopped := await AppRoot.FlightDrawWarmup._prepare(candidate, launch._warmup_ready, true)
	if stopped.passes != 0 or candidate.get_child_count() != 1:
		printerr("Focus loss must dispose the temporary camera and particle pool")
		failures += 1
	launch._loading_focus_lost = false
	var start := Engine.get_process_frames()
	process_frame.connect(func() -> void: launch._loading_focus_lost = true, CONNECT_ONE_SHOT)
	await AppRoot.FlightDrawWarmup.settle_flight(candidate, launch._covered_view_ready)
	if not launch._loading_focus_lost or Engine.get_process_frames() - start > 1:
		printerr("Covered flight draws must stop on focus loss")
		failures += 1
	launch._loading_focus_lost = false
	start = Engine.get_process_frames()
	await AppRoot.FlightDrawWarmup.settle_flight(candidate, launch._covered_view_ready)
	if Engine.get_process_frames() - start > 10 or view.get_camera_3d() != camera or pool.emitting:
		printerr("The covered flight must bound its wait and preserve the camera and live emitters")
		failures += 1
	candidate.free()


func test_exhaust_warmup(view: SubViewport, launch: Shell, camera: Camera3D) -> void:
	var candidate := ExhaustFlight.new()
	view.add_child(candidate)
	var smoke := AppRoot.FlightDrawWarmup.ProfileSmoke.new()
	smoke.name = "Smoke"
	candidate.add_child(smoke)
	var entry := PlaneRoute.StockSmoke._entry("source_exhaust", 0.22, 1.25)
	var outlet := {"id": entry.slot, "kind": "source", "source_kind": "glow_prop", "source_anchor_ref": "exhausts[0]"}
	if not smoke.configure({"version": 2, "visual_seed": 42, "schedule_policy": "ticks-240-v1", "smoke": [entry]},
			{"smoke_slots": [outlet]}):
		printerr("Expected a valid exhaust fixture")
		failures += 1
	var children := camera.get_child_count()
	process_frame.connect(func() -> void:
		if camera.get_child_count() != children + 1:
			printerr("The paused flight must submit a private exhaust sample")
			failures += 1
		launch._loading_focus_lost = true, CONNECT_ONE_SHOT)
	await AppRoot.FlightDrawWarmup.settle_flight(candidate, launch._covered_view_ready)
	if camera.get_child_count() != children or smoke.has_smoke() or smoke._last_tick != -1:
		printerr("Focus loss must retire the sample without advancing live smoke")
		failures += 1
	launch._loading_focus_lost = false
	candidate.free()


func test_flight(route: Node, session: Node, label: String) -> void:
	route.add_child(session)
	route.session = session
	shell.flight = route
	session.sim.paused = false
	expect(session, true, label + " running")
	session.holds["menu"] = true
	expect(session, false, label + " held")
	session.holds.clear()
	session.sim.paused = true
	expect(session, false, label + " paused")
	session.sim.paused = false
	expect(session, true, label + " resumed")
	shell.flight = null
	expect(null, false, label + " exited")
	route.free()


func test_activity(route: Node3D, session: Node, menu_property: String, label: String) -> void:
	var menu := ActivityMenu.new()
	route.add_child(menu)
	route.add_child(session)
	route.session = session
	route.set(menu_property, menu)
	shell.ground_vehicle = route
	session.paused = false
	expect(session, false, label + " unprepared")
	session.prepared = true
	expect(session, true, label + " running")
	menu.menu_visible = true
	expect(session, false, label + " menu open")
	menu.menu_visible = false
	session.paused = true
	expect(session, false, label + " simulation paused")
	session.paused = false
	shell.drawable = false
	expect(session, false, label + " window unavailable")
	shell.drawable = true
	expect(session, true, label + " resumed")
	shell.ground_vehicle = null
	expect(null, false, label + " exited")
	route.free()


func expect(session: Node, active: bool, label: String) -> void:
	recorder.session_id = -1
	shell._tick_flight_dynamic_resolution()
	var expected_id := session.get_instance_id() if session != null else 0
	if recorder.session_id != expected_id or recorder.active != active:
		failures += 1
		printerr("FAIL %s: session=%d active=%s, expected %d/%s" % [
			label, recorder.session_id, recorder.active, expected_id, active])
