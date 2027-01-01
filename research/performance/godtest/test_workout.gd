extends SceneTree
## Fly the workout headless with any airplanes: `-- a10-thunderbolt impulso-xl` (default: the stock Stik).
## Add phase names to fly only those: `-- mega-stick full_throttle`. Prints one WORKOUT line per phase. It fails when a phase refuses, never ends or ends without its evidence.
const Pilot := preload("pilot.gd")
const Session := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Field := preload("res://data/field_loader.gd")
const Weather := preload("res://physics/wind_config.gd")
var failures := 0
var phases: Array = Pilot.Workout.PHASES


func _initialize() -> void:
	var wanted := PackedStringArray()
	var only: Array = []
	for argument: String in OS.get_cmdline_user_args():
		if argument in Pilot.Workout.PHASES: only.append(argument)
		else: wanted.append(argument)
	if not only.is_empty(): phases = only
	if wanted.is_empty(): wanted = PackedStringArray([Pilot.STIK])
	var field: Dictionary = Field.load_from().field
	var flown := 0
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		if not entry.id in wanted: continue
		flown += 1
		_fly(entry, field)
	if flown != wanted.size():
		failures += 1
		printerr("FAIL unknown airplane in ", wanted)
	print("GOD_WORKOUT_TESTS: %d airplanes, %d failed" % [flown, failures])
	quit(0 if failures == 0 else 1)


func _fly(entry: Dictionary, field: Dictionary) -> void:
	var session := Session.new()
	session.crash_auto_restart = false
	session.setup_stage_backend("native")  # as the game does; `reason` below says why a flight used the reference
	session.setup(entry.data, entry.id)
	session.set_field(field)
	session.setup_weather(Weather.defaults())
	session.start_choice = Session.START_AIRBORNE
	session.trim_throttle = Session.CRUISE_TRIM_THROTTLE  # the launch the game uses: faster than the reference trim
	session.reset()
	var pilot := Pilot.new()
	var ready: Dictionary = pilot.configure(session, field, {}, {aircraft = entry.id, sample_s = 8, phases = phases})
	if not ready.ok:
		failures += 1
		printerr("FAIL %s %s %s" % [entry.id, ready.reason, session.start_error])
		session.free()
		return
	session.read_raw = pilot.read_raw
	for phase: String in ["recover"] + phases:
		var begun: Dictionary = pilot.begin_phase(phase)
		var first: int = session.sim.tick
		while begun.ok and not pilot.done and not pilot.failed and session.crash.is_empty() and session.sim.fault_reason.is_empty() \
				and session.sim.tick - first < 72000:
			session._physics_process(session.sim.dt())
			session.sim.step()
		var problem: String = str(begun.get("reason", pilot.reason))
		if not session.crash.is_empty(): problem = "crash: " + str(session.crash).left(160)
		elif not session.sim.fault_reason.is_empty(): problem = session.sim.fault_reason
		var good: bool = begun.ok and pilot.done and problem.is_empty() and (phase == "recover" or pilot.workout.kind == phase)
		print("WORKOUT ", JSON.stringify({aircraft = entry.id, phase = phase, ok = good, problem = problem,
			sim_s = (session.sim.tick - first) * session.sim.dt(), backend = session.stage_backend_identity().get("backend", ""), reason = session.stage_backend_error,
			workout = pilot.workout.receipt() if phase != "recover" and pilot.workout != null else {}}))
		if not good:
			failures += 1
			break
	session.free()
