## X-PERC-9.2. Real shell, controls, pause stack and flight. Supply the missing
## headset, window focus and transmitter in this headless test only.
extends SceneTree

const Pilot := preload("res://app_state/vr_pilot.gd")
const Preferences := preload("res://app_state/preferences.gd")
const Display := preload("res://app_state/display_preferences.gd")
const Renderer := preload("res://app_state/renderer_preference.gd")
const EXTRA := "gp-extra-300s-60"
const UiDriver := preload("res://tests/ui_driver.gd")
const RADIO := {"id": 15, "name": "EdgeTX Radio", "guid": "vr-test-radio", "known": false,
	"kind": "radio", "vendor_id": 1209, "product_id": 500, "serial_number": "A"}
const HEAD := Transform3D(Basis.IDENTITY, Vector3(0.2, 1.6, 0.1))

class TestPilot extends Pilot:
	var state := OpenXRInterface.SESSION_STATE_VISIBLE
	func _state() -> int:
		return state

class LocationSample extends RefCounted:
	var flags := 15
	func tracking_flags() -> int:
		return flags
	func close_tracking() -> void:
		pass

class TestShell extends "res://app_root.gd":
	var quits := 0
	var focused := true
	var devices := [RADIO]
	func _ready() -> void:
		window_focus_probe = func() -> bool: return focused
		_vr_pilot = TestPilot.new()
		user_args = Pilot.flight_args()
		user_args.remove_at(0) # Skip the live runtime preflight in this fixture.
		child_entered_tree.connect(func(child: Node) -> void:
			if child == controllers:
				controllers.enumerate_devices = func() -> Array: return devices
			if child == flight:
				flight.vr_simulated = true)
		super._ready()

	func _initialize_controllers() -> void:
		super._initialize_controllers()
		var profile := preload("res://input/controller_profile.gd").defaults("radio", "radio_custom")
		var saved: Dictionary = controllers.save_settings_from_setup(profile, RADIO.id, -1)
		if not saved.ok:
			push_error(saved.error)

	func quit_app() -> void:
		quits += 1

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)


func _arm(session: Node) -> void:
	session.radio.on_motion(session.radio.device_id, 2, -1.0)
	session._poll_controller(false)


func _cycle_window(app: TestShell) -> void:
	await process_frame
	app.focused = false
	await physics_frame
	for i in 5:
		await process_frame
	app.focused = true


