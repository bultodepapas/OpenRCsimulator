## AND-01 / AND-03. The private preview reports UI transitions to Logcat. This observer
## receives no commands and has no access to a test server, files or player identifiers.
extends Node

const Gimbal := preload("res://ui/controls/stick_gimbal_view.gd")
const RB := preload("res://physics/rigid_body.gd")

var _last: Dictionary = {}
var _flight_id := 0
var _north := 0.0
var _east := 0.0
var _pause_tick := -1
var _next_msec := 0


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now < _next_msec:
		return
	_next_msec = now + 50
	var event := sample(get_parent())
	if not event.is_empty() and changed(event):
		print("ANDROID_UI ", JSON.stringify(event))


## Keep changing flight values in the evidence, but only emit when crossing a milestone.
func changed(event: Dictionary) -> bool:
	var key := event.duplicate()
	key.erase("tick")
	if event.screen == "flight":
		key.throttle = int(event.throttle > 0.05) + int(event.throttle > 0.45)
		key.taxi_m = event.taxi_m >= 0.3
	if key == _last:
		return false
	_last = key
	return true


static func _pixel(point: Vector2) -> Array:
	return [roundi(point.x), roundi(point.y)]


static func _center(control: Control) -> Array:
	return _pixel(control.get_screen_transform() * (control.size * 0.5))


func sample(app: Node) -> Dictionary:
	if app._loading_active:
		return {screen = "loading"}
	if app.screens.is_top("home"):
		_pause_tick = -1
		if app.home_build_pending or not is_instance_valid(app.home) or app.home.fly_button.disabled:
			return {}
		return {screen = "home", fly = _center(app.home.fly_button), settings = _center(app.home.settings_button),
			mode = app.preferences.get("touch_stick_mode", 2)}
	if app.screens.is_top("settings"):
		return _settings(app.screens.top())
	if not is_instance_valid(app.flight):
		return {}
	var touch := app.flight.get_node_or_null("TouchFlight") as CanvasLayer
	if touch == null:
		return {}
	var session: Node = app.flight.session
	if app.screens.is_top("pause"):
		_pause_tick = session.sim.tick
		var menu: Node = app.pause_menu
		var scroll: ScrollContainer = menu.find_child("PauseScroll", true, false)
		var event := {screen = "pause", resume = _center(menu.continue_button), tick = session.sim.tick}
		if scroll.get_global_rect().has_point(menu.end_button.get_global_rect().get_center()):
			event["end"] = _center(menu.end_button)
		else:
			event.scroll = _center(scroll)
		return event
	# Resume can display the old command until the next accepted physics tick.
	if not touch.visible or session.sim.tick <= 0 or session.sim.tick == _pause_tick:
		return {}
	return _flight(session, touch)


static func _settings(menu: Node) -> Dictionary:
	var picker: OptionButton = menu._touch_mode
	var event := {screen = "settings", interface = _center(menu._category_buttons[1]), mode = picker.selected + 1}
	if picker.is_visible_in_tree():
		event.picker = _center(picker)
		var popup := picker.get_popup()
		if popup.visible and popup.get_item_count() == 2:
			# Both rows have the same height and contain no icons, headers or separators.
			event.option1 = _pixel(popup.get_screen_transform() * (Vector2(popup.size) * Vector2(0.5, 0.25)))
			event.option2 = _pixel(popup.get_screen_transform() * (Vector2(popup.size) * Vector2(0.5, 0.75)))
	return event


func _flight(session: Node, touch: Node) -> Dictionary:
	var state: PackedFloat64Array = session.sim.state
	if session.get_instance_id() != _flight_id:
		_flight_id = session.get_instance_id()
		_north = state[RB.POS]
		_east = state[RB.POS + 1]
	var north := state[RB.POS] - _north
	var east := state[RB.POS + 1] - _east
	var sticks: RefCounted = touch.sticks
	var throttle: Control = touch.left if sticks.throttle_left else touch.right
	var box: Rect2 = throttle.box_rect()
	var transform := throttle.get_screen_transform()
	var contacts := int(sticks._left_id >= 0) + int(sticks._right_id >= 0)
	return {screen = "flight", tick = session.sim.tick, throttle = session.commands.throttle,
		taxi_m = sqrt(north * north + east * east), mode = 2 if sticks.throttle_left else 1,
		left = _center(touch.left), right = _center(touch.right),
		idle = _pixel(transform * Gimbal.to_local_point(Vector2.DOWN, box)),
		full = _pixel(transform * Gimbal.to_local_point(Vector2.UP, box)),
		cut = _center(touch._buttons[0]), pause = _center(touch._buttons[3]),
		contacts = contacts, crossed = contacts == 2 and sticks.left.x > 0.95 and sticks.right.x < -0.95,
		cut_held = sticks._cut_until_lift}
