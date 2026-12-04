extends SceneTree
## NK-11h: the session's collision world is read-only once set_collision_world accepts it, and the native contact reach
## proofs, which copy its proxy bounds once and then follow it by identity, are given only for such a world.
## - Accepted: the world, its proxies array, every proxy and the bins are read-only; the caller's dictionary stays
##   writable and detached; the installation prepares the reach world from it and scenery proofs are given.
## - Each route to a proxy bound after installation. A container write cannot be made (the containers are read-only).
##   A packed leaf written through an alias (a bin's index list) reaches the world but not the bounds: the flight stays
##   byte-identical to its reference-sweep twin. The world replaced by an equal writable copy refuses every scenery
##   proof; replaced through set_collision_world by a frozen copy it is prepared again and proofs return.
## - A proxy moved onto the flight path: with the freeze off, in place (bounds, centre and bins); with it on, by a
##   replacement through set_collision_world. Either way the native flight meets the proxy exactly as its twin that
##   runs every reference sweep, tick for tick. Negative control (the deliberate mutation "skip the freeze but keep
##   trusting identity", test-only): the kernel given the writable world's bounds as before NK-11h misses the moved
##   proxy and the twins diverge.
## - With the freeze off the world stays writable and no scenery proof is given; unedited flights are byte-identical
##   with the freeze on and off.
## Skips (passes) without a verified native library; --require-native fails instead.
## "NK11H_FROZEN_WORLD_NATIVE verdict=pass" is printed only after the native checks pass.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const CollisionWorld := preload("res://scenery/collision_world.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const RB := preload("res://physics/rigid_body.gd")

const AIRCRAFT := ["jensen-das-ugly-stik-60", "f4u-corsair-250"]
const TICKS := 480

var _checks := 0
var _failures := 0
var _field: Dictionary
var _world: Dictionary
var _native_rows := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	var required := OS.get_environment("OPENRC_REQUIRE_NATIVE") == "1" or "--require-native" in OS.get_cmdline_user_args()
	_field = FieldLoader.load_from().field
	var built: Dictionary = CollisionSetup.build(_field)
	_check("collision world builds", built.get("ok", false))
	_world = built.world
	_accepted()
	var status: Dictionary = NativeStage.library_status()
	if not status.get("ok", false):
		if required:
			printerr("FAIL a verified native library is required: ", status)
			quit(1)
			return
		print("NK11H_FROZEN_WORLD_SKIP no verified native library: ", status.get("reason", ""))
		print("native frozen world: %d checks, %d failed" % [_checks, _failures])
		quit(1 if _failures > 0 else 0)
		return
	for id: String in AIRCRAFT:
		_installation(id)
		_routes(id)
		_unedited(id)
		_moved(id, false)
		_moved(id, true)
		_moved(id, false, true)
	Flight.freeze_collision_world = true
	print("native frozen world: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0 and _native_rows > 0:
		print("NK11H_FROZEN_WORLD_NATIVE verdict=pass")
	quit(1 if _failures > 0 or (required and _native_rows == 0) else 0)


## The accepted world's containers are read-only; the caller's are not, and a caller's later edit does not reach it.
func _accepted() -> void:
	var s: Node = Flight.new()
	var caller: Dictionary = _world.duplicate(true)
	_check("set_collision_world accepts the stock world", s.set_collision_world(caller))
	var world: Dictionary = s._collision_world
	var proxies_frozen := true
	for proxy: Dictionary in world.proxies:
		proxies_frozen = proxies_frozen and proxy.is_read_only()
	_check("the accepted world, its proxies, every proxy and the bins are read-only", world.is_read_only()
		and (world.proxies as Array).is_read_only() and proxies_frozen and (world.bins as Dictionary).is_read_only())
	_check("the caller's world stays writable", not caller.is_read_only() and not (caller.proxies as Array).is_read_only())
	var key: String = (caller.bins as Dictionary).keys()[0]
	var alias: PackedInt64Array = caller.bins[key]
	var held: int = world.bins[key][0]
	alias[0] = held + 100000
	_check("a caller's packed alias write does not reach the session's copy", world.bins[key][0] == held)
	var detached: Dictionary = s.collision_world()
	_check("the read view is a writable copy", not detached.is_read_only() and detached == world)
	var timed: Dictionary = _world.duplicate(true)
	var start := Time.get_ticks_usec()
	Flight._freeze_collision_world(timed)
	print("NK11H_FREEZE_COST proxies=%d usec=%d (untimed indication; shared host)" % [timed.proxies.size(),
		Time.get_ticks_usec() - start])
	Flight.freeze_collision_world = false
	_check("with the freeze off set_collision_world accepts the world", s.set_collision_world(_world.duplicate(true)))
	_check("with the freeze off the accepted world stays writable", not (s._collision_world as Dictionary).is_read_only()
		and not (s._collision_world.proxies[0] as Dictionary).is_read_only())
	Flight.freeze_collision_world = true
	s.free()


func _session(id: String, reach: bool) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.start_choice = Flight.START_AIRBORNE
	s.native_contact_reach_enabled = reach
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	s.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
	s.set_field(_field)
	s.set_collision_world(_world)
	s.reset()
	s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.6}
	return s


