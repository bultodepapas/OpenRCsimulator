## UI-22-R11: bounded, event-driven feedback beneath native controls.
extends Node2D

const UiTheme := preload("res://ui/ui_theme.gd")
const GLASS := preload("res://ui/shaders/crystal.gdshader")
const PRIMARY_TYPES := [&"PrimaryButton", &"CompactPrimaryButton", &"SettingsAction"]
const PANEL_TYPES := [&"SettingsPanel", &"Card", &"Sidebar", &"HomeSidebar"]
const STATES := [&"normal", &"pressed", &"hover", &"disabled", &"hover_pressed"]
const POINTER_CENTER := Vector2(0.5, 0.5)

var _target: Control
var _button: Button
var _is_primary := false
var _glass: ColorRect
var _material: ShaderMaterial
var _skins: Dictionary = {}
var _sources: Dictionary = {}
var _updating := false
var _energy_tween: Tween
var _shine_tween: Tween
var _press_tween: Tween
var _color_tween: Tween
var _pointer_tween: Tween
var _confirm_tween: Tween
var _uniforms: Dictionary = {}
var _base_goal := Color.TRANSPARENT
var _pointer_goal := POINTER_CENTER
var _pointer_pending := false
var _engaged := false
var _settled := false
var _lazy_hooks := false
var _last_sync_key := &""
var _last_sync_supported := false
var _last_sync_disabled := false
var _last_sync_source_id := -1
var _last_sync_corner_radius := -1.0

static var _skin_cache: Dictionary = {}


static func _border_skin(source: StyleBoxFlat) -> StyleBoxFlat:
	var id := source.get_instance_id()
	if _skin_cache.has(id):
		var entry: Dictionary = _skin_cache[id]
		if entry.source.get_ref() == source:
			return entry.skin
	if _skin_cache.size() >= 64:
		for cached_id: Variant in _skin_cache.keys():
			if (_skin_cache[cached_id] as Dictionary).source.get_ref() == null:
				_skin_cache.erase(cached_id)
	var skin := source.duplicate() as StyleBoxFlat
	skin.draw_center = false
	_skin_cache[id] = {source = weakref(source), skin = skin}
	return skin


## Temporary overrides need the filled style. The surface owns its border-only
## replacement and will recreate it when the temporary override is removed.
static func source_style(target: Control, key: StringName) -> StyleBox:
	var current := target.get_theme_stylebox(key)
	var surface := target.get_node_or_null("CrystalSurface")
	if surface != null and surface._skins.get(key) == current:
		return surface._sources[key]
	return current


static func attach(target: Control) -> void:
	if not target is Button \
		and not (target is PanelContainer and target.theme_type_variation in PANEL_TYPES):
		return
	if target.get_node_or_null("CrystalSurface") != null:
		return
	var effect := new() as Node2D
	effect.name = "CrystalSurface"
	target.add_child(effect, false, Node.INTERNAL_MODE_BACK)


static func decorate(root: Node) -> void:
	if root is Control:
		attach(root)
	for child in root.get_children():
		decorate(child)


func _needs_eager_setup() -> bool:
	return _target is PanelContainer or (_button != null and _target.theme_type_variation in PRIMARY_TYPES)


func _ready() -> void:
	_target = get_parent() as Control
	_button = _target as Button
	show_behind_parent = true
	set_process(false)
	set_physics_process(false)
	# 2026-11-26: a surface on a hidden page (another tab of Controls or Settings) is built when it first shows.
	# Building all of them when a screen opens (221 on Controls, 84% on hidden tabs) was part of its 150–250 ms
	# freeze; its duplicated styles keep the native margins, so the layout does not depend on it.
	# Secondary buttons stay identical to native StyleBoxFlat at rest, so they also defer Material/ColorRect
	# creation until first hover/focus/press or promotion to a primary variation.
	if _needs_eager_setup():
		if is_visible_in_tree():
			_setup()
	else:
		_connect_lazy_hooks()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _material == null and is_node_ready() and is_visible_in_tree() and _needs_eager_setup():
		_disconnect_lazy_hooks()
		_setup()


func _connect_lazy_hooks() -> void:
	if _lazy_hooks or _button == null:
		return
	_lazy_hooks = true
	_target.mouse_entered.connect(_on_lazy_engage)
	_target.focus_entered.connect(_on_lazy_engage)
	_target.button_down.connect(_on_lazy_press)
	_target.pressed.connect(_on_lazy_confirm)
	_target.theme_changed.connect(_on_lazy_theme_changed)


