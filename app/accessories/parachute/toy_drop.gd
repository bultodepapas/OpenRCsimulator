## TPD-10c. Follows a stock FlightSession and drops the toys. The airplane's step never waits for it: a toy fault retires
## the toys and the flight goes on. Each accepted tick k is handled twice: `stepped(k)` moves the toys outside, and
## `before_step(k)`, when the session's crash decision for k is final, takes presses and releases at the state of tick k.
extends RefCounted

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const Mount := preload("res://accessories/parachute/toy_parachute_mount.gd")
const Shapes := preload("res://accessories/parachute/toy_shapes.gd")
const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const Weather := preload("res://sim/native/weather_adapter.gd")
const Damage := preload("res://sim/scenery_damage.gd")
const Ground := preload("res://physics/ground_contact.gd")
const Lake := preload("res://physics/lake_surface.gd")
const M := preload("res://physics/math3d.gd")

const NATIVE_CLASS := &"OpenRCNativeToyDrop"
const DIGEST_TICKS := 240
const DENIED_TICKS := 360
const MAX_LOAD_SHARE := 0.15
const AFTERMATH_MAX_TICKS := 24 # per frame, as the crash director bounds its own catch-up

## For the flight log, the counter and sound: press, denied, release, stop, landed, slipped, opened, lost, broken, digest,
## fault.
signal happened(kind: String, detail: Dictionary)

## "native" or "reference"; chosen once, when the pod is fitted.
var backend := ""
## Why the toys stopped working; empty while they work.
var fault := ""
var mount := {}
var load_config := {}

## True while recorded events decide, because replay runs without the session's crash checks.
var replaying := false

var _session: Node
var _law: RefCounted
var _specs: Array[Dictionary] = []
var _damage_ids := PackedStringArray()
var _solids := PackedFloat64Array()
var _pressed := false
var _denied_at := -DENIED_TICKS
var _rebuild := false # weather or restart: the law must read the installed field again
var _fresh := false # and start with a full pod
var _broken_dirty := false
var _broken := PackedInt32Array()
var _pull := PackedFloat64Array() # Realism: the load on the airplane, force NED and body arm, and the tick it was set for
var _pull_tick := -1
var _window := PackedFloat64Array()
var _after: RefCounted # the display copy that keeps falling after a crash
var _after_from := 0


## Fits the pod to a loaded flight at tick 0. Returns "" or the reason it cannot fly with toys.
func install(session: Node, config: Dictionary, aircraft_scale := 1.0, force_reference := false) -> String:
	var place: Variant = _place(session, config, aircraft_scale)
	if place is String:
		return place
	var reason := _fit(session, config, place, force_reference)
	return reason if not reason.is_empty() else prepare_start(session, config, aircraft_scale)


## Realism: lets the airplane's start equilibrium carry the pod. Call it before the reset that begins the flight; from
## install() it applies to the restarts. Returns "" or the reason install() would give.
static func prepare_start(session: Node, config: Dictionary, aircraft_scale := 1.0) -> String:
	var place: Variant = _place(session, config, aircraft_scale)
	if place is String:
		return place
	if config.get("realism", false):
		if load_share(config, session.sim.mass) > MAX_LOAD_SHARE:
			return "the parachutes are too heavy for this airplane"
		session.set_start_load(Law.POD_MASS_KG + Law.MASS_KG * int(config.count),
			_body_arm(session, place, place.mount_aft, place.mount_up))
	return ""


static func _place(session: Node, config: Dictionary, aircraft_scale: float) -> Variant:
	if not Loadout.valid(config):
		return "invalid toy load"
	var identity: Dictionary = session.workshop_identity
	var base_id: String = session.expected_aircraft_id
	if not identity.is_empty():
		if identity.get("trial_id") != base_id or not identity.get("base_id") is String:
			return "unknown aircraft"
		base_id = identity.base_id
	elif aircraft_scale != 1.0:
		return "unknown aircraft"
	var place := Mount.resolve(base_id, aircraft_scale)
	return place if not place.is_empty() else "this airplane has no place for the pod"