func _native(s: Node, label: String) -> bool:
	var native: bool = s.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE
	_check(label + " flies natively", native, str(s.stage_backend_status()))
	return native


func _tick(s: Node) -> void:
	var dt: float = s.sim.dt()
	s._physics_process(dt)
	s.sim._physics_process(dt)


## Scenery proof counters for one query at the session's own state (no proxy is near the airborne start).
func _probe(s: Node) -> Dictionary:
	s.native_contact_reach_stats(true)
	var state: PackedFloat64Array = s.sim.state
	var reach: int = s._native_contact_reach(state, state)
	var stats: Dictionary = s.native_contact_reach_stats(true)
	stats.bit = reach & Flight.REACH_SCENERY_CLEAR
	return stats


## The installation prepares a frozen world, and the kernel proves scenery clear from it.
func _installation(id: String) -> void:
	var s := _session(id, true)
	if not _native(s, id + " installation"):
		s.free()
		return
	_native_rows += 1
	var stage: RefCounted = s._native_stage
	_check(id + ": the installation prepared a frozen reach world",
		stage.reach_world_preparations >= 1 and stage.reach_world_unfrozen == 0 and is_same(stage._reach_world, s._collision_world),
		"%d / %d" % [stage.reach_world_preparations, stage.reach_world_unfrozen])
	var stats := _probe(s)
	_check(id + ": a scenery proof is given for the frozen world", stats.bit != 0 and int(stats.get("scenery_clear", 0)) == 1
		and int(stats.get("scenery_unprepared", 0)) == 0, str(stats))
	s.free()
	Flight.freeze_collision_world = false
	s = _session(id, true)
	if _native(s, id + " with the freeze off"):
		stage = s._native_stage
		stats = _probe(s)
		_check(id + ": with the freeze off the world is writable and refused at installation",
			not (s._collision_world as Dictionary).is_read_only() and stage.reach_world_unfrozen >= 1, str(stage.reach_world_unfrozen))
		_check(id + ": with the freeze off no scenery proof is given", stats.bit == 0
			and int(stats.get("scenery_clear", 0)) == 0 and int(stats.get("scenery_unprepared", 0)) == 1, str(stats))
	Flight.freeze_collision_world = true
	s.free()


## Routes to the bounds after installation, freeze on, in a twin pair: A answers with the native reach, B runs every
## reference sweep. Each route is applied to both; they must fly identically.
func _routes(id: String) -> void:
	var pair: Array[Node] = [_session(id, true), _session(id, false)]
	if not _native(pair[0], id + " routes") or not _native(pair[1], id + " routes twin"):
		for s: Node in pair: s.free()
		return
	var a: Node = pair[0]
	var stage: RefCounted = a._native_stage
	var detail := _fly(pair, 60)
	_check(id + ": the twins agree before any route", detail.is_empty(), detail)
	# A bin's packed index list written through an alias: the world changes in place, its bounds do not.
	for s: Node in pair:
		var bins: Dictionary = s._collision_world.bins
		var key: String = _cell_key(s.sim.state[RB.POS], s.sim.state[RB.POS + 1], s.sim.state[RB.POS + 2])
		var alias: PackedInt64Array = bins.get(key, PackedInt64Array())
		if bins.has(key):
			alias.append(0)
		else:
			alias = bins[bins.keys()[0]]
			alias.append(0)
	var stats := _probe(a)
	_check(id + ": a bin alias write keeps the frozen bounds and their proofs", stats.bit != 0
		and stage.reach_world_unfrozen == 0 and is_same(stage._reach_world, a._collision_world), str(stats))
	detail = _fly(pair, 60)
	_check(id + ": after a bin alias write the twins fly identically", detail.is_empty(), detail)
	# The world replaced (bypassing set_collision_world) by an equal writable copy: every scenery proof refuses.
	var frozen: Dictionary = a._collision_world
	for s: Node in pair:
		s._collision_world = frozen.duplicate(true)
	stats = _probe(a)
	_check(id + ": an equal writable world is refused, no scenery proof", stats.bit == 0 and stage.reach_world_unfrozen == 1
		and int(stats.get("scenery_unprepared", 0)) == 1, "%s %d" % [str(stats), stage.reach_world_unfrozen])
	detail = _fly(pair, 60)
	_check(id + ": with a writable world the twins fly identically", detail.is_empty(), detail)
	# Replaced through set_collision_world (same identity, mid-flight): a new frozen copy, prepared again.
	var preparations: int = stage.reach_world_preparations
	for s: Node in pair:
		_check(id + ": set_collision_world replaces the world mid-flight", s.set_collision_world(_world))
	stats = _probe(a)
	_check(id + ": a frozen replacement is prepared again and proves scenery clear", stats.bit != 0
		and stage.reach_world_preparations == preparations + 1 and stage.reach_world_unfrozen == 1
		and (a._collision_world as Dictionary).is_read_only(), "%s %d" % [str(stats), stage.reach_world_preparations])
	detail = _fly(pair, 60)
	_check(id + ": after the replacement the twins fly identically", detail.is_empty(), detail)
	for s: Node in pair: s.free()