func _enter(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.physical_keycode = KEY_ENTER
	event.pressed = pressed
	Input.parse_input_event(event)


func _desktop(path: String, ui: UiDriver) -> void:
	var app: Node = preload("res://app_root.tscn").instantiate()
	app.preferences_path = path
	app.user_args = PackedStringArray()
	app.child_entered_tree.connect(func(child: Node) -> void:
		if child == app.controllers:
			app.controllers.enumerate_devices = func() -> Array: return [])
	root.add_child(app)
	await ui.settle()
	check("desktop Home restores the saved aircraft without XR", app.home != null
		and app.home.aircraft_id == EXTRA and app._vr_pilot == null and not root.use_xr
		and XRServer.primary_interface == null and app.display_preferences.config.scene_detail == "low")
	app.start_flight()
	await ui.settle()
	var flight: Node = app.flight
	if flight == null or flight._rig == null or flight.session == null:
		check("desktop flight started", false)
	else:
		await physics_frame
		await process_frame
		check("Extra flies with the desktop pilot camera", flight.aircraft_id == EXTRA
			and flight.session.sim.tick > 0 and flight.vr_view == null and flight._rig.view == "pilot"
			and flight._camera != null and root.get_camera_3d() == flight._camera
			and not root.use_xr and XRServer.primary_interface == null)
		await ui.tap(KEY_C)
		check("desktop camera cycling still works", flight._rig.view == "chase")
	await ui.close_app(app)


func _run() -> void:
	for args in [[], ["--vr-pilot=true"], ["--vr-pilot", "--vr-pilot"], ["--vr-pilot", "--scripted"],
			["--vr-pilot", "--vehicle=neve-360"], ["--vr-pilot", "--weather=storm"],
			["--vr-pilot", "--aircraft=other"], ["--vr-pilot", "--landscape=other"]]:
		check("refuse unsafe route " + str(args), not Pilot.argument_error(PackedStringArray(args)).is_empty())
	check("fixed preset accepted", Pilot.argument_error(Pilot.flight_args()).is_empty())
	check("single opt-in accepted", Pilot.argument_error(PackedStringArray(["--vr-pilot"])).is_empty())
	var action_map := load("res://openxr_action_map.tres") as OpenXRActionMap
	check("one sync set, no headset flight inputs", action_map.action_sets.size() == 1
		and action_map.action_sets[0].actions.is_empty() and action_map.interaction_profiles.is_empty())
	preload("res://render/scene_detail.gd").set_preference("low")
	var folder := DirAccess.create_temp("openrc-vr-session")
	if folder == null:
		printerr("FAIL creating private settings directory")
		quit(1)
		return
	var path := folder.get_current_dir().path_join("settings.cfg")
	var previous_renderer_path := Renderer.override_path
	Renderer.override_path = path + ".graphics"
	var prefs := Preferences.DEFAULTS.merged({aircraft = EXTRA, check_updates = false}, true)
	check("save private desktop settings", Preferences.save_to(path, prefs) == OK
		and Display.save_to(path + ".display", Display.defaults().merged({scene_detail = "low"}, true)) == OK
		and Renderer.save_state({mode = "standard", renderer = "gl_compatibility"}))
	var desktop_files := [path, path + ".display", Renderer.override_path]
	var contents := desktop_files.map(FileAccess.get_file_as_bytes)
	var app := TestShell.new()
	app.preferences_path = path
	root.add_child(app)
	await process_frame
	var pilot: TestPilot = app._vr_pilot
	var flight: Node = app.flight
	var view: Node3D = flight.vr_view
	var session: Node = flight.session
	var sim: Node = session.sim
	var ui := UiDriver.new(self)
	var axes := {2: -1.0}
	session.read_axis = func(_id: int, axis: int) -> float: return float(axes.get(axis, 0.0))
	session.read_button = func(_id: int, _button: int) -> bool: return false
	await ui.settle()
	check("held on the runway", app.pause_menu != null and session.holds.has("menu")
		and session.holds.has("vr_start") and sim.paused and sim.tick == 0 and session.start_choice == "runway")
	check("stock Stik and Club Field", flight.aircraft_id == "jensen-das-ugly-stik-60"
		and flight.landscape_id == "club_field")
	check("no desktop glare", not flight.has_node("SunGlare"))
	check("selected transmitter attached", session.radio.connected and not session.radio.is_gamepad())
	pilot.state = OpenXRInterface.SESSION_STATE_FOCUSED
	await ui.tap(KEY_ENTER)
	check("cannot start without tracking", sim.tick == 0 and sim.paused and session.holds.has("vr_tracking"))
	var sample := LocationSample.new()
	sample.flags = 7
	pilot._tracking = sample
	view.set_simulated_pose(HEAD)
	await ui.tap(KEY_ENTER)
	check("inferred position cannot establish the pilot station", not pilot._ready_reported
		and pilot._last_reason == "Waiting for headset position" and sim.paused and sim.tick == 0
		and session.holds.has("vr_tracking") and session.holds.has("vr_start"))
	# A simulator preview can own the desktop even when OpenXR is focused.
	app.focused = false
	sample.flags = 15
	await physics_frame
	await ui.settle()
	_enter(true)
	await ui.settle()
	check("a focused headset cannot start an unfocused game", not pilot._ready_reported
		and pilot._last_reason == "Return to the OpenRC window" and sim.paused and sim.tick == 0
		and session.holds.has("vr_tracking") and session.holds.has("vr_start"))
	app.focused = true
	await physics_frame
	await ui.settle()
	_enter(false)
	await ui.settle()
	check("returning to the game discards the early start", pilot._ready_reported
		and sim.paused and sim.tick == 0 and session.holds.has("menu") and session.holds.has("vr_start"))
	check("the start panel faces the centered pilot after focus returns",
		app.pause_menu._panel.global_transform.is_equal_approx(
			view.camera.global_transform.translated_local(Vector3(0, 0, -1.65))))
	check("tracked and centered at tick zero", pilot._ready_reported and not session.holds.has("vr_tracking")
		and sim.tick == 0 and sim.paused and app.pause_menu.continue_button.has_focus())
	check("no spotting viewport by default", flight._vr_spotter == null)
	var initial_panel: Transform3D = app.pause_menu._panel.global_transform
	view.set_simulated_pose(HEAD.rotated_local(Vector3.UP, PI / 2.0))
	var looking_away: Transform3D = view.camera.global_transform
	await ui.settle()
	check("panel stays at the station until requested", app.pause_menu._panel.global_transform == initial_panel)
	await ui.tap(KEY_END)
	check("retrieve panel without recentering or starting", view.camera.global_transform == looking_away
		and app.pause_menu._panel.global_transform.is_equal_approx(looking_away.translated_local(Vector3(0, 0, -1.65)))
		and sim.paused and sim.tick == 0 and app.pause_menu.continue_button.has_focus())
	view.set_simulated_pose(HEAD)
	await ui.tap(KEY_END)
	for i in 3:
		await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	check("spotter selected without resuming", app.pause_menu._spotter_button.has_focus()
		and app.pause_menu._spotter_button.text.ends_with("On") and flight._vr_spotter != null
		and not flight._vr_spotter.shown and sim.paused and sim.tick == 0)
	app.pause_menu.continue_button.grab_focus()
	await ui.tap(KEY_ENTER)
	check("missing throttle evidence blocks start", sim.paused and app.pause_menu != null and session.holds.has("vr_start"))
	_arm(session)
	axes[2] = 0.7
	app.continue_flight()
	check("high throttle after arming blocks start", sim.paused and session.holds.has("vr_start"))
	axes[2] = -1.0
	_arm(session)
	session.hold("test")
	app.continue_flight()
	check("other holds survive Start", sim.paused and session.holds.has("test") and session.holds.has("vr_start"))
	session.release("test")
	var previous_timing := OS.get_environment("OPENRC_VR_TIMING")
	var had_timing := OS.has_environment("OPENRC_VR_TIMING")
	OS.set_environment("OPENRC_VR_TIMING", "1")
	await ui.tap(KEY_ENTER)
	await ui.settle()
	check("start through the actual menu", app.pause_menu == null and not sim.paused and session.holds.is_empty())
	var timing: RefCounted = pilot._timing
	check("opted-in flight samples between process boundaries", timing != null
		and timing.elapsed_usec() > 0 and not timing._interval.is_empty())
	check("spotter visible in flight", flight._vr_spotter.shown and flight._vr_spotter.screen.is_visible_in_tree())
	pilot.state = OpenXRInterface.SESSION_STATE_VISIBLE
	pilot._focus_lost()
	OS.unset_environment("OPENRC_VR_TIMING")
	var tick: int = sim.tick
	await ui.settle()
	check("XR focus loss pauses and clears stale input", sim.paused and sim.tick == tick and not session.radio.armed)
	check("focus hold ends the segment and releases all timing callbacks", pilot._timing == null
		and not process_frame.is_connected(pilot._sample_timing) and timing != null and timing.timing.metadata().stopped)
	check("focus hold suspends the spotter", not flight._vr_spotter.shown
		and flight._vr_spotter._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	app.pause_menu._spotter_button.pressed.emit()
	check("cannot change spotter while unfocused", flight._vr_spotter != null)
	_arm(session)
	app.focused = false
	var centered: Transform3D = view.camera.transform
	view.set_simulated_pose(HEAD.translated(Vector3.RIGHT * 0.2))
	var leaned: Transform3D = view.camera.transform
	app.pause_menu._recenter()
	check("overlay cannot recenter", leaned != centered and view.camera.transform == leaned)
	var held_panel: Transform3D = app.pause_menu._panel.global_transform
	await ui.tap(KEY_END)
	check("overlay cannot retrieve the menu", app.pause_menu._panel.global_transform == held_panel)
	view.set_simulated_pose(HEAD)
	pilot.state = OpenXRInterface.SESSION_STATE_FOCUSED
	await ui.settle()
	check("desktop focus is independent", session.holds.has("vr_tracking") and app.pause_menu != null)
	app.focused = true
	check("a pending focus transition cannot resume early", not pilot.can_continue() and sim.paused)
	await physics_frame
	await ui.settle()
	check("focus return discards overlay input", not session.holds.has("vr_tracking") and sim.paused
		and sim.tick == tick and not session.radio.armed)
	_arm(session)
	await ui.tap(KEY_ESCAPE)
	check("explicit resume", app.pause_menu == null and not sim.paused)
	# Keep the engine's pose fully confident throughout. Inferred position
	# alone must stop the flight before the next simulation step.
	tick = sim.tick
	sample.flags = 7
	check("dispatch rechecks the current location", not pilot.can_operate())
	await physics_frame
	await ui.settle()
	check("inferred position disarms a live radio", sim.paused and sim.tick == tick
		and not session.radio.armed and session.holds.has("vr_tracking") and session.holds.has("menu")
		and pilot._last_reason == "Waiting for headset position" and view.tracking_ready())
	for flags: int in [5, 13, 11, 14, 0, -1]:
		sample.flags = flags
		await physics_frame
		await ui.settle()
		app.continue_flight()
		check("incomplete or failed location %d blocks Resume" % flags, sim.paused
			and sim.tick == tick and session.holds.has("vr_tracking") and app.pause_menu != null)
	sample.flags = 15
	await physics_frame
	await ui.settle()
	app.continue_flight()
	check("restored position leaves the menu hold and requires fresh controls", sim.paused
		and sim.tick == tick and not session.holds.has("vr_tracking")
		and session.holds.has("menu") and not session.radio.armed)
	_arm(session)
	await ui.tap(KEY_ENTER)
	check("explicit resume after tracked position returns", app.pause_menu == null and not sim.paused)
	check("normal flights collect no timing", pilot._timing == null and not process_frame.is_connected(pilot._sample_timing))
	if had_timing:
		OS.set_environment("OPENRC_VR_TIMING", previous_timing)
	view.set_simulated_pose(HEAD, false)
	tick = sim.tick
	await physics_frame
	await ui.settle()
	check("tracking loss pauses", sim.paused and sim.tick == tick and app.pause_menu != null)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	check("tracking loss blocks Restart at a nonzero tick", tick > 0 and sim.tick == tick
		and sim.paused and app.pause_menu.restart_button.has_focus())
	app.pause_menu.continue_button.grab_focus()
	_enter(true)
	await ui.settle()
	view.set_simulated_pose(HEAD)
	await physics_frame
	await ui.settle()
	_arm(session)
	_enter(false)
	await ui.settle()
	check("a key held through recovery cannot resume", sim.paused and app.pause_menu != null)
	var panel: Transform3D = app.pause_menu._panel.global_transform
	view.set_simulated_pose(HEAD.translated(Vector3.RIGHT * 0.2))
	await ui.settle()
	check("menu stays in world", panel == app.pause_menu._panel.global_transform)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	check("recenter through keyboard", view.camera.position.is_zero_approx() and sim.paused
		and app.pause_menu._panel.global_transform.is_equal_approx(
			view.camera.global_transform.translated_local(Vector3(0, 0, -1.65))))
	app.devices.clear()
	app.controllers.refresh()
	await ui.settle()
	check("unplug while paused", session._controller_lost and sim.tick == tick)
	app.devices.append({"id": 14, "name": "Other Radio", "guid": "wrong"})
	app.controllers.refresh()
	app.continue_flight()
	check("another device cannot take over", session._controller_lost and sim.paused)
	app.devices.assign([RADIO.merged({"id": 13}, true)])
	app.controllers.refresh()
	app.continue_flight()
	check("explicit reconnect, new handle", not session._controller_lost and session.radio.device_id == 13 and sim.paused)
	app.continue_flight()
	check("fresh controls required", sim.paused and app.pause_menu != null)
	_arm(session)
	axes[0] = 0.7
	app.continue_flight()
	check("recovered stick must center", sim.paused and app.pause_menu != null)
	axes[0] = 0.0
	app.continue_flight()
	check("deliberate second resume", not sim.paused and app.pause_menu == null)
	await ui.tap(KEY_ESCAPE)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_DOWN)
	var menu: Node = app.pause_menu
	check("world panel marks Restart instead of Resume", menu.restart_button.has_focus()
		and menu._rows[2].text == "›  Restart flight  ‹" and menu._rows[0].text == "Resume")
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	check("spotter off releases its viewport", flight._vr_spotter == null and sim.paused
		and menu._spotter_button.text.ends_with("Off"))
	await ui.tap(KEY_DOWN)
	check("world panel follows focus to Quit", menu._buttons[4].has_focus()
		and menu._rows[4].text == "›  Quit  ‹" and menu._rows[2].text == "Restart flight")
	await ui.tap(KEY_UP)
	await ui.tap(KEY_UP)
	await ui.tap(KEY_ENTER)
	check("restart remains held", sim.paused and sim.tick == 0 and app.pause_menu != null)
	axes[2] = 0.7
	await ui.tap(KEY_ENTER)
	check("restart rechecks throttle", sim.paused and sim.tick == 0 and app.pause_menu != null)
	axes[2] = -1.0
	_arm(session)
	await ui.tap(KEY_ENTER)
	axes[2] = 0.7
	await physics_frame
	await process_frame
	check("second flight accepts the reconnected radio after Resume", app.pause_menu == null
		and sim.tick > 0 and sim.inputs[3] > 0.0 and root.get_camera_3d() == view.camera)
	axes[2] = -1.0
	var probe := preload("res://tests/probe_vr_runtime.gd")
	_cycle_window(app)
	check("focus trial freezes the whole checkpoint through recovery", await probe.exercise_focus(app))
	check("the paused flight cannot stand in for a focus interruption", not await probe.exercise_focus(app))
	app.continue_flight()
	check("restoring focus alone cannot rearm the transmitter", sim.paused and not session.radio.armed)
	_arm(session)
	await ui.tap(KEY_ENTER)
	check("fresh controls and deliberate resume after window switch", not sim.paused and app.pause_menu == null)
	app.open_pause.call_deferred()
	check("a manual pause before focus loss cannot pass the trial", not await probe.exercise_focus(app))
	var profile: Dictionary = session.radio.profile.duplicate(true)
	profile.actions["accept"] = {"type": "button", "button": 10}
	profile.actions["back"] = {"type": "button", "button": 11}
	profile.actions["pause"] = {"type": "button", "button": 12}
	var verified := preload("res://input/radio_menu.gd").verified_profile(profile)
	var saved: Dictionary = app.controllers.save_settings_from_setup(verified, 13, 13)
	await ui.settle()
	check("radio navigation hint appears only in 3D", saved.ok and app._radio_menu_hint == null and app.pause_menu != null
		and app.pause_menu._message.text.contains("Accept"))
	pilot.state = OpenXRInterface.SESSION_STATE_LOSS_PENDING
	await physics_frame
	await ui.settle()
	check("terminal loss quits once (%d)" % app.quits, app.quits == 1 and sim.paused and session.holds.has("vr_stopping"))
	app.free()
	await process_frame
	check("VR shell leaves no current camera", root.get_camera_3d() == null and not root.use_xr)
	check("VR leaves desktop settings unchanged", contents == desktop_files.map(FileAccess.get_file_as_bytes))
	await _desktop(path, ui)
	Renderer.override_path = previous_renderer_path
	print("VR session: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