func _fit(session: Node, config: Dictionary, place: Dictionary, force_reference: bool) -> String:
	mount = place
	if session.sim == null or session.sim.dt() != Law.H or not session.environment.weather is RefCounted \
			or session.environment.road.is_valid():
		return "this flight does not support toys"
	var carried: bool = config.get("realism", false)
	if carried and load_share(config, session.sim.mass) > MAX_LOAD_SHARE:
		return "the parachutes are too heavy for this airplane"
	_session = session
	load_config = config.duplicate(true)
	_specs = Loadout.recipes(config)
	var shapes := Shapes.build(session._collision_world)
	_solids = shapes.solids
	_damage_ids = shapes.damage
	backend = "native" if not force_reference and ClassDB.class_exists(NATIVE_CLASS) else "reference"
	var reason := _start_law(session.sim.tick)
	if not reason.is_empty() and backend == "native":
		print("toy drop: native law refused (%s); using the reference" % reason)
		backend = "reference"
		reason = _start_law(session.sim.tick)
	if not reason.is_empty():
		return reason
	session.sim.stepped.connect(_on_stepped)
	session.sim.before_step.connect(_on_before_step)
	session.sim.paused_changed.connect(_on_paused)
	session.resetting.connect(_on_resetting)
	session.scenery_damage_changed.connect(_on_scenery_damage)
	return ""


## Leaves a flight that goes on without the toys. Call it before the last reference goes: a load held for the airplane
## would otherwise stay on it. A second call does nothing.
func uninstall() -> void:
	if not is_instance_valid(_session) or not _session.sim.stepped.is_connected(_on_stepped):
		return
	_session.sim.stepped.disconnect(_on_stepped)
	_session.sim.before_step.disconnect(_on_before_step)
	_session.sim.paused_changed.disconnect(_on_paused)
	_session.resetting.disconnect(_on_resetting)
	_session.scenery_damage_changed.disconnect(_on_scenery_damage)
	_drop_pull()
	_session.set_start_load(0.0)
	fault = "removed"


## Weight of pod and toys over the airplane's.
static func load_share(config: Dictionary, airplane_kg: float) -> float:
	return (Law.POD_MASS_KG + Law.MASS_KG * int(config.get("count", 0))) / maxf(airplane_kg, 0.001)


func capacity() -> int:
	return _specs.size()


func remaining() -> int:
	return _law.remaining()


func current_tick() -> int:
	return _law.current_tick()


func busy() -> bool:
	return _law.busy()


## Tick at which the next toy leaves, -1 for none.
func next_due() -> int:
	return _law.next_due()


## True for a moment after a press that could not be honoured on the ground.
func denied() -> bool:
	return _law.current_tick() - _denied_at < DENIED_TICKS and _denied_at >= 0


func _config(start_tick: int) -> Dictionary:
	var environment: RefCounted = _session.environment
	var diameters := PackedFloat64Array()
	for spec in _specs:
		diameters.append(spec.diameter)
	return {start_tick = start_tick, diameters = diameters, release_all = load_config.batch,
		carried = load_config.get("realism", false), pod_scale = float(mount.pod_scale),
		surfaces = environment.surfaces, lake = environment.lake, track = environment.terrain_overlay,
		solids = _solids, weather = Weather.snapshot(environment.weather)}


func _new_law(start_tick: int) -> Variant:
	var config := _config(start_tick)
	var law: RefCounted
	var reason: String
	if backend == "native":
		law = ClassDB.instantiate(NATIVE_CLASS)
		reason = law.configure(config)
	else:
		law = Law.new()
		reason = law.configure(config, _session.environment.weather)
	return law if reason.is_empty() else reason


func _start_law(start_tick: int) -> String:
	var made: Variant = _new_law(start_tick)
	if made is String:
		return made
	_law = made
	_pull_tick = -1
	_rebuild = false
	_fresh = false
	_broken_dirty = true
	_pressed = false
	_denied_at = -DENIED_TICKS
	_end_aftermath()
	return ""


