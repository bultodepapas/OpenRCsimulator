# SM-29: what the air does to smoke that is already flying, for profile_smoke.gd's `pose.air`.
# It follows the wing and hands the puff shader a short path: where the wing was, how strong its two wingtip vortices
# were and how hard the propeller blew. The shader then finds, for each puff, the vortex pair it was born in and the
# wake of the airplane that flew through it later. Read-only: nothing here reaches the simulation.
# The path is kept in air axes (it drifts with the wind), so uniform wind never makes it resend a node.
extends RefCounted

const SmokeWash := preload("res://render/smoke/smoke_wash.gd")
const MAX_NODES := 40 # MAX_AIR_NODES in profile_process.gdshader
const NODE_S := 0.25 # between nodes; the cubic path stays within a centimetre in a loop of 12 m radius
const TURN_NODE_S := 0.1 # while rolling
const ROLLED := 0.94 # cosine of the bank change that asks for a node early
const AGES := 4 # points along the plume where wind and ground are read
const MAX_GAP_S := 0.15
const MIN_AIRSPEED_MPS := 3.0
const GRAVITY := 9.80665
const LOAD_S := 0.08 # smooths the lift, because a drawn pose moves in straight lines between two ticks
## The vortices carry no more lift than the wing could give at this coefficient; the wheels carry the rest.
const MAX_CL := 1.4
const NO_GROUND := -1.0e6
const GROUND_HEIGHT_M := 60.0 # the ground is not read under higher smoke
## Scale of the authored spread and swirl with the wind, because calm air is stiller. An estimate; 1 at 3 m/s.
const STIR_CALM := 0.55
const STIR_PER_MPS := 0.15
const STIR_MAX := 2.0

var tips := PackedStringArray() ## the slots of the left and the right wingtip
var wind_at := Callable() ## render position, seconds -> render wind; asked only when `spatial`
var spatial := false
var ground := Callable() ## render x, z -> render y
var life_s := 8.0

var _nodes := PackedVector4Array() # three rows each: place and time, airspeed and circulation, half span and wash
var _winds := PackedVector4Array() # wind and ground height along the plume, newest first
var _facts := {}
var _epoch := NAN
var _last_s := NAN
var _drift := Vector3.ZERO
var _centre := Vector3.ZERO
var _speed := Vector3.ZERO # through the air, now
var _halfway := Vector3.ZERO # and between the last two frames
var _last_dt := 0.0
var _over_ground := Vector3.INF
var _load := GRAVITY # what the wing gives across itself (m/s2), smoothed
var _reading := 0
var _revision := 0


func clear() -> void:
	_nodes.clear()
	_winds.clear()
	_epoch = NAN
	_last_s = NAN
	_drift = Vector3.ZERO
	_speed = Vector3.ZERO
	_over_ground = Vector3.INF
	_load = GRAVITY
	_revision += 1


## One presented frame. `left` and `right` are the wingtips in render axes. `facts` answers the airplane's
## {mass_kg, rho_kgm3, wing_area_m2, wash_mps, jet_radius_m, jet_side_m}; it is asked only when a node is added.
func follow(clock_s: float, left: Vector3, right: Vector3, wind: Vector3, facts: Callable) -> Dictionary:
	if not (wind.is_finite() and left.is_finite() and right.is_finite()):
		clear()
		return {}
	var centre := (left + right) * 0.5
	var half := (right - left) * 0.5
	var dt := clock_s - _last_s
	if is_nan(_last_s) or dt < 0.0 or dt > MAX_GAP_S:
		clear()
		_epoch = clock_s
		_winds.resize(AGES)
		_winds.fill(Vector4(wind.x, wind.y, wind.z, _ground_under(centre)))
	elif dt > 0.0:
		_drift += wind * dt
		var over_ground := (centre - _centre) / dt
		# The difference of two places is the speed halfway between them. The path needs it at its ends: at the last
		# frame from both sides, and now by carrying the change on. Half a frame late would bend each stretch wrongly.
		var halfway := over_ground - wind
		var change := (halfway - _halfway) / (dt + _last_dt) if _over_ground.is_finite() else Vector3.ZERO
		if _nodes.size() > 0 and is_equal_approx(_nodes[-3].w, _last_s - _epoch):
			var then := halfway - change * dt
			_nodes[-2] = Vector4(then.x, then.y, then.z, _nodes[-2].w)
			_revision += 1
		_speed = halfway + change * dt
		_halfway = halfway
		if _over_ground.is_finite():
			var pull := (over_ground - _over_ground) / dt + Vector3(0.0, GRAVITY, 0.0)
			_load += (pull.dot(half.cross(_speed).normalized()) - _load) * (1.0 - exp(-dt / LOAD_S))
		_over_ground = over_ground
		_read_along_plume(clock_s, wind)
		if spatial:
			_shear(clock_s - _epoch, dt, wind)
		_keep(clock_s - _epoch, centre, half, facts)
	if dt > 0.0:
		_last_dt = dt
	_last_s = clock_s
	_centre = centre
	return {"clock_s": clock_s - _epoch, "drift": _drift, "nodes": _nodes, "revision": _revision,
		"head": _rows(clock_s - _epoch, centre, half), "winds": _winds.duplicate(), "age_step_s": life_s / (AGES - 1),
		"stir": clampf(STIR_CALM + STIR_PER_MPS * wind.length(), STIR_CALM, STIR_MAX),
		"jet": Vector2(_facts.get("jet_radius_m", 0.0), _facts.get("jet_side_m", 0.0))}


