# CR-22a: production crash presentation leaves the flight state authoritative and cleans up per fleet.
# Run: godot --headless --path . --script res://tests/test_crash_integration.gd
extends SceneTree

const MainScene = preload("res://main.tscn")
const Catalog = preload("res://app_state/aircraft_catalog.gd")
const M = preload("res://physics/math3d.gd")
const RB = preload("res://physics/rigid_body.gd")
const HullContact = preload("res://physics/hull_contact.gd")
const CrashDirector = preload("res://render/crash/director.gd")
const CrashPresentationContext = preload("res://render/crash/presentation_context.gd")
const CrashSimulation = preload("res://sim/simulation.gd")
const CrashImpactSnapshot = preload("res://physics/impact_snapshot.gd")
const SceneryCollision = preload("res://sim/scenery_collision.gd")


class CrashFlightSession extends "res://sim/flight_session.gd":
	var shifted := false

	func mass_properties() -> Dictionary:
		var sample := super.mass_properties()
		if shifted:
			sample.finite_fuel = true
			sample.cg_body_m = PackedFloat64Array([0.5, 0.0, 0.0])
		return sample


class QuietWreck extends "res://render/crash/wreck.gd":
	func start(_pose: Transform3D, _velocity: Vector3, _angular_velocity: Vector3, _severity: Dictionary) -> void:
		pass


class QuietEffects extends "res://render/crash/effects.gd":
	func start(_point: Vector3, _velocity: Vector3, _severity: Dictionary, _kerosene: float, _hot: bool, _wind: Vector3) -> void:
		pass

	func apply_energy(_outcome: Dictionary) -> void:
		pass

var _count := 0
var _failures := 0


func _check(label: String, ok: bool) -> void:
	_count += 1
	if not ok:
		_failures += 1
	print(("ok   " if ok else "FAIL ") + label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_director_normal_and_scenery()
	for aircraft_id: String in Catalog.airplane_flyable_ids(): # TT-06: a preview refuses the flight scene (main.gd)
		await _test_aircraft(aircraft_id)
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures else 0)