# A weather or restart transition can leave the weather unreadable for a moment, so the copy is renewed only here.
func _refresh(tick: int) -> bool:
	if _rebuild or _fresh:
		var kept: PackedByteArray = PackedByteArray() if _fresh else _law.snapshot()
		var reason := _start_law(tick)
		if reason.is_empty() and not kept.is_empty() and not _law.restore(kept):
			reason = "the toys could not continue with the new weather"
		if not reason.is_empty():
			return _retire(reason)
	if _broken_dirty:
		_broken_dirty = false
		var gone := PackedInt32Array()
		var damage: Dictionary = _session._scenery_damage
		if not damage.is_empty():
			for i in _damage_ids.size():
				if Damage.id_is_broken(damage, _damage_ids[i]):
					gone.append(i)
		if not replaying:
			_set_broken(gone)
	return true


func _set_broken(gone: PackedInt32Array) -> void:
	_law.set_gone(gone)
	if gone != _broken:
		_broken = gone
		_emit("broken", {solids = gone})


func _on_resetting() -> void:
	_pressed = false
	_rebuild = true
	if _session.last_transition().get("kind") in ["start", "restore"]:
		_fresh = true # a checkpoint with toys calls restore() next
		fault = "" # a new flight tries again


func _on_scenery_damage() -> void:
	_broken_dirty = true


func _on_paused(paused: bool) -> void:
	if paused:
		_pressed = false


## One press of the drop key, button or switch.
func request() -> void:
	if fault.is_empty() and not _session.sim.paused and _session.holds.is_empty() and _session.crash.is_empty():
		_pressed = true


func discard_press() -> void:
	_pressed = false


func _on_stepped(tick: int, _time_s: float, _state: PackedFloat64Array, _loads: PackedFloat64Array,
		_inputs: PackedFloat64Array, aux: PackedFloat64Array) -> void:
	if not fault.is_empty():
		return
	if tick == 0:
		_window = _turbulence(aux)
		_fresh = true
		if _refresh(0):
			_emit("digest", {})
		return
	if not _refresh(tick - 1):
		return
	_window = _turbulence(aux)
	var events: int = _law.advance(tick, _window)
	if events < 0:
		_retire("the toy law refused tick %d" % tick)
		return
	if events != 0:
		_report(events)
	elif tick % DIGEST_TICKS == 0:
		_emit("digest", {})


func _on_before_step(tick: int) -> void:
	if not fault.is_empty() or (not _pressed and _law.next_due() != tick and not load_config.get("realism", false)):
		return
	if _law.current_tick() != tick or not _session.crash.is_empty() or not _refresh(tick):
		_pressed = false
		if _pull_tick >= 0:
			_drop_pull()
		return
	if _pressed:
		_pressed = false
		if not _law.busy() and _law.remaining() > 0:
			if _clear(outlet(capacity() - _law.remaining())):
				_law.press(tick)
				_emit("press", {})
			else:
				_denied_at = tick
				_emit("denied", {})
	if _law.next_due() == tick and not replaying:
		var slot: int = capacity() - _law.remaining()
		_release(tick, slot, outlet(slot), true)
	if load_config.get("realism", false) and fault.is_empty():
		_pull_airplane(tick)


## Realism: weight, inertia and drag of the pod and the toys still aboard, held on the airplane for this tick.
func _pull_airplane(tick: int) -> void:
	if _pull_tick == tick: # a recording begun at this tick brings the load already set for it
		return
	var arm := _arm(mount.mount_aft, mount.mount_up)
	var force: PackedFloat64Array = _law.carried_load(tick, _carried_point(mount.mount_aft, mount.mount_up), _window)
	if force.size() != 3 or not _session.set_carried_load(force, arm):
		_retire("the carried weight could not be applied at tick %d" % tick)
		return
	_pull = force
	_pull.append_array(arm)
	_pull_tick = tick


func _drop_pull() -> void:
	_pull = PackedFloat64Array()
	_pull_tick = -1
	if _session != null and load_config.get("realism", false):
		_session.set_carried_load(PackedFloat64Array(), PackedFloat64Array())


