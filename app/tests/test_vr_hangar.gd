## X-PERC-9.5. Exercise the same menu and activity scenes used in the headset.
extends SceneTree

const Hangar := preload("res://app_state/vr_hangar.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")

var room: Node
var app: Node
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ", message)
		errors += 1


func _run() -> void:
	var actions := load("res://app_state/vr_hangar_actions.tres") as OpenXRActionMap
	check(actions.get_action_set_count() == 1 and actions.get_interaction_profile_count() == 3, "controller profiles")
	for profile in actions.interaction_profiles:
		check(profile.get_binding_count() == 5, "five right controller bindings")
		for binding in profile.bindings:
			check(binding.binding_path.begins_with("/user/hand/right/input/"), "menu input only")
	room = Hangar.new()
	root.add_child(room)
	room.start(true, "user://test_hangar_%d.cfg" % OS.get_process_id())
	app = room.app
	room.view.set_simulated_pose(Transform3D.IDENTITY)
	await physics_frame
	await process_frame
	await process_frame
	check(app.screens.is_top("home") and room.panel.visible, "Home visible in the visor")
	check(room.gaze_position(Transform3D.IDENTITY).is_equal_approx(Vector2(960, 540)), "centered gaze")
	check(room.gaze_position(Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)) == Vector2(-1, -1), "looking away")
	await _menus()
	var routes := [
		["gp-extra-300s-60", "green_paradise"],
		["xcell-60-research", "club_field"],
		["openrc-fpv5-x1", "green_paradise"],
		["mt8-bisonte", "club_field"],
		[Roster.BOAT_ID, "club_field"],
	]
	for route: Array in routes:
		if not OS.get_cmdline_user_args().is_empty() and not OS.get_cmdline_user_args().has(route[0]):
			continue
		await _launch(route[0], route[1])
		if not app.screens.is_top("home"):
			break
	await app.shutdown_home_for_exit()
	room.queue_free()
	await process_frame
	await process_frame
	if errors == 0:
		print("VR_HANGAR checks passed")
	quit(int(errors > 0))


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)
	await process_frame


func _click(button: Control) -> void:
	var pos := button.get_global_rect().get_center()
	var event := InputEventMouseMotion.new()
	event.position = pos * root.get_visible_rect().size / Vector2(Hangar.SIZE)
	root.push_input(event, true)
	check(room.cursor.position.distance_to(pos) < 0.1, "window to panel coordinates")
	for pressed in [true, false]:
		var button_event := InputEventMouseButton.new()
		button_event.position = event.position
		button_event.button_index = MOUSE_BUTTON_LEFT
		button_event.pressed = pressed
		root.push_input(button_event, true)
	await process_frame
	await process_frame


func _menus() -> void:
	var before: String = app.home.selected_id()
	await _click(app.home.next_button)
	check(before != app.home.selected_id(), "pointer selects the next aircraft")
	for name in ["help", "settings", "controls", "weather"]:
		var button: Button = app.home.get(name + "_button")
		await _click(button)
		check(app.screens.is_top(name), name + " opens")
		if name == "controls" and app.screens.is_top("controls"):
			var picker: OptionButton = app.screens.top().flight_device_picker
			picker.grab_focus()
			await _key(KEY_ENTER)
			var popup := picker.get_popup()
			check(popup.visible and popup.is_embedded(), "device list is inside the visor")
			await _key(KEY_ESCAPE)
			check(not popup.visible and app.screens.is_top("controls"), "Back dismisses only the device list")
		if not app.screens.is_top("home"):
			await _key(KEY_ESCAPE)
			check(app.screens.is_top("home"), name + " closes")
	await _click(app.home.landscape_button)
	check(app.landscape_id == "green_paradise", "landscape selector")
	app.home.landscape_button.grab_focus()
	await _key(KEY_ENTER)
	check(app.home.landscape_id == "kyoto_pontocho", "keyboard selects Kyoto")
	var pos: Vector2 = app.home.help_button.get_global_rect().get_center()
	var target := Vector3(pos.x - 960, 540 - pos.y, 0) * Hangar.WIDTH / Hangar.SIZE.x
	var head := Transform3D.IDENTITY.looking_at(room.panel.to_global(target))
	room.view.set_simulated_pose(head)
	room._controller_input(1, 0, false, false)
	check(app.screens.is_top("home") and not room._trigger, "held trigger cannot select on arrival")
	for value in [0.0, 0.5, 1.0, 0.0]:
		room._controller_input(value, 0, false, false)
	await process_frame
	check(app.screens.is_top("help"), "gaze selects Help with a fresh trigger press")
	room._controller_input(0, 0, false, true)
	await process_frame
	check(app.screens.is_top("home"), "controller Back returns from Help")
	room.view.set_simulated_pose(Transform3D.IDENTITY)