func _test_aircraft(aircraft_id: String) -> void:
	var base_bus_count: int = AudioServer.bus_count
	var base_root_children: int = root.get_child_count()
	var enabled: Variant = _make_main(aircraft_id, true, "CrashEnabled")
	var disabled: Variant = _make_main(aircraft_id, false, "CrashDisabled")
	var enabled_session: Variant = enabled.get("session")
	var disabled_session: Variant = disabled.get("session")
	if enabled_session == null or disabled_session == null:
		_check("%s: both production sessions initialize" % aircraft_id, false)
		enabled.queue_free()
		disabled.queue_free()
		await process_frame
		await process_frame
		return
	enabled_session.input_enabled = false
	disabled_session.input_enabled = false
	_check("%s: effects-on production path disables legacy auto-restart" % aircraft_id,
		enabled.get("_crash_director") != null and not enabled_session.crash_auto_restart)
	_check("%s: effects-off production path keeps legacy auto-restart" % aircraft_id,
		disabled.get("_crash_director") == null and disabled_session.crash_auto_restart)

	var first_tick: int = enabled_session.sim.tick
	# Catch-up physics ticks may run before this coroutine resumes. Stop at the exact
	# comparison boundary instead of depending on wall-clock scheduling.
	var enabled_stop: int = enabled_session.sim.stop_at_tick
	var disabled_stop: int = disabled_session.sim.stop_at_tick
	enabled_session.sim.stop_at_tick = first_tick + 100
	disabled_session.sim.stop_at_tick = first_tick + 100
	var frame_guard := 0
	while (enabled_session.sim.tick < first_tick + 100 or disabled_session.sim.tick < first_tick + 100) and frame_guard < 500:
		# Native focus loss intentionally pauses production simulations. This controlled
		# healthy-flight phase owns resume; the crash hold assertions below still test pause.
		enabled_session.sim.set_paused(false)
		disabled_session.sim.set_paused(false)
		await physics_frame
		frame_guard += 1
	var enabled_checkpoint: Dictionary = enabled_session.sim.checkpoint()
	var disabled_checkpoint: Dictionary = disabled_session.sim.checkpoint()
	_check("%s: both healthy flights reach the same 100-tick checkpoint" % aircraft_id,
		enabled_session.sim.tick == first_tick + 100 and disabled_session.sim.tick == first_tick + 100)
	_check("%s: healthy flight checkpoint is valid" % aircraft_id,
		not enabled_checkpoint.is_empty() and not disabled_checkpoint.is_empty())
	_check("%s: healthy physics is identical with crash effects on or off through 100 ticks" % aircraft_id,
		enabled_checkpoint == disabled_checkpoint)
	enabled_session.sim.stop_at_tick = enabled_stop
	disabled_session.sim.stop_at_tick = disabled_stop

	disabled.queue_free()
	await process_frame
	await process_frame
	var director: Variant = enabled.get("_crash_director")
	var session: Variant = enabled.get("session")
	if director == null or session == null:
		_check("%s: production crash director exists" % aircraft_id, false)
		enabled.queue_free()
		await process_frame
		await process_frame
		_check("%s: cleanup restores root nodes and audio buses" % aircraft_id,
			root.get_child_count() == base_root_children and AudioServer.bus_count == base_bus_count)
		return

	if director.effects.fragments != null:
		_check("%s: the loaded aircraft selects a debris material" % aircraft_id,
			director.effects.construction in ["wood", "foam", "composite"])
	session.input_enabled = false
	session.set_physics_process(false)
	var airplane: Dictionary = enabled.get("_airplane")
	var source_root: Node3D = airplane.get("root") as Node3D
	var source_propeller: Node3D = airplane.get("propeller") as Node3D
	var source_root_id: int = source_root.get_instance_id() if source_root != null else 0
	var source_propeller_id: int = source_propeller.get_instance_id() if source_propeller != null else 0
	var source_signature: PackedStringArray = _subtree_signature(source_root) if source_root != null else PackedStringArray()
	var hinge_ids: Dictionary = _hinge_ids(airplane)
	var pool_ids: PackedInt64Array = _instance_ids(director.wreck._bodies)
	var twin_id: int = director.wreck._twin.get_instance_id()

	var impact_state: PackedFloat64Array = _place_hull_contact(session)
	_check("%s: generated state intersects this aircraft's own crash hull" % aircraft_id,
		session.touches_ground(impact_state))
	var previous_state: PackedFloat64Array = _tick_before(impact_state)
	var first_impact_tick: int = session.sim.tick
	var previous_continuous: PackedFloat64Array = session.sim.continuous.duplicate()
	session.sim.state = previous_state.duplicate()
	session.sim.previous = previous_state.duplicate()
	session.sim.set_paused(false)
	# Exercise the accepted tick. Glow terminals are evaluated inside post_tick_joint with the incoming
	# live mass snapshot; other families classify the same accepted endpoint in FlightSession.
	session.sim.step()
	var accepted_checkpoint: Dictionary = session.sim.checkpoint()
	var accepted_tick: int = session.sim.tick
	if session.crash.is_empty():
		session._physics_process(session.sim.dt())
	var after_crash: Dictionary = session.sim.checkpoint()
	_check("%s: production detects a typed hull-contact crash" % aircraft_id,
		not session.crash.is_empty() and session.crash.impact.trigger == "hull_contact")
	_check("%s: impact commits exactly one fault-free simulation tick" % aircraft_id,
		accepted_tick == first_impact_tick + 1 and session.sim.tick == accepted_tick
			and session.sim.fault_reason.is_empty() and session.crash.impact.tick == accepted_tick)
	_check("%s: accepted production hull event has an available crossing" % aircraft_id,
		not session.crash.is_empty() and session.crash.impact.crossing != null
			and session.crash.impact.crossing.available)
	_check("%s: crash detection preserves the complete simulation checkpoint" % aircraft_id,
		not accepted_checkpoint.is_empty() and accepted_checkpoint == after_crash)
	if session.glow_is_active() and not session.crash.is_empty():
		var mass_at_tick: Callable = session._contact_mass_sampler(previous_continuous, session.sim.continuous)
		var incoming_properties: Dictionary = mass_at_tick.call(0.0) if mass_at_tick.is_valid() else {}
		var incoming_terminal: Dictionary = HullContact.terminal_at_properties(previous_state,
			session.sim.state, session._hull_contact, incoming_properties)
		var incoming_event: Dictionary = incoming_terminal.get("event", {})
		_check("%s: Glow terminal classification uses the documented incoming live-mass snapshot" % aircraft_id,
			incoming_terminal.get("ok", false) and int(incoming_event.get("index", -1)) == session.crash.impact.point_index
				and str(incoming_event.get("rule", "")) == session.crash.impact.soft_rule)
	director.update(session.sim.dt())
	_check("%s: crash director and disposable wreck presentation become active" % aircraft_id,
		director.active and director.effects._active and director.wreck.stats().started
			and int(director.wreck.stats().active_body_count) > 0)
	_check("%s: source aircraft is hidden while its disposable wreck is active" % aircraft_id,
		not source_root.visible)
	var audio: Variant = director.audio
	var renders_audio := AudioServer.get_driver_name() != "Dummy"
	if renders_audio:
		_check("%s: crash produces at least one audio one-shot" % aircraft_id,
			audio.active_voice_count() > 0)
	else:
		print("skip %s: Dummy has no playback; native integration covers audio" % aircraft_id)

	# Allow the presentation bodies to advance before pausing, then compare their full visible state.
	for _frame in 3:
		await physics_frame
	_check("%s: source-airplane shadow stays hidden during the wreck" % aircraft_id,
		not enabled.get("_shadow").visible)
	var body_snapshot: Array[Dictionary] = _visible_body_snapshot(director.wreck._bodies)
	var emitter_states: Array[bool] = []
	for emitter: CPUParticles3D in director.effects.emitters:
		emitter_states.append(emitter.emitting)
	session.hold("crash-integration")
	director.update(session.sim.dt())
	for _frame in 3:
		await physics_frame
	_check("%s: user hold freezes every visible wreck body" % aircraft_id,
		director.wreck.stats().paused == true and _visible_bodies_unchanged(body_snapshot))
	_check("%s: user hold pauses all particle emitters" % aircraft_id,
		director.effects._paused == true and _emitters_held(director.effects.emitters, emitter_states))
	if renders_audio:
		_check("%s: user hold mutes crash audio" % aircraft_id,
			_audio_is_held(audio))

	var impact_snapshot: RefCounted = session.crash.impact
	var held_ticks: int = int(session.crash.ticks_left)
	var held_simulation: Dictionary = session.sim.checkpoint()
	session.release("crash-integration")
	for _tick in 361:
		session._physics_process(session.sim.dt())
	_check("%s: presentation crash never auto-restarts after 361 physics callbacks" % aircraft_id,
		not session.crash.is_empty() and session.sim.tick == impact_snapshot.tick
			and session.crash.impact == impact_snapshot and session.crash.ticks_left == held_ticks
			and session.sim.checkpoint() == held_simulation and director.active)

	session.reset()
	director.update(session.sim.dt())
	var effects_after_reset: Dictionary = director.effects.stats()
	var wreck_after_reset: Dictionary = director.wreck.stats()
	_check("%s: explicit reset clears report, wreck bodies, marks, particles and fire" % aircraft_id,
		not director.active and director.report.is_empty() and not wreck_after_reset.started
			and int(wreck_after_reset.active_body_count) == 0 and int(effects_after_reset.splinters) == 0
			and int(effects_after_reset.marks) == 0 and float(effects_after_reset.fire) == 0.0
			and _effects_are_clear(director.effects) and _wreck_is_clear(director.wreck))
	_check("%s: explicit reset stops and clears crash audio" % aircraft_id,
		audio.active_voice_count() == 0 and not audio._fire_voice.playing)
	_check("%s: original airplane, propeller and every hinge remain intact after reset" % aircraft_id,
		source_root != null and is_instance_valid(source_root) and source_root.visible
			and source_root.get_parent() == enabled and source_root.get_instance_id() == source_root_id
			and _subtree_signature(source_root) == source_signature
			and source_propeller != null and is_instance_valid(source_propeller)
			and source_propeller.get_instance_id() == source_propeller_id and _hinges_match(airplane, hinge_ids))

	var second_state: PackedFloat64Array = _place_hull_contact(session)
	var second_previous: PackedFloat64Array = _tick_before(second_state)
	var second_tick: int = session.sim.tick
	session.sim.state = second_previous.duplicate()
	session.sim.previous = second_previous.duplicate()
	session.sim.set_paused(false)
	session.sim.step()
	var second_accepted_tick: int = session.sim.tick
	if session.crash.is_empty():
		session._physics_process(session.sim.dt())
	director.update(session.sim.dt())
	_check("%s: second hull event follows one accepted fault-free tick" % aircraft_id,
		second_accepted_tick == second_tick + 1 and session.sim.tick == second_accepted_tick
			and session.sim.fault_reason.is_empty() and not session.crash.is_empty()
			and session.crash.impact.trigger == "hull_contact" and session.crash.impact.tick == second_accepted_tick)
	_check("%s: a second hull crash reuses the prepared wreck body and mesh pools" % aircraft_id,
		director.active and session.crash.impact.trigger == "hull_contact"
			and _instance_ids(director.wreck._bodies) == pool_ids
			and director.wreck._twin.get_instance_id() == twin_id)

	enabled.queue_free()
	await process_frame
	await process_frame
	_check("%s: cleanup leaves no production scene orphan or audio bus" % aircraft_id,
		root.get_child_count() == base_root_children and AudioServer.bus_count == base_bus_count)