func _release(tick: int, slot: int, leaving: PackedFloat64Array, check: bool) -> void:
	var result: int = _law.release(tick, leaving, not check or _clear(leaving))
	if result < 0:
		_retire("the toy law refused a release at tick %d" % tick)
	elif result > 0:
		_emit("release", {slot = slot, outlet = leaving})
	else:
		_emit("stop", {slot = slot, outlet = leaving})


## Position and velocity NED of a toy at its place in the pod, with the airplane's own turning included.
func outlet(slot: int) -> PackedFloat64Array:
	var aft: float = mount.mount_aft + Mount.station(slot, capacity()) * mount.pod_scale
	return _carried_point(aft, mount.exit_up)


func _carried_point(aft: float, up: float) -> PackedFloat64Array:
	var s: PackedFloat64Array = _session.sim.state
	var arm := _arm(aft, up)
	var q := s.slice(6, 10)
	var out := M.add(s.slice(0, 3), M.q_rotate(q, arm))
	out.append_array(M.q_rotate(q, M.add(s.slice(3, 6), M.cross(s.slice(10, 13), arm))))
	return out


## Body arm of a point of the airframe from the session's CG datum.
func _arm(aft: float, up: float) -> PackedFloat64Array:
	return _body_arm(_session, mount, aft, up)


static func _body_arm(session: Node, place: Dictionary, aft: float, up: float) -> PackedFloat64Array:
	var cg: PackedFloat64Array = session.aircraft.model.cg_le
	return M.v3(place.le + cg[0] - aft, -cg[1], place.thrust + cg[2] - up)


# No crash, no hull contact, every wheel off the ground and the hatch above the surface.
func _clear(leaving: PackedFloat64Array) -> bool:
	if not _session.crash.is_empty() or _session.touches_ground(_session.sim.state):
		return false
	var environment: RefCounted = _session.environment
	var wheels := Ground.compressions(_session.sim.state, _session.current_landing_gear(_session.sim.aux),
		environment.surfaces, environment.lake, environment.terrain_overlay)
	for compression: float in wheels:
		if not compression < 0.0:
			return false
	var height: float = environment.ground(leaving[0], leaving[1])[0]
	if not environment.lake.is_empty() and float(Lake.sample_covered_terrain_validated(environment.lake, leaving[0],
			leaving[1]).get("signed_shore_distance_m", -1.0)) >= 0.0:
		height = maxf(height, -float(environment.lake.water_level_down_m))
	return leaving[2] + Law.PROBE_M < -height


# The finished interval's turbulence: start (three), end (three), start time.
func _turbulence(aux: PackedFloat64Array) -> PackedFloat64Array:
	return aux.slice(aux.size() - 7) if _session.environment.weather.has_turbulence() else PackedFloat64Array()


func _report(events: int) -> void:
	var rows: PackedFloat64Array = _law.poses()
	var tick: int = _law.current_tick()
	for slot in capacity():
		var at := Law.POSE_HEAD + Law.POSE_STRIDE * slot
		var state := int(rows[at])
		if events & Law.Event.CONTACT and int(rows[at + 2]) == tick and state not in [Law.State.STOWED, Law.State.AIR, Law.State.LOST]:
			_emit("landed", {slot = slot, state = state, surface = int(rows[at + 3])})
		elif events & Law.Event.LOST and int(rows[at + 2]) == tick and state == Law.State.LOST:
			_emit("lost", {slot = slot})
		elif events & Law.Event.SLIPPED and state == Law.State.AIR and rows[at + 26] > 0.0:
			_emit("slipped", {slot = slot})
		elif events & Law.Event.OPENED and state == Law.State.AIR and rows[at + 8] == 1.0 and rows[at + 7] < 1.0:
			_emit("opened", {slot = slot})


func _emit(kind: String, detail: Dictionary) -> void:
	detail.tick = _law.current_tick()
	happened.emit(kind, detail)


func _retire(reason: String) -> bool:
	fault = reason
	_pressed = false
	_drop_pull()
	_end_aftermath()
	push_warning("Toy drop stopped: " + reason)
	happened.emit("fault", {tick = _law.current_tick() if _law != null else -1, reason = reason})
	return false


