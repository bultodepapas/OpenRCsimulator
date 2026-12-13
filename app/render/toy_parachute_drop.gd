## TPD-04/05. Only loaded for the opt-in flight. No simulation writes from presentation.
extends RefCounted

const Drop := preload("res://accessories/parachute/toy_parachute_flight.gd")
const View := preload("res://render/toy_parachute_view.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Detail := preload("res://render/lighting/scene_light_policy.gd")
const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")

var _flight := Drop.new()
var _view := View.new()
var _label: Label
var _layer: CanvasLayer
var _capacity := 0
var _lights := "auto"
var _batch := false
var _last: RefCounted
var _previous := {}
var _current := {}
var _status := ""
var model: RefCounted:
	get: return _flight.model
var failure: String:
	get: return _flight._session.sim.fault_reason


func setup(owner: Node3D, carrier: Node3D, session: Node, args: Dictionary,
		aircraft_scale: float = 1.0, selection: Dictionary = {}) -> String:
	var recipes: Array[Dictionary]
	if selection.is_empty():
		var value: Variant = args["toy-parachutes"]
		var names := Loadout.size_list(3) if is_same(value, true) else str(value)
		_lights = str(args.get("toy-lights", "auto"))
		if _lights not in ["auto", "on", "off"] or not is_same(args.get("toy-batch", true), true):
			return "Use --toy-lights=auto|on|off and a bare --toy-batch switch."
		_batch = args.has("toy-batch")
		recipes = Loadout.slots(names, _lights)
	else:
		recipes = Loadout.recipes(selection)
		if recipes.is_empty():
			return tr("Toy parachutes need a supported airplane at Club field.")
		_batch = selection.batch
		_lights = selection.get("lights", "auto")
	_capacity = recipes.size()
	if recipes.is_empty():
		return "Choose one to four parachutes, for example --toy-parachutes=medium,large."
	var diameters := PackedFloat64Array()
	for spec in recipes:
		diameters.append(spec.diameter)
	if not _flight.install(session, diameters, _batch, _lights, aircraft_scale, Loadout.fabric_key(recipes)):
		return tr("Toy parachutes need a supported airplane at Club field.")
	session.resetting.connect(_forget_pose)
	var fit := _flight.installed_mount()
	_view.setup(carrier, owner, Vector3(0, fit.mount_up, fit.mount_aft) / aircraft_scale, recipes,
		fit.pod_scale / aircraft_scale)
	_layer = CanvasLayer.new()
	_layer.name = "ToyParachuteStatus"
	_layer.layer = 24
	owner.add_child(_layer)
	_label = Label.new()
	_layer.add_child(_label)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_label.offset_top = -75
	_label.offset_bottom = -42
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(0.03, 0.05, 0.09, 0.91)
	backing.set_corner_radius_all(7)
	backing.content_margin_left = 14
	backing.content_margin_right = 14
	_label.add_theme_stylebox_override("normal", backing)
	present(1.0, 0.0, 1.0, true)
	return ""


func request() -> void:
	_flight.request()


func discard_press() -> void:
	_flight.discard_press()


func cancel() -> void:
	_flight.cancel()


func _forget_pose() -> void:
	# A seek or restart may run several physics ticks before the next draw.
	_last = null
	_previous = {}
	_current = {}


func dispose() -> void:
	_view.dispose()
	if is_instance_valid(_layer):
		_layer.free()


static func _render(v: PackedFloat64Array) -> Vector3:
	return Vector3(v[1], -v[2], -v[0])


static func _sample(source: RefCounted) -> Dictionary:
	var frame: Dictionary = source.snapshot()
	for item: Dictionary in frame.slots:
		item.position = _render(item.position)
		item.flow = _render(item.flow)
	return frame


func present(fraction: float, night: float, exposure: float, hud: bool) -> void:
	_layer.visible = hud
	var boundary := _flight.accepted
	# On a seek the new boundary points both samples at the restored pose.
	if not is_same(_last, boundary):
		if _last == null or _last.current.remaining != boundary.current.remaining \
				or not boundary.current.settled or not boundary.previous.settled \
				or is_same(boundary.previous, boundary.current) or not _last.current.settled:
			_current = _sample(boundary.current)
			_previous = _sample(boundary.previous) if not boundary.current.settled else _current
		_last = boundary
	var frame := _current
	if fraction < 1.0 and not is_same(_current, _previous):
		frame = _current.duplicate(true)
		frame.door = lerpf(_previous.door, _current.door, fraction)
		for i: int in _capacity:
			var a: Dictionary = _previous.slots[i]
			var b: Dictionary = frame.slots[i]
			if a.phase == "stowed" or b.phase == "stowed":
				continue # Never interpolate a departing toy from world zero.
			b.position = a.position.lerp(b.position, fraction)
			b.flow = a.flow.lerp(b.flow, fraction)
			b.age = lerpf(a.age, b.age, fraction)
			b.fill = lerpf(a.fill, b.fill, fraction)
			b.collapse = lerpf(a.collapse, b.collapse, fraction)
	var power := night if _lights == "auto" else float(_lights == "on")
	_view.present(frame, power, Policy.reduced_flashes, Detail.level, exposure)
	if hud:
		_feedback(boundary)


func _feedback(boundary: Drop.Boundary) -> void:
	var action := tr("Release all") if _batch else tr("Release one")
	if boundary.current.busy:
		action = tr("Opening") if boundary.current.next_due >= 0 else tr("Closing")
	elif boundary.current.remaining == 0:
		action = tr("Empty")
	elif boundary.denied >= 0 and boundary.current.tick - boundary.denied < 360:
		action = tr("On ground")
	else:
		action = "[I] " + action
	var text := tr("Parachutes %d/%d") % [boundary.current.remaining, _capacity] + "   ·   " + action
	if text != _status:
		_status = text
		_label.text = text
