## TPD-03 / 06. Drive the actual Main input, flight, paired checkpoint and restart paths.
extends SceneTree

const Main := preload("res://main.gd")
const REQUEST_TICK := 2
const FIRST := REQUEST_TICK + 48
const SECOND := REQUEST_TICK + 108

var _checks := 0
var _failures := 0
var _baseline: Array[PackedByteArray] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	for enabled: bool in [false, true]:
		var args := PackedStringArray(["--start=airborne", "--physics-backend=gdscript_reference",
			"--weather=turbulent", "--rc_track=off", "--soundscape=off", "--smoke=off",
			"--accident-report=off", "--crash-effects=off"])
		if enabled:
			args.append_array(PackedStringArray(["--toy-parachutes", "--toy-batch"]))
		var flight: Node = Main.new()
		# Keep the real session and all signal handlers. Only this fixture drives ticks.
		flight.process_mode = Node.PROCESS_MODE_DISABLED
		flight.external_controller_selection = true
		flight.set_user_args(args)
		root.add_child(flight)
		var deadline := Time.get_ticks_msec() + 120000
		while not flight.startup_complete and flight.startup_error.is_empty() and Time.get_ticks_msec() < deadline:
			await process_frame
		var started: bool = flight.startup_complete and flight.startup_error.is_empty() \
			and is_instance_valid(flight.session) and flight.session.is_flyable()
		_check("ready stock flight", started, str(flight.startup_error))
		if started:
			var session: Node = flight.session
			_check("airborne Ugly Stik on reference backend", flight.aircraft_id == "jensen-das-ugly-stik-60" \
				and session.start_choice == "airborne" and session.sim.tick == 0 and not session.sim.paused \
				and session.stage_backend_identity().backend == "gdscript_reference")
			if enabled:
				_equipped(flight)
			else:
				_ordinary(flight)
		if flight.recorder != null:
			flight.recorder.detach()
		var owner: WeakRef = weakref(flight._toy_drop) if flight._toy_drop != null else null
		flight.free()
		await process_frame
		_check("flight releases its drop controller", owner == null or owner.get_ref() == null)
	print("Toy parachute flight: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _key(flight: Node, code: int, echo := false, shift := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	event.echo = echo
	event.shift_pressed = shift
	flight._unhandled_input(event)


func _ordinary(flight: Node) -> void:
	_check("ordinary flight keeps the legacy checkpoint", flight._toy_drop == null and flight.flight_log != null \
		and flight.checkpoint().get("format") == "openrc-visual-checkpoint v1" \
		and not flight.session.checkpoint().has("toy_drop"))
	var sim: Node = flight.session.sim
	for tick: int in range(SECOND + 1):
		if tick == REQUEST_TICK:
			_key(flight, KEY_I)
		if tick > 0:
			sim.step()
		var record: Dictionary = sim.checkpoint()
		if sim.tick != tick or not sim.fault_reason.is_empty() or record.is_empty():
			_check("ordinary flight tick %d" % tick, false, sim.fault_reason)
			return
		_baseline.append(var_to_bytes(record))
	_check("I leaves ordinary flight unequipped", flight._toy_drop == null)


func _advance(flight: Node, target: int) -> bool:
	var sim: Node = flight.session.sim
	for tick: int in range(sim.tick + 1, target + 1):
		sim.step()
		if sim.tick != tick or not sim.fault_reason.is_empty() or flight._toy_drop.model.tick != tick \
				or not flight._toy_drop.failure.is_empty():
			_check("accepted aircraft and accessory endpoint %d" % tick, false,
				str([sim.fault_reason, flight._toy_drop.failure, flight._toy_drop.model.tick]))
			return false
		if var_to_bytes(sim.checkpoint()) != _baseline[tick]:
			_check("unchanged aircraft checkpoint at tick %d" % tick, false)
			return false
	_check("aircraft and accessory match through tick %d" % target, sim.tick == target)
	return true


func _equipped(flight: Node) -> void:
	_check("batch installed from launch arguments", flight._toy_drop != null \
		and flight._toy_drop.model.remaining >= 2 and flight._toy_drop.failure.is_empty())
	if flight._toy_drop == null or _baseline.size() != SECOND + 1:
		return
	_check("legacy recorder unavailable even through the debug bridge", flight.flight_log == null)
	var initial: Dictionary = flight._toy_drop.model.checkpoint()
	_check("assigned button is accepted", flight.controller_action("toy_release"))
	flight.discard_toy_press() # selection changed before the aircraft advanced
	_check("identical tick-zero aircraft", var_to_bytes(flight.session.sim.checkpoint()) == _baseline[0])
	_key(flight, KEY_I, true)
	_key(flight, KEY_I, false, true)
	if not _advance(flight, REQUEST_TICK - 1): return
	_check("echo and modified I do not arm release", not flight._toy_drop.model.busy)
	_key(flight, KEY_I)
	_check("input alone cannot advance the door", not flight._toy_drop.model.busy)
	if not _advance(flight, REQUEST_TICK): return
	_check("accepted I starts the batch", flight._toy_drop.model.next_due == FIRST)
	if not _advance(flight, FIRST - 1): return
	_check("nothing leaves early", flight._toy_drop.model.checkpoint().slots.is_empty())
	if not _advance(flight, FIRST): return
	var first: Dictionary = flight._toy_drop.model.checkpoint()
	_check("first separation at k + 48", first.slots.size() == 1 and first.slots[0].separated == FIRST \
		and flight._toy_drop.model.next_due == SECOND)
	if first.slots.is_empty() or not _advance(flight, FIRST + 1): return
	_check("toy samples exactly one midpoint turbulence interval", _midpoint_wind(flight, first.slots[0]))
	if not _advance(flight, SECOND - 1): return
	var saved: Dictionary = flight.checkpoint()
	var paired: bool = saved.get("format") == "openrc-visual-checkpoint v1" and saved.has("payload_sha256") \
		and saved.get("physics", {}).get("toy_drop", {}).get("model", {}) == flight._toy_drop.model.checkpoint()
	_check("paired save during inflation with one departure pending", paired \
		and flight._toy_drop.model.snapshot().slots[0].phase == "inflating" \
		and flight._toy_drop.model.checkpoint().slots.size() == 1)
	if not paired or not _advance(flight, SECOND): return
	var second: Dictionary = flight._toy_drop.model.checkpoint()
	_check("second separation at k + 108", second.slots.size() == 2 and second.slots[1].separated == SECOND)
	var before := var_to_bytes(flight.checkpoint())
	var bad: Dictionary = saved.duplicate(true)
	bad.physics.toy_drop.model.tick += 1
	_check("altered payload leaves both owners unchanged", not flight.restore_checkpoint(bad).ok \
		and var_to_bytes(flight.checkpoint()) == before)
	var bad_session: Dictionary = flight.session.checkpoint()
	bad_session.toy_drop.model.tick += 1
	_check("session independently refuses a mismatched accessory tick",
		not flight.session.restore_checkpoint(bad_session) and var_to_bytes(flight.checkpoint()) == before)
	flight._toy_drop.present(1.0, 0.0, 1.0, true)
	_check("second toy visible before seeking", flight._toy_drop._view._toys[1].body.visible)
	var restored: Dictionary = flight.restore_checkpoint(bytes_to_var(var_to_bytes(saved)))
	_check("paired restore rewinds both owners", restored.ok and flight.session.sim.tick == SECOND - 1 \
		and flight._toy_drop.model.tick == SECOND - 1 and flight._toy_drop.model.next_due == SECOND, str(restored))
	if not restored.ok: return
	_check("paused seek redraws the two sides of the door immediately", flight._toy_drop._view._toys[0].body.visible \
		and not flight._toy_drop._view._toys[1].body.visible and flight._toy_drop._view._toys[1].band.visible)
	flight.session.sim.set_paused(false)
	if not _advance(flight, SECOND): return
	_check("restored departure repeats bit for bit", var_to_bytes(flight._toy_drop.model.checkpoint()) == var_to_bytes(second))
	flight._toy_drop.present(0.5, 1.0, 1.0, true)
	_check("both toys visible before restart", flight._toy_drop._view._toys[1].body.visible)
	# Pause / Workshop temporarily detaches a flight even if the next trial is refused.
	var owner: RefCounted = flight._toy_drop
	var before_detach: Dictionary = owner.model.checkpoint()
	flight.set_tentative_detach(true)
	root.remove_child(flight)
	flight.set_tentative_detach(false)
	root.add_child(flight)
	_check("reattach preserves the same pod and deployed toys", flight._toy_drop == owner \
		and flight._airplane.root.has_node("ToyPod") and flight.has_node("ToyDrops/Toy1") \
		and owner.model.checkpoint() == before_detach)
	_key(flight, KEY_R)
	_check("R restarts with a closed door and all toys stowed", flight.session.sim.tick == 0 \
		and flight._toy_drop.failure.is_empty() and flight._toy_drop.model.checkpoint() == initial)
	_check("restart stows both toys before the next frame", not owner._view._toys[0].body.visible \
		and not owner._view._toys[1].body.visible and owner._view._toys[0].band.visible)
	if not _advance(flight, 4): return
	flight._toy_drop.present(0.75, 0.0, 1.0, true)
	_check("restart clears the visible toys even after skipped frames", \
		not flight._toy_drop._view._toys[0].body.visible and not flight._toy_drop._view._toys[1].body.visible)


## Recover the wind seen by the first falling toy. Compare with the weather
## background plus the mean of the two committed noise endpoints.
func _midpoint_wind(flight: Node, released: Dictionary) -> bool:
	var sim: Node = flight.session.sim
	var offset: int = flight.session.turbulence_index()
	var dt: float = sim.dt()
	if sim.aux.size() != offset + 7 or absf(sim.aux[offset + 6] - FIRST * dt) > 1e-12:
		return false
	var mid: PackedFloat64Array = released.position.duplicate()
	for axis: int in 3:
		mid[axis] += released.velocity[axis] * (dt * 0.5)
	var base: PackedFloat64Array = flight.session.environment.weather.sample_world(mid, (FIRST + 0.5) * dt)
	var toy: Dictionary = flight._toy_drop.model.checkpoint().slots[0]
	for axis: int in 3:
		var mean: float = (sim.aux[offset + axis] + sim.aux[offset + 3 + axis]) * 0.5
		var seen: float = toy.flow[axis] + toy.velocity[axis]
		if not is_finite(base[axis]) or absf(seen - base[axis] - mean) > 1e-11:
			return false
	return true
