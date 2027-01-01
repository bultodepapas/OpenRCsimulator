## Android preview. The existing flight session reads the transmitter only when no radio is selected.
extends CanvasLayer

const Sticks := preload("res://input/touch_sticks.gd")
const Gimbal := preload("res://ui/controls/stick_gimbal_view.gd")
const Widgets := preload("res://ui/widgets.gd")
const UiTheme := preload("res://ui/ui_theme.gd")

signal pause_requested
signal hud_area_changed(area: Rect2)

var sticks := Sticks.new()
var left := Gimbal.new()
var right := Gimbal.new()
var _session: Node
var _buttons: Array[Button] = []
var _safe := Rect2()


func _init(session: Node) -> void:
	name = "TouchFlight"
	layer = 9 # Below Pause and loading.
	_session = session
	var theme := UiTheme.build()
	for view: Control in [left, right]:
		view.theme = theme
		view.modulate.a = 0.78
		add_child(view)
	for caption: String in ["Throttle cut", "Camera", session.rate_profile_label(), "Pause"]:
		var button := Widgets.button(caption, "QuietButton")
		button.theme = theme
		button.focus_mode = Control.FOCUS_NONE
		# Finger indices, including the third finger on Cut, own these actions.
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.clip_text = true
		_buttons.append(button)
		add_child(button)
	set_mode(2)


func set_mode(mode: int) -> void:
	if is_inside_tree() and not _session.sim.paused:
		return
	sticks.throttle_left = mode == 2
	left.one_ended_y = sticks.throttle_left
	right.one_ended_y = not sticks.throttle_left
	_reset()


func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_session.sim.paused_changed.connect(_pause_changed)
	_session.resetting.connect(_reset)
	_layout()
	_pause_changed(_session.sim.paused)


func _reset() -> void:
	sticks.reset()
	var throttle := left if sticks.throttle_left else right
	throttle.end_labels = PackedStringArray([tr("Full"), tr("Low")])
	_buttons[2].text = tr(_session.rate_profile_label())
	_refresh()


## Only Fly and a committed Restart may supply power. Continue always starts at idle.
func sync_launch() -> void:
	if visible and not _session.sim.paused and not _session.radio.connected and _session.sim.tick == 0:
		sticks.reset(_session.commands.throttle)
		_refresh()


func _pause_changed(paused: bool) -> void:
	_reset()
	visible = not paused and _session.input_enabled and not _session.radio.connected
	set_process_input(visible)
	if visible:
		_layout()
	_sync_hud_area()


## The paused overlay editor should preview the same layout as the next flight frame.
func _sync_hud_area() -> void:
	if _session.radio.connected or not _session.input_enabled:
		hud_area_changed.emit(Rect2())
		return
	var top := _buttons[0].get_rect().end.y
	hud_area_changed.emit(Rect2(_safe.position.x, top, _safe.size.x, left.position.y - top))


## Safe insets arrive in display pixels. Touch positions and gimbal rectangles use viewport coordinates.
static func usable_area(view: Rect2, screen: Transform2D, safe_pixels: Rect2) -> Rect2:
	if not safe_pixels.has_area() or is_zero_approx(screen.determinant()):
		return view
	var usable := view.intersection(screen.affine_inverse() * safe_pixels)
	return usable if usable.has_area() else view


func _layout() -> void:
	var viewport := get_viewport()
	var pixels := Rect2(DisplayServer.get_display_safe_area()) if OS.has_feature("android") else Rect2()
	var area := usable_area(viewport.get_visible_rect(), viewport.get_screen_transform(), pixels)
	if area == _safe:
		return
	var interrupted := sticks.has_capture()
	_safe = area
	var margin := minf(area.size.x, area.size.y) * 0.045
	var edge := minf(area.size.x * 0.36, area.size.y * 0.39)
	for view: Gimbal in [left, right]:
		view.side = edge
		view.size = Vector2.ONE * edge
	left.position = Vector2(area.position.x + margin, area.end.y - edge - margin)
	right.position = Vector2(area.end.x - edge - margin, left.position.y)
	var gap := margin * 0.4
	var width := minf((area.size.x - margin * 2.0 - gap * 3.0) / 4.0, area.size.y * 0.26)
	for i: int in _buttons.size():
		var button := _buttons[i]
		button.size = Vector2(width, area.size.y * 0.115)
		button.position = Vector2(area.get_center().x + (i - 2) * (width + gap) + gap * 0.5, area.position.y + margin)
	_sync_hud_area()
	if interrupted:
		_interrupt()


func _interrupt() -> void:
	_reset()
	pause_requested.emit()


func _refresh() -> void:
	left.set_stick(sticks.left)
	right.set_stick(sticks.right)


static func _point(view: Gimbal, position: Vector2) -> Vector2:
	var box := view.box_rect()
	var low := Gimbal.to_local_point(-Vector2.ONE, box)
	var high := Gimbal.to_local_point(Vector2.ONE, box)
	return (position - view.position - low) * 2.0 / (high - low) - Vector2.ONE


func _input(event: InputEvent) -> void:
	if not visible or _session.sim.paused or _session.radio.connected or not _session.holds.is_empty():
		return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.canceled and sticks.owns(event.index):
			get_viewport().set_input_as_handled()
			_interrupt()
		elif not event.pressed:
			if sticks.owns(event.index):
				get_viewport().set_input_as_handled()
				sticks.release(event.index)
				_refresh()
		elif not sticks.owns(event.index) and not event.canceled:
			_press(event.index, event.position)
	elif event is InputEventScreenDrag and sticks.owns(event.index):
		get_viewport().set_input_as_handled()
		var view := left if sticks.owns_left(event.index) else right
		sticks.drag(event.index, _point(view, event.position))
		_refresh()


func _press(index: int, position: Vector2) -> void:
	for view: Gimbal in [left, right]:
		if view.get_global_rect().has_point(position):
			get_viewport().set_input_as_handled()
			sticks.press(index, view == left, _point(view, position))
			_refresh()
			return
	for i: int in _buttons.size():
		if not _buttons[i].get_global_rect().has_point(position):
			continue
		get_viewport().set_input_as_handled()
		match i:
			0: sticks.cut()
			1: get_parent().controller_action("camera_cycle")
			2:
				get_parent().controller_action("rates_toggle")
				_buttons[2].text = tr(_session.rate_profile_label())
			3: pause_requested.emit()
		_refresh()
		return
