## TPD-03 / 06. Exercise the opt-in session's real fixed-step commit and restore boundaries.
extends SceneTree

const Ground := preload("res://physics/ground_contact.gd")
const Session := preload("res://accessories/parachute/toy_parachute_session.gd")
const Drop := preload("res://accessories/parachute/toy_parachute_flight.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Weather := preload("res://physics/wind_config.gd")
const STIK_PATH := "res://data/aircraft/jensen_ugly_stik_60.json"
const FIRST := 1 + 48
const SECOND := FIRST + 60


# The first toy's provisional fall succeeds before the second departure fails.
class RefuseDeparture extends "res://accessories/parachute/toy_parachute_field.gd":
	var reads := 0

	func air(pos_ned: PackedFloat64Array, time_s: float) -> PackedFloat64Array:
		reads += 1
		if reads == 2:
			return PackedFloat64Array()
		return super.air(pos_ned, time_s)


var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rotating_outlet()
	var loaded := FieldLoader.load_from()
	_check("stock field loads", loaded.ok)
	if loaded.ok:
		for runway: bool in [true, false]:
			var session := Session.new()
			session.process_mode = Node.PROCESS_MODE_DISABLED
			session.external_controller_selection = true
			session.input_enabled = false
			if not runway:
				_check("seeded turbulence", session.setup_weather(Weather.GENTLE_PRACTICE))
			session.setup(STIK_PATH, Drop.STIK)
			_check("install Club field", session.set_field(loaded.field))
			session.start_choice = Session.START_RUNWAY if runway else Session.START_AIRBORNE
			root.add_child(session)
			session.reset()
			var drop := Drop.new()
			var ready: bool = session.is_flyable() and not session.sim.paused and session.sim.tick == 0 \
				and drop.install(session, PackedFloat64Array([0.55, 0.35]), true, "off")
			_check("install on " + session.start_choice, ready, session.start_error)
			if ready:
				if runway:
					_runway(session)
				else:
					_airborne(session)
			session.free()
		_land_at_club(loaded.field)
	print("Toy parachute session: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _land_at_club(field: Dictionary) -> void:
	var session := Session.new()
	session.process_mode = Node.PROCESS_MODE_DISABLED
	session.input_enabled = false
	session.external_controller_selection = true
	session.setup(STIK_PATH, Drop.STIK)
	var configured := session.set_field(field)
	session.start_choice = Session.START_AIRBORNE
	root.add_child(session)
	session.set_start_altitude(5.0)
	session.reset()
	var drop := Drop.new()
	var active := configured and drop.install(session, PackedFloat64Array([0.35]), false, "auto")
	_check("calm low pass installed", active)
	if active:
		drop.request()
		var phases: Array[String] = []
		var touchdown := -1
		for tick: int in range(1, 1201):
			if not _through(session, tick):
				break
			var frame: Dictionary = drop.model.snapshot()
			var phase: String = frame.slots[0].phase
			if phases.is_empty() or phase != phases.back():
				phases.append(phase)
			if phase == "collapsing" and touchdown < 0:
				touchdown = tick
			if phase == "landed":
				break
		_check("observed packing, opening, collapse and rest above the Club surface",
			phases == ["stowed", "packed", "inflating", "open", "collapsing", "landed"] \
			and drop.model.settled and drop.model.tick == touchdown + 96, str(phases))
		if drop.model.settled and drop.model.remaining == 0:
			var resting: Dictionary = drop.model.checkpoint().slots[0]
			var surface: PackedFloat64Array = session.environment.terrain(resting.position[0], resting.position[1])
			_check("probe at ground, aircraft still flying", resting.material == "ground" and session.crash.is_empty() \
				and absf(resting.position[2] + Drop.Law.PROBE_M + surface[0]) < 1.0e-6)
			if _through(session, drop.model.tick + 24):
				_check("landed position is stable", resting == drop.model.checkpoint().slots[0])
	session.free()


## Every step goes through the simulation's pause gate. The tree never auto-steps this session.
func _through(session: Node, target: int) -> bool:
	var sim: Node = session.sim
	for tick: int in range(sim.tick + 1, target + 1):
		sim._physics_process(sim.dt())
		if sim.tick != tick or session.toy_drop.model.tick != tick or not sim.fault_reason.is_empty():
			_check("paired tick %d" % tick, false, sim.fault_reason)
			return false
	return true


func _runway(session: Node) -> void:
	var drop: RefCounted = session.toy_drop
	drop.request()
	if not _through(session, 1): return
	_check("loaded wheels block release at the accepted endpoint", drop.accepted.denied == 1 \
		and not drop.model.busy and drop.model.remaining == 2 and drop.model.next_due == -1)
	if not _through(session, FIRST): return
	_check("runway denial leaves no deferred departure", drop.model.checkpoint().slots.is_empty())


func _banked_clearance(session: Node) -> void:
	var drop: RefCounted = session.toy_drop
	var body: PackedFloat64Array = session.sim.state.duplicate()
	body[2] = -0.45
	body[6] = sqrt(0.5)
	body[7] = sqrt(0.5)
	body[8] = 0.0
	body[9] = 0.0
	var gear := Ground.compressions(body, session.current_landing_gear(), session.ground_surfaces, session.environment.lake)
	var outlet := Drop.outlet(body, session.aircraft.model.cg_le, drop.installed_mount(), 0, 2)
	_check("banked fixture touches with the wing alone", not gear.is_empty() and Array(gear).max() < 0.0 \
		and outlet.position[2] < -0.035 and session.touches_ground(body))
	_check("wingtip down denies release", drop._clear(body, outlet.position, 0, session.sim.aux) == 0)


func _airborne(session: Node) -> void:
	_banked_clearance(session)
	var drop: RefCounted = session.toy_drop
	var sim: Node = session.sim
	drop.request()
	if not _through(session, FIRST): return
	var first: Dictionary = drop.model.checkpoint()
	_check("first toy separates in flight", first.slots.size() == 1 \
		and first.slots[0].separated == FIRST and drop.model.next_due == SECOND)
	if not _through(session, SECOND - 1): return
	var scheduled: Dictionary = session.checkpoint()
	session.crash = {why = "pre-step guard"}
	sim.set_paused(true)
	_check("pre-step crash freezes the accepted schedule without cancellation", drop.checkpoint() == scheduled.toy_drop)
	session.crash = {}
	sim.set_paused(false)
	sim.set_paused(true)
	sim._physics_process(sim.dt())
	var paused: Dictionary = session.checkpoint()
	_check("pause freezes both clocks and records the pending cancellation",
		sim.tick == SECOND - 1 and drop.model.tick == sim.tick \
		and not scheduled.get("toy_drop", {}).get("cancelled", true) \
		and paused.get("toy_drop", {}).get("cancelled", false))
	sim.set_paused(false)
	if not _through(session, SECOND): return
	_check("cancellation wins on the departure tick", drop.model.remaining == 1 \
		and drop.model.next_due == -1 and drop.model.checkpoint().cancel == SECOND)
	if not _through(session, SECOND + 48): return
	var expected := _boundary(session)
	_check("door closes with first toy still falling", not drop.model.busy and drop.model.remaining == 1 \
		and drop.model.snapshot().slots[0].phase == "inflating")
	var restored: bool = session.restore_checkpoint(bytes_to_var(var_to_bytes(paused)))
	_check("seek restores pending cancellation", restored and sim.paused and drop.checkpoint().cancelled)
	if not restored: return
	sim.set_paused(false)
	if not _through(session, SECOND + 48): return
	_check("cancelled batch resumes byte for byte", expected == _boundary(session))
	restored = session.restore_checkpoint(scheduled)
	_check("restoring an active schedule preserves its next departure",
		restored and sim.paused and not drop.checkpoint().cancelled and drop.model.next_due == SECOND)
	if restored:
		_refused_departure(session)


func _refused_departure(session: Node) -> void:
	var sim: Node = session.sim
	var refusing := RefuseDeparture.new()
	_check("failure fixture keeps the installed field", refusing.configure(session.environment))
	session.toy_drop._field = refusing
	var published: Array[int] = []
	var observe := func(tick: int) -> void: published.append(tick)
	sim.stepped.connect(observe.unbind(5), CONNECT_ONE_SHOT)
	sim.set_paused(false)
	var before := _boundary(session)
	sim._physics_process(sim.dt())
	_check("second departure was attempted after the first toy's fall", refusing.reads == 2)
	_check("rejected preparation explicitly faults and pauses the aircraft",
		sim.paused and sim.fault_reason.contains("toy parachute"), sim.fault_reason)
	_check("rejected endpoint publishes no step and changes neither owner",
		published.is_empty() and sim.tick == SECOND - 1 and before == _boundary(session))


# Faulted kernels intentionally refuse checkpoints. Inspect the accepted data directly.
func _boundary(session: Node) -> PackedByteArray:
	var sim: Node = session.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.continuous, sim.aux, sim.modes,
		sim.inputs, sim.last_loads, sim.last_events, session.toy_drop.checkpoint()])


func _rotating_outlet() -> void:
	# Synthetic CG puts the attachment at (-0.2, -0.03, 0.2) m in body axes.
	# Body rates (1, 2, 3) add (0.49, -0.8, 0.37) m/s before 90-degree yaw.
	var h := sqrt(0.5)
	var body := PackedFloat64Array([10, 4, -90, 12, -2, 1, h, 0, 0, h, 1, 2, 3])
	var outlet := Drop.outlet(body, PackedFloat64Array([0.141, 0.03, 0.047248]), Drop.Mount.resolve(Drop.STIK), 0, 1)
	for axis: int in 3:
		_check("rotated outlet position and velocity axis %d" % axis,
			absf(outlet.position[axis] - [10.03, 3.8, -89.8][axis]) < 1e-12 \
			and absf(outlet.velocity[axis] - [2.8, 12.49, 1.37][axis]) < 1e-12)
