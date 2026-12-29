## RCV-53b. Select the tracked vehicle through Home and exercise the runtime rig.
extends SceneTree

const Activity := preload("res://vehicles/ground/ground_scene.gd")
const AppRoot := preload("res://app_root.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const Model := preload("res://vehicles/ground/neve_360_model.gd")
const ID := "neve-360"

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
		app.set_livery("glacier")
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
		_motion(activity)
		activity.handle_action("home")
		await process_frame
		await process_frame
		_check(app.home != null and app.home.ground_vehicle_id == ID and app.home.livery_id == "glacier",
			"return to the selected tracked vehicle and paint")
	await ui.close_app(app)
	print("RCV Névé visual: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _garage(activity: Node3D) -> void:
	var visual: Dictionary = activity.visual
	var nodes: Dictionary = visual.nodes
	_check(activity.vehicle_id == ID and visual.skin == "glacier" and activity.session.paused
		and activity.dashboard.tracked and activity.dashboard.menu_visible, "tracked identity and selected paint")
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
	var closed := true
	for belt: Array in visual.shoe_poses.values():
		for i in Model.COUNT:
			var a: Transform3D = belt[i]
			var b: Transform3D = belt[(i + 1) % Model.COUNT]
			var gap := a.origin.distance_to(b.origin)
			closed = closed and gap > 0.0137 and gap < 0.01401 and is_equal_approx(a.basis.determinant(), 1.0)
	_check(closed, "both loops close at the expected straight or wrapped chord length")
	pose[13] = 0.015
	_check(Model.draw(visual, pose, 0.023) and visual.travel_outside_art, "art limits are reported")
	pose[25] = NAN
	_check(not Model.draw(visual, pose, 0.023), "reject invalid belt phase")
	_check(activity.session.state_snapshot() == initial, "rendering cannot advance the solver")