## CR-AUD-28 / CR-AUD-11: Director._start grades every snapshot kind against its own contact normal and
## provisions the aftermath scenery for any non-water crash. Prescribed hull-point snapshot: mass 2 kg, inertia
## 1 kg m^2, arm (1,0,0) m, point velocity (7,0,7.2) m/s NED. Oracle: m_eff = 1/(1/m + (r x n)^T I^-1 (r x n)).
func _test_director_normal_and_scenery() -> void:
	var session: Variant = CrashFlightSession.new()
	var sim: Variant = CrashSimulation.new()
	sim.mass = 2.0
	sim.inertia = PackedFloat64Array([1.0, 1.0, 1.0, 0.0, 0.0, 0.0])
	sim.modes = PackedInt64Array([0])
	sim.tick = 1
	session.sim = sim
	session.aircraft = {ok = false, model = {
		propulsion = {kind = "electric"}, reference = {b = 2.0, c = 1.0},
		start_speed = 10.0, crash_hull_components = PackedStringArray(["nose"]),
	}}
	var source := Node3D.new()
	var bindings: Variant = CrashPresentationContext.ModelBindings.new()
	bindings.root = source
	bindings.empty = false
	var context: Variant = CrashPresentationContext.new()
	context.session = session
	context.model_bindings = bindings
	context.field = {}
	context.cg_model = Vector3.ZERO
	context.pose_provider = func() -> Dictionary:
		return {basis = Basis.IDENTITY, pos = Vector3(0.0, 2.0, 0.0)}
	context.wind_provider = func(_t: float) -> Vector3: return Vector3.ZERO
	var director: Variant = CrashDirector.new()
	director.context = context
	director._audio_enabled = false
	var wreck := QuietWreck.new()
	var effects := QuietEffects.new()
	director.wreck = wreck
	director.effects = effects

	var velocity := PackedFloat64Array([7.0, 0.0, 7.2])
	var state: PackedFloat64Array = RB.make_state(PackedFloat64Array([0.0, 0.0, -2.0]), velocity,
		PackedFloat64Array([1.0, 0.0, 0.0, 0.0]), PackedFloat64Array([0.0, 0.0, 0.0]))
	var snapshot: Variant = CrashImpactSnapshot.hull_point(state, 1, PackedFloat64Array([1.0, 0.0, 0.0]), 0)
	session.crash = {impact = snapshot}
	_check("director fixture: prescribed point snapshot and live mass sample",
		snapshot.has_kinematics and snapshot.trigger != "scenery" and bool(session.mass_properties().get("ok", false)))

	var flat: Dictionary = _director_report(director, snapshot, PackedFloat64Array([0.0, 0.0, -1.0]))
	var inv_sqrt2: float = 1.0 / sqrt(2.0)
	var slope: Dictionary = _director_report(director, snapshot, PackedFloat64Array([inv_sqrt2, 0.0, -inv_sqrt2]))
	# Flat: closing 7.2 m/s, m_eff 2/3 kg, normal KE 17.28 J. Slope: closing 0.2/sqrt(2) m/s, m_eff 1 kg, KE 0.01 J.
	_check("flat normal control keeps m_eff 0.666667 kg, 17.28 J, class 2",
		absf(float(flat.effective_mass_kg) - 2.0 / 3.0) < 1.0e-6 and absf(float(flat.normal_energy_j) - 17.28) < 1.0e-6
		and int(flat["class"]) == 2)
	_check("sloped normal uses m_eff 1 kg along the snapshot normal",
		absf(float(slope.effective_mass_kg) - 1.0) < 1.0e-6)
	_check("sloped normal closing speed 0.141421 m/s gives 0.01 J and class 0",
		absf(float(slope.normal_energy_j) - 0.01) < 1.0e-6 and int(slope["class"]) == 0)
	var scaled: Dictionary = _director_report(director, snapshot, PackedFloat64Array([2.0, 0.0, -2.0]))
	_check("a non-unit normal is normalised (same result as the unit slope)",
		absf(float(scaled.normal_energy_j) - float(slope.normal_energy_j)) < 1.0e-9
		and absf(float(scaled.effective_mass_kg) - 1.0) < 1.0e-6)
	var bad_normals: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array([0.0, 0.0, 0.0]),
		PackedFloat64Array([NAN, 0.0, -1.0]), PackedFloat64Array([1.0, 0.0])]
	var fallback_ok := true
	for bad: PackedFloat64Array in bad_normals:
		var report: Dictionary = _director_report(director, snapshot, bad)
		fallback_ok = fallback_ok and absf(float(report.normal_energy_j) - 17.28) < 1.0e-6 and int(report["class"]) == 2
	_check("missing, zero, non-finite or short normals fall back to the flat convention", fallback_ok)
	snapshot.soft_rule = "impact"
	var soft: Dictionary = _director_report(director, snapshot, PackedFloat64Array([inv_sqrt2, 0.0, -inv_sqrt2]))
	snapshot.soft_rule = ""
	_check("a soft-hull rule still floors presentation at class 2 on the sloped normal",
		int(soft["class"]) == 2 and soft.get("soft_rule") == "impact")

	# CR-AUD-11: no world, no provisioning; with a world a ground/hull-triggered crash provisions nearby scenery.
	_check("no collision world provisions no scenery contacts", int(director.stats().scenery_contacts) == 0)
	context.collision_world = {proxies = [{
		id = "test_box", shape = "box", response_class = "rigid", north = 3.0, east = 0.0, down = -1.0,
		half_x = 0.5, half_z = 0.5, half_down = 1.0, sin_heading = 0.0, cos_heading = 1.0,
		bounds_north_min = 2.5, bounds_north_max = 3.5, bounds_east_min = -0.5, bounds_east_max = 0.5,
		bounds_down_min = -2.0, bounds_down_max = 0.0,
	}]}
	_director_report(director, snapshot, PackedFloat64Array([0.0, 0.0, -1.0]))
	_check("a hull-triggered crash provisions the nearby wreck scenery when a world exists",
		str(snapshot.trigger) != "scenery" and int(director.stats().scenery_contacts) == 1)
	_director_report(director, snapshot, PackedFloat64Array([0.0, 0.0, -1.0]))
	_check("restarting replaces rather than accumulates the scenery contacts", int(director.stats().scenery_contacts) == 1
		and director.get_child_count() == 1)

	_gear_reports(director, session)
	director.wreck = null
	director.effects = null
	session.sim = null
	wreck.free()
	effects.free()
	director.free()
	source.free()
	sim.free()
	session.free()