func _disconnect_lazy_hooks() -> void:
	if not _lazy_hooks or _target == null:
		return
	_lazy_hooks = false
	if _target.mouse_entered.is_connected(_on_lazy_engage): _target.mouse_entered.disconnect(_on_lazy_engage)
	if _target.focus_entered.is_connected(_on_lazy_engage): _target.focus_entered.disconnect(_on_lazy_engage)
	if _target.button_down.is_connected(_on_lazy_press): _target.button_down.disconnect(_on_lazy_press)
	if _target.pressed.is_connected(_on_lazy_confirm): _target.pressed.disconnect(_on_lazy_confirm)
	if _target.theme_changed.is_connected(_on_lazy_theme_changed): _target.theme_changed.disconnect(_on_lazy_theme_changed)


func _materialize() -> void:
	_disconnect_lazy_hooks()
	if _material == null:
		_setup()


func _on_lazy_engage() -> void:
	if _button != null and _button.disabled:
		return
	_materialize()
	_engage()


func _on_lazy_press() -> void:
	if _button != null and _button.disabled:
		return
	_materialize()
	_press(true)


func _on_lazy_confirm() -> void:
	if _button != null and _button.disabled:
		return
	_materialize()
	_confirm()


func _on_lazy_theme_changed() -> void:
	if _needs_eager_setup():
		if is_visible_in_tree():
			_materialize()
		else:
			_disconnect_lazy_hooks()


func _setup() -> void:
	UiTheme.ensure_glass_global()
	_material = ShaderMaterial.new()
	_material.shader = GLASS
	_glass = ColorRect.new()
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.focus_mode = Control.FOCUS_NONE
	_glass.material = _material
	add_child(_glass, false, Node.INTERNAL_MODE_BACK)
	_target.resized.connect(_resize)
	_target.theme_changed.connect(_rebuild_styles)
	_target.visibility_changed.connect(_visibility_changed)
	_target.draw.connect(_sync_state)
	if _button != null:
		_target.mouse_entered.connect(_engage)
		_target.focus_entered.connect(_engage)
		_target.mouse_exited.connect(_release)
		_target.focus_exited.connect(_release)
		_target.button_down.connect(_press.bind(true))
		_target.button_up.connect(_press.bind(false))
		_target.pressed.connect(_confirm)
	_rebuild_styles()
	_resize()
	if _target is PanelContainer:
		_engage()


func _resize() -> void:
	if _glass.size == _target.size and _uniforms.get(&"rect_size") == _target.size:
		return
	_glass.size = _target.size
	_uniform(&"rect_size", _target.size)


func _uniform(key: StringName, value: Variant) -> void:
	if _material == null:
		return # not built yet (hidden since it entered the tree): _setup() applies every uniform
	if _uniforms.get(key) == value:
		return
	_uniforms[key] = value
	_material.set_shader_parameter(key, value)


func _rebuild_styles() -> void:
	if _updating:
		return
	_updating = true
	_target.begin_bulk_theme_override()
	for key: StringName in STATES if _button != null else [&"panel"]:
		if _skins.has(key) and _target.get_theme_stylebox(key) == _skins[key]:
			_target.remove_theme_stylebox_override(key)
		# Respect any screen-specific style override; do not replace another owner's customization.
		if _target.has_theme_stylebox_override(key):
			_sources[key] = _target.get_theme_stylebox(key)
			_skins.erase(key)
			continue
		var source := _target.get_theme_stylebox(key) as StyleBoxFlat
		if source == null or not source.draw_center:
			_sources.erase(key)
			_skins.erase(key)
			continue
		_sources[key] = source
		var skin := _border_skin(source)
		_skins[key] = skin
		_target.add_theme_stylebox_override(key, skin)
	_target.end_bulk_theme_override()
	_updating = false
	_last_sync_source_id = -1
	var was_primary := _is_primary
	_is_primary = _button != null and _target.theme_type_variation in PRIMARY_TYPES
	if was_primary != _is_primary:
		_settle() # Do not carry pending input or unused channels into another material kind.
	# Secondary controls have no pointer-local lighting and need no GUI-input listener.
	if _is_primary and not _target.gui_input.is_connected(_pointer_input):
		_target.gui_input.connect(_pointer_input)
	elif not _is_primary and _target.gui_input.is_connected(_pointer_input):
		_target.gui_input.disconnect(_pointer_input)
	_uniform(&"primary", 1.0 if _is_primary else (-1.0 if _button != null else 0.0))
	_uniform(&"crystal_color", UiTheme.CRYSTAL if _is_primary else UiTheme.SURFACE_LIGHT)
	var accent := UiTheme.ERROR if _target.theme_type_variation == &"DestructiveButton" else UiTheme.FOCUS
	_uniform(&"emission_color", UiTheme.GLASS_EMISSION if _is_primary else (accent if _button != null else UiTheme.SURFACE_LIGHT))
	_sync_state(false)
	if was_primary != _is_primary and _button != null and (_button.has_focus() or _button.is_hovered()):
		_engage()


