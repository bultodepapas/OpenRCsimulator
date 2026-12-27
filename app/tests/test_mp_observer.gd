## MP-PUB-00a/01a. Real staged Club launch, deterministic wall clock and a
## prescribed hull strike. No network calls or changes to the activity shell.
extends SceneTree

const Main := preload("res://main.gd")
const Club := preload("res://landscapes/club_field/landscape.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Observer := preload("res://networking/flight_observer.gd")
const ClubFlight := preload("res://networking/club_flight.gd")
const Flight := preload("res://sim/flight_session.gd")
const Math3 := preload("res://physics/math3d.gd")

var checks := 0
var failed := 0
var clock_usec := 100_000


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", label)


func _run() -> void:
	preload("res://scenery/rc_track_option.gd").set_preference("off")
	var main := Main.new()
	main.interactive_start = true
	main.aircraft_id = Catalog.DEFAULT_ID
	main.user_args = PackedStringArray(["--soundscape=off", "--rt=off", "--smoke=off", "--start=airborne"])
	if OS.get_name() == "macOS":
		main.user_args.append("--physics-backend=gdscript_reference")
	main.startup_checkpoint = func(_label: String) -> bool: return true
	root.add_child(main)
	if not main.startup_complete:
		await main.startup_finished
	var flight: Flight = main.session
	check("staged Club launch " + main.startup_error, main.startup_error.is_empty() and flight != null)
	if flight != null:
		check("held stock Stik", main.landscape_id == Club.ID and flight.ground_field_id == Club.RUNWAY_FIELD_ID
			and flight.holds.has("loading") and flight.sim.paused and flight.weather_is_calm()
			and flight.rc_track_context().is_empty() and main.companion_status().active == 0)
		print("MP-PUB Club ", JSON.stringify({landscape = main.landscape_id, field = flight.ground_field_id,
			field_sha256 = FileAccess.get_sha256(Club.FIELD_PATH), world = flight.collision_world().get("identity"),
			lake = flight.lake_context().get("identity"),
			aircraft = flight.aircraft.model.id, input = flight.aircraft.input_identity.sha256,
			manifest = main._airplane.model_manifest_sha256, backend = flight.stage_backend_status(),
			weather = flight.weather_configuration(), holds = flight.holds}))
		_geometry(flight.collision_world())
		_transitions(flight)
	main.free()
	print("MP-PUB observer: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)


func _geometry(world: Dictionary) -> void:
	check("stock room geometry", ClubFlight.room_geometry(world)
		== "d437feba14289ee8210fc7611f83e2f084d999771155ebc4c127533bd72fc62c")
	var proxy: Dictionary = world.proxies[0]
	var fixture := {format = world.format, cell_size_m = world.cell_size_m, proxies = [proxy]}
	var original := fixture.duplicate(true)
	var expected := ClubFlight.room_geometry(fixture)
	check("normalization leaves local proxies untouched", fixture == original)
	var named := {}
	for key: Variant in proxy:
		named[StringName(key)] = proxy[key]
	check("key representation does not change room geometry", ClubFlight.room_geometry(
		{format = world.format, cell_size_m = world.cell_size_m, proxies = [named]}) == expected)
	proxy.sin_heading = 0.7213599854087691
	proxy.bounds_north_max = 776.8665760630316
	var linux := ClubFlight.room_geometry(fixture)
	proxy.sin_heading = 0.721359985408769
	proxy.bounds_north_max = 776.8665760630317
	check("platform trig and derived bounds agree", linux == ClubFlight.room_geometry(fixture))
	check("different orientation refused", linux != expected)
	proxy.bounds_north_max += 0.000001
	check("different extent refused", linux != ClubFlight.room_geometry(fixture))
	proxy.bounds_north_max -= 0.000001
	proxy.east += 1.0e-10
	check("position stays exact", linux != ClubFlight.room_geometry(fixture))
	proxy.east = original.proxies[0].east
	proxy.damage_id += "-other"
	check("different contact identity refused", linux != ClubFlight.room_geometry(fixture))


func _transitions(flight: Flight) -> void:
	var observer := Observer.new(func() -> int: return clock_usec)
	var sim: Node = flight.sim
	var listeners: int = sim.stepped.get_connections().size()
	check("bind after loading", observer.attach(flight))
	var initial := observer.take()
	check("initial held observation", initial.get("status") == "held" and initial.tick == 0 and initial.epoch == 1)
	if initial.is_empty():
		return
	initial.position.fill(INF)
	initial.surfaces.elevator = NAN
	check("detached sample", is_finite(sim.state[0]) and is_finite(flight.surface_angles_deg().elevator))
	clock_usec += 10_000_000
	flight.release("loading")
	check("release alone cannot resume or restamp", sim.paused and observer.take().is_empty())
	flight.resume()
	var active := observer.take()
	check("explicit resume reobserves frozen tick", active.get("status") == "active" and active.tick == 0
		and active.epoch == 2 and active.capture_usec == clock_usec)
	for i in 4:
		clock_usec += 4000
		sim.step()
	check("no early motion", observer.take().is_empty())
	var accepted_at := clock_usec
	clock_usec += 250_000
	var pose := observer.take()
	check("stall coalesces, preserves capture time", pose.get("tick") == 4 and pose.capture_usec == accepted_at
		and pose.position == sim.state.slice(0, 3) and pose.attitude == sim.state.slice(6, 10)
		and pose.rpm == sim.aux[0] and pose.surfaces == flight.surface_angles_deg() and observer.take().is_empty())
	flight.hold("menu")
	var held := observer.take()
	check("immediate hold preserves pose time", held.get("status") == "held" and held.capture_usec == accepted_at)
	check("no midflight attach", not Observer.new().attach(flight))
	var prior := flight.last_transition()
	var refused := flight.try_runway_start(NAN, 0.0, 0.0)
	check("refused restart preserves held flight", not refused.ok and flight.last_transition() == prior
		and sim.tick == 4 and observer.take().is_empty() and observer.failure.is_empty())
	flight.reset()
	var restart := observer.take()
	check("committed held restart", restart.get("epoch") == 3 and restart.tick == 0 and restart.status == "held")
	var saved := flight.checkpoint()
	flight.release("menu")
	flight.resume()
	observer.take()
	_crash(flight, observer, 4)
	flight.hold("menu")
	flight.reset()
	check("committed crash restart", observer.take().get("epoch") == 5)
	# Strict hull contacts publish the pause inside stepped. With the default
	# soft policy on this Stik the next session guard observes the contact.
	flight.soft_hull_contacts = false
	flight.release("menu")
	flight.resume()
	observer.take()
	_crash(flight, observer, 6)
	flight.soft_hull_contacts = true
	flight.hold("menu")
	flight.reset()
	check("restore requires readmission", flight.restore_checkpoint(saved) and observer.take().is_empty()
		and not observer.failure.is_empty())
	var generation := observer.generation
	observer.detach()
	observer.detach()
	check("teardown retires binding", observer.generation > generation and observer.take().is_empty()
		and sim.stepped.get_connections().size() == listeners)
	flight.reset()
	check("fresh held binding", observer.attach(flight) and observer.take().get("tick") == 0)
	check("weather publication closes binding", flight.setup_weather(flight.weather_configuration())
		and observer.take().is_empty() and not observer.failure.is_empty())
	flight.reset()
	check("fresh after weather", observer.attach(flight) and observer.take().get("tick") == 0)
	var during := []
	sim.stepped.connect(func(_k, _t, _s, _l, _i, _a): during.append(observer.take()), CONNECT_ONE_SHOT)
	flight.resetting.connect(func() -> void: sim.mass = 0.0, CONNECT_ONE_SHOT)
	flight.reset()
	check("publication fault suppresses spawn", sim.paused and not sim.fault_reason.is_empty()
		and during == [{}] and observer.take().is_empty() and not observer.failure.is_empty())
	observer.detach()
	flight.reset()
	var fresh := Observer.new()
	check("real clock sample", fresh.attach(flight) and fresh.take().get("capture_usec", 0) > 0)
	generation = fresh.generation
	for i in 50:
		fresh.detach()
		check("rebind without duplicate subscriptions", fresh.attach(flight)
			and sim.stepped.get_connections().size() == listeners + 1)
	check("no stale callbacks", fresh.generation > generation)
	fresh.detach()
	# Several physics steps and even an entire pause can occur between
	# presentation frames. The reliable baselines must survive both cases.
	check("bind before deferred polling", observer.attach(flight))
	flight.release("menu")
	flight.resume()
	var resumed_at := clock_usec
	clock_usec += 4000
	sim.step()
	flight.hold("menu")
	clock_usec += 3_000_000
	flight.release("menu")
	flight.resume()
	var first := observer.take()
	var started := observer.take()
	var paused := observer.take()
	var resumed := observer.take()
	check("held tick zero precedes movement", first.get("status") == "held" and first.tick == 0
		and started.get("status") == "active" and started.tick == 0 and started.capture_usec == resumed_at)
	check("unpolled pause and resume preserve the frozen observation", paused.get("status") == "held"
		and paused.tick == 1 and paused.capture_usec == resumed_at + 4000 and paused.epoch == 2
		and resumed.get("status") == "active" and resumed.tick == paused.tick and resumed.epoch == 3
		and resumed.position == paused.position and resumed.capture_usec == clock_usec and observer.take().is_empty())
	clock_usec += 56_000
	sim.step()
	check("slightly late poll still publishes", observer.take().get("tick") == 2)
	clock_usec += 44_000
	sim.step()
	check("no cumulative cadence drift", observer.take().get("tick") == 3)
	clock_usec += 182_000
	sim.step()
	check("late poll skips missed deadlines", observer.take().get("tick") == 4)
	clock_usec += 18_000
	sim.step()
	check("no burst after a stall", observer.take().is_empty())
	for i in Observer.MAX_TRANSITIONS:
		flight.hold("menu")
		flight.release("menu")
		flight.resume()
	check("control backlog closes publication", not observer.failure.is_empty() and observer.take().is_empty())
	observer.detach()
	flight.hold("menu")
	flight.reset()
	check("fresh after control backlog", fresh.attach(flight))
	check("same runway without obstacles invalidates publication", flight.set_collision_world({})
		and fresh.take().is_empty() and not fresh.failure.is_empty() and not Observer.new().attach(flight))
	fresh.detach()


func _crash(flight: Flight, observer: Observer, epoch: int) -> void:
	# As in test_crash_integration, start one centimetre above hull contact.
	var sim: Node = flight.sim
	var state: PackedFloat64Array = sim.state.duplicate()
	var attitude := state.slice(6, 10)
	var hull: PackedFloat64Array = flight.aircraft.model.crash_hull
	var deepest := -INF
	for index in range(0, hull.size(), 3):
		deepest = maxf(deepest, Math3.q_rotate(attitude, hull.slice(index, index + 3))[2])
	state[2] = -deepest - 0.009
	var velocity := Math3.q_rotate(Math3.q_conj(attitude), PackedFloat64Array([0, 0, 20]))
	for axis in 3:
		state[3 + axis] = velocity[axis]
		state[10 + axis] = 0.0
	sim.state = state
	sim.previous = state.duplicate()
	var order := []
	sim.paused_changed.connect(func(_paused): order.append("pause"), CONNECT_ONE_SHOT)
	sim.stepped.connect(func(_k, _t, _s, _l, _i, _a): order.append("step"), CONNECT_ONE_SHOT)
	clock_usec += 4000
	sim.step()
	if flight.crash.is_empty():
		flight.input_enabled = false
		flight._physics_process(sim.dt())
	var terminal := observer.take()
	var expected := ["step", "pause"] if flight.soft_hull_contacts else ["pause", "step"]
	check("incident becomes one accepted crash " + str(expected), order == expected
		and terminal.get("status") == "crashed" and terminal.tick == 1 and terminal.epoch == epoch
		and terminal.capture_usec == clock_usec and terminal.position == sim.state.slice(0, 3)
		and terminal.surfaces == flight.surface_angles_deg() and observer.take().is_empty())
	print("MP-PUB impact ", order, " ", terminal)
