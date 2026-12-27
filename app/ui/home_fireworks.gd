## Show toys share the Home extras layout. Preview parts stay outside the cached aircraft.
extends "res://ui/home_option_card.gd"

const KeyCap := preload("res://ui/key_cap.gd")
const Prompts := preload("res://ui/controller_prompts.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Choice := preload("res://app_state/firework_choice.gd")
signal choice_changed(id: String, choice: String)
signal skin_changed(id: String, skin: String)

var saved_choice := Callable()
var saved_skin := Callable()
var scene_source := Callable()
var buttons: Dictionary[String, Button] = {}
var previous_skin := Widgets.arrow_button("PreviousFireworkSkin", "left")
var next_skin := Widgets.arrow_button("NextFireworkSkin", "right")
var _skin_name := Widgets.label("", "SectionLabel", true, false)
var _sample := TextureRect.new()
var _studio: SkinSample
var _skin := Choice.DEFAULT_SKIN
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
	var selector := Widgets.button_row(6)
	previous_skin.pressed.connect(_step_skin.bind(-1))
	next_skin.pressed.connect(_step_skin.bind(1))
	_skin_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skin_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skin_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	selector.add_child(previous_skin)
	selector.add_child(_skin_name)
	selector.add_child(next_skin)
	_options.add_child(selector)
	_sample.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sample.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sample.custom_minimum_size.y = 50
	_sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_options.add_child(_sample)
	_options.add_child(HSeparator.new())
	var keys := {toy_bomb = KEY_X, toy_rocket = KEY_M, follow = KEY_6}
	for action: String in keys:
		var line := Widgets.button_row(10)
		var cap := KeyCap.for_key(keys[action])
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
	var paint: Variant = saved_skin.call(_aircraft_id) if offered() and saved_skin.is_valid() else ""
	_skin = paint if Choice.valid_skin(_aircraft_id, paint) else Choice.DEFAULT_SKIN
	_refresh()
	sync_preview()


func launch_choice() -> String:
	return _selected


func launch_skin() -> String:
	return _skin


func _step_skin(direction: int) -> void:
	if not _added():
		return
	var ids := Choice.SKINS.keys()
	_skin = ids[posmod(ids.find(_skin) + direction, ids.size())]
	_refresh()
	sync_preview()
	skin_changed.emit(_aircraft_id, _skin)


func _added() -> bool:
	return not _selected.is_empty()


func _first_option() -> Control:
	return buttons.get(_selected, buttons.both)


func rows() -> Array[Button]:
	return [row, remove_button, buttons.both, buttons.bombs, buttons.rockets, previous_skin, next_skin]


func small_texts() -> Array[Label]:
	return [_actions.toy_bomb, _actions.toy_rocket, _actions.follow, _hint, _skin_name]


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
	_skin_name.text = "%s · %s" % [tr("Paint"), tr(Choice.SKINS[_skin])]
	previous_skin.tooltip_text = tr("Previous paint")
	next_skin.tooltip_text = tr("Next paint")
	previous_skin.accessibility_name = previous_skin.tooltip_text
	next_skin.accessibility_name = next_skin.tooltip_text
	_update_sample()
	_badge.kind = _selected
	_place_icons()
	for key: String in buttons:
		var button := buttons[key]
		button.text = tr(Choice.LOADS[key])
		button.button_pressed = _selected == key
	refresh_hint()


func _update_sample() -> void:
	if not _added():
		if _studio != null:
			_sample.texture = null
			_badge.texture = null
			for button: Button in buttons.values():
				button.get_node("ToyIcon").texture = null
			_studio.free()
			_studio = null
		return
	if _studio == null:
		_studio = SkinSample.new()
		add_child(_studio)
	_studio.show_skin(_skin)
	_sample.texture = _studio.picture(_selected)
	_badge.texture = _sample.texture
	for key: String in buttons:
		buttons[key].get_node("ToyIcon").texture = _studio.picture(key)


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
	var capabilities := {toy_bomb = _selected != "rockets", toy_rocket = _selected != "bombs"}
	var bindings := preload("res://input/controller_actions.gd").effective_bindings(_profile, capabilities)
	_actions.follow.text = tr("Follow firework / return")
	for action: String in ["toy_bomb", "toy_rocket"]:
		var label := _actions[action]
		label.get_parent().visible = capabilities[action]
		label.text = tr("Drop toy bomb") if action == "toy_bomb" else tr("Launch toy rocket")
		var binding := Prompts.equipment_prompt(_profile, _device, action, bindings, true)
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
	# preview cache and rebuild it when the airframe, load or toy paint changes.
	var key := [scene.get_instance_id(), _aircraft_id, _selected, _skin]
	if key != _preview_key or not is_instance_valid(_preview):
		_clear_preview()
		_preview = Node3D.new()
		_preview.name = "FireworkPreview"
		scene.add_child(_preview)
		load("res://render/toy_fireworks.gd").mount(_aircraft_id, _selected, _preview, _preview, _skin)
		_preview_key = key
	_preview.transform = scene.airplane.root.transform


## One still of the actual mesh pair for the picker and all three icons.
## The isolated viewport draws once per paint, even if the load changes.
class SkinSample extends SubViewport:
	const SkinQuality := preload("res://render/skin_quality.gd")
	var _shown := ""
	var _scene: PackedScene
	var _bomb := MeshInstance3D.new()
	var _rocket := MeshInstance3D.new()
	var _pictures := {}

	func _init() -> void:
		size = Vector2i(640, 112)
		match SkinQuality.level():
			"high": msaa_3d = Viewport.MSAA_4X
			"medium": msaa_3d = Viewport.MSAA_2X
		transparent_bg = true
		own_world_3d = true
		gui_disable_input = true
		var camera := Camera3D.new()
		camera.set_orthogonal(0.112, 0.05, 2.0)
		camera.position.z = 1.0
		var env := Environment.new()
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		env.ambient_light_energy = 0.6
		camera.environment = env
		add_child(camera)
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-38, -25, 0)
		add_child(light)
		for body in [_bomb, _rocket]:
			body.rotation_degrees.y = 98
			body.position.x = -0.16 if body == _bomb else 0.16
			add_child(body)

	func show_skin(skin: String) -> void:
		if _shown == skin:
			return
		# Keep the selected scene cached for the matching aircraft preview.
		_scene = load("res://render/toy_fireworks.gd").models_for(skin)
		var pair := _scene.instantiate()
		_bomb.mesh = pair.get_node("Bomb").mesh
		_rocket.mesh = pair.get_node("Rocket").mesh
		pair.free()
		_shown = skin
		render_target_update_mode = SubViewport.UPDATE_ONCE

	func picture(kind: String) -> Texture2D:
		if kind == "both":
			return get_texture()
		if not _pictures.has(kind):
			var crop := AtlasTexture.new()
			crop.atlas = get_texture()
			crop.region = Rect2(0 if kind == "bombs" else 320, 0, 320, 112)
			_pictures[kind] = crop
		return _pictures[kind]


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
	var texture: Texture2D:
		set(value):
			texture = value
			queue_redraw()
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
		if texture != null:
			draw_set_transform(center, 0.42)
			if kind == "both":
				draw_texture_rect_region(texture, Rect2(-21, -12, 36, 13), Rect2(0, 0, 320, 112))
				draw_texture_rect_region(texture, Rect2(-15, -1, 36, 13), Rect2(320, 0, 320, 112))
			else:
				draw_texture_rect(texture, Rect2(-22, -8, 44, 16), false)
		if _age < 1.0:
			draw_set_transform(Vector2.ZERO)
			_sparks(center, _age)

	func _sparks(center: Vector2, age: float) -> void:
		for i in 12:
			var ray := Vector2.RIGHT.rotated(i * TAU / 12)
			var color: Color = [GOLD, RED, BLUE][i % 3]
			var radius := age * 6 + (7 if i % 2 else 10)
			draw_line(center + ray * (radius - 6), center + ray * radius, Color(color, 1.0 - age * age), 2, true)