func _gear_reports(director: Variant, session: Variant) -> void:
	# A gear datum is not a rigid impact point. At 2 kg and 4 m/s down, the proxy has 16 J.
	var state := RB.make_state(M.v3(0, 0, -0.09994), M.v3(3, 0, 4), M.q_identity(), M.v3(0, 2, 0))
	var gear := {reach=1.1, contacts=[{name="main_left", position=M.v3(0, -1, 0.2), max_compression=0.1}]}
	var hit := CrashImpactSnapshot.gear_limit(state, 42, gear)
	session.crash = {impact=hit}
	var normal := M.v3(0, 0, -1)
	var flat := _director_report(director, hit, normal)
	_check("gear proxy uses whole mass and never splits off a second impact",
		flat.kinematics_is_proxy and flat.effective_mass_kg == 2.0 and flat.normal_energy_j == 16.0
		and flat.slapdown_energy_j == 0.0 and flat.mass_basis.begins_with("whole aircraft mass"))
	var card: String = director.description()
	_check("gear report identifies the limit without inventing a wheel speed or structural failure",
		card.contains("Left main") and card.contains("100 mm") and card.contains("<0.1 mm")
		and card.contains("Aircraft speed 5.0 m/s") and card.contains("Estimated damage") and not card.contains("collapsed"))
	# Pitch rate about the fixed datum subtracts 1 m/s at the shifted CG.
	session.shifted = true
	var shifted := _director_report(director, hit, normal)
	_check("dynamic gear proxy uses velocity at the selected center of mass",
		shifted.normal_energy_j == 9.0 and shifted.slapdown_energy_j == 0.0 and shifted.effective_mass_kg == 2.0)
	_shifted_reports(director, session, state, normal)
	session.shifted = false
	state[RB.VEL + 2] = -4.0
	hit = CrashImpactSnapshot.gear_limit(state, 43, gear)
	session.crash = {impact=hit}
	var separating := _director_report(director, hit, normal)
	_check("separating motion contributes to aircraft speed but no closing energy",
		separating.normal_energy_j == 0.0 and director.description().contains("Aircraft speed 5.0 m/s"))