func _keep(now: float, centre: Vector3, half: Vector3, facts: Callable) -> void:
	var last := _nodes.size() - 3
	if last >= 0:
		var since := now - _nodes[last].w
		var was := Vector3(_nodes[last + 2].x, _nodes[last + 2].y, _nodes[last + 2].z)
		if since < TURN_NODE_S or (since < NODE_S and was.dot(half) > ROLLED * was.length() * half.length()):
			return
	_facts = facts.call()
	_nodes.append_array(_rows(now, centre, half))
	while _nodes.size() > 3 and (_nodes.size() > MAX_NODES * 3 or now - _nodes[3].w > life_s + 0.5):
		_nodes = _nodes.slice(3)
	_revision += 1


func _rows(now: float, centre: Vector3, half: Vector3) -> PackedVector4Array:
	var at := centre - _drift
	return PackedVector4Array([Vector4(at.x, at.y, at.z, now), Vector4(_speed.x, _speed.y, _speed.z, circulation(half)),
		Vector4(half.x, half.y, half.z, _facts.get("wash_mps", 0.0))])


## Of each wingtip vortex (m2/s), from the lift that turns and holds the airplane: L = rho V b0 circulation, with
## b0 = pi b / 4 for an elliptical wing. Positive lift is positive.
func circulation(half: Vector3) -> float:
	var v := _speed.length()
	if v < MIN_AIRSPEED_MPS or half.length() < 0.01 or _facts.is_empty():
		return 0.0
	var apart := 0.5 * PI * half.length()
	var most: float = 0.5 * v * _facts.wing_area_m2 * MAX_CL / apart
	return clampf(_facts.mass_kg * _load / (_facts.rho_kgm3 * v * apart), -most, most)


## Where the path was `age` seconds ago, in render axes.
func _past(age: float) -> Vector3:
	var then := _last_s - _epoch - age
	var i := _nodes.size() - 3
	while i > 0 and _nodes[i].w > then:
		i -= 3
	return _centre if i < 0 or age <= 0.0 else Vector3(_nodes[i].x, _nodes[i].y, _nodes[i].z) + _drift


## Wind and ground at one more point of the plume each frame.
func _read_along_plume(clock_s: float, wind: Vector3) -> void:
	_reading = (_reading + 1) % AGES
	for i in AGES:
		if i > 0 and i != _reading and spatial:
			continue
		var here := wind
		if spatial and i > 0:
			here = wind_at.call(_past(i * life_s / (AGES - 1)), clock_s)
			if not here.is_finite():
				here = wind
		_winds[i] = Vector4(here.x, here.y, here.z, _winds[i].w)
	_winds[_reading].w = _ground_under(_past(_reading * life_s / (AGES - 1)))


func _ground_under(at: Vector3) -> float:
	if not ground.is_valid() or at.y > GROUND_HEIGHT_M:
		return NO_GROUND
	var height: float = ground.call(at.x, at.z)
	return height if is_finite(height) else NO_GROUND


## Wind that changes along the plume moves the old path as it moves the old smoke.
func _shear(now: float, dt: float, wind: Vector3) -> void:
	for i in range(0, _nodes.size(), 3):
		var place := clampf((now - _nodes[i].w) / life_s, 0.0, 1.0) * (AGES - 1)
		var at := mini(int(place), AGES - 2)
		var here := _winds[at].lerp(_winds[at + 1], place - at)
		_nodes[i] += Vector4(here.x - wind.x, here.y - wind.y, here.z - wind.z, 0.0) * dt
	_revision += 1


## The two wingtip slots of a built airplane, [] without them.
static func wingtips(bindings: Dictionary) -> PackedStringArray:
	var found := {}
	for slot: Dictionary in bindings.get("smoke_slots", []):
		found[slot.get("role", "")] = str(slot.id)
	if not found.has("wing_tip_left") or not found.has("wing_tip_right"):
		return PackedStringArray()
	return PackedStringArray([found.wing_tip_left, found.wing_tip_right])


## The accepted airplane as follow() asks for it. The jet is the slipstream's far wake: twice the speed that the
## propeller adds, in a tube of about 0.8 of its radius.
static func airplane_facts(session: Node, jet_side_m: float) -> Dictionary:
	var model: Dictionary = session.aircraft.model
	var prop: Dictionary = model.propulsion
	var state: PackedFloat64Array = session.sim.state
	var mass: Dictionary = session.mass_properties()
	var wash := 0.0
	if prop.has("slipstream") and session.propulsion_source_running():
		wash = clampf(SmokeWash.speed(session, prop, state, session.sim.aux[0], session.sim.time()), 0.0, SmokeWash.MAX_WASH_MPS)
	return {"mass_kg": float(mass.get("mass_kg", session.sim.mass)), "rho_kgm3": maxf(session.air_density(state), 0.1),
		"wing_area_m2": float(model.reference.S), "wash_mps": 2.0 * wash,
		"jet_radius_m": 0.4 * float(prop.get("diameter", 0.0)), "jet_side_m": jet_side_m}