func _sync_state(animate := true) -> void:
	if _updating or _material == null:
		return
	var key: StringName = STATES[_button.get_draw_mode()] if _button != null else &"panel"
	# Respect flat buttons and screen-owned styles before applying focus parity.
	var supported := _skins.has(key)
	if _button != null and _button.flat and key in [&"normal", &"disabled"]:
		supported = false
	if _button != null and key == &"normal" and _target.has_focus() and _skins.has(&"hover"):
		key = &"hover"
	var source := _sources.get(key) as StyleBoxFlat
	var is_disabled := _button != null and _button.disabled
	var source_id := source.get_instance_id() if source != null else 0
	var should_show := source != null and supported
	var corner_radius := float(source.corner_radius_top_left) if source != null else 0.0
	if key == _last_sync_key and supported == _last_sync_supported and is_disabled == _last_sync_disabled \
			and source_id == _last_sync_source_id and corner_radius == _last_sync_corner_radius \
			and _glass.visible == should_show:
		if source != null and _base_goal == source.bg_color:
			return
	_last_sync_key = key
	_last_sync_supported = supported
	_last_sync_disabled = is_disabled
	_last_sync_source_id = source_id
	_last_sync_corner_radius = corner_radius
	_glass.visible = should_show
	if not _glass.visible:
		_settle()
	if source == null:
		return
	_fade_base(source.bg_color, animate)
	_uniform(&"corner_radius", corner_radius)
	_uniform(&"disabled", 1.0 if is_disabled else 0.0)
	if is_disabled:
		_settle()


func _fade_base(color: Color, animate: bool) -> void:
	if animate and _base_goal == color and _uniforms.has(&"base_color"):
		return
	_base_goal = color
	if not animate or not _can_animate() or not _uniforms.has(&"base_color") or _uniforms[&"base_color"] == color:
		if _color_tween != null and _color_tween.is_valid(): _color_tween.kill()
		_uniform(&"base_color", color)
		return
	_color_tween = _replace_tween(_color_tween, Tween.TRANS_CUBIC)
	_color_tween.tween_method(_color, _uniforms[&"base_color"], color, 0.14)


func _color(value: Color) -> void:
	if not _can_animate():
		_settle()
		return
	_uniform(&"base_color", value)


func _can_animate() -> bool:
	return is_inside_tree() and _target.is_visible_in_tree() and _glass.visible and not UiTheme.reduced_motion \
		and (_button == null or not _button.disabled)


func _can_animate_advanced() -> bool:
	return _can_animate() and UiTheme.advanced_glass


static func _kill_tween(tween: Tween) -> void:
	if tween != null and tween.is_valid():
		tween.kill()


## Each channel has one owner; replacing it preserves its displayed value.
func _replace_tween(previous: Tween, transition := Tween.TRANS_QUAD, ease := Tween.EASE_OUT) -> Tween:
	if previous != null and previous.is_valid(): previous.kill()
	_settled = false
	return create_tween().set_trans(transition).set_ease(ease)