func _shifted_reports(director: Variant, session: Variant, state: PackedFloat64Array, normal: PackedFloat64Array) -> void:
	# The same rigid probe moves down at 2 m/s. Its 0.5 m lever arm engages 4/3 kg.
	var hull := CrashImpactSnapshot.hull_point(state, 42, M.v3(1, 0, 0), 0)
	session.crash = {impact=hull}
	var flat := _director_report(director, hull, normal)
	_check("hull grades rigid point energy and bounds slapdown by closing CG energy",
		not flat.kinematics_is_proxy and absf(flat.normal_energy_j - 8.0 / 3.0) < 1e-12
		and absf(flat.slapdown_energy_j - (9.0 - 8.0 / 3.0) * 0.88) < 1e-12)
	# At the swept contact the CG was at 0.25 m, closing at 3.5 m/s. Its kinetic energy was 12.25 J.
	var obstacle := SceneryCollision.Event.new()
	obstacle._state_at_contact = state.duplicate()
	obstacle.contact_mass_properties = session.mass_properties()
	obstacle.contact_mass_properties.cg_body_m = M.v3(0.25, 0, 0)
	obstacle.obstacle_kind = "building"
	obstacle.effective_mass_kg = 16.0 / 17.0
	obstacle.has_kinematics = true
	obstacle.body_point = hull.body_point
	obstacle.point_ned = hull.point_ned
	obstacle.velocity_ned = hull.velocity_ned
	session.crash = {impact=obstacle}
	var swept := _director_report(director, obstacle, normal)
	_check("obstacle slapdown uses the contact sample rather than endpoint CG or datum",
		absf(swept.normal_energy_j - 32.0 / 17.0) < 1e-12
		and absf(swept.slapdown_energy_j - (12.25 - 32.0 / 17.0)) < 1e-12)


