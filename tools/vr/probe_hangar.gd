## X-PERC-9.5b. Test-only entry scene staged beside the Linux Pilot executable.
## Keep the installed Hangar unchanged and sample the real XR camera.
extends Node

const EyeCapture := preload("res://tests/vr_eye_capture.gd")
const Diagnostics := preload("res://app_state/vr_diagnostics.gd")
var room: Node
var app: Node


func _ready() -> void:
	if OS.get_environment("OPENRC_VR_HANGAR") != "1" or not OS.has_feature("openrc_vr_experimental") \
			or DisplayServer.get_name() == "headless" or not Input.get_connected_joypads().is_empty():
		_fail("Requires the isolated Linux VR edition, a display and no controllers")
		return
	room = load("res://app_state/vr_hangar.tscn").instantiate()
	add_child(room)
	_run.call_deferred()


func _fail(note: String) -> void:
	push_error("VR_HANGAR_PROBE " + note)
	get_tree().quit(1)


func _settle(frames := 4) -> void:
	for i in frames:
		await RenderingServer.frame_post_draw


func _tap(key: Key, control := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.ctrl_pressed = control
		event.pressed = down
		get_tree().root.push_input(event, true)
	await _settle()


func _press(control: Button) -> void:
	control.grab_focus()
	await _tap(KEY_ENTER)


func _eyes(tag: String, screen: bool) -> bool:
	var camera: Camera3D = get_tree().root.get_camera_3d()
	if not room.can_operate() or room.panel.visible != screen or camera != room.view.camera \
			or not camera is XRCamera3D or not camera.get_viewport().use_xr:
		return false
	return await EyeCapture.capture(camera, tag)


func _run() -> void:
	while room._blocked:
		await get_tree().process_frame
	app = room.app
	while app.home == null or app.home_build_pending or app._loading_active:
		await get_tree().process_frame
	await _settle(10)
	if not app.screens.is_top("home") or not await _eyes("home", true):
		_fail("Missing Home")
		return
	await _tap(KEY_PAGEDOWN, true)
	if not is_equal_approx(room.panel.scale.x, 0.8) or not await _eyes("compact", true):
		_fail("Missing compact Home")
		return
	await _tap(KEY_PAGEUP, true)
	await _tap(KEY_G, true)
	if not room.cursor.visible or room.cursor.position.distance_to(Vector2(960, 540)) > 1:
		_fail("Missing head pointer")
		return
	await _tap(KEY_G, true)
	await _press(app.home.controls_button)
	if not app.screens.is_top("controls"):
		_fail("Missing Controls")
		return
	var picker: OptionButton = app.screens.top().flight_device_picker
	await _press(picker)
	if not picker.get_popup().is_embedded() or not picker.get_popup().visible or not await _eyes("devices", true):
		_fail("Missing device picker")
		return
	await _tap(KEY_ESCAPE)
	if picker.get_popup().visible or not app.screens.is_top("controls"):
		_fail("Escape did not dismiss the picker")
		return
	await _tap(KEY_ESCAPE)
	await _press(app.home.settings_button)
	if not app.screens.is_top("settings") or not await _eyes("settings", true):
		_fail("Missing Settings")
		return
	await _tap(KEY_ESCAPE)
	if not app.screens.is_top("home") or not app.set_vehicle("gp-extra-300s-60"):
		_fail("Missing aircraft selection")
		return
	await _settle()
	await _press(app.home.fly_button)
	while app._loading_active or app.flight == null or app.flight.session == null:
		await get_tree().process_frame
	await _settle(10)
	if app.flight.aircraft_id != "gp-extra-300s-60" or not await _eyes("flight", true):
		_fail("Missing flight screen")
		return
	var session: Node = app.flight.session
	Diagnostics.report(XRServer.primary_interface, room.view.camera, session.stage_backend_identity().backend)
	var tick: int = session.sim.tick
	await _tap(KEY_F12)
	if room.station != app.flight or session.sim.tick <= tick or not await _eyes("station", false):
		_fail("Missing active stereo station")
		return
	await _tap(KEY_ESCAPE)
	if not app.screens.is_top("pause") or not session.sim.paused:
		_fail("Pause did not hold the session")
		return
	var held: int = session.sim.tick
	if not await _eyes("pause", true) or session.sim.tick != held:
		_fail("Missing paused panel or tick advanced")
		return
	app.end_flight()
	await _home()
	for route: Array in [
		["helicopter", "xcell-60-research", "club_field"],
		["quad", "openrc-fpv5-x1", "green_paradise"],
		["car", "mt8-bisonte", "green_paradise"],
		["boat", "openrc-speedboat-460", "club_field"],
	]:
		if not await _activity(route[0], route[1], route[2]):
			_fail("Missing stereo activity " + route[0])
			return
	print("VR_HANGAR_PROBE completed start=", tick, " held=", held)
	app.quit_app()


func _home() -> void:
	await _settle()
	while app.home == null or app.home_build_pending or app._loading_active or not app.screens.is_top("home"):
		await get_tree().process_frame
	await _settle()


func _activity(tag: String, id: String, landscape: String) -> bool:
	print("VR_HANGAR_PROBE selecting ", id, " ", landscape)
	if not app.set_landscape(landscape):
		return false
	await _home()
	if not app.set_vehicle(id):
		return false
	await _settle()
	if app.home.fly_button.disabled or app.home.selected_id() != id or app.landscape_id != landscape:
		return false
	await _press(app.home.fly_button)
	while app._loading_active:
		await get_tree().process_frame
	await _settle()
	var activity: Node = app.flight if app.flight != null else app.ground_vehicle
	if activity == null or activity.session == null:
		return false
	if app.flight != null:
		if activity.aircraft_id != id or activity.field_path != app.field_path:
			return false
		# The rendered launch holds rotorcraft on Pause for an explicit
		# Continue. The headless route skips this staged launch.
		if tag == "helicopter":
			if not app.screens.is_top("pause") or not activity.session.sim.paused:
				return false
			await _press(app.pause_menu.continue_button)
	elif activity.vehicle_id != id:
		return false
	elif activity.session.paused and activity.has_method("handle_action"):
		activity.handle_action("resume")
	await _settle()
	if room._playing() != activity:
		print("VR_HANGAR_PROBE not ready ", tag, " pause=", app.screens.is_top("pause"))
		return false
	var before: int = activity.session.sim.tick
	await _tap(KEY_F12)
	if room.station != activity or activity.session.sim.tick <= before or not await _eyes(tag, false):
		return false
	await _tap(KEY_F12)
	if room.station != null or not room.panel.visible:
		return false
	if app.flight != null:
		app.end_flight()
	else:
		app.end_ground_vehicle()
	await _home()
	return true