func _engage() -> void:
	_sync_state()
	if not _can_animate():
		_settle()
		return
	if _engaged:
		return # Mouse entry and focus acquisition are one engagement, not two sweeps.
	_engaged = true
	if _button != null:
		if _is_primary and UiTheme.advanced_glass and not _button.is_hovered(): _point_to(POINTER_CENTER)
		_energy_tween = _replace_tween(_energy_tween)
		_energy_tween.tween_method(_energy, float(_uniforms.get(&"energy", 0.0)), 1.0, 0.18)
	# Panel reflections use shine only; they do not consume button energy.
	if _can_animate_advanced():
		_shine_tween = _replace_tween(_shine_tween, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
		_shine_tween.tween_method(_shine, -0.25, 1.65, 0.56)
	else:
		_kill_tween(_shine_tween)
		_uniform(&"shine_progress", -1.0)


func _release() -> void:
	if _button == null:
		return
	if _button.has_focus() or _button.is_hovered():
		if _is_primary and not _button.is_hovered(): _point_to(POINTER_CENTER)
		return
	var was_engaged := _engaged
	_engaged = false
	_sync_state()
	if not _can_animate():
		_settle()
		return
	if not was_engaged:
		return
	if _is_primary: _point_to(POINTER_CENTER)
	_energy_tween = _replace_tween(_energy_tween)
	_energy_tween.tween_method(_energy, float(_uniforms.get(&"energy", 0.0)), 0.0, 0.22)


func _press(down: bool) -> void:
	_sync_state()
	if not _can_animate():
		_settle()
		return
	if not _is_primary:
		return # Secondary controls already transition their native pressed color.
	if not _can_animate_advanced():
		_kill_tween(_press_tween)
		_uniform(&"press_depth", 0.0)
		return
	_press_tween = _replace_tween(_press_tween)
	_press_tween.tween_method(_depth, float(_uniforms.get(&"press_depth", 0.0)), 1.0 if down else 0.0, 0.08 if down else 0.14)


func _pointer_input(event: InputEvent) -> void:
	if UiTheme.advanced_glass and event is InputEventMouseMotion and _button.is_hovered():
		_point_to((event.position / _target.size.max(Vector2.ONE)).clamp(Vector2.ZERO, Vector2.ONE))


func _point_to(position: Vector2) -> void:
	if not _is_primary or not _can_animate_advanced() or _pointer_goal.is_equal_approx(position):
		return
	_pointer_goal = position
	_settled = false
	if not _pointer_pending:
		_pointer_pending = true
		_flush_pointer.call_deferred()


## Keep the newest position in a burst instead of allocating a Tween for every event.
func _flush_pointer() -> void:
	if not _pointer_pending:
		return
	_pointer_pending = false
	if not _can_animate():
		_settle()
		return
	if not UiTheme.advanced_glass:
		_kill_tween(_pointer_tween)
		_pointer_goal = POINTER_CENTER
		_uniform(&"pointer_uv", POINTER_CENTER)
		return
	var current: Vector2 = _uniforms.get(&"pointer_uv", POINTER_CENTER)
	if current.is_equal_approx(_pointer_goal):
		if _pointer_tween != null and _pointer_tween.is_valid(): _pointer_tween.kill()
		return
	_pointer_tween = _replace_tween(_pointer_tween)
	_pointer_tween.tween_method(_pointer, current, _pointer_goal, 0.12)


func _pointer(value: Vector2) -> void:
	if not _can_animate():
		_settle()
		return
	if not UiTheme.advanced_glass:
		_kill_tween(_pointer_tween)
		_pointer_pending = false
		_pointer_goal = POINTER_CENTER
		_uniform(&"pointer_uv", POINTER_CENTER)
		return
	_uniform(&"pointer_uv", value)


func _confirm() -> void:
	# Only native activation confirms: releasing a cancelled press does not.
	_sync_state()
	if not _can_animate():
		_settle()
		return
	_confirm_tween = _replace_tween(_confirm_tween)
	_confirm_tween.tween_method(_confirmation, float(_uniforms.get(&"confirmation", 0.0)), 1.0, 0.06)
	_confirm_tween.tween_method(_confirmation, 1.0, 0.0, 0.24)


func _confirmation(value: float) -> void:
	if not _can_animate():
		_settle()
		return
	_uniform(&"confirmation", value)


func _energy(value: float) -> void:
	if not _can_animate():
		_settle()
		return
	_uniform(&"energy", value)


func _shine(value: float) -> void:
	if not _can_animate():
		_settle()
		return
	if not UiTheme.advanced_glass:
		_kill_tween(_shine_tween)
		_uniform(&"shine_progress", -1.0)
		return
	_uniform(&"shine_progress", value)


func _depth(value: float) -> void:
	if not _can_animate():
		_settle()
		return
	if not UiTheme.advanced_glass:
		_kill_tween(_press_tween)
		_uniform(&"press_depth", 0.0)
		return
	_uniform(&"press_depth", value)


func _visibility_changed() -> void:
	if not _target.is_visible_in_tree():
		_settle()
	elif _target is PanelContainer:
		_engage()


func _settle() -> void:
	if _settled:
		return
	_settled = true
	_kill_tween(_energy_tween)
	_kill_tween(_shine_tween)
	_kill_tween(_press_tween)
	_kill_tween(_color_tween)
	_kill_tween(_pointer_tween)
	_kill_tween(_confirm_tween)
	_engaged = false
	_pointer_pending = false
	_pointer_goal = POINTER_CENTER
	_uniform(&"base_color", _base_goal)
	_uniform(&"pointer_uv", _pointer_goal)
	_uniform(&"confirmation", 0.0)
	_uniform(&"energy", 0.0)
	_uniform(&"shine_progress", -1.0)
	_uniform(&"press_depth", 0.0)


func _exit_tree() -> void:
	_disconnect_lazy_hooks()
	_settle()
