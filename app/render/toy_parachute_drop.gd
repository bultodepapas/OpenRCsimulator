## TPD-10e. Shows one flight's toys: feeds the follower's poses to the view and tells the pilot what happened.
## Created only for a flight with a pod. It never writes to the simulation.
extends RefCounted

const Drop := preload("res://accessories/parachute/toy_drop.gd")
const Law := preload("res://accessories/parachute/toy_parachute.gd")
const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const ToyLog := preload("res://accessories/parachute/toy_log.gd")
const View := preload("res://render/toy_parachute_view.gd")
const Sound := preload("res://render/toy_parachute_sound.gd")
const Light := preload("res://render/toy_parachute_light.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Detail := preload("res://render/lighting/scene_light_policy.gd")
const Lake := preload("res://physics/lake_surface.gd")
const Obstacles := preload("res://render/camera/camera_collision.gd")

const S := Law.State
const F := Law.Surface
const PHASES := {S.STOWED: "stowed", S.GROUND: "landed", S.TREE: "hanging", S.REST: "resting", S.WATER: "floating",
	S.SLIDE: "sliding", S.LOST: "lost"}
const NEWS_TICKS := 960
const STATUS_TICKS := 24 # the counter is rewritten on every event, and otherwise ten times a second
const STILL_S := 2.0 # the cloth of a toy at rest has settled by then, on every surface
const GROUND_STEP_M := 0.5 # how far a toy moves before the ground under its lamp is looked up again

var drop: RefCounted
var _session: Node
var _recorder: RefCounted
var _sound: RefCounted
var _carrier: Node3D
var _owner: Node3D
var _light := Light.new()
var _heights := PackedFloat64Array()
var _view := View.new()
var _layer: CanvasLayer
var _label: Label
var _lights := "auto"
var _news := ""
var _news_until := -1
var _status_tick := -STATUS_TICKS
var _recipes := []
var _frame := {door = 0.0, slots = []}


## Returns "" or a reason in plain words; then nothing was created and the airplane flies without the pod.
func setup(owner: Node3D, carrier: Node3D, session: Node, config: Dictionary, aircraft_scale := 1.0,
		force_reference := false) -> String:
	drop = Drop.new()
	var reason: String = drop.install(session, config, aircraft_scale, force_reference)
	if not reason.is_empty():
		drop = null
		return reason
	_session = session
	_carrier = carrier
	_owner = owner
	_heights.resize(drop.capacity())
	_lights = config.get("lights", "auto")
	var fit: Dictionary = drop.mount
	_recipes = Loadout.recipes(config)
	reason = _view.setup(carrier, owner, Vector3(0, fit.mount_up, fit.mount_aft) / aircraft_scale, _recipes,
		fit.pod_scale / aircraft_scale, fit.filler / aircraft_scale)
	if not reason.is_empty():
		drop.uninstall()
		drop = null
		return reason
	drop.happened.connect(_tell)
	session.resetting.connect(_forget)
	for i: int in drop.capacity():
		_frame.slots.append({})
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
	return ""


## F10 logs carry the toys too.
func record_with(flight_log: RefCounted) -> void:
	_recorder = ToyLog.Recorder.new(flight_log, drop, _session)


## Without a soundscape the toys stay silent.
func sound_with(owner: Node3D, soundscape: Node) -> void:
	_sound = Sound.new(owner, soundscape, drop.capacity())


func dispose() -> void:
	drop.uninstall()
	_view.dispose()
	_light.dispose()
	if _sound != null:
		_sound.dispose()
	if is_instance_valid(_layer):
		_layer.free()


func _forget() -> void:
	_news = ""
	_status_tick = -STATUS_TICKS
	for slot: Dictionary in _frame.slots:
		slot.clear() # the weather or the field may have changed
	if _sound != null:
		_sound.silence()


static func _render(values: PackedFloat64Array, at: int) -> Vector3:
	return Vector3(values[at + 1], -values[at + 2], -values[at])


## `aftermath_s` is the time since a crash on the wreck's clock, 0 in flight.
func present(fraction: float, night: float, exposure: float, hud: bool, aftermath_s := 0.0) -> void:
	var rows: PackedFloat64Array = drop.poses(aftermath_s)
	var share := 1.0 if aftermath_s > 0.0 else fraction
	var lit: float = night if _lights == "auto" else float(_lights == "on")
	var lamps := minf(lit, night) > 0.0 and Light.allowed() > 0
	_frame.door = lerpf(rows[1], rows[2], share)
	for i: int in drop.capacity():
		_slot(i, _frame.slots[i], rows, Law.POSE_HEAD + Law.POSE_STRIDE * i, share)
		_heights[i] = _height(_frame.slots[i], rows, Law.POSE_HEAD + Law.POSE_STRIDE * i) if lamps else INF
	_frame.clock = (rows[0] - 1.0 + share) * Law.H + aftermath_s # the flight's own time: a pause stops the beacons
	_view.present(_frame, lit, Policy.reduced_flashes, Detail.level, exposure)
	_light.present(_owner, _frame.slots, _heights, minf(lit, night), exposure, _view.flashes)
	if _sound != null:
		_sound.pause(_session.sim.paused and _session.crash.is_empty())
	_layer.visible = hud
	if hud and absi(int(rows[0]) - _status_tick) >= STATUS_TICKS:
		_status_tick = int(rows[0])
		var line := _status(rows)
		if line != _label.text:
			_label.text = line


func _height(slot: Dictionary, rows: PackedFloat64Array, at: int) -> float:
	if slot.phase in ["stowed", "lost", "packed"]:
		return INF
	var north := rows[at + 14]
	var east := rows[at + 15]
	if maxf(absf(north - slot.get("north", INF)), absf(east - slot.get("east", INF))) > GROUND_STEP_M:
		slot.north = north
		slot.east = east
		slot.ground = float(_session.environment.ground(north, east)[0])
	return slot.position.y - slot.ground


func _slot(index: int, out: Dictionary, rows: PackedFloat64Array, at: int, share: float) -> void:
	var state := int(rows[at])
	var before: String = out.get("phase", "")
	var hit := rows[at + 2]
	if not drop.fault.is_empty():
		state = S.LOST if state != S.STOWED else S.STOWED
	var moves := state == S.TREE or state == S.WATER
	var still := (moves or state == S.GROUND or state == S.REST) and rows[at + 26] >= STILL_S
	if still and out.get("still", false) and out.hit == hit:
		if moves:
			out.settle_s = lerpf(rows[at + 26], rows[at + 27], share)
			_float(index, out, rows, at, share)
		return
	out.still = still
	out.hit = hit
	out.fill = lerpf(rows[at + 7], rows[at + 8], share)
	out.collapse = lerpf(rows[at + 9], rows[at + 10], share)
	out.age = lerpf(rows[at + 5], rows[at + 6], share)
	out.settle_s = lerpf(rows[at + 26], rows[at + 27], share)
	if state == S.AIR:
		out.phase = "open" if out.fill >= 1.0 else "inflating" if out.fill > 0.0 else "packed"
	elif state == S.GROUND and out.collapse < 1.0:
		out.phase = "collapsing"
	else:
		out.phase = PHASES[state]
	if out.phase != before: # sliding off a roof onto the grass: the cloth starts from how it hung
		out.from = before if before in ["sliding", "hanging", "resting"] and out.fill > 0.0 and state != S.AIR else ""
	if state == S.STOWED:
		out.position = Vector3.ZERO
		out.flow = Vector3.ZERO
		out.normal = Vector3.UP
		return
	out.flow = _render(rows, at + 17).lerp(_render(rows, at + 20), share)
	out.normal = _render(rows, at + 23)
	_float(index, out, rows, at, share)
	if out.phase != before:
		out.edge = state == S.REST and _over_edge(out.position, out.flow, _recipes[index].diameter)


## The toy's place now, on the drawn waves if it floats.
func _float(index: int, out: Dictionary, rows: PackedFloat64Array, at: int, share: float) -> void:
	out.position = _render(rows, at + 11).lerp(_render(rows, at + 14), share)
	if out.phase == "floating":
		out.position.y += _swell(_session.environment.lake, out.position, out.flow, _recipes[index].diameter, (rows[0] - 1.0 + share) * Law.H)


## The law floats a toy on still water. The drawn one rides the drawn waves: the higher of the toy and the far rim of its
## cloth, downwind, so no wave covers the canopy.
static func _swell(lake: Dictionary, at: Vector3, flow: Vector3, diameter: float, time_s: float) -> float:
	var rim := at + Vector3(flow.x, 0, flow.z).normalized() * (1.1 * diameter)
	var up := -INF
	for point: Vector3 in [at, rim]:
		var down: float = Lake.water_height_down(lake, -point.z, point.x, time_s)
		if is_finite(down):
			up = maxf(up, float(lake.water_level_down_m) - down)
	return up if is_finite(up) else 0.0


## Looked up once per landing: is there nothing to lie on where the canopy falls, downwind?
func _over_edge(at: Vector3, flow: Vector3, diameter: float) -> bool:
	var downwind := Vector3(flow.x, 0, flow.z)
	if downwind.length_squared() < 0.01:
		return false
	var tip := at + downwind.normalized() * (0.5 * diameter)
	return tip.y - 0.5 > float(_session.environment.ground(-tip.z, tip.x)[0]) \
		and Obstacles.free_fraction(_session._collision_world, tip + Vector3(0, 0.1, 0), tip - Vector3(0, 0.5, 0), 0.02, 0.0) >= 1.0


# ---- words ----

func _tell(kind: String, detail: Dictionary) -> void:
	_status_tick = -STATUS_TICKS
	if _sound != null:
		if kind == "press":
			_sound.hatch(_carrier.global_position)
		elif kind in ["opened", "landed"]:
			_sound.rustle(detail.slot, _render(drop.poses(), Law.POSE_HEAD + Law.POSE_STRIDE * int(detail.slot) + 14))
	var text := ""
	var toy: int = int(detail.get("slot", -1)) + 1
	match kind:
		"landed":
			match int(detail.surface):
				F.GROUND: text = tr("Toy %d landed") % toy
				F.WATER: text = tr("Toy %d is floating in the water") % toy
				F.TREE: text = tr("Toy %d is stuck in a tree") % toy
				F.ROOF: text = tr("Toy %d is on a roof") % toy
				F.VEHICLE: text = tr("Toy %d is on a vehicle") % toy
				_: text = tr("Toy %d is on top of something") % toy
			if int(detail.state) == S.SLIDE:
				return # it is still on its way down
		"slipped":
			text = tr("Toy %d fell out of the tree") % toy
		"lost":
			text = tr("Toy %d drifted away") % toy
		_:
			return
	_news = text
	_news_until = int(detail.tick) + NEWS_TICKS


func _status(rows: PackedFloat64Array) -> String:
	if not drop.fault.is_empty():
		return tr("Toy drop unavailable")
	var tick := int(rows[0])
	var left := int(rows[3])
	var action := tr("Release all") if drop.load_config.batch else tr("Release one")
	if rows[5] > 0.0:
		action = tr("Opening") if rows[6] >= 0.0 else tr("Closing")
	elif left == 0:
		action = _summary(rows, tick)
	elif drop.denied():
		action = tr("On ground")
	else:
		action = "[I] " + action
	if not _news.is_empty() and tick < _news_until:
		action = _news
	return tr("Parachutes %d/%d") % [left, drop.capacity()] + "   ·   " + action


## "2 on the ground, 1 in a tree" once everybody has come to rest.
func _summary(rows: PackedFloat64Array, tick: int) -> String:
	var counts := {}
	for i: int in drop.capacity():
		var at := Law.POSE_HEAD + Law.POSE_STRIDE * i
		var state := int(rows[at])
		if state in [S.AIR, S.SLIDE]:
			return tr("Empty")
		var place := F.NONE if state == S.LOST else int(rows[at + 3])
		counts[place] = counts.get(place, 0) + 1
	var words := PackedStringArray()
	for pair: Array in [[F.GROUND, tr("%d on the ground")], [F.TREE, tr("%d in a tree")], [F.ROOF, tr("%d on a roof")],
			[F.WATER, tr("%d in the water")], [F.NONE, tr("%d lost")]]:
		if counts.has(pair[0]):
			words.append(pair[1] % counts[pair[0]])
	var other: int = counts.get(F.VEHICLE, 0) + counts.get(F.OBJECT, 0)
	if other > 0:
		words.append(tr("%d on top of something") % other)
	return ", ".join(words)
