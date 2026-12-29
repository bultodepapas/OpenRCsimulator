## RCB session, course, replay and presentation. No full field build or hardware required.
extends SceneTree

const Activity := preload("res://vehicles/boat/boat_scene.gd")
const Course := preload("res://sim/boat/course.gd")
const Session := preload("res://sim/boat/session.gd")
const Visual := preload("res://vehicles/boat/visual.gd")

const Impact := Session.Impact

var failures := 0


func _check(condition: bool, what: String) -> void:
	print("ok " if condition else "FAIL ", what)
	if not condition:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := Activity.new()
	scene.enable_world = false
	scene.enable_effects = true
	root.add_child(scene)
	var s := scene.session
	_check(scene.startup_error.is_empty() and s.prepared and not s.armed, "cold launch disarmed")
	var mark := scene._buoys[0]
	_check(absf(mark.mesh.get_aabb().size.x - 2.0*Course.BUOY_RADIUS) < 0.001
			and absf(mark.mesh.get_aabb().size.z - 2.0*Course.BUOY_RADIUS) < 0.001
			and mark.mesh.get_surface_count() == 1 and mark.mesh == scene._buoys[1].mesh
			and mark.material_override.get_shader_parameter("gate") == 0, "return mark matches the contact circle")
	if not s.prepared:
		scene.free()
		quit(1)
		return
	_check(not s.arm(1.0, 0.0) and not s.arm(0.0, 1.0), "reject non-neutral arming")
	var start := s.sim.state.duplicate()
	for i in 120:
		scene._advance(1.0, 0.0)
	_check(absf(s.sim.state[2] - start[2]) < 1e-8 and s.sim.continuous[0] == 0.0, "disarmed float")
	_check(s.arm(0.0, 0.0), "arm")
	for i in 360:
		scene._advance(0.8, -0.25)
		if i % 4 == 0:
			scene._process(1.0 / 60.0)
	var final := s.sim.state.duplicate()
	var charge := s.sim.continuous[2]
	var deposits := scene.visual._next
	_check(final[1] > start[1] + 1.5 and charge < 1.0 and deposits > 0, "drive, consume charge and leave a wake")
	_check(scene.visual._prop != null and scene.visual._rudder != null and scene.visual._blur != null, "GLB rig and prop blur")
	_wet_stern(s.native)
	if s.native != null:
		var plane := Session.Boat.water_plane(final, s.sim.time(), s.lake)
		var a := Visual.wake_sample(final, plane, 0.8)
		var b: PackedFloat64Array = s.native.wake_sample(final, plane, 0.8)
		var agree := a.size() == 9 and b.size() == 9
		for i in mini(a.size(), b.size()):
			agree = agree and absf(a[i] - b[i]) < 0.000001
		_check(agree, "native wake emitter agrees with reference")
	var trail := scene.visual
	_check(trail._deposits.size() == (Visual.SAMPLES if trail.spray_enabled else Visual.LOW_SAMPLES),
			"trail capacity follows detail")
	var batch := trail._trail.multimesh
	var mesh := batch.mesh
	var first_pass := batch.buffer.duplicate()
	_check(batch.use_colors, "wet spans and entry share the trail batch")
	var quads := 9 if trail.spray_enabled else 3
	_check(mesh.surface_get_array_len(0) == quads * 4 and mesh.surface_get_array_index_len(0) == quads * 6,
			"indexed wake uses four vertices per quad")
	_check(trail._foam.get_shader_parameter("froth") is Texture2D, "shared wake lookup bound")
	trail.reset_effects()
	trail._emit(Vector3.ZERO, Vector3.FORWARD, 2.0, 0.6, 1.0)
	_check(trail._next == 0 and trail._last_emission < 0.0, "dry shore rejects deposit without extending trail")
	trail._emit(Vector3(125, 0, -110), Vector3.FORWARD, 3.0, 0.5, 7.9)
	trail._emit(Vector3(125, 0, -110), Vector3.FORWARD, 3.0, 0.5, 8.1)
	_check(absf(trail._deposits[0].r + 0.2) < 0.001, "wake age survives epoch transition")
	trail._emit(Vector3(125, 0, -110), Vector3.FORWARD, 3.0, 0.5, 1799.0)
	trail._emit(Vector3(125, 0, -110), Vector3.FORWARD, 3.0, 0.5, 1799.01)
	_check(trail._deposits[1].r <= -Visual.LIFETIME_S
			and absf(trail._deposits[3].r - 0.01) < 0.0001, "late wake precision without reviving old deposits")
	trail.present(1799.02, 0.0)
	_check(absf(float(trail._foam.get_shader_parameter("ride_seconds")) - 775.02) < 0.0001,
			"wake phase follows wrapped lake clock")
	trail.present(1801.0, 0.0)
	_check(not trail._trail.visible, "wake expires after stopping")
	trail.reset_effects()
	for i in batch.instance_count + 1:
		var contact := Color(0, 1, 0) if i == batch.instance_count else Color(1, 0, 1)
		trail._emit(Vector3(125, 0, -110), Vector3.FORWARD, 4.0, 0.5, 0.01 * i, contact)
	_check(trail._next == 1 and batch.visible_instance_count == batch.instance_count,
			"contact history wraps at fixed capacity")
	if DisplayServer.get_name() != "headless":
		_check(batch.get_instance_color(0).g > 0.99 and batch.get_instance_color(0).r < 0.01,
				"slot reuse overwrites previous spray side")
	scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(s.paused and not s.armed and not s.tick_once(1.0, 0.0), "focus loss pauses and disarms")
	scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_check(s.replay_run(), "replay available")
	scene._sync_lake()
	for i in 480:
		scene._advance(0.0, 1.0)
		if i % 8 == 0:
			scene._process(1.0 / 30.0)
	_check(s.sim.state == final and s.sim.continuous[2] == charge and s.paused and scene.visual._next == deposits,
			"replay at different render cadence restores pose, charge and samples")
	if DisplayServer.get_name() != "headless":
		var stride := 20
		var count := batch.visible_instance_count * stride
		_check(count > 0 and first_pass.slice(0, count) == batch.buffer.slice(0, count),
			"all live transforms, side contacts and stamps match across render cadences")
	_key(scene, KEY_P)
	_check(s.paused, "end of tape cannot resume into an empty tick")
	_key(scene, KEY_F)
	_check(s.replaying and not s.paused and s.sim.tick == 0 and batch.visible_instance_count == 0,
			"F restarts a completed replay and resets the trail")
	scene._advance(0.0, 0.0)
	_key(scene, KEY_F)
	_check(s.sim.tick == 0 and s.replaying and not s.paused, "restart playback from the middle")
	_key(scene, KEY_R)
	_check(s.sim.continuous[2] == charge and not s.armed and not s.replaying and s.tape.is_empty(),
			"retrieving during a replay keeps the live pack, not the rewind charge")
	_check(s.arm(0.0, 0.0), "rearm after retrieval")
	_key(scene, KEY_F)
	_check(s.armed and not s.replaying, "empty replay request leaves live input alone")
	_check(s.launch(true) and s.arm(0.0, 0.0), "new trial")
	scene._sync_lake()
	for i in 100:
		scene._advance(0.85, 0.0)
	scene._process(0.0)
	var changes := [0]
	scene._target.visibility_changed.connect(func(): changes[0] += 1)
	scene._process(0.0)
	_check(changes[0] == 0 and scene._target.visible, "steady gate indicator stays visible without toggles")
	_key(scene, KEY_P)
	scene._process(0.0)
	var frozen := trail.transform
	var size := batch.visible_instance_count
	_key(scene, KEY_P)
	scene._process(0.0)
	_check(trail.transform == frozen and size > 0 and batch.visible_instance_count == size,
			"resume before a physics tick preserves presentation and wake")
	trail.reset_effects()
	scene._advance(0.0, 0.0)
	_check(s.sim.aux[0] == 0.0 and trail._next == 1 and trail._deposits[0].b > 0.0,
			"coasting shaft keeps wash after throttle release")
	_check(s.launch(true) and s.arm(0.0, 0.0), "restart after coast")
	scene._sync_lake()
	for i in 720:
		if not s.tick_once(0.95, 0.0):
			break
	_check(s.course.next == 1 and s.course.start_tick > 0.0, "flying start")
	var saved := s.sim.checkpoint()
	_check(not saved.is_empty() and saved.modes[1] == 1 and saved.aux[3] == s.course.start_tick, "course in kernel checkpoint")
	if not saved.is_empty():
		var corrupt := saved.duplicate(true)
		corrupt.modes[1] = 42
		_check(not s.sim.restore_checkpoint(corrupt) and s.sim.checkpoint() == saved, "bad gate restore refused atomically")
		corrupt = saved.duplicate(true)
		corrupt.aux[3] = s.sim.tick + 0.5
		_check(not s.sim.restore_checkpoint(corrupt) and s.sim.checkpoint() == saved, "future start refused")
		corrupt = saved.duplicate(true)
		corrupt.modes[2] = Course.LAPS
		corrupt.aux[4] = s.sim.tick + 0.5
		_check(not s.sim.restore_checkpoint(corrupt) and s.sim.checkpoint() == saved, "future finish refused")
	for view in 3:
		scene._view = view
		scene._process(0.016)
		_check(scene.camera.global_transform.is_finite(), "camera %d" % view)
	var oval_model := s.sim.model
	var evaluator := s.native
	_key(scene, KEY_K)
	_check(scene.waves and s.sim.tick == 0 and s.course == null and not s.armed
			and s.tape.is_empty() and s.native == evaluator and s.sim.model.identity.lake == s.lake.identity,
			"condition switch starts clean practice on the installed backend")
	_key(scene, KEY_S)
	var slalom_model := s.sim.model
	var wave_start := s.sim.state.duplicate()
	_key(scene, KEY_K)
	_key(scene, KEY_T)
	_check(not scene.waves and s.sim.model == oval_model and s.course.next == 0
			and not s.course.slalom and s.sim.model.identity.lake == s.lake.identity,
			"calm restart reuses only the calm oval model and clears the gates")
	_key(scene, KEY_K)
	_key(scene, KEY_S)
	_check(s.sim.model == slalom_model and s.sim.state == wave_start and s.course.slalom
			and s.arm(0.0, 0.0), "waves slalom launch keeps its own trim and layout")
	for i in 480:
		scene._advance(1.0, 0.0)
	scene._process(0.0)
	var buoy := scene._buoys[0].position
	var expected := Session.Boat.Lake.water_height_down(s.lake, -buoy.z, buoy.x, s.sim.time())
	scene._update_course(s.sim.time())
	_check(absf(scene._buoys[0].position.y - (0.10 - expected)) < 0.00001, "slalom buoy follows lake")
	_check(s.course.slalom and s.course.next == 1 and not s.course.invalid, "cross the slalom start")
	_check(mark.material_override.get_shader_parameter("gate") == 1
			and scene._buoys[2].material_override.get_shader_parameter("gate") == 2
			and scene._buoys[2].material_override.get_shader_parameter("jacket") == Color("ffda18")
			and mark.material_override.get_shader_parameter("jacket") == Color.WHITE, "gate numbering and active jacket")
	_incidents(scene)
	_check(s.prepare(true, false) and s.lake.waves.size() == 2 and s.native == null, "wave mode and reference selection")
	scene._sync_lake()
	_check(scene.visual._trail.multimesh.visible_instance_count == 0, "no trail across launches")
	_check(s.select_water(false) and s.launch(true) and s.sim.model != oval_model
			and s.sim.model.identity.hull == "reference", "preparation discards cached native trials")
	scene.free()
	var dry := Visual.new()
	dry.effects_enabled = false
	dry.observe(PackedFloat64Array(), 1.0, 1.0, null, PackedFloat64Array())
	_check(dry._trail == null and dry._deposits.is_empty(), "effects off allocates no wake pool")
	dry.free()
	_rig()
	for paint_id in ["marea_electrica", "laton_remachado"]:
		_paints(paint_id)
	_controller()
	_course()
	print("Boat activity failures: ", failures)
	quit(int(failures != 0))


