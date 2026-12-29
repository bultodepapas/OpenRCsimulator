## RCV-53e. Select the tracked vehicle through Home and exercise the runtime rig.
extends SceneTree

const Activity := preload("res://vehicles/ground/ground_scene.gd")
const AppRoot := preload("res://app_root.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const Model := preload("res://vehicles/ground/neve_360_model.gd")
const ID := "neve-360"

class CountedRig:
	static var draws := 0
	static func draw(visual, state, cg, road, pose, contacts) -> bool:
		draws += 1
		return Model.draw(visual, state, cg, road, pose, contacts)

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)


func _factory() -> Node3D:
	var activity := Activity.new()
	activity.enable_audio = false
	activity.enable_course_visual = false
	return activity


func _run() -> void:
	var ui := UiDriver.new(self)
	var app := AppRoot.new()
	app.user_args = PackedStringArray()
	app.preferences_path = "user://test_rcv_neve.cfg"
	app.update_check_url = "http://127.0.0.1:1/unavailable"
	app.ground_vehicle_factory = _factory
	root.add_child(app)
	await process_frame
	await process_frame
	var button: int = app.home._catalog_ids.find(ID)
	_check(button >= 0, "Home lists the Névé")
	if button >= 0:
		app.home._catalog_buttons[button].pressed.emit()
		await process_frame
		await _preview_shells(app, ui)
		_check(app.home.livery_button.text.contains(tr("Body and paint"))
			and app.home.livery_button.tooltip_text.contains(tr("Body and paint changes are cosmetic. Mass and collisions stay the same.")),
			"Home distinguishes bodies from changes to the handling model")
		app.home.fly_button.pressed.emit()
		await process_frame
		await process_frame
	var activity: Node3D = app.ground_vehicle
	var ready: bool = activity != null and activity.startup_error.is_empty()
	_check(ready, "Home opens the tracked garage" + (": " + activity.startup_error if activity else ""))
	if ready:
		activity.set_physics_process(false)
		activity.set_process(false)
		_garage(activity)
		_parked(activity)
		_bridge_sampling(activity)
		_motion(activity)
		_drive(activity)
		_precision(activity)
		activity.handle_action("home")
		await process_frame
		await process_frame
		_check(app.home != null and app.home.ground_vehicle_id == ID and app.home.livery_id == "apex_86",
			"return to the selected tracked vehicle and body")
	await ui.close_app(app)
	print("RCV Névé visual: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _preview_shells(app: Node, ui: UiDriver) -> void:
	var shapes := {}
	for skin: String in ["", "apex_86", "paramo", "selene", "titan_900", "veloce_gt", "khepri",
			"titan_900", "glacier", "apex_86"]:
		app.set_livery(skin)
		var ready: bool = await ui.wait_until(func() -> bool: return app.home_scene.preview_state() != "loading")
		var parked: Dictionary = app.home_scene.airplane
		_check(ready and app.home_scene.preview_state() == "ready" and parked.get("aircraft_id") == ID
			and parked.get("livery") == skin, "Home shows the requested Névé " + skin)
		if not parked.has("root"):
			return
		var body := parked.root.get_node_or_null("Body") as MeshInstance3D
		_check(body != null and parked.root.has_node("Tracks"), "parked cab and tracks " + skin)
		if body == null:
			return
		var key := "" if skin == "glacier" else skin
		if shapes.has(key):
			_check(shapes[key] == body.get_aabb(), "return to the correct shell for " + skin)
		else:
			_check(body.get_aabb() not in shapes.values(), "distinct shell geometry for " + skin)
			shapes[key] = body.get_aabb()


func _garage(activity: Node3D) -> void:
	var visual: Dictionary = activity.visual
	var nodes: Dictionary = visual.nodes
	_check(activity.vehicle_id == ID and visual.skin == "apex_86" and activity.session.paused
		and activity.dashboard.tracked and activity.dashboard.menu_visible, "tracked identity and selected body")
	_check(activity.camera_rig._has_front_mount and activity._effects._wheel_nodes.size() == 4
		and activity._wet_effects != null and activity._damage_view != null, "front camera, contact effects and damage")
	_check(visual.track_contacts.size() == 4 and is_equal_approx(visual.track_contacts[0].y, -Model.DATUM),
		"Home rests on the belts")
	activity.handle_action("body")
	_check(not nodes.Body.visible and nodes.Frame.visible and nodes.Belt_L.visible, "lift off the cab")
	activity.handle_action("body")
	var pods: Dictionary = visual.bumper_lamps
	activity.handle_action("lights")
	activity._effects.refresh_lights({"brake": 1.0})
	_check(pods.head.emission_energy_multiplier == 0.0 and pods.tail.emission_energy_multiplier > 0.0,
		"brake lights with roof bar off")
	activity._effects.refresh_lights({"reverse": true})
	_check(pods.backup.emission_energy_multiplier > 0.0 and pods.tail.emission_energy_multiplier == 0.0,
		"reverse strip")
	activity.handle_action("lights")
	_check(pods.head.emission_energy_multiplier > 0.0, "running lights")


func _parked(activity: Node3D) -> void:
	activity._visual_adapter = CountedRig
	activity.handle_action("reset")
	activity._process(0.0)
	var started := CountedRig.draws
	for i in 300:
		activity._process(1.0 / 60.0)
	_check(started == 1 and CountedRig.draws == started, "no shoe writes or rocker samples in 300 identical paused frames")
	activity.handle_action("reset")
	activity._process(0.0)
	_check(CountedRig.draws == started + 1, "same-tick reset refreshes the parked tracks")
	activity._visual_adapter = Model


func _bridge_sampling(activity: Node3D) -> void:
	var course: Dictionary = activity.session.course_snapshot()
	var track: Dictionary = course.track
	var unbaked := course.duplicate()
	unbaked.erase("scenery_walls")
	unbaked.erase("scenery_bins")
	unbaked.erase("bridge_boxes")
	var render := Activity._make_render_road(unbaked, false)
	var reference := Activity.SimEnvironment.course_road(unbaked, false)
	var matched := true
	for along in range(-10, 11):
		for across in range(-8, 9):
			var n: float = track.center_north_m + along * 0.4
			var e: float = track.center_east_m + across * 0.35
			matched = matched and render.call(n, e) == reference.call(n, e)
	_check(matched and not unbaked.has("bridge_boxes"), "cached reference rendering preserves deck, walls and approaches")


func _motion(activity: Node3D) -> void:
	var visual: Dictionary = activity.visual
	var nodes: Dictionary = visual.nodes
	var initial: PackedFloat64Array = activity.session.state_snapshot()
	var pose := initial.duplicate()
	pose.fill(0.0)
	pose[6] = 1.0
	_check(Model.draw(visual, pose, 0.023), "neutral rig")
	var left: MultiMesh = nodes.Belt_L.multimesh
	var right: MultiMesh = nodes.Belt_R.multimesh
	_check(left.mesh == right.mesh and left.instance_count == 52 and right.instance_count == 52,
		"one shared shoe mesh with 52 instances per track")
	# The dummy renderer discards MultiMesh buffers. Inspect the very same
	# transforms that the model sends to each instance.
	var first: Transform3D = visual.shoe_poses.L[8]
	pose[13] = 0.009
	pose[14] = -0.004
	for i in 4:
		pose[25 + i] = (1.0 if i % 2 == 0 else -1.0) * Model.PITCH / Model.RADIUS
	_check(Model.draw(visual, pose, 0.023) and not visual.travel_outside_art, "opposite drives with articulation")
	_check(is_equal_approx(visual.shoe_poses.L[8].origin.z, first.origin.z - Model.PITCH)
		and is_equal_approx(visual.shoe_poses.R[8].origin.z, first.origin.z + Model.PITCH),
		"one pitch of opposite belt travel")
	_check(nodes.Sprocket_L.basis.x.is_equal_approx(Vector3.RIGHT)
		and nodes.Sprocket_L.basis.y.z < 0.0 and nodes.Sprocket_R.basis.y.z > 0.0,
		"drive wheels oppose each other about fixed axes")
	_check(absf(nodes.FL_WheelMesh.position.y - nodes.FR_WheelMesh.position.y - 0.013) < 0.00001
		and nodes.Idler_L.position.z != nodes.Idler_R.position.z, "independent bogie travel and take-up")
	for front: float in [-0.005, 0.010]:
		for rear: float in [-0.005, 0.010]:
			pose[13] = front
			pose[15] = rear
			pose[25] += 0.47
			pose[27] = pose[25]
			_check(Model.draw(visual, pose, 0.023) and not visual.travel_outside_art
				and absf(nodes.FL_WheelMesh.position.y + Model.DROP - front) < 0.00001
				and absf(nodes.RL_WheelMesh.position.y + Model.DROP - rear) < 0.00001
				and _closed(visual), "both belts wrap with elastic stop travel %s / %s" % [front, rear])
	pose[13] = 0.015
	_check(Model.draw(visual, pose, 0.023) and visual.travel_outside_art, "art limits are reported")
	pose[25] = NAN
	_check(not Model.draw(visual, pose, 0.023), "reject invalid belt phase")
	_check(activity.session.state_snapshot() == initial, "rendering cannot advance the solver")


static func _closed(visual: Dictionary) -> bool:
	for belt: Array in visual.shoe_poses.values():
		for i in Model.COUNT:
			var a: Transform3D = belt[i]
			var b: Transform3D = belt[(i + 1) % Model.COUNT]
			var gap := a.origin.distance_to(b.origin)
			if gap < 0.0137 or gap > 0.01401 or not is_equal_approx(a.basis.determinant(), 1.0):
				return false
	return true


func _drive(activity: Node3D) -> void:
	var session: Node = activity.session
	var drive := {"throttle": 0.0, "steering": 0.0, "reverse": false, "brake": 0.0, "armed": true}
	session.tick_once(drive)
	activity.handle_action("resume")
	_check(not session.paused and not activity.dashboard.menu_visible, "drive from the selected garage")
	var followed := true
	for tick in 360:
		drive.steering = 0.63 if tick < 120 else 0.0
		drive.throttle = 0.87 if tick >= 120 and tick < 240 else 0.0
		drive.brake = 1.0 if tick >= 240 else 0.0
		if not session.tick_once(drive):
			followed = false
			break
		var state: PackedFloat64Array = session.state_snapshot()
		if tick == 119:
			_check(state[21] > 0.0 and state[22] < 0.0 and state[12] > 1.0, "pivot on the field")
		if tick == 239:
			_check(state[3] > 0.5, "drive forward after a pivot")
		if not Model.draw(activity.visual, state, 0.023) or activity.visual.travel_outside_art:
			followed = false
	_check(followed and absf(session.forward_speed_m_per_s()) < 0.1, "follow the suspension through a stop")
	activity.open_garage()


func _precision(activity: Node3D) -> void:
	var session: Node = activity.session
	var previous: String = session.spawn_id
	var recorded: PackedByteArray = session.state_snapshot().to_byte_array()
	activity.dashboard.mode_selected.emit(Activity.PRECISION_MODE)
	_check(activity._trail == null and activity._pending_spawn_id == "track_rollers"
		and session.state_snapshot().to_byte_array() == recorded, "choosing a lesson preserves a driven run")
	activity.handle_action("cancel_spawn")
	_check(activity.mode == 0 and session.spawn_id == previous and activity.dashboard.modes.get_selected_id() == 0,
		"cancelling Bridge returns to free drive")
	activity.dashboard.mode_selected.emit(Activity.PRECISION_MODE)
	activity.dashboard.mode_selected.emit(0)
	_check(activity._pending_spawn_id.is_empty() and not activity.dashboard.spawn_proposal.visible,
		"switching back to free drive cancels a pending lesson start")
	activity.dashboard.mode_selected.emit(Activity.PRECISION_MODE)
	activity.handle_action("restart_at_spawn")
	_check(activity._trail != null and session.spawn_id == "track_rollers" and not activity._trail.visible
		and activity.camera_rig.precision_course and activity.camera_rig.mode == activity.camera_rig.ORBIT,
		"admit the course only at Bridge")
	if activity._trail == null: return
	activity.handle_action("resume")
	session.tick_once({"armed": true, "steering": 0.0, "throttle": 0.0, "brake": 0.0, "reverse": false})
	activity.handle_action("track_view")
	activity._process(0.016)
	_check(activity._trail.visible and activity._trail.elapsed_ticks == 1 and activity._heading_arrow.visible,
		"guidance uses accepted ticks and the overview marks heading")
	activity.dashboard.heading_marker.button_pressed = false
	activity._process(0.016)
	_check(not activity._heading_arrow.visible and activity._trail.elapsed_ticks == 1,
		"marker visibility and redundant renders have no scoring authority")
	activity.handle_action("recover")
	_check(activity._trail.recoveries == 1 and session.spawn_id == "track_rollers", "recovery counts at Bridge")
	activity.handle_action("reset")
	_check(session.spawn_id == "track_rollers" and activity._trail.recoveries == 0 and session.tick == 0,
		"restart preserves Bridge and clears the score")
	activity.dashboard.mode_selected.emit(0)
	_check(activity._trail == null and not activity.camera_rig.precision_course, "free drive removes the lesson")
	activity.handle_action("resume")
	for i in 190:
		session.tick_once({"armed": true, "steering": 0.0, "throttle": 1.0, "brake": 0.0, "reverse": false})
	activity.open_garage()
	recorded = session.state_snapshot().to_byte_array()
	activity.dashboard.mode_selected.emit(Activity.PRECISION_MODE)
	_check(activity._trail == null and activity._pending_spawn_id == session.spawn_id
		and activity.dashboard.spawn_proposal.visible and session.state_snapshot().to_byte_array() == recorded,
		"even at Bridge a driven run needs a confirmed restart")
	activity.handle_action("restart_at_spawn")
	activity.handle_action("resume")
	activity.handle_action("recover")
	activity.dashboard.mode_selected.emit(0)
	activity.dashboard.mode_selected.emit(Activity.PRECISION_MODE)
	_check(activity._trail == null and activity.dashboard.spawn_proposal.visible and not session.run_valid
		and not session.recovery_actions_snapshot().is_empty(), "mode change cannot hide a recovery on the same run")
	activity.handle_action("restart_at_spawn")
	_check(session.run_valid and session.tick == 0 and activity._trail.recoveries == 0,
		"only a new attempt starts at Bridge with clean history")