# ---- saved state and replay ----

func snapshot() -> PackedByteArray:
	return _law.snapshot() if fault.is_empty() else PackedByteArray()


## SHA-256 of the exact state, for logs and replay.
func digest() -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(_law.snapshot())
	return hash.finish().hex_encode()


## Whether restore() would take these bytes, checked before the airplane itself changes.
func accepts(bytes: PackedByteArray) -> bool:
	var made: Variant = _new_law(_session.sim.tick)
	return not made is String and made.restore(bytes)


## Continues saved toys. Call it after the session's own restore; the ticks must agree.
func restore(bytes: PackedByteArray) -> bool:
	if not _start_law(_session.sim.tick).is_empty() or not _law.restore(bytes) or _law.current_tick() != _session.sim.tick:
		_start_law(_session.sim.tick)
		return false
	fault = ""
	return true


## What a log needs to continue these toys from the current tick (toy_log.gd).
func recording() -> Dictionary:
	return {revision = Law.REVISION, load = load_config, mount = mount, broken = _broken, state = snapshot(),
		pull = _pull if _pull_tick == _law.current_tick() else PackedFloat64Array()}


## Continues a recording on a replayed flight that stands at the same tick.
func install_recorded(session: Node, recorded: Dictionary, force_reference := false) -> String:
	if recorded.get("revision") != Law.REVISION:
		return "the toys were recorded with another version of their flight law"
	if not Loadout.valid(recorded.get("load")) or not recorded.get("mount") is Dictionary \
			or not recorded.get("broken") is PackedInt32Array or not recorded.get("state") is PackedByteArray:
		return "the recorded toys are damaged"
	replaying = true
	var reason := _fit(session, recorded.load, recorded.mount, force_reference)
	if reason.is_empty():
		reason = "" if restore(recorded.state) and _refresh(session.sim.tick) else "the recorded toys are damaged"
	if reason.is_empty():
		_set_broken(recorded.broken)
		var pull: Variant = recorded.get("pull", PackedFloat64Array())
		if not pull is PackedFloat64Array or (not pull.is_empty() and (pull.size() != 6 \
				or not session.set_carried_load(pull.slice(0, 3), pull.slice(3)))):
			return "the recorded toys are damaged"
		if not pull.is_empty():
			_pull = pull
			_pull_tick = session.sim.tick
	return reason


## Repeats one recorded event at the tick it belongs to. Returns false if the toys refuse it.
func repeat(kind: String, detail: Dictionary) -> bool:
	var tick: int = _law.current_tick()
	if not fault.is_empty() or detail.tick != tick:
		return false
	match kind:
		"press":
			return _law.press(tick)
		"release":
			return _law.release(tick, detail.outlet, true) == 1
		"stop":
			return _law.release(tick, detail.outlet, false) == 0
		"broken":
			_set_broken(detail.solids)
	return true


# ---- drawing ----

## Rows of poses for this frame (Law.POSE_*). After a crash `aftermath_s` runs a display copy that is never saved.
func poses(aftermath_s := 0.0) -> PackedFloat64Array:
	if _session.crash.is_empty() or aftermath_s <= 0.0 or not fault.is_empty():
		_end_aftermath()
		return _law.poses()
	if _after == null:
		var made: Variant = _new_law(_law.current_tick())
		if made is String or not made.restore(_law.snapshot()):
			return _law.poses()
		_after = made
		_after_from = _law.current_tick()
	var goal := mini(_after_from + floori(aftermath_s / Law.H), _after.current_tick() + AFTERMATH_MAX_TICKS)
	while _after.current_tick() < goal:
		var next: int = _after.current_tick() + 1
		var window := PackedFloat64Array()
		if not _window.is_empty(): # the last gust, held
			window = _window.slice(3, 6)
			window.append_array(_window.slice(3, 6))
			window.append((next - 1) * Law.H)
		if _after.advance(next, window) < 0:
			break
	return _after.poses()


func _end_aftermath() -> void:
	_after = null
