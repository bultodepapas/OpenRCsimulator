## The shell's normal focus chain and menu hold, with a world-space face.
## No pointer rays, second camera, render texture or per-eye UI calculations.
extends CanvasLayer

const Surface := preload("res://ui/screen.gd")
const INK := Color("f0f5fa")
const ACCENT := Color("66f2cc")
var continue_button: Button
var restart_button: Button
var _spotter_button: Button
var _app: Node
var _view: Node3D
var _session: Node
var _panel := Node3D.new()
var _title: Label3D
var _message: Label3D
var _rows: Array[Label3D] = []
var _buttons: Array[Button] = []
var _reason := ""
var _note := ""


func configure(app: Node, view: Node3D, session: Node) -> void:
	name = "VRPause"
	_app = app
	_view = view
	_session = session
	var surface := Surface.mount(self, "Screen")
	surface.escape_before_gui = true
	surface.close_requested.connect(app.continue_flight)
	var choices := VBoxContainer.new()
	# The visible controls are drawn in 3D. Keep the existing keyboard, radio
	# and gamepad focus navigation in the window's input viewport.
	choices.modulate.a = 0.0
	choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.add_child(choices)
	add_child(_panel)
	var background := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.38, 0.92)
	background.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = 100
	material.albedo_color = Color("101d29")
	background.material_override = material
	_panel.add_child(background)
	_title = _text(0.365, 48, ACCENT)
	_message = _text(0.247, 30, INK)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.width = 1200
	continue_button = _choice(choices, "Start flight", app.continue_flight)
	_choice(choices, "Recenter", _recenter)
	restart_button = _choice(choices, "Restart flight", app.restart_flight)
	_spotter_button = _choice(choices, "", _toggle_spotter)
	_choice(choices, "Quit", app.quit_app)
	var hint := _text(-0.384, 25, Color("bbcbdb"))
	hint.text = "Up / Down    ·    Enter to select    ·    Esc to pause or resume    ·    End to find menu"
	if _app._vr_pilot._demo_look != null:
		hint.position.y = -0.357
		hint.text += "\nSimulator    ·    Right-drag to look    ·    Wheel to lean    ·    Home to reset"
	surface.focus_fallback = continue_button.grab_focus


func _choice(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.pressed.connect(action)
	parent.add_child(button)
	_rows.append(_text(0.119 - _buttons.size() * 0.093, 43, INK))
	_buttons.append(button)
	return button


func _text(y: float, size_px: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.font_size = size_px
	label.pixel_size = 0.001
	label.outline_size = 2
	label.no_depth_test = true
	label.outline_render_priority = 101
	label.render_priority = 102
	label.modulate = color
	label.position = Vector3(0.0, y, 0.004)
	_panel.add_child(label)
	return label


func _ready() -> void:
	place_after_tracking()


func _input(event: InputEvent) -> void:
	# Retrieve a panel left outside the view without moving the pilot station
	# or triggering the selected action. Also works in runtime-owned Local space.
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_END \
			and not event.is_command_or_control_pressed() and not event.alt_pressed and not event.shift_pressed:
		get_viewport().set_input_as_handled()
		if _app.pause_menu == self and _app._vr_pilot.can_operate():
			place_after_tracking()
			print("VR_PILOT menu_recalled tick=", _session.sim.tick)


func _toggle_spotter() -> void:
	if not _app._vr_pilot.can_operate():
		return
	_app.flight.set_vr_spotter(_app.flight._vr_spotter == null)
	refresh()


func place_after_tracking() -> void:
	# Set this once on open or recovery. The user can turn away from the panel.
	var head: Transform3D = _view.panel_head()
	_panel.global_transform = head.translated_local(Vector3(0.0, 0.0, -1.65))


func _recenter() -> void:
	if not _app._vr_pilot.can_operate():
		return
	if _view.uses_local_space():
		set_note("Use the headset's system recenter action.")
	elif _view.recenter():
		set_note("View centered")
		place_after_tracking()
	else:
		set_note("Look straight ahead with tracking active.")


func set_blocker(reason: String) -> void:
	if _reason != reason:
		_reason = reason
		_note = ""
		# A press begun before focus or tracking returned cannot activate on release.
		for button in _buttons:
			if button.has_focus():
				button.release_focus()
				button.grab_focus()
				break


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	var start: bool = _session.holds.has("vr_start")
	_title.text = "OpenRC    /    Experimental VR" if start else "Flight paused"
	continue_button.text = "Start flight" if start else "Resume"
	_spotter_button.text = "Spotting inset   ·   " + ("On" if _app.flight._vr_spotter != null else "Off")
	if _session._controller_lost:
		continue_button.text = "Reconnect controller"
	var text := _note
	if not _reason.is_empty():
		text = _reason
	elif not _session.is_flyable():
		text = _session.pause_reason
	elif not _session.crash.is_empty():
		text = "Aircraft crashed. Choose Restart flight."
	elif _session._controller_lost and text.is_empty():
		text = "Controller disconnected. Reconnect it before flying."
	elif _app._radio_menu_input != null and not _app._radio_menu_ready_once:
		text = "Move roll and pitch, then center. Cycle Accept, Back and Pause to OFF."
	elif _session.radio.connected and not _session.radio.armed:
		text = status_text(_session)
	elif text.is_empty():
		var device := "Keyboard"
		if _session.radio.connected:
			device = str(_app.controllers.registry.device_for_id(_session.radio.device_id).get("name", "Controller"))
		text = "Ugly Stik    ·    Club Field    ·    " + device
		if start and _view.uses_local_space():
			text += "\nUse system recenter if the view is offset."
	_message.text = text
	for i in _buttons.size():
		var selected := _buttons[i].has_focus()
		_rows[i].text = "›  " + _buttons[i].text + "  ‹" if selected else _buttons[i].text
		_rows[i].modulate = ACCENT if selected else INK


func status_text(session: Node) -> String:
	return "Center sticks and release triggers." if session.radio.is_gamepad() else "Lower throttle and center sticks to arm."


func set_note(message: String) -> void:
	_note = message


func set_localized_note(message: String) -> void:
	set_note(tr(message))


func focus_controller_recovery() -> void:
	continue_button.grab_focus()
