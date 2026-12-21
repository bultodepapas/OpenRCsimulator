## FWU-60 / AFC-02-R6. Sample real airplane keys in Main's player session
## during a short, synthetic head-on encounter with one external pilot.
extends SceneTree

const Main := preload("res://main.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Config := preload("res://ai/companions/config.gd")
const Manager := preload("res://ai/companions/manager.gd")
const Field := preload("res://data/field_loader.gd")
const Body := preload("res://physics/rigid_body.gd")
const Math3D := preload("res://physics/math3d.gd")

var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures <= 5:
			printerr("FAIL ", label)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var backend := "native" if args.has("--native") else "gdscript_reference"
	var main := Main.new()
	main.aircraft_id = Catalog.DEFAULT_ID
	main.battery_mode = Catalog.default_battery_mode(main.aircraft_id)
	main.companion_config.enabled = true
	var setup := main._new_flight_setup({"physics-backend": backend})
	main.free()
	var field := Field.load_from()
	if setup.is_empty() or not field.ok:
		quit(1)
		return
	var player: Node = setup.session
	player.setup(setup.path, setup.expected_id)
	if not player.is_flyable() or not player.set_field(field.field):
		player.free()
		quit(1)
		return
	player.reset()
	var fleet := Manager.new()
	var config := Config.defaults()
	config.enabled = true
	config.count = 1
	config.seed = 20261020
	var result := fleet.configure(player, field.field, "club_field", config, false, false)
	_check(result.ok, str(result.get("errors", [])))
	if result.ok:
		_encounter(player, fleet, backend, args.has("--previous-reader"))
	fleet.free()
	player.free()
	quit(int(failures > 0))


func _encounter(player: Node, fleet: Node, backend: String, previous: bool) -> void:
	var agent: Node = fleet.agents[0]
	var pose: Dictionary = agent.pilot.initial_pose()
	var heading: float = pose.heading_rad
	# Same 45 m head-on geometry as test_companions_traffic_lifecycle.
	var start := PackedFloat64Array([pose.north + 45*cos(heading), pose.east + 45*sin(heading), -pose.height_m])
	player.sim.state = Body.make_state(start, PackedFloat64Array([15, 0, 0]),
		Math3D.q_from_euler(heading+PI, 0, 0), PackedFloat64Array([0, 0, 0]))
	var dt: float = player.sim.dt()
	var rolls := PackedFloat64Array()
	var observations := 0
	var avoided := false
	for tick in 36:
		if tick == 0:
			_key(KEY_RIGHT, true)
		elif tick == 12:
			_key(KEY_RIGHT, false)
			_key(KEY_LEFT, true)
		elif tick == 24:
			_key(KEY_LEFT, false)
		var before: PackedFloat64Array = player.sim.state.duplicate()
		player._physics_process(dt)
		var inputs: PackedFloat64Array = player.sim.inputs.duplicate()
		player.sim._physics_process(dt)
		_check(player.stage_backend_identity().backend == backend, "player fallback")
		_check(agent.session.stage_backend_identity().backend == "gdscript_reference", "companion backend")
		_check(player.sim.tick == tick+1 and agent.session.sim.tick == tick+1, "tick alignment")
		_check(player.sim.fault_reason.is_empty() and player.crash.is_empty(), "player stopped")
		_check(agent.failure.is_empty() and agent.session.sim.fault_reason.is_empty()
			and agent.session.crash.is_empty(), "companion stopped")
		_check(player.raw.roll == [1.0, -1.0, 0.0][tick / 12], "key state")
		if tick in [11, 23, 35]:
			rolls.append(player.commands.roll)
		if not fleet._snapshot.is_empty():
			observations += 1
			var sample: Dictionary = fleet._snapshot[0]
			_check(sample.is_player and sample.state == before and sample.command == inputs, "player observation")
			var plan: Dictionary = agent.pilot.snapshot_state()
			_check(plan.planning_tick == tick, "pilot observation time")
			avoided = avoided or plan.has_held_maneuver
	# Each interval is 50 ms. Reversing from +0.1 takes 15 ms to center,
	# leaving 35 ms of travel at 2/s. The previous reader used 4/s both ways.
	var expected := [0.2, 0.0, 0.0] if previous else [0.1, -0.07, 0.0]
	for i in expected.size():
		_check(absf(rolls[i]-expected[i]) < 1e-12, "roll response")
	_check(observations == 9 and observations == fleet.observation_batches and avoided, "avoidance")
	print("FWU-60 ", backend, " roll=", rolls, " observations=", observations,
		" avoided=", avoided, " failures=", failures)
