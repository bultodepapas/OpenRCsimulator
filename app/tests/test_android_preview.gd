## AND-01 / AND-03. Run the preview route on the ordinary headless editor and isolate all player files.
extends SceneTree

const UiDriver := preload("res://tests/ui_driver.gd")
const Gimbal := preload("res://ui/controls/stick_gimbal_view.gd")
const Preferences := preload("res://app_state/preferences.gd")
const PREFS := "user://test_android_preview.cfg"
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)


func _clear_prefs() -> void:
	for suffix in ["", ".display", ".controllers", ".controllers.rollback", ".legacy_rc"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS + suffix))


func _run() -> void:
	_clear_prefs()
	var ui := UiDriver.new(self)
	var app: Node = load("res://app_root.tscn").instantiate()
	var old_back := quit_on_go_back
	quit_on_go_back = ProjectSettings.get_setting("application/config/quit_on_go_back.openrc_android_preview", true)
	_check("the preview owns Back", not quit_on_go_back)
	app.android_preview = true
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	app.home_flight_prefetch_mode = "off"
	app.flight_loading_enabled = true
	app.window_focus_probe = func() -> bool: return true
	app.update_check_url = "http://127.0.0.1:1/unused"
	root.add_child(app)
	await ui.settle()
	# The headless display initially forces a 64 x 64 window.
	root.size = Vector2i(1920, 1080)
	await ui.settle()
	app.controllers.enumerate_devices = func() -> Array: return []
	app.controllers.refresh()
	_check("Home uses the ordinary interactive route", app.screens.is_top("home") and app.user_args.is_empty())
	_check("Home describes Mode 2 touch flight and menus", app.home.input_chip.text == "● Touch · Mode 2"
		and app.home.control_label.text == "Flight input: Touch · Mode 2" and not app.home.keys_legend.visible
		and app.home.input_chip.accessibility_name == app.home.control_label.text
		and app.home.input_chip.tooltip_text == "Touch · Mode 2 (throttle left)"
		and app.home.controller_prompt_label.text == "Menu input: Touch")
	app.check_updates_now()
	_check("automatic and manual updates, telemetry and desktop restart stay off", app.update_checker == null
		and app.telemetry == null and app._update_source_url().is_empty() and not app._can_restart_graphics())
	app.open_settings()
	await ui.settle()
	var settings: Node = app.screens.top()
	_check("Settings keeps render scale and hides desktop operations", settings._render_scale_picker.is_visible_in_tree()
		and not settings._window_picker.get_parent().visible and not settings._resolution_picker.get_parent().visible
		and not settings._graphics_restart_button.visible and not settings._update_check_button.visible)
	_check("touch defaults to Mode 2", settings._touch_mode.selected == 1)
	settings._touch_mode.select(0)
	settings._touch_mode.item_selected.emit(0)
	_check("touch mode is persisted independently", Preferences.load_from(PREFS).get("touch_stick_mode") == 1)
	root.go_back_requested.emit()
	await ui.settle()
	_check("Back dismisses Settings", app.screens.is_top("home"))
	_check("Home updates the transmitter immediately", app.home.input_chip.text == "● Touch · Mode 1"
		and app.home.input_chip.accessibility_name == "Flight input: Touch · Mode 1"
		and app.home.input_chip.tooltip_text == "Touch · Mode 1 (throttle right)")
	root.go_back_requested.emit()
	await ui.settle()
	var dialogs: Array[Node] = app.home.find_children("*", "ConfirmationDialog", true, false)
	_check("Back on Home asks before quitting", dialogs.any(func(dialog: Node) -> bool: return dialog.visible))
	root.go_back_requested.emit()
	await ui.settle()
	_check("Back dismisses the exit decision", not app.home.find_children("*", "ConfirmationDialog", true, false).any(
		func(dialog: Node) -> bool: return dialog.visible))
	# A staged launch can be cancelled without touching the live scene.
	app.start_flight()
	root.go_back_requested.emit()
	var returned := await ui.wait_until(func() -> bool: return not app._loading_active)
	_check("Back cancels loading and returns to Home", returned and app.screens.is_top("home") and app.flight == null)
	app.start_flight()
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	var loaded := await ui.wait_until(func() -> bool: return not app._loading_active, 60000)
	_check("an interruption during loading opens Pause before takeoff", loaded and app.screens.is_top("pause")
		and app.flight.session.sim.paused and app.flight.session.sim.tick == 0)
	if is_instance_valid(app.flight) and app.flight.has_node("TouchFlight"):
		app.continue_flight()
		await _fly(app, ui)
		await ui.settle()
		if app.screens.is_top("home"):
			app.home.set_start_choice("airborne")
			await _powered_start(app, ui, "airborne", 0.5)
		if app.screens.is_top("home"):
			# Cover the direct launch path too, with the other stick mode and a gearless aircraft.
			app.open_settings()
			await ui.settle()
			settings = app.screens.top()
			settings._touch_mode.select(1)
			settings._touch_mode.item_selected.emit(1)
			root.go_back_requested.emit()
			await ui.settle()
			app.flight_loading_enabled = false
			app.home.set_aircraft("moonrunner-x99")
			app.home.set_start_choice("runway")
			await _powered_start(app, ui, "hand_launch", 1.0)
	else:
		_check("touch flight started", false)
	await ui.close_app(app)
	quit_on_go_back = old_back
	_clear_prefs()
	print("Android preview: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _powered_start(app: Node, ui: UiDriver, start: String, power: float) -> void:
	app.start_flight()
	var active := await ui.wait_until(func() -> bool:
		return not app._loading_active and is_instance_valid(app.flight) and app.flight.session.sim.tick > 0, 60000)
	_check(start + " keeps launch power without a finger", active and app.flight.session.start_choice == start
		and app.flight.has_node("TouchFlight") and is_equal_approx(app.flight.session.commands.throttle, power))
	if not active:
		return
	app.open_pause()
	app.restart_flight()
	await physics_frame
	await physics_frame
	_check(start + " restart seeds launch power again", not app.flight.session.sim.paused
		and app.flight.session.sim.tick > 0 and is_equal_approx(app.flight.session.commands.throttle, power))
	app.open_pause()
	app.continue_flight()
	await physics_frame
	await physics_frame
	_check(start + " Continue stays disarmed", app.flight.session.commands.throttle == 0.0)
	app.open_pause()
	app.end_flight()
	_check(start + " returns to Home", await ui.wait_until(func() -> bool: return app.screens.is_top("home") and app.flight == null))
	await ui.settle()


func _fly(app: Node, ui: UiDriver) -> void:
	var session: Node = app.flight.session
	var touch: Node = app.flight.get_node("TouchFlight")
	var status: Dictionary = session.stage_backend_status()
	_check("reference backend selected explicitly", status.requested == "gdscript_reference"
		and status.identity.backend == status.requested and status.reason.is_empty())
	_check("no keyboard tutorial over the touch controls", not app.flight.has_node("FirstFlightHint"))
	_check("accepted an initial runway tick", await ui.wait_until(func() -> bool: return session.sim.tick > 0)
		and session.start_choice == "runway" and touch.visible)
	var hud: CanvasLayer = app.flight._overlays
	_check("touch replaces the keyboard guide and duplicate transmitter", not hud.frames.controls.visible
		and not hud.frames.transmitter.visible and not hud.needs_radio_controls())
	_check("the touch layout keeps the pilot's saved HUD", hud.settings.visible.has("transmitter")
		and hud.settings.visible.has("controls") and hud.frames.flight.visible and hud.frames.wind.visible)
	for panel: Control in [hud.frames.flight, hud.frames.wind]:
		_check(panel.name + " clears the action row and both touch sticks",
			panel.get_rect().position.y >= touch._buttons[0].get_rect().end.y
			and not panel.get_rect().intersects(touch.left.get_rect())
			and not panel.get_rect().intersects(touch.right.get_rect()))
	_check("the saved Mode 1 reaches flight", touch.right.one_ended_y and not touch.left.one_ended_y)
	var throttle: Gimbal = touch.right
	var finger := InputEventScreenTouch.new()
	finger.index = 4
	finger.pressed = true
	finger.position = throttle.position + Gimbal.to_local_point(Vector2.DOWN, throttle.box_rect())
	root.push_input(finger, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 4
	drag.position = throttle.position + Gimbal.to_local_point(Vector2(0, 0.5), throttle.box_rect())
	root.push_input(drag, true)
	await physics_frame
	await physics_frame
	_check("absolute touch throttle reaches the shared flight", is_equal_approx(session.commands.throttle, 0.25))
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var stopped: int = session.sim.tick
	_check("suspension freezes immediately and disarms fingers", session.sim.paused and not touch.sticks.has_capture())
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await ui.settle()
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await ui.settle()
	_check("duplicate notifications leave just one Pause hold", session.sim.tick == stopped
		and app.screens.is_top("pause") and session.holds.size() == 1 and session.holds.has("menu"))
	root.go_back_requested.emit()
	await ui.settle()
	_check("Back never resumes a suspended flight", app.screens.is_top("pause") and session.sim.tick == stopped)
	app.continue_flight()
	root.push_input(drag, true)
	await physics_frame
	await physics_frame
	_check("explicit Continue resumes at idle without stale drag", session.sim.tick > stopped
		and session.commands.throttle == 0.0 and session.holds.is_empty() and touch.visible)
	root.go_back_requested.emit()
	_check("Back in flight opens Pause", app.screens.is_top("pause") and session.sim.paused)
	app.open_overlays()
	await ui.settle()
	var dialog: Node = app.screens.top()
	_check("Pause previews the touch HUD without unavailable switches", app.screens.is_top("overlays")
		and dialog.switches.flight.visible and not dialog.switches.controls.visible
		and not dialog.switches.transmitter.visible and not hud.frames.controls.visible)
	app.close_overlays()
	app.end_flight()
	_check("End flight returns to Home", await ui.wait_until(func() -> bool: return app.screens.is_top("home") and app.flight == null))