## Unedited flights with the freeze on and off (native reach on both) are byte-identical; off gives no scenery proof.
func _unedited(id: String) -> void:
	var on := _session(id, true)
	Flight.freeze_collision_world = false
	var off := _session(id, true)
	Flight.freeze_collision_world = true
	if not _native(on, id + " unedited") or not _native(off, id + " unedited, freeze off"):
		on.free()
		off.free()
		return
	on.native_contact_reach_stats(true)
	off.native_contact_reach_stats(true)
	var detail := _fly([on, off], TICKS)
	_check(id + ": %d ticks byte-identical with the freeze on and off" % TICKS, detail.is_empty(), detail)
	var on_stats: Dictionary = on.native_contact_reach_stats()
	var off_stats: Dictionary = off.native_contact_reach_stats()
	_check(id + ": the freeze on proves scenery clear, off never", int(on_stats.get("scenery_clear", 0)) > 0
		and int(off_stats.get("scenery_clear", 0)) == 0 and int(off_stats.get("scenery_unprepared", 0)) > 0,
		"%s / %s" % [str(on_stats), str(off_stats)])
	print("NK11H_UNEDITED %s on=%s off=%s" % [id, str(on_stats), str(off_stats)])
	on.free()
	off.free()


## A proxy moved onto the flight path 20 m ahead after installation: in place with the freeze off, by a replacement
## through set_collision_world with it on. The native flight must meet it exactly as its reference-sweep twin does.
## `trusted`: the negative control; the kernel is given the writable world's bounds, as without NK-11h.
func _moved(id: String, freeze: bool, trusted := false) -> void:
	Flight.freeze_collision_world = freeze
	var pair: Array[Node] = [_session(id, true), _session(id, false)]
	Flight.freeze_collision_world = true
	var label := "%s moved proxy, freeze %s%s" % [id, "on" if freeze else "off", ", trusted (mutation)" if trusted else ""]
	if not _native(pair[0], label) or not _native(pair[1], label + " twin"):
		for s: Node in pair: s.free()
		return
	for s: Node in pair:
		var body: PackedFloat64Array = s.sim.state.duplicate()
		_level(body, 20.0)
		s.sim.reset(body)
	var detail := _fly(pair, 10)
	_check(label + ": the twins agree before the move", detail.is_empty(), detail)
	var a: Node = pair[0]
	if trusted:
		_check(label + ": the kernel takes the writable world's bounds",
			bool(a._native_stage._native.prepare_reach_world(a._collision_world.proxies)))
	var index := _tallest(a._collision_world.proxies)
	var target := PackedFloat64Array([a.sim.state[RB.POS] + 20.0, a.sim.state[RB.POS + 1], a.sim.state[RB.POS + 2]])
	for s: Node in pair:
		if freeze:
			var edited: Dictionary = (s._collision_world as Dictionary).duplicate(true)
			_move(edited, index, target)
			_check(label + ": set_collision_world accepts the moved proxy", s.set_collision_world(edited))
		else:
			_move(s._collision_world, index, target)
	var stage: RefCounted = a._native_stage
	detail = _fly(pair, TICKS)
	var hit: bool = a._last_scenery_event != null or not a.crash.is_empty() or not a.sim.fault_reason.is_empty()
	if trusted:
		var b: Node = pair[1]
		var reference_hit: bool = b._last_scenery_event != null or not b.crash.is_empty() or not b.sim.fault_reason.is_empty()
		_check(label + ": the stale proof is detected: the twins diverge and only the reference meets the proxy",
			not detail.is_empty() and reference_hit, detail)
		print("NK11H_MUTATION %s detected=%s native_hit=%s reference_hit=%s first=%s" % [id, not detail.is_empty(), hit,
			reference_hit, detail])
		for s: Node in pair: s.free()
		return
	_check(label + ": the native flight meets the moved proxy exactly as the reference sweeps", detail.is_empty(), detail)
	_check(label + ": the moved proxy is hit", hit, "%s %s" % [str(a.crash.keys()), a.sim.fault_reason])
	_check(label + ": the reach world was %s" % ("prepared again" if freeze else "never trusted"),
		stage.reach_world_unfrozen == (0 if freeze else 1), str(stage.reach_world_unfrozen))
	print("NK11H_MOVED %s freeze=%s hit=%s crash=%s stats=%s" % [id, freeze, hit, str(a.crash.keys()),
		str(a.native_contact_reach_stats())])
	for s: Node in pair: s.free()