func _director_report(director: Variant, snapshot: Variant, normal: PackedFloat64Array) -> Dictionary:
	snapshot.normal_ned = normal
	director._start()
	return director.report.duplicate(true)


func _make_main(aircraft_id: String, effects_enabled: bool, node_name: String) -> Variant:
	var scene: Variant = MainScene.instantiate()
	scene.name = node_name
	scene.set("aircraft_id", aircraft_id)
	scene.set("crash_effects_enabled", effects_enabled)
	scene.set("accident_reports_enabled", false) # This fixture isolates the legacy VFX-on/off contract.
	root.add_child(scene)
	return scene


func _place_hull_contact(session: Variant) -> PackedFloat64Array:
	var state: PackedFloat64Array = session.sim.state.duplicate()
	var attitude: PackedFloat64Array = state.slice(RB.ATT, RB.ATT + 4)
	var hull: PackedFloat64Array = session.aircraft.model.crash_hull
	var deepest_down := -INF
	for index in range(0, hull.size(), 3):
		var point: PackedFloat64Array = PackedFloat64Array([hull[index], hull[index + 1], hull[index + 2]])
		var world_point: PackedFloat64Array = M.q_rotate(attitude, point)
		deepest_down = maxf(deepest_down, world_point[2])
	state[RB.POS + 2] = -deepest_down + 0.001
	# E3d1: production flights use soft hull contacts, so arm a real impact: descending at 20 m/s (C2 or worse at
	# any hull point) instead of a point resting on the ground.
	var v_body: PackedFloat64Array = M.q_rotate(M.q_conj(attitude), PackedFloat64Array([0.0, 0.0, 20.0]))
	for axis in 3:
		state[RB.VEL + axis] = v_body[axis]
		state[RB.RATE + axis] = 0.0
	return state