## Seed short approaches so the real accepted endpoint, pause and recovery
## paths run in both the native and reference test configurations.
func _incidents(scene: Activity) -> void:
	var s := scene.session
	_key(scene, KEY_T)
	var body := s.sim.state.duplicate()
	body[0] = 105.0
	body[1] = 138.53
	body[3] = 5.0
	_check(s.sim.reset(body) and s.arm(0.0, 0.0), "approach the second buoy before crossing gate one")
	scene._advance(1.0, 0.0)
	scene._process(0.0)
	var events := s.sim.last_events
	_check(s.course.invalid and s.course.next == 0 and s.sim.modes[0] == Impact.BUOY and s.sim.aux[0] == 0.0
			and events.size() == 1 and events[0].type == "boat_buoy_hit" and events[0].gate == 2,
			"strike cuts power and reports the actual gate once")
	_check(scene._incident.visible and not scene._guide.visible and not scene._target.visible
			and scene._reason.text.contains(tr("Hit buoy at gate %d") % 2) and scene._actions.text.begins_with("T"),
			"incident replaces the normal controls and identifies the retry key")
	var saved := s.sim.checkpoint()
	var bad := saved.duplicate(true)
	bad.aux[Impact.HULL] = 1.1
	_check(not s.sim.restore_checkpoint(bad) and s.sim.checkpoint() == saved, "invalid damage refused atomically")
	_check(not s.arm(0, 0) and s.sim.state[3] < 0 and s.sim.aux[Impact.KICK] > 0.0,
			"head-on strike reverses the hull and transfers momentum")
	for i in 24:
		scene._advance(1.0, 1.0)
	scene._process(0.0)
	_check(scene._buoys[3].position.x > 139.05 and scene._buoys[2].position.x == 139.0
			and scene._burst.visible and s.sim.last_events.is_empty() and s.sim.aux[0] == 0.0,
			"only the struck buoy moves, spray visible and no repeat hit")
	var hit_state := s.sim.state.duplicate()
	_check(s.sim.restore_checkpoint(saved), "restore buoy contact")
	for i in 24:
		scene._advance(1.0, 1.0)
	_check(s.sim.state == hit_state, "reproduce rebound from accepted frame")
	for i in Impact.SETTLE_TICKS - 24:
		scene._advance(1.0, 1.0)
	scene._process(0.0)
	s.set_pause(false)
	_check(s.paused and not s.arm(0.0, 0.0) and not s.tick_once(1.0, 0.0) and not scene._burst.visible
			and scene._reason.text.contains(tr("Hit buoy at gate %d") % 2), "gate persists after spray expires")
	var damage := s.sim.aux[Impact.HULL]
	_key(scene, KEY_R)
	scene._process(0.0)
	_check(not scene._incident.visible and scene._guide.visible and s.sim.last_events.is_empty()
			and not s.armed and not s.paused, "retrieve clears the incident and returns disarmed")
	_check(damage > 0.0 and s.sim.aux[Impact.HULL] == damage and scene.visual._hull.material_overlay != null,
			"retrieval preserves hull damage")
	_key(scene, KEY_S)
	body = s.sim.state.duplicate()
	body[0] = 110.0
	body[1] = 169.85
	body[3] = 4.0
	_check(s.sim.reset(body) and s.arm(0.0, 0.0), "approach the bank")
	scene._advance(1.0, 0.0)
	scene._process(0.0)
	_check(s.sim.modes[0] == 1 and s.course.invalid and s.sim.aux[0] == 0.0 and not s.paused
			and s.sim.last_events.size() == 1 and s.sim.last_events[0].type == "boat_grounded"
			and scene._reason.text.contains(tr("Grounded")) and scene._actions.text.begins_with("S"),
			"grounding invalidates the slalom without claiming a buoy hit")
	var initial_e := s.sim.state[1]
	for i in Impact.SETTLE_TICKS:
		scene._advance(1.0, 0.0)
	_check(s.paused and s.sim.state[1] > initial_e and absf(s.sim.state[3]) < 0.001, "progressive bank stop")
	_key(scene, KEY_N)
	scene._process(0.0)
	_check(scene.visual._hull.material_overlay == null and scene.visual._damage == Vector3.ZERO, "repair clears wear")
	body = s.sim.state.duplicate()
	body[6] = 0.0
	body[7] = 1.0
	body[8] = 0.0
	body[9] = 0.0
	_check(s.sim.reset(body), "begin inverted fixture")
	for i in 143:
		scene._advance(0.0, 0.0)
	_check(not s.paused and s.sim.modes[0] == 0, "roll is not an instant capsize")
	for i in 2:
		scene._advance(0.0, 0.0)
	scene._process(0.0)
	_check(not s.paused and s.sim.modes[0] == 2 and s.sim.last_events.size() == 1
			and s.sim.last_events[0].type == "boat_capsized" and scene._reason.text.contains(tr("Capsized")),
			"sustained inversion ends practice with a distinct cause")
	var capsize := s.sim.state.duplicate()
	_key(scene, KEY_U)
	_check(not s.arm(0.0, 0.0) and s.sim.modes[0] == Impact.RIGHTING, "recovery blocks the motor")
	for i in Impact.RIGHT_TICKS:
		scene._advance(1.0, 1.0)
	var upright := s.sim.state.duplicate()
	_check(s.sim.modes[0] == Impact.FREE and not s.armed and upright[0] == capsize[0] and upright[1] == capsize[1]
			and absf(upright[7]) + absf(upright[8]) < 1e-8, "assisted recovery at the same station")
	_key(scene, KEY_F)
	for i in Impact.RIGHT_TICKS:
		scene._advance(0.0, 0.0)
	_check(s.paused and s.sim.state == upright, "replay begins at inverted pose")
	_key(scene, KEY_N)
	_check(s.arm(0.0, 0.0), "arm for live beaching")
	for i in 1600:
		if s.paused:
			break
		scene._advance(minf(1.0, (i + 1) * 1.6 / 240.0), 0.0)
	var stopped := s.sim.state.duplicate()
	var wear := s.sim.aux.duplicate()
	var tick := s.sim.tick
	_check(s.paused and wear[Impact.RUDDER] > 0 and wear[Impact.PROP] > 0, "running gear scrapes during run-up")
	_key(scene, KEY_L)
	var frames := 0
	while not s.paused and frames < 4000:
		scene._physics_process(1.0 / 240.0)
		frames += 1
	_check(s.paused and s.sim.state == stopped and s.sim.aux == wear and frames == tick + 3 * (Session.SLOW_LEAD_TICKS + Impact.SETTLE_TICKS),
			"quarter-speed replay preserves the accepted state and damage")
	_key(scene, KEY_F)
	_key(scene, KEY_R)
	_check(s.sim.aux.slice(Impact.HULL, Impact.AT) == wear.slice(Impact.HULL, Impact.AT),
			"retrieval mid-replay keeps live wear")
	_key(scene, KEY_K)
	body = s.sim.state.duplicate()
	body[0] = 87.0
	body[1] = 124.53
	body[3] = 5.0
	_check(s.sim.reset(body), "approach the practice float")
	for i in 24:
		scene._advance(0.0, 0.0)
	scene._process(0.0)
	_check(s.sim.modes[0] == Impact.BUOY and s.sim.aux[Impact.MARK] == 1 and s.course == null
			and scene._buoys[0].position.x > 125.05 and scene._reason.text.contains(tr("Hit a return buoy")),
			"calm practice float moves without creating a lap")
	_key(scene, KEY_R)
	scene._process(0.0)
	_check(scene._buoys[0].position.x == 125.0 and scene._buoys[0].basis == Basis.IDENTITY, "mooring reset")
	_key(scene, KEY_K)
	body = s.sim.state.duplicate()
	body[0] = 93.0
	body[1] = 122.4
	body[3] = 5.5
	_check(s.sim.reset(body) and s.arm(0, 0), "powered approach on waves")
	var gap := INF
	var strikes := 0
	for i in 600:
		if s.paused:
			break
		scene._advance(minf(1.0, (i + 1) * 1.6 / 240.0), 0.0)
		strikes += s.sim.last_events.size()
		if s.sim.modes[0] == Impact.BUOY:
			scene._update_course(s.sim.time())
			var mark := scene._buoys[1].position
			var b := s.sim.state
			var axis := Session.Boat.M.q_rotate(b.slice(6, 10), Session.Boat.M.v3(1, 0, 0))
			var center := Vector2(b[1], -b[0])
			var heading := Vector2(axis[1], -axis[0])
			var point := Vector2(mark.x, mark.z)
			var nearest := Geometry2D.get_closest_point_to_segment(point,
					center + Course.STERN * heading, center + Course.BOW * heading)
			gap = minf(gap, point.distance_to(nearest) - Course.HALF_BEAM - Course.BUOY_RADIUS)
	_check(s.paused and strikes == 1 and gap >= -0.00003 and gap < 0.01,
			"coasting prop cannot drive through the returning float, minimum gap %.6f m" % gap)