## Fly both sessions `ticks` ticks (stopping at a crash or fault); "" when every tick agrees, else the first difference.
func _fly(sessions: Array, ticks: int) -> String:
	for tick: int in ticks:
		for s: Node in sessions:
			_tick(s)
		var a: Node = sessions[0]
		var b: Node = sessions[1]
		if var_to_bytes([a.sim.tick, a.sim.state, a.sim.continuous, a.sim.aux, a.sim.fault_reason, a.crash.keys(),
				a._contact_events, a.sim.last_events]) != var_to_bytes([b.sim.tick, b.sim.state, b.sim.continuous, b.sim.aux,
				b.sim.fault_reason, b.crash.keys(), b._contact_events, b.sim.last_events]):
			return "tick %d: %s / %s" % [a.sim.tick, str(a.sim.state.slice(0, 3)), str(b.sim.state.slice(0, 3))]
		if not a.crash.is_empty() or not a.sim.fault_reason.is_empty():
			break
	return ""


## Move proxy `index` so its bounds' centre is `target`: centre and bounds shifted alike, and its index added to the
## bins of every cell the new bounds cover (CollisionWorld's 32 m cells), so the reference sweep can find it there.
func _move(world: Dictionary, index: int, target: PackedFloat64Array) -> void:
	var proxy: Dictionary = world.proxies[index]
	var shift := PackedFloat64Array()
	for axis: Array in [["north", 0], ["east", 1], ["down", 2]]:
		var low: float = proxy["bounds_%s_min" % axis[0]]
		var high: float = proxy["bounds_%s_max" % axis[0]]
		shift.append(target[axis[1]] - (low + high) * 0.5)
	for axis: Array in [["north", 0], ["east", 1], ["down", 2]]:
		var delta: float = shift[axis[1]]
		proxy[axis[0]] = float(proxy[axis[0]]) + delta
		proxy["bounds_%s_min" % axis[0]] = float(proxy["bounds_%s_min" % axis[0]]) + delta
		proxy["bounds_%s_max" % axis[0]] = float(proxy["bounds_%s_max" % axis[0]]) + delta
	var cell: float = float(world.cell_size_m)
	var bins: Dictionary = world.bins
	for n: int in range(floori(float(proxy.bounds_north_min) / cell), floori(float(proxy.bounds_north_max) / cell) + 1):
		for e: int in range(floori(float(proxy.bounds_east_min) / cell), floori(float(proxy.bounds_east_max) / cell) + 1):
			for d: int in range(floori(float(proxy.bounds_down_min) / cell), floori(float(proxy.bounds_down_max) / cell) + 1):
				var key := "%d,%d,%d" % [n, e, d]
				var list: PackedInt64Array = bins.get(key, PackedInt64Array()).duplicate()
				list.append(index)
				bins[key] = list


func _cell_key(north: float, east: float, down: float) -> String:
	return "%d,%d,%d" % [floori(north / CollisionWorld.CELL_SIZE_M), floori(east / CollisionWorld.CELL_SIZE_M),
		floori(down / CollisionWorld.CELL_SIZE_M)]


func _tallest(proxies: Array) -> int:
	var best := 0
	for i: int in proxies.size():
		var proxy: Dictionary = proxies[i]
		var top: Dictionary = proxies[best]
		if float(proxy.bounds_down_max) - float(proxy.bounds_down_min) > float(top.bounds_down_max) - float(top.bounds_down_min):
			best = i
	return best


## Level attitude heading north at `forward` m/s, no rotation; position kept.
func _level(body: PackedFloat64Array, forward: float) -> void:
	body[RB.ATT] = 1.0
	for axis: int in range(1, 4):
		body[RB.ATT + axis] = 0.0
	body[RB.VEL] = forward
	body[RB.VEL + 1] = 0.0
	body[RB.VEL + 2] = 0.0
	for axis: int in 3:
		body[RB.RATE + axis] = 0.0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])