## The same state one centimetre higher: every hull point is clear of the ground on the previous tick.
func _tick_before(state: PackedFloat64Array) -> PackedFloat64Array:
	var before := state.duplicate()
	before[RB.POS + 2] -= 0.01
	return before


func _visible_body_snapshot(bodies: Array) -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	for body: RigidBody3D in bodies:
		if body.visible:
			snapshot.append({body = body, transform = body.global_transform,
				linear = body.linear_velocity, angular = body.angular_velocity})
	return snapshot


func _visible_bodies_unchanged(snapshot: Array[Dictionary]) -> bool:
	if snapshot.is_empty():
		return false
	for record: Dictionary in snapshot:
		var body: RigidBody3D = record.body as RigidBody3D
		if body == null or not is_instance_valid(body) or not body.freeze \
			or body.global_transform != record.transform or body.linear_velocity != record.linear \
			or body.angular_velocity != record.angular:
			return false
	return true


func _emitters_held(emitters: Array, initial_states: Array[bool]) -> bool:
	if emitters.size() != initial_states.size() or emitters.is_empty():
		return false
	for index in emitters.size():
		var emitter: CPUParticles3D = emitters[index]
		if emitter.speed_scale != 0.0 or emitter.emitting != initial_states[index]:
			return false
	return true


func _audio_is_held(audio: Variant) -> bool:
	if audio.get("_user_paused") != true:
		return false
	var has_impact_voice := false
	for index in audio._voices.size():
		var voice: AudioStreamPlayer3D = audio._voices[index]
		if float(audio._voice_gain[index]) > 0.0:
			has_impact_voice = true
			if voice.volume_db > -79.0:
				return false
	return has_impact_voice


func _effects_are_clear(effects: Variant) -> bool:
	for emitter: CPUParticles3D in effects.emitters:
		if emitter.emitting or emitter.visible or emitter.speed_scale != 1.0:
			return false
	for mark: MeshInstance3D in effects.marks:
		if mark.visible:
			return false
	for decal: Decal in effects.mark_decals:
		if decal.visible:
			return false
	if effects.fragments != null and effects.fragments.multimesh.visible_instance_count != 0:
		return false
	return effects.stats().splinters == 0 and not effects.light.visible


func _wreck_is_clear(wreck: Variant) -> bool:
	for body: RigidBody3D in wreck._bodies:
		if body.visible or not body.freeze or body.collision_layer != 0 or body.collision_mask != 0 \
			or body.linear_velocity != Vector3.ZERO or body.angular_velocity != Vector3.ZERO:
			return false
	return not wreck._twin.visible


func _hinge_ids(airplane: Dictionary) -> Dictionary:
	var ids: Dictionary = {}
	for hinge_name: String in airplane.get("hinges", {}).keys():
		var hinge: Node = _hinge_node(airplane.hinges[hinge_name])
		if hinge != null:
			ids[hinge_name] = hinge.get_instance_id()
	return ids


func _hinges_match(airplane: Dictionary, expected: Dictionary) -> bool:
	var hinges: Dictionary = airplane.get("hinges", {})
	if hinges.size() != expected.size() or hinges.is_empty():
		return false
	for hinge_name: String in expected:
		var hinge: Node = _hinge_node(hinges.get(hinge_name))
		if hinge == null or not is_instance_valid(hinge) or hinge.get_instance_id() != int(expected[hinge_name]):
			return false
	return true


func _hinge_node(value: Variant) -> Node:
	if value is Node:
		return value
	if value is Dictionary:
		return value.get("node") as Node
	return null


func _subtree_signature(node: Node) -> PackedStringArray:
	var signature := PackedStringArray()
	_append_subtree_signature(node, signature)
	return signature


func _append_subtree_signature(node: Node, signature: PackedStringArray) -> void:
	if node == null or not is_instance_valid(node):
		return
	signature.append("%d:%s:%s" % [node.get_instance_id(), node.name, node.get_class()])
	for child: Node in node.get_children():
		_append_subtree_signature(child, signature)


func _instance_ids(nodes: Array) -> PackedInt64Array:
	var ids := PackedInt64Array()
	for node: Node in nodes:
		ids.append(node.get_instance_id())
	return ids