func _launch(id: String, landscape: String) -> void:
	print("VR_HANGAR trying ", id, " ", landscape)
	check(app.set_landscape(landscape), "select " + landscape)
	app.home._emit_vehicle_request(id)
	check(app.home.selected_id() == id, "select " + id)
	await process_frame
	await process_frame
	check(not app.home.fly_button.disabled, id + " admitted")
	await _click(app.home.fly_button)
	for frame in 120:
		if app.flight != null or app.ground_vehicle != null:
			break
		await process_frame
	var active: Node = app.flight if app.flight != null else app.ground_vehicle
	check(active != null and active.session != null, "launch " + id)
	if active == null or active.session == null:
		return
	if app.flight != null:
		check(active.aircraft_id == id and active.field_path == app.field_path, "accepted aircraft and landscape")
	else:
		check(active.vehicle_id == id, "accepted activity")
		if active.session.paused and active.has_method("handle_action"):
			active.handle_action("resume")
	await process_frame
	await _key(KEY_F12)
	check(room.station == active and not room.panel.visible, id + " enters stereo")
	room._controller_input(0, 0, false, false)
	room._controller_input(1, 0, false, false)
	await _key(KEY_F12)
	check(room.station == null and room.panel.visible, id + " switches back to dashboard")
	room._controller_input(1, 0, false, false)
	check(not room._trigger and not room._gaze, id + " ignores a squeeze begun in stereo")
	room._controller_input(0, 0, false, false)
	room._controller_input(0, 0, true, false)
	room._controller_input(0, 0, true, false)
	check(room.station == active, id + " controller switches once per press")
	var station: Transform3D = room.view.transform
	var tick: int = active.session.sim.tick
	for frame in 6:
		await physics_frame
	check(active.session.sim.tick > tick and room.view.transform == station, id + " advances with fixed station")
	if app.flight != null:
		await _key(KEY_ESCAPE)
		await process_frame
		check(room.panel.visible and app.screens.is_top("pause"), "Esc exposes the pause menu")
		if app.screens.is_top("pause"):
			await _click(app.pause_menu.settings_button)
			check(app.screens.is_top("settings"), "settings above pause")
			await _key(KEY_ESCAPE)
			check(app.screens.is_top("pause"), "Back restores pause")
			await _click(app.pause_menu.continue_button)
			check(not active.session.sim.paused and room.panel.visible, "Continue keeps the screen")
			await _key(KEY_F12)
			check(room.station == active, "explicit return to pilot station")
	room.view.set_simulated_pose(Transform3D.IDENTITY, false)
	await physics_frame
	await process_frame
	var held: int = active.session.sim.tick
	await physics_frame
	await physics_frame
	check(room._blocked and room.station == null and held == active.session.sim.tick, id + " tracking hold")
	room.view.set_simulated_pose(Transform3D.IDENTITY)
	await physics_frame
	await process_frame
	check(held == active.session.sim.tick and room.panel.visible and room.station == null, id + " recovery remains paused")
	if app.flight != null:
		app.end_flight()
	else:
		app.end_ground_vehicle()
	await process_frame
	await process_frame
	check(app.screens.is_top("home"), id + " returns to Home")
