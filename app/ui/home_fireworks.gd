## Show toys share the Home extras layout. Preview parts stay outside the cached aircraft.
extends "res://ui/home_option_card.gd"

const KeyCap := preload("res://ui/key_cap.gd")
const Prompts := preload("res://ui/controller_prompts.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Choice := preload("res://app_state/firework_choice.gd")
signal choice_changed(id: String, choice: String)

var saved_choice := Callable()
var scene_source := Callable()
var buttons: Dictionary[String, Button] = {}
var _actions: Dictionary[String, Label] = {}
var _profile := {}
var _device := {}
var _badge := ToyIcon.new()
var _selected := ""
var _hint: Label
var _preview: Node3D
var _preview_key := []


func _init() -> void:
	_build("ToyFireworks", "AddFireworks", _badge, "Fireworks", "RemoveFireworks")
	_dialog_name = "ToyFireworksDialog"
	_dialog_title = "Toy fireworks"
	var group := ButtonGroup.new()
	for key: String in Choice.LOADS:
		var button := _choice(_options, "Firework" + key.capitalize(), "")
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(_choose.bind(key))
		var icon := ToyIcon.new()
		icon.kind = key
		icon.set_anchors_preset(Control.PRESET_LEFT_WIDE)
		button.add_child(icon)
		button.icon = _icon_space
		var tick := Selection.new()
		button.add_child(tick)
		button.toggled.connect(func(_on: bool) -> void: tick.queue_redraw())
		buttons[key] = button
	_options.add_child(HSeparator.new())
	for action: String in ["toy_bomb", "toy_rocket"]:
		var line := Widgets.button_row(10)
		var cap := KeyCap.for_key(KEY_X if action == "toy_bomb" else KEY_M)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(cap)
		var label := Widgets.label("", "SecondaryLabel", true, false)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)
		_options.add_child(line)
		_actions[action] = label
	_hint = Widgets.label("", "SecondaryLabel", true, false)
	_hint.name = "FireworkStatus"
	_options.add_child(_hint)
	_refresh()


func offered() -> bool:
	return Choice.offered(_aircraft_id)


func reload() -> void:
	var saved: Variant = saved_choice.call(_aircraft_id) if offered() and saved_choice.is_valid() else ""
	_selected = saved if Choice.valid(_aircraft_id, saved) else ""
	_refresh()
	sync_preview()


func launch_choice() -> String:
	return _selected


func _added() -> bool:
	return not _selected.is_empty()


func _first_option() -> Control:
	return buttons.get(_selected, buttons.both)


func rows() -> Array[Button]:
	return [row, remove_button, buttons.both, buttons.bombs, buttons.rockets]


func small_texts() -> Array[Label]:
	return [_actions.toy_bomb, _actions.toy_rocket, _hint]


func _press_row() -> void:
	if not offered():
		return
	var adding := not _added()
	if adding:
		_commit("both")
	else:
		refresh_hint()
	_set_open(true)
	if in_place:
		_first_option().grab_focus()
	if adding:
		_celebrate()


func _choose(key: String) -> void:
	if key != _selected:
		_commit(key)
	_celebrate()


func _celebrate() -> void:
	if not UiTheme.reduced_motion and Policy.effects_allowed():
		buttons[_selected].get_node("ToyIcon").pop()


func remove() -> void:
	_commit("")
	_set_open(false)
	row.grab_focus()


func _commit(next: String) -> void:
	_selected = next
	_refresh()
	sync_preview()
	choice_changed.emit(_aircraft_id, next)


func _refresh() -> void:
	_row_glyph.kind = "open" if _added() else "add"
	_row_glyph.queue_redraw()
	row.text = tr(Choice.LOADS[_selected]) if _added() else tr("Add fireworks")
	_badge.kind = _selected
	_place_icons()
	for key: String in buttons:
		var button := buttons[key]
		button.text = tr(Choice.LOADS[key])
		button.button_pressed = _selected == key
	refresh_hint()


func _place_icons() -> void:
	_place_row_icon()
	for button: Button in buttons.values():
		var icon: Control = button.get_node("ToyIcon")
		icon.offset_left = button.get_theme_stylebox("normal").content_margin_left
		icon.offset_right = icon.offset_left + _icon_space.get_width()


func set_controller(profile: Dictionary, device: Dictionary) -> void:
	_profile = profile
	_device = device
	refresh_hint()