func _key(scene: Activity, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	scene._unhandled_input(event)


func _pose(n: float, e: float, yaw := PI / 2.0) -> PackedFloat64Array:
	return PackedFloat64Array([n, e, 0, 0, 0, 0, cos(yaw / 2.0), 0, 0, sin(yaw / 2.0)])


func _course() -> void:
	var c := Course.new()
	c.observe(_pose(102, 126), _pose(102, 124), 1)
	_check(c.start_tick < 0.0, "ignore reverse gate crossing")
	for i in Course.LAPS * Course.GATES.size() + 1:
		var g: Array = Course.GATES[i % Course.GATES.size()]
		c.observe(_pose(g[0] - g[2], g[1] - g[3]), _pose(g[0] + g[2], g[1] + g[3]), i * 240 + 2)
	_check(c.laps == 3 and c.elapsed(99999) == 21.0, "three ordered laps and fixed finish time")
	c = Course.new()
	c.observe(_pose(105, 124.9), _pose(105, 125.1), 1)
	_check(c.invalid and c.start_tick < 0.0, "buoy contact precedes crossing")
	c = Course.new()
	c.observe(_pose(104.6, 124.9), _pose(104.6, 125.1), 1)
	_check(not c.invalid and c.next == 1, "clean beam clearance through close gate")
	c = Course.new()
	c.observe(_pose(104.6, 125.0, 0.0), _pose(104.6, 125.0, 0.0), 1)
	_check(c.invalid, "bow at same clearance strikes marker")
	c = Course.new()
	c.observe(_pose(104.8, 124.0), _pose(104.8, 126.0), 1)
	_check(c.invalid, "swept contact between clear endpoints")
	c = Course.new(true)
	for i in Course.SLALOM.size():
		var g: Array = Course.SLALOM[i]
		c.observe(_pose(g[0], g[1] - 0.1), _pose(g[0], g[1] + 0.1), i * 240 + 2)
	_check(c.laps == 1 and c.elapsed(99999) == 6.0, "slalom finishes on the last pair")


func _controller() -> void:
	var scene := Activity.new()
	scene.enable_world = false
	scene.enable_audio = false
	var registry := preload("res://input/controller_registry.gd").new()
	var profile := preload("res://input/controller_profile.gd").defaults("gamepad", "mode2")
	profile.actions = {"pause": {"type": "button", "button": JOY_BUTTON_X}, "overlay_preset": {"type": "unbound"}}
	registry.update_devices([{id = 7, name = "Pad", guid = "selected", known = true, kind = "gamepad"}])
	registry.select_device("flight", 7)
	scene.controller_registry = registry
	scene.controller_profile_for = func(_id: int) -> Dictionary: return profile.duplicate(true)
	root.add_child(scene)
	var s := scene.session
	_check(not s.paused and s.arm(0.0, 0.0), "selected controller starts neutral")
	scene._connection_changed(3, false)
	var press := InputEventJoypadButton.new()
	press.device = 3
	press.button_index = JOY_BUTTON_X
	press.pressed = true
	scene._input(press)
	_check(s.armed and not s.paused, "unrelated pad cannot pause or disarm")
	press.device = 7
	scene._input(press)
	scene._input(press)
	_check(s.paused and not s.armed, "one pause per selected button press")
	press.pressed = false
	scene._input(press)
	press.pressed = true
	scene._input(press)
	_check(not s.paused and not s.armed, "resume requires rearming")
	registry.update_devices([])
	_check(s.paused and not scene._pilot.radio.connected, "controller loss pauses")
	registry.update_devices([{id = 7, name = "Other", guid = "other", known = true, kind = "gamepad"}])
	_check(not scene._pilot.radio.connected, "recycled id cannot take control")
	scene.free()


func _wet_stern(native: RefCounted) -> void:
	var body := PackedFloat64Array([0, 0, 0, 4, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	for observer: Callable in [Visual.wake_sample, Callable(native, "wake_sample") if native != null else Callable()]:
		if not observer.is_valid():
			continue
		var plane := PackedFloat64Array([-0.034, 0.03, 0, 1, 0, 0, 1, 0])
		body[3] = 4.0
		body[5] = 0.0
		var dry: PackedFloat64Array = observer.call(body, plane, 0.0)
		var bubbles: PackedFloat64Array = observer.call(body, plane, 0.6)
		plane[1] = -0.03
		var wet: PackedFloat64Array = observer.call(body, plane, 0.0)
		_check(dry.is_empty() and wet.size() == 9 and absf(wet[4] - 4.0) < 1e-9,
			"wave slope switches transom wetness at fixed CG height")
		_check(bubbles.size() == 9 and bubbles[4] == 0.0, "wet prop without dry transom spray")
		plane[0] = -0.034 + 0.03375 * tan(deg_to_rad(18.0))
		plane[1] = 0.0
		var half: PackedFloat64Array = observer.call(body, plane, 0.0)
		_check(half.size() == 9 and absf(half[6] - 0.5) < 1e-9 and absf(half[7] - 0.5) < 1e-9,
			"flat cut halfway up the 18 degree V")
		plane[2] = 0.12
		var right: PackedFloat64Array = observer.call(body, plane, 0.0)
		plane[2] = -0.12
		var left: PackedFloat64Array = observer.call(body, plane, 0.0)
		_check(right[7] > right[6] and right[7] == left[6] and right[6] == left[7],
			"mirrored surface exchanges port and starboard spray")
		plane[0] = -0.036
		plane[2] = 0.45
		var edge: PackedFloat64Array = observer.call(body, plane, 0.0)
		_check(edge.size() == 9 and edge[6] == 0.0 and edge[7] > 0.0,
			"wet chine remains active with the keel clear")
		plane[7] = -1.0
		var entry: PackedFloat64Array = observer.call(body, plane, 0.0)
		plane[7] = 1.0
		var release: PackedFloat64Array = observer.call(body, plane, 0.0)
		_check(entry[8] > 0.0 and release[8] == 0.0, "rising water amplifies entry only")
		body[3] = 0.0
		body[5] = 1.0
		var bob: PackedFloat64Array = observer.call(body, plane, 0.0)
		_check(bob.is_empty(), "pure heave cannot create a travelling wake")


func _rig() -> void:
	var model := Visual.new()
	root.add_child(model)
	_check(model._pushrod != null, "steering linkage imported")
	if model._pushrod != null:
		_check(model._prop.position.is_equal_approx(Vector3(0, -0.046, 0.180))
			and model._rudder.position.is_equal_approx(Vector3(0, -0.046, 0.205)), "shaft and rudder pivots")
		for command in [-1.0, 1.0, 0.0]:
			model.present(0.0, command)
			var pin: Vector3 = model._rudder.transform * Vector3(0.017, 0.062, 0)
			var rod := model._pushrod.transform
			var boot := Vector3(0.017, 0.016, 0.158)
			_check(pin.distance_to(rod.origin) < 0.00001 and (boot - pin).length() < 0.070
				and -rod.basis.z.dot((boot - pin).normalized()) > 0.99999,
				"pushrod joins horn to boot at helm %s" % command)
	model.free()


func _paints(skin_id: String) -> void:
	const Quality := preload("res://render/skin_quality.gd")
	const Paint := preload("res://render/vehicle_paint.gd")
	var previous := Quality.mode
	var factory := Visual.new()
	factory.build()
	var hull := factory.find_child("hull", true, false) as MeshInstance3D
	var original := hull.get_active_material(0)
	var racer := Visual.new()
	racer.skin = skin_id
	racer.build()
	var body := racer.find_child("hull", true, false) as MeshInstance3D
	_check(body != null and body.mesh == hull.mesh, "paint shares the factory geometry")
	if body != null:
		for part in ["hatch", "hull", "propeller", "rudder_hinge"]:
			var node := racer.find_child(part, true, false) as MeshInstance3D
			for index in node.mesh.get_surface_count():
				var source := node.mesh.surface_get_material(index)
				if source.resource_name != "Sprint enamel":
					_check(node.get_active_material(index) == source, "preserve " + part + " " + source.resource_name)
		for level in ["high", "low", "medium", "high"]:
			Quality.mode = level
			var result := Paint.apply(racer, Visual.ID, racer.skin)
			var enamel := body.get_active_material(0) as ShaderMaterial
			var brass := skin_id == "laton_remachado"
			var shader_file := "laton.gdshader" if brass else "marea.gdshader"
			_check(result.ok and enamel != null and enamel.get_shader_parameter("part") == 1
				and enamel.shader.resource_path.get_file() == shader_file
				and (not brass or enamel.get_shader_parameter("brushing") is Texture2D)
				and enamel.get_shader_parameter("fine_detail") == (level != "low")
				and hull.get_active_material(0) == original, "isolated Sprint enamel " + skin_id + " " + level)
		_check(Paint.apply(racer, Visual.ID).ok and body.get_active_material(0) == original,
			"factory restores imported paint")
	Quality.mode = previous
	factory.free()
	racer.free()
