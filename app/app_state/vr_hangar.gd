## X-PERC-9.5. One OpenXR session around the ordinary Home and activity stack.
## A fixed screen keeps every desktop view available. Only the pilot station
## renders the accepted world directly into both eyes.
extends Node3D

const Frames := preload("res://render/frames.gd")
const BuildInfo := preload("res://app_state/build_info.gd")
const Landscapes := preload("res://landscapes/catalog.gd")
const Pilot := preload("res://app_state/vr_pilot.gd")
const Renderer := preload("res://app_state/renderer_preference.gd")
const View := preload("res://render/camera/vr_pilot_view.gd")
const SIZE := Vector2i(1920, 1080)
const WIDTH := 2.56
const DISTANCE := 1.65
const SCALES := [0.65, 0.8, 1.0, 1.1]

class MenuHand extends XRController3D:
	var neutral := false

# Quit guards (recordings, unsaved settings, loading) run before XR teardown.
class HangarApp extends "res://app_root.gd":
	var stop_xr: Callable

	func _commit_app_quit() -> void:
		if not _home_preparation_quit_pending and not _quit_audio_pending:
			await stop_xr.call()
			super._commit_app_quit()


class Pointer extends Control:
	func _draw() -> void:
		draw_circle(Vector2.ZERO, 10, Color.BLACK, false, 5, true)
		draw_circle(Vector2.ZERO, 10, Color.WHITE, false, 2, true)
		draw_circle(Vector2.ZERO, 3, Color.WHITE)


var app: Node
var game: SubViewport
var view: Node3D
var panel: MeshInstance3D
var cursor: Control
var station: Node3D
var _xr: OpenXRInterface
var _bridge: RefCounted
var _hands: Array[MenuHand] = []
var _owner_hand: MenuHand
var _size_index := 2
var _resize_ready := false
var _demo: Node
var _waiting: Label3D
var _blocked := true
var _closing := false
var _gaze := false
var _look_mouse := false
var _trigger := false
var _mouse_down := false
var _pending_center := false
var _desktop := false
var _released := false
var _buttons_ready := false
var _scroll_after := 0
var _previous_mode: ProcessMode
var _previous_renderer_path := ""


func _ready() -> void:
	if OS.has_feature("template") and OS.get_environment("OPENRC_VR_HANGAR") != "1":
		# Preserve the original setup, pilot, replay and simulator entry points.
		get_tree().change_scene_to_file.call_deferred("res://ui/startup.tscn")
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100
	if DisplayServer.get_name() == "headless":
		if OS.has_feature("template_release") and OS.get_cmdline_user_args() == PackedStringArray(["--vr-check"]):
			_check_package()
		return # Tests explicitly supply a simulated pose and an isolated profile.
	if OS.has_feature("template") and not OS.has_feature(BuildInfo.VR_VARIANT):
		printerr("VR_HANGAR needs the experimental VR edition.")
		get_tree().quit(ERR_UNAVAILABLE)
		return
	var pilot := Pilot.new()
	var error := pilot.prepare(PackedStringArray(["--vr-pilot"]))
	pilot.free()
	if not error.is_empty():
		printerr("VR_HANGAR refused ", error)
		get_tree().quit(ERR_UNAVAILABLE)
		return
	# The exported shell can restart into Forward+ on first Home. That loses
	# the live OpenXR session and launcher flags. Keep the calibrated radio
	# and player settings, but isolate this renderer decision from VR Setup.
	_previous_renderer_path = Renderer.override_path
	Renderer.override_path = "user://hangar-renderer.cfg"
	if not Renderer.save_state({mode = "standard"}):
		printerr("VR_HANGAR cannot store the VR renderer preference.")
		get_tree().quit(ERR_CANT_CREATE)
		return
	_xr = XRServer.primary_interface as OpenXRInterface
	_bridge = preload("res://app_state/vr_exit.gd").load_bridge()
	if _bridge == null and OS.has_feature("template"):
		printerr("VR_HANGAR cannot verify tracking. Extract a fresh copy with its matching exit library.")
		get_tree().quit(ERR_UNAVAILABLE)
		return
	_xr.session_visible.connect(_suspend)
	_xr.session_synchronized.connect(_suspend)
	_xr.pose_recentered.connect(_runtime_recentered)
	_xr.session_stopping.connect(_runtime_stop)
	_xr.session_loss_pending.connect(_runtime_stop)
	_xr.instance_exiting.connect(_runtime_stop)
	start()