func refresh_hint() -> void:
	if not _added():
		return
	for action: String in _actions:
		var label := _actions[action]
		var bomb := action == "toy_bomb"
		label.get_parent().visible = _selected != ("rockets" if bomb else "bombs")
		label.text = tr("Drop toy bomb") if bomb else tr("Launch toy rocket")
		var binding := Prompts.firework_binding(_profile, _device, action, true)
		if not binding.is_empty():
			label.text += "  ·  " + binding
	var effects := tr("Sound and confetti") if Policy.effects_allowed() else tr("Sound only")
	_hint.text = "%s > 1 m  ·  %s" % [tr("Height"), effects]
	_hint.tooltip_text = tr("Fly more than 1 m above the surface.")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _hint != null:
		_refresh()
	elif what == NOTIFICATION_THEME_CHANGED and _hint != null:
		_place_icons.call_deferred()
	elif what == NOTIFICATION_EXIT_TREE:
		_clear_preview()
	elif what == NOTIFICATION_ENTER_TREE:
		sync_preview.call_deferred()


func _clear_preview() -> void:
	if is_instance_valid(_preview):
		_preview.free()
	_preview = null


func sync_preview() -> void:
	var scene: Node3D = scene_source.call() if _added() and scene_source.is_valid() else null
	if not is_inside_tree() or not is_instance_valid(scene) or not scene.is_inside_tree() \
			or scene.airplane.get("aircraft_id", "") != _aircraft_id:
		_clear_preview()
		return
	# A paint change can replace or reseat the model. Keep the rack beside the
	# preview cache and only rebuild it when the airframe or load changes.
	var key := [scene.get_instance_id(), _aircraft_id, _selected]
	if key != _preview_key or not is_instance_valid(_preview):
		_clear_preview()
		_preview = Node3D.new()
		_preview.name = "FireworkPreview"
		scene.add_child(_preview)
		load("res://render/toy_fireworks.gd").mount(_aircraft_id, _selected, _preview, _preview)
		_preview_key = key
	_preview.transform = scene.airplane.root.transform


## A tick stays on the fitted load even when the pilot moves focus elsewhere.
class Selection extends Widgets.RowGlyph:
	func _draw() -> void:
		var center := size * 0.5
		if not get_parent().button_pressed:
			draw_circle(center, 6, UiTheme.TEXT_2, false, 1.5, true)
			return
		draw_circle(center, 8, UiTheme.FOCUS, true, -1, true)
		draw_polyline(PackedVector2Array([center + Vector2(-4, 0), center + Vector2(-1, 3),
			center + Vector2(4, -3)]), UiTheme.ACCENT_INK, 2.0, true)


## Small enamel silhouettes echo the fitted toys. Only redraw during a short burst.
class ToyIcon extends Control:
	const GOLD := Color("ffbe19")
	const RED := Color("ff4954")
	const BLUE := Color("16bfed")
	var kind := "":
		set(value):
			kind = value
			queue_redraw()
	var _burst: Tween
	var _age := 1.0:
		set(value):
			_age = value
			queue_redraw()

	func _init() -> void:
		name = "ToyIcon"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(46, 28)
		resized.connect(queue_redraw)

	func pop() -> void:
		if _burst != null:
			_burst.kill()
		_age = 0.0
		_burst = create_tween()
		_burst.tween_property(self, "_age", 1.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		var center := Vector2(19, size.y * 0.5)
		if kind.is_empty():
			_sparks(center, 0.35)
			draw_circle(center, 3, Color("fff5da"), true, -1, true)
			return
		var pair := kind == "both"
		if kind != "rockets":
			_toy(center + (Vector2(-7, -3) if pair else Vector2.ZERO), false, pair)
		if kind != "bombs":
			_toy(center + (Vector2(7, 3) if pair else Vector2.ZERO), true, pair)
		if _age < 1.0:
			draw_set_transform(Vector2.ZERO)
			_sparks(center, _age)

	func _sparks(center: Vector2, age: float) -> void:
		for i in 12:
			var ray := Vector2.RIGHT.rotated(i * TAU / 12)
			var color: Color = [GOLD, RED, BLUE][i % 3]
			var radius := age * 6 + (7 if i % 2 else 10)
			draw_line(center + ray * (radius - 6), center + ray * radius, Color(color, 1.0 - age * age), 2, true)

	func _toy(center: Vector2, rocket: bool, pair: bool) -> void:
		draw_set_transform(center, -0.78 if pair else -0.48, Vector2.ONE * (0.8 if pair else 1.0))
		var fin := RED if rocket else GOLD
		draw_colored_polygon(PackedVector2Array([Vector2(-14, -8), Vector2(-3, 0), Vector2(-14, 8)]), fin)
		draw_line(Vector2(-10, 0), Vector2(7, 0), BLUE if rocket else RED, 9 if rocket else 12, true)
		if rocket:
			draw_colored_polygon(PackedVector2Array([Vector2(7, -5), Vector2(16, 0), Vector2(7, 5)]), RED)
		else:
			draw_circle(Vector2(5, 0), 8, RED, true, -1, true)
		draw_line(Vector2(-6, -4), Vector2(-6, 4), Color.WHITE, 2, true)
		draw_circle(Vector2(4, -1), 2.6, Color.WHITE, true, -1, true)
		draw_circle(Vector2(5, -1), 1.6, UiTheme.ACCENT_INK, true, -1, true)
