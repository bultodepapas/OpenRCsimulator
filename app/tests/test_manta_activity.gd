## Club Manta integration. Use the same accepted session for play and replay.
extends SceneTree

const Activity := preload("res://vehicles/boat/boat_scene.gd")
const Session := Activity.Session
const Manta := Session.Manta
const Design := Manta.Design
const Visual := Activity.Visual
const Course := Session.Course
var failures := 0


func _check(ok: bool, label: String) -> void:
	print("ok  " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rejected := Session.new()
	_check(not rejected.prepare(false, false, Design.NITRO, 3), "refuse invalid fill")
	rejected.free()
	var b := PackedFloat64Array([0,0,0,3,0,0,1,0,0,0,0,0,0])
	var plane := PackedFloat64Array([-0.03,0,0,1,0,0,1,0])
	var flat := Visual.wake_sample(b, plane, 0.0, true)
	plane[2] = 0.2
	var rolled := Visual.wake_sample(b, plane, 0.0, true)
	_check(absf(flat[0]+0.27) < 1e-6 and flat[6] == 1.0 and flat[7] == 1.0 and rolled[6] == 0.0 \
			and rolled[7] > 0.9, "separate sponson trails")
	for id: String in [Design.ELECTRIC, Design.NITRO]:
		_ride(id)
		_parity(id)
		_impact(id)
		_empty(id)
	_course()
	print("Manta activity failures: ", failures)
	quit(int(failures > 0))


func _ride(id: String) -> void:
	var ride := Activity.new()
	ride.enable_world = false
	ride.vehicle_id = id
	ride.energy_option = 1
	root.add_child(ride)
	var s := ride.session
	var nitro := id == Design.NITRO
	_check(s.prepared and ride.startup_error.is_empty() and s.sim.model.identity.vehicle == id, id + " cold start")
	if not s.prepared or not ride.startup_error.is_empty():
		ride.free()
		return
	var start := s.sim.continuous.duplicate()
	var props := Manta.properties(s.spec, start)
	_check(start[2] == (0.5 if nitro else 1.0) and s.spec.capacity == (300.0 if nitro else 3.5), "pit configuration")
	_check(ride.visual._prop.get_parent() == ride.visual._rudder and (ride.visual._nitro != null) == nitro, "outboard rig")
	ride.visual.prime_surfaces()
	var blur := ride.visual._blur
	_check(blur != null and blur.blur > 0.0 and blur.blur < 1.0, "covered draw includes blades and disc")
	var exhaust := ride.visual._nitro._exhaust if nitro else null
	if nitro and ride.visual.effects_enabled and ride.visual.spray_enabled:
		_check(exhaust != null and exhaust.multimesh.visible_instance_count > 0, "covered exhaust draw")
	else:
		_check(exhaust == null, "disabled exhaust has no draw or buffer")
	ride.visual.reset_effects()
	_check(blur != null and blur.rpm == 0.0 and blur.blur == 0.0, "covered draw restores the stopped propeller")
	_check((exhaust == null or exhaust.multimesh.visible_instance_count == 0) and s.sim.continuous == start,
			"covered draw leaves no smoke or fuel consumption")
	_check(not s.arm(1.0,0.0) and s.arm(0.0,0.0), "neutral arm")
	for i in 240:
		ride._advance(0.0, 0.0)
	ride._process(0.0)
	_check(s.sim.continuous[0] == 0.0 and s.sim.continuous[2] < start[2], "idle or receiver draw with prop stopped")
	if nitro:
		_check(s.sim.continuous[Manta.Drive.CRANK] > 300.0 and ride._audio.motor.stream.resource_path.ends_with("/two_stroke.wav") \
				and ride._status.text.contains("mL"), "idle uses crank speed and liquid HUD")
		if ride.visual.effects_enabled and ride.visual.spray_enabled:
			_check(ride.visual._nitro._exhaust.multimesh.visible_instance_count > 0, "idle exhaust")
	else:
		_check(ride._status.text.contains("3500 mAh"), "electric HUD")
	for i in 400:
		ride._advance(0.87, -0.35)
		if i % 6 == 0:
			ride._process(0.0)
	var final := s.sim.continuous.duplicate()
	var pose := s.sim.state.duplicate()
	var live := Manta.properties(s.spec, final)
	_check(s.error.is_empty() and pose[4] != 0.0 and final[0] > 200.0 and final[4] > start[4], "powered turn and heat")
	_check((live.mass_kg < props.mass_kg and live.cg_body_m != props.cg_body_m) if nitro \
			else live.mass_kg == props.mass_kg, "only fuel changes mass and balance")
	_check(s.replay_run(), "start replay")
	for i in 640:
		ride._advance(0.0, 0.0)
	_check(s.paused and s.sim.continuous == final and s.sim.state == pose, "ignition, thermal and mass states replay exactly")
	_check(s.replay_run() and s.tick_once(0.0,0.0) and s.launch(false,false) and not s.armed \
			and s.sim.continuous[2] == final[2] and s.sim.continuous[4] == final[4], "R during replay keeps live energy and heat")
	_check(s.launch() and s.sim.continuous == start, "N services to selected configuration")
	_check(s.launch(true) and s.course.lap_target == 3, "short course")
	var short_key := s.result_key()
	_check(s.launch(true,true,false,false,PackedFloat64Array(),true) and s.course.lap_target == Course.ENDURANCE \
			and short_key != s.result_key() and s.tick_once(0,0) and s.replay_run() \
			and s.course.lap_target == Course.ENDURANCE, "endurance replay and score isolation")
	_check(s.select_water(true) and s.sim.continuous == start and s.spec.id == id, "waves retain setup")
	ride.free()


func _empty(id: String) -> void:
	var s := Session.new()
	_check(s.prepare(false,false,id), "empty setup")
	s.sim.continuous[2] = 1e-10
	_check(s.sim.reset(s.sim.state.duplicate()) and s.arm(0,0) and s.tick_once(1,0) and s.depleted() \
			and not s.armed and not s.arm(0,0) and s.sim.continuous[2] == 0.0, "exhaustion is an accepted stop")
	var loaded_depth := s.sim.state[2]
	var coast := s.sim.state.duplicate()
	coast[3] = 4.0
	_check(s.sim.reset(coast) and s.tick_once(0.0, 1.0) \
			and (s.sim.continuous[1] > 0.0 if id == Design.NITRO else s.sim.continuous[1] == 0.0),
			"only the separate nitro receiver can steer while empty")
	_check(s.tick_once(1,0) and s.sim.continuous[2] == 0.0 and s.launch(false,false) \
			and (id != Design.NITRO or s.sim.state[2] < loaded_depth - 0.001) \
			and not s.arm(0,0) and s.launch() and s.arm(0,0), "recovery cannot refill an empty boat")
	s.free()


func _parity(id: String) -> void:
	var a := Session.new()
	var b := Session.new()
	var ok := a.prepare(true,true,id) and b.prepare(true,false,id) and a.arm(0,0) and b.arm(0,0)
	print(id," hull ",a.sim.model.identity.hull, " vs ",b.sim.model.identity.hull)
	var peak := 0.0
	for i in 480:
		var steer := 0.65 if i < 360 else -0.45
		ok = ok and a.tick_once(0.85, steer) and b.tick_once(0.85, steer)
		if not ok:
			break
		for j in a.sim.state.size():
			peak = maxf(peak, absf(a.sim.state[j]-b.sim.state[j]))
		for j in a.sim.continuous.size():
			peak = maxf(peak, absf(a.sim.continuous[j]-b.sim.continuous[j]))
	_check(ok and peak < 1e-8, "matched Club turn peak %.12f" % peak)
	a.free()
	b.free()


func _course() -> void:
	var shape := {capsules = Manta.CAPSULES, radius = 0.49}
	var course := Course.new(false, shape, Course.ENDURANCE)
	for i in Course.ENDURANCE * Course.GATES.size() + 1:
		var g: Array = Course.GATES[i % Course.GATES.size()]
		course.observe(_pose(g[0]-g[2],g[1]-g[3]), _pose(g[0]+g[2],g[1]+g[3]), i+1)
	_check(course.laps == Course.ENDURANCE and course.finish_tick > 0 and not course.invalid, "all ordered endurance gates")
	var b := PackedFloat64Array([0,0,0,0,0,0,1,0,0,0,0,0,0])
	for side: float in [-1.0,1.0]:
		var bow := Course._contact(b,b,[[0.48,0.146*side+3.0,1.0,0.0]], shape)
		_check(not bow.is_empty() and bow.local[1]*side > 0.1, "each bow can strike a buoy")
	var leg := Course._contact(b,b,[[-0.49,3.0,1.0,0.0]], shape)
	_check(not leg.is_empty() and leg.part == Session.Impact.RUDDER, "outboard reaches buoy before transom")


func _pose(n: float, e: float) -> PackedFloat64Array:
	return PackedFloat64Array([n,e,0,0,0,0,1,0,0,0,0,0,0])


func _impact(id: String) -> void:
	var ride := Activity.new()
	ride.vehicle_id = id
	ride.enable_world = false
	ride.enable_audio = false
	root.add_child(ride)
	var s := ride.session
	_check(s.prepared and s.arm(0.0,0.0), "bank start")
	for tick in 2400:
		if not s.tick_once(1.0, 0.0) or s.paused:
			break
	_check(s.error.is_empty() and s.sim.modes[0] == Session.Impact.BANK and s.paused \
			and not s.armed and s.sim.aux[Manta.IGNITION] == 0.0, "bank strike cuts drive and settles")
	_check(s.launch(true, true, false, false, PackedFloat64Array(), true), "restart on endurance oval")
	var body := s.sim.state.duplicate()
	body[0] = 105.146
	body[1] = 138.36
	body[3] = 5.0
	_check(s.sim.reset(body) and s.arm(0.0, 0.0), "starboard bow aimed at gate two")
	for tick in 12:
		if not s.tick_once(1.0, 0.0) or s.sim.modes[0] == Session.Impact.BUOY:
			break
	var events := s.sim.last_events
	_check(s.error.is_empty() and s.course.invalid and s.sim.modes[0] == Session.Impact.BUOY \
			and not s.armed and s.sim.aux[Manta.IGNITION] == 0.0 and events.size() == 1 \
			and events[0].type == "boat_buoy_hit" and events[0].gate == 2, "buoy strike cuts drive and identifies gate")
	ride._process(0.0)
	_check(ride._incident.visible and ride._actions.text.begins_with("E"), "retry preserves endurance mode")
	ride.free()