## Run inside the final extracted game on each target OS, without an XR runtime.
func _check_package() -> void:
	var build := BuildInfo.current()
	if not OS.has_feature(BuildInfo.VR_VARIANT) or build.get("variant") != BuildInfo.VR_VARIANT \
			or OS.get_user_data_dir().get_file() != "OpenRC Simulator VR" \
			or ProjectSettings.get_setting_with_override("application/config/project_settings_override") != "" \
			or not ProjectSettings.get_setting("xr/shaders/enabled", false) \
			or not preload("res://app_state/native_package.gd").identity().get("ok", false) \
			or preload("res://app_state/vr_exit.gd").load_bridge() == null:
		printerr("VR_HANGAR package check failed")
		get_tree().quit(ERR_UNAVAILABLE)
		return
	print("VR_HANGAR package verified ", build.commit)
	get_tree().quit()


func start(simulated := false, profile := "") -> void:
	view = View.new({north = 0, east = 0, down = 0, eye_height = 0}, Vector3.FORWARD, simulated)
	add_child(view)
	if not simulated:
		_waiting = Label3D.new()
		_waiting.font_size = 36
		_waiting.pixel_size = WIDTH / SIZE.x
		_waiting.position.z = -DISTANCE
		_waiting.no_depth_test = true
		_waiting.text = "Waiting for headset tracking and OpenRC window focus"
		view.camera.add_child(_waiting)
		if ProjectSettings.get_setting("xr/openxr/default_action_map") == "res://app_state/vr_hangar_actions.tres":
			for tracker_name in [&"right_hand", &"left_hand"]:
				var hand := MenuHand.new()
				hand.tracker = tracker_name
				view.camera.get_parent().add_child(hand)
				_hands.append(hand)
		if OS.has_feature("windows") and (OS.is_debug_build() or OS.has_feature(BuildInfo.VR_VARIANT)) \
				and OS.get_environment("OPENRC_VR_DEMO_LOOK") == "1":
			_attach_demo(_xr.get_system_info())
	game = SubViewport.new()
	game.name = "Simulator"
	game.size = SIZE
	game.world_3d = World3D.new()
	game.gui_embed_subwindows = true
	game.audio_listener_enable_3d = true
	game.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(game)
	game.notify_mouse_entered()
	_build_screen()
	app = load("res://app_root.tscn").instantiate()
	app.set_script(HangarApp)
	app.stop_xr = _shutdown
	app.user_args = PackedStringArray()
	app.home_wait_for_predictions = false
	app.process_mode = Node.PROCESS_MODE_PAUSABLE
	if not profile.is_empty():
		app.preferences_path = profile
	app.window_focus_probe = can_operate
	game.add_child(app)
	_previous_mode = app.process_mode
	app.process_mode = Node.PROCESS_MODE_DISABLED
	print("VR_HANGAR started ", BuildInfo.current().label)


func _attach_demo(system: Dictionary) -> void:
	_demo = load("res://app_state/vr_demo_look.gd").attach_to(self, system)
	if _demo != null:
		# The bundled Pilot helper consumes plain wheel presses. Route only
		# simulator gestures to it so menus keep normal scrolling.
		_demo.set_process_input(false)


func menu_focused() -> bool:
	# Pilot 01's demo helper calls this on each right-drag motion.
	return not _blocked and can_operate()


func _demo_gesture(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return event.button_index == MOUSE_BUTTON_RIGHT or (event.shift_pressed and
			event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN])
	if event is InputEventMouseMotion:
		return (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0
	return event is InputEventKey and event.keycode == KEY_HOME and not event.get_modifiers_mask()


func _build_screen() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.disable_fog = true
	material.albedo_texture = game.get_texture()
	var quad := QuadMesh.new()
	quad.size = Vector2(WIDTH, WIDTH * SIZE.y / SIZE.x)
	quad.material = material
	panel = MeshInstance3D.new()
	panel.mesh = quad
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.visible = false
	add_child(panel)
	var hint := Label3D.new()
	hint.text = "F12   •   VR     /     Ctrl + End   •   " + tr("Menu")
	hint.font_size = 36
	hint.pixel_size = WIDTH / SIZE.x
	hint.position.y = -quad.size.y / 2 - 0.05
	panel.add_child(hint)
	var layer := CanvasLayer.new()
	layer.layer = 120
	game.add_child(layer)
	cursor = Pointer.new()
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor.visible = false
	layer.add_child(cursor)


func can_operate() -> bool:
	if _closing or view == null:
		return false
	if _desktop:
		return get_window().has_focus()
	if _xr != null:
		if not _xr.is_initialized() or _xr.get_session_state() != OpenXRInterface.SESSION_STATE_FOCUSED \
				or not DisplayServer.window_is_focused(get_window().get_window_id()):
			return false
		if _bridge != null:
			var flags: int = _bridge.tracking_flags()
			if flags < 0 or (flags & 15) != 15:
				return false
	if not view.tracking_ready():
		return false
	if _pending_center:
		if not view.uses_local_space() and not view.recenter():
			return false
		_pending_center = false
	return true


func _runtime_recentered() -> void:
	if not _desktop:
		_pending_center = true
		_suspend()


func _physics_process(_delta: float) -> void:
	if app == null or _closing or _desktop:
		return
	if not can_operate():
		_suspend()
	elif _blocked:
		_blocked = false
		if _waiting != null:
			_waiting.hide()
		app.process_mode = _previous_mode
		app.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
		show_screen()
		print("VR_HANGAR focused")


func _suspend() -> void:
	if _blocked or app == null or _desktop:
		return
	_blocked = true
	if _waiting != null:
		_waiting.show()
	_buttons_ready = false
	_owner_hand = null
	for hand in _hands:
		hand.neutral = false
	if _demo != null:
		_demo.cancel()
	show_screen()
	panel.hide()
	_previous_mode = app.process_mode
	app.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	app.process_mode = Node.PROCESS_MODE_DISABLED
	print("VR_HANGAR held")


func show_screen() -> void:
	_reset_pointer()
	# Switch only the outer render target. Moving either World3D through the
	# scene tree would detach cameras, listeners and the active simulation.
	if station != null or not panel.visible:
		RenderingServer.viewport_set_scenario(get_viewport().get_viewport_rid(), get_viewport().find_world_3d().scenario)
	station = null
	view.transform = Transform3D.IDENTITY
	panel.global_transform = view.panel_head().translated_local(Vector3(0, 0, -DISTANCE))
	panel.scale = Vector3.ONE * SCALES[_size_index]
	panel.visible = true


func _resize(step: int) -> void:
	if panel.visible and not _trigger and not _mouse_down:
		_size_index = clampi(_size_index + step, 0, SCALES.size() - 1)
		panel.scale = Vector3.ONE * SCALES[_size_index]


func _playing() -> Node3D:
	if app.screens.top() != null or app._loading_active or app._exit_request_active or app.online != null:
		return null
	if app.flight != null:
		# Home retains its bundled field while an imported runway is active.
		if Landscapes.is_phoenix(app.flight.landscape_id):
			return null
		if app.flight.session == null or app.flight.session.sim.paused:
			return null
		return app.flight
	var activity: Node3D = app.ground_vehicle
	if activity == null or activity.session == null or activity.session.get("paused") != false:
		return null
	return activity


func toggle_station() -> void:
	if not panel.visible:
		show_screen()
		return
	var active := _playing()
	if active == null:
		return
	var eye: Vector3
	var target: Node3D
	if active.get_script().resource_path == "res://vehicles/boat/boat_scene.gd":
		eye = Vector3(125.0, 1.65, -79.0) # Club lake shore camera.
		target = active.visual
	else:
		var field: Variant = active.get("field")
		if not field is Dictionary or not field.has("pilot"):
			return
		var pilot: Dictionary = field.pilot
		eye = Frames.ned_to_render([pilot.north, pilot.east, pilot.down - pilot.eye_height])
		var model: Variant = active._airplane if active == app.flight else active.get("visual")
		if model == null:
			return
		target = model.get("root") as Node3D
	if not is_instance_valid(target):
		return
	var bearing := target.global_position - eye
	bearing.y = 0
	if not bearing.is_finite() or bearing.is_zero_approx():
		return
	_reset_pointer()
	station = active
	view.transform = Transform3D(Basis.looking_at(bearing), eye)
	panel.visible = false
	RenderingServer.viewport_set_scenario(get_viewport().get_viewport_rid(), game.world_3d.scenario)
	print("VR_HANGAR station ", active.get_script().resource_path)


func _process(_delta: float) -> void:
	if _blocked or _closing or _desktop or app == null:
		return
	if Engine.max_fps != 0:
		Engine.max_fps = 0
	if not panel.visible and (not is_instance_valid(station) or _playing() != station):
		show_screen()
	if _look_mouse and panel.visible and can_operate():
		_move_gaze()
	elif not _hands.is_empty() and can_operate():
		for hand in _hands:
			_sample_hand(hand, hand.get_is_active(), hand.get_float(&"trigger"), hand.get_vector2(&"primary"),
				hand.is_button_pressed(&"ax_button"), hand.is_button_pressed(&"by_button"))


func _sample_hand(hand: MenuHand, active: bool, squeeze: float, stick: Vector2, toggle: bool, back: bool) -> void:
	if not active:
		hand.neutral = false
		if hand == _owner_hand:
			_owner_hand = null
			_reset_pointer()
		return
	# Only an idle hand can be replaced. A grip already held on arrival,
	# reconnect or during the other hand's drag cannot take over mid-press.
	var was_neutral := hand.neutral
	hand.neutral = squeeze < 0.1 and stick.length() < 0.4 and not toggle and not back
	if hand != _owner_hand:
		if not was_neutral or hand.neutral or (_owner_hand != null and not _owner_hand.neutral):
			return
		_owner_hand = hand
		_buttons_ready = true
		_released = panel.visible
		_resize_ready = true
	if stick.length() < 0.4:
		_resize_ready = true
	if absf(stick.x) > 0.75 and absf(stick.y) < 0.4:
		if _resize_ready and squeeze < 0.1 and not toggle and not back:
			_resize(1 if stick.x > 0 else -1)
		_resize_ready = false
	_controller_input(squeeze, stick.y, toggle, back)


func _input(event: InputEvent) -> void:
	if _blocked or not can_operate():
		return
	if _desktop:
		if event is InputEventMouse:
			var scale_factor := Vector2(SIZE) / get_viewport().get_visible_rect().size
			event = event.duplicate()
			event.position *= scale_factor
			event.global_position = event.position
			if event is InputEventMouseMotion:
				event.relative *= scale_factor
		game.push_input(event, true)
		get_viewport().set_input_as_handled()
		return
	if _demo != null and _demo_gesture(event):
		_demo._input(event)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and (event.keycode == KEY_F12 or (event.ctrl_pressed
			and event.keycode in [KEY_END, KEY_G, KEY_PAGEUP, KEY_PAGEDOWN])):
		if event.pressed and not event.echo:
			match event.keycode:
				KEY_F12: toggle_station()
				KEY_END: show_screen()
				KEY_G:
					if panel.visible and _hands.is_empty():
						_reset_pointer()
						_look_mouse = not _look_mouse
				KEY_PAGEUP: _resize(1)
				KEY_PAGEDOWN: _resize(-1)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse and panel.visible:
		if _look_mouse:
			get_viewport().set_input_as_handled()
			if event is InputEventMouseButton:
				var pos := _move_gaze()
				if event.button_index == MOUSE_BUTTON_LEFT:
					if (_trigger and not event.pressed) or (event.pressed and _on_screen(pos)):
						_click(event.pressed, pos)
				elif _on_screen(pos):
					event = event.duplicate()
					event.position = pos
					event.global_position = pos
					game.push_input(event, true)
			return
		if _trigger:
			return
		_gaze = false
		var pos := _mirror_position(event.position)
		var inside := _on_screen(pos)
		if not inside:
			pos = Vector2(-1, -1)
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed and inside:
					_mouse_down = true
				elif not event.pressed and _mouse_down:
					_mouse_down = false
					if not inside:
						_move_pointer(pos)
				else:
					get_viewport().set_input_as_handled()
					return
			elif not inside:
				get_viewport().set_input_as_handled()
				return
		event = event.duplicate()
		event.position = pos
		event.global_position = event.position
		if event is InputEventMouseMotion:
			event.relative = pos - cursor.position if cursor.visible else Vector2.ZERO
		cursor.visible = inside
		cursor.position = pos
	game.push_input(event, true)
	get_viewport().set_input_as_handled()


func gaze_position(head: Transform3D) -> Vector2:
	return _panel_position(head.origin, -head.basis.z)


func _mirror_position(position_px: Vector2) -> Vector2:
	if _xr == null:
		# Headless input fixtures have a flat viewport and no XR mirror.
		return position_px * Vector2(SIZE) / get_viewport().get_visible_rect().size
	var target := _xr.get_render_target_size()
	var camera: Camera3D = view.camera
	var offsets := _xr.get_camera_offsets(&"head")
	var projections := _xr.get_camera_projections(&"head", target.x / maxf(target.y, 1.0), camera.near, camera.far)
	if offsets.is_empty() or projections.is_empty():
		return Vector2(-1, -1)
	var pixel := get_viewport().get_final_transform() * position_px
	return mirror_position(pixel, get_window().size, target, projections[0], view.panel_head() * offsets[0])


func mirror_position(pixel: Vector2, window_size: Vector2, target: Vector2,
		projection: Projection, eye: Transform3D) -> Vector2:
	# OpenXRInterface::post_draw_viewport fills the window with a centered
	# crop of layer zero. Undo that crop before unprojecting the left eye.
	if window_size.x <= 0 or window_size.y <= 0 or target.x <= 0 or target.y <= 0:
		return Vector2(-1, -1)
	var full := target * maxf(window_size.x / target.x, window_size.y / target.y)
	var ndc := (pixel * 2.0 - window_size) / full
	var point := projection.inverse() * Vector4(ndc.x, -ndc.y, 0.0, 1.0)
	var direction := eye.basis * Vector3(point.x, point.y, point.z)
	if not direction.is_finite() or direction.is_zero_approx():
		return Vector2(-1, -1)
	return _panel_position(eye.origin, direction.normalized())


func _panel_position(origin: Vector3, direction: Vector3) -> Vector2:
	var local := panel.global_transform.affine_inverse()
	var start := local * origin
	var ray := local.basis * direction
	if start.z <= 0 or ray.z > -0.001:
		return Vector2(-1, -1)
	var hit := start - ray * (start.z / ray.z)
	return Vector2(SIZE) * 0.5 + Vector2(hit.x, -hit.y) * SIZE.x / WIDTH


func _click(down: bool, position_px: Vector2) -> void:
	_trigger = down
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	click.position = position_px
	click.global_position = position_px
	game.push_input(click, true)


func _reset_pointer() -> void:
	# A squeeze begun on a hidden screen must never activate a newly visible
	# button. Cancel an outstanding virtual press outside the hit area.
	if _trigger or _mouse_down:
		_mouse_down = false
		# BaseButton tests the last motion when it decides to activate on release.
		_move_pointer(Vector2(-1, -1))
		_click(false, Vector2(-1, -1))
	if _gaze:
		cursor.hide()
	_gaze = false
	_released = false


func _on_screen(pos: Vector2) -> bool:
	return Rect2(Vector2.ZERO, Vector2(SIZE)).has_point(pos)


func _move_gaze() -> Vector2:
	_gaze = true
	var pos := gaze_position(view.panel_head())
	_move_pointer(pos)
	return pos


func _move_pointer(pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	motion.relative = pos - cursor.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if _trigger else 0
	cursor.position = pos
	cursor.visible = _on_screen(pos)
	game.push_input(motion, true)


func _controller_input(squeeze: float, scroll: float, toggle: bool, back: bool) -> void:
	if not toggle and not back:
		_buttons_ready = true
	elif _buttons_ready:
		_buttons_ready = false
		if back:
			_reset_pointer()
			for down in [true, false]:
				var key := InputEventKey.new()
				key.keycode = KEY_ESCAPE
				key.physical_keycode = KEY_ESCAPE
				key.pressed = down
				game.push_input(key, true)
		elif _playing() == null:
			show_screen()
		else:
			toggle_station()
		return
	if not panel.visible:
		return
	if squeeze < 0.25:
		_released = true
	if (squeeze > 0.1 and _released) or absf(scroll) > 0.6:
		_gaze = true
	if not _gaze:
		return
	var pos := _move_gaze()
	if _trigger and squeeze < 0.25:
		_click(false, pos)
	elif not _trigger and _released and squeeze > 0.75:
		_released = false
		if _on_screen(pos):
			_click(true, pos)
	if absf(scroll) > 0.6 and Time.get_ticks_msec() >= _scroll_after:
		_scroll_after = Time.get_ticks_msec() + 160
		var wheel := InputEventMouseButton.new()
		wheel.position = pos
		wheel.global_position = pos
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP if scroll > 0 else MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = true
		game.push_input(wheel, true)


func _runtime_stop() -> void:
	if _closing or _desktop:
		return
	_suspend()
	_desktop = true
	_recover_on_desktop.call_deferred()


func _recover_on_desktop() -> void:
	# A runtime loss can arrive with unsaved work or an exclusive popup.
	# Restore a usable surface before AppRoot asks for a decision.
	if _closing or not is_inside_tree():
		return
	if _bridge != null:
		_bridge.close_tracking()
	get_viewport().use_xr = false
	view.hide()
	var layer := CanvasLayer.new()
	add_child(layer)
	var screen := TextureRect.new()
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.texture = game.get_texture()
	layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cursor.hide()
	app.process_mode = _previous_mode
	_blocked = false
	print("VR_HANGAR runtime stopped. Finish any pending decisions on the desktop.")
	app.quit_app()


func _shutdown() -> void:
	if _closing:
		return
	_suspend()
	_closing = true
	if _desktop or _bridge == null:
		return
	_bridge.close_tracking()
	var api := OpenXRAPIExtension.new()
	if not api.is_running() or _bridge.request_exit() != OK:
		return
	var deadline := Time.get_ticks_msec() + Pilot.STOP_TIMEOUT_MS
	while api.is_running() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	print("VR_HANGAR exit running=", api.is_running())


func _exit_tree() -> void:
	if not _previous_renderer_path.is_empty():
		Renderer.override_path = _previous_renderer_path
	if _bridge != null:
		_bridge.close_tracking()
