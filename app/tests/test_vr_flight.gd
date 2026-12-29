## X-PERC-9.2. Two real Quick Flights with synthetic keys and head motion.
## Headless checks exercise presentation and simulation, with no OpenXR or stereo claim.
extends SceneTree

const Main := preload("res://main.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const RB := preload("res://physics/rigid_body.gd")
const TICKS := 1200

# Exercise the late crash-camera writer without changing the flight to force a crash.
class ActiveCrash extends "res://render/crash/director.gd":
	var aimed := false
	func update(_delta: float) -> void:
		active = true
	func aim(_camera: Camera3D, _inspect: bool) -> void:
		aimed = true

var _checks := 0
var _failed := 0
var _reads := 0
var _baseline: Array[PackedByteArray] = []
var _backend: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL ", label)


## Zero-based tick before sampling. W to full throttle, Down to rotate, Right to bank.
static func raw_keys(tick: int) -> Dictionary:
	return {airplane_keys = true, throttle = 1.0 if tick < 500 else 0.0,
		pitch = 1.0 if tick >= 816 and tick < 888 else 0.0,
		roll = 1.0 if tick >= 1100 and tick < 1124 else 0.0, yaw = 0.0}


func _read_keys(sim: Node) -> Dictionary:
	_reads += 1
	return raw_keys(sim.tick)


## Identical byte stream for headless and rendered runs on the same build.
static func numeric_frame(sim: Node) -> PackedByteArray:
	return var_to_bytes([sim.tick, sim.inputs, sim.state, sim.continuous, sim.aux, sim.modes])


func _tick(session: Node) -> void:
	var dt: float = session.sim.dt()
	session._physics_process(dt)
	session.sim._physics_process(dt)


func _start_vr(flight: Main) -> void:
	var session: Node = flight.session
	var view := flight.vr_view
	session.resume()
	_tick(session)
	_check("startup hold precedes the first input sample", session.holds.has("vr_start")
		and session.sim.paused and session.sim.tick == 0 and _reads == 0 and not view.tracking_ready())
	view.set_simulated_pose(Transform3D.IDENTITY)
	_check("tracking alone cannot start flight", view.tracking_ready() and session.sim.paused)
	var bearing: Vector3 = flight._last_render_pose.pos - view.camera.global_position
	bearing.y = 0.0
	_check("the only current camera faces the accepted runway start",
		root.get_camera_3d() == view.camera and flight._camera == view.camera
		and (-view.camera.global_basis.z).dot(bearing.normalized()) > 0.9999)
	_check("desktop presentation stays out of the VR view", flight._rig == null and flight._lens == null
		and flight._magnifier == null and flight._ray_tracing == null and flight._hud == null)
	session.release("vr_start")
	session.resume()


func _pause_restart(flight: Main, start: Vector3) -> void:
	var session: Node = flight.session
	var camera := flight.vr_view.camera
	var before: PackedByteArray = var_to_bytes(session.sim.checkpoint())
	session.hold("menu")
	var pose := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.RIGHT * 0.20)
	flight.vr_view.set_simulated_pose(pose)
	var expected := flight.vr_view.global_transform * pose
	var fov := camera.fov
	for key: Key in [KEY_C, KEY_2, KEY_Z, KEY_EQUAL, KEY_BACKSPACE]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = true
		flight._unhandled_input(event)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	flight._unhandled_input(wheel)
	for action: String in ["camera_cycle", "camera_zoom_in", "camera_auto_zoom", "view_reset"]:
		flight.controller_action(action)
	var director := ActiveCrash.new()
	var previous := flight._crash_director
	flight._crash_director = director
	_tick(session)
	flight._process(1.0 / 60.0)
	_check("head tracking survives pause, desktop view commands and active crash focus",
		not director.aimed and camera.global_transform.is_equal_approx(expected) and camera.fov == fov)
	flight._crash_director = previous
	director.free()
	_check("pause consumes no keys or ticks", _reads == TICKS and before == var_to_bytes(session.sim.checkpoint()))
	session.reset()
	flight._process(0.0)
	_check("reset restores the parked model while preserving the pilot's lean and heading",
		session.sim.tick == 0 and session.sim.paused and session.holds.has("menu")
		and flight._last_render_pose.pos.is_equal_approx(start) and camera.global_transform.is_equal_approx(expected))


func _fly(flight: Main) -> void:
	var vr := flight.vr_pilot
	var session: Node = flight.session
	var sim: Node = session.sim
	_reads = 0
	session.read_raw = _read_keys.bind(sim)
	var start: Vector3 = flight._last_render_pose.pos
	_check("stock Club Field runway start", flight.aircraft_id == "jensen-das-ugly-stik-60"
		and flight.landscape_id == "club_field" and session.weather_is_calm() and start.x < 0.0
		and sim.dt() == 1.0 / 240.0 and not session.radio.connected)
	if vr:
		_start_vr(flight)
	else:
		_backend = session.stage_backend_identity()
		_check("desktop retains the pilot rig", flight._rig != null and flight.vr_view == null
			and flight._rig.view == "pilot" and not root.use_xr)
	var station := flight._camera.global_transform
	var head := Transform3D.IDENTITY
	var stride := 8 if vr else 12
	var crossed := false
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for tick in range(1, TICKS + 1):
		_tick(session)
		if sim.tick != tick or not session.crash.is_empty() or not sim.fault_reason.is_empty():
			_check("accepted tick %d (%s)" % [tick, sim.fault_reason], false)
			return
		if not crossed and sim.state[RB.POS + 1] >= flight.field.pilot.east:
			crossed = true
			print("Crossing tick=", tick, " NED=", sim.state.slice(0, 3))
			_check("airborne before crossing the pilot station", -sim.state[RB.POS + 2] > start.y + 1.0)
		if tick % stride == 0:
			if vr:
				# Look away, then turn toward the crossing and reacquire the banked aircraft.
				if tick == 720:
					head = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.RIGHT * 0.20)
				elif tick == 960:
					head = Transform3D(Basis(Vector3.UP, -PI / 4.0), Vector3.ZERO)
				elif tick == TICKS:
					head = Transform3D(Basis(Vector3.UP, deg_to_rad(-120.0)), Vector3.ZERO)
				flight.vr_view.set_simulated_pose(head)
			flight._process(stride * sim.dt())
			if vr:
				if not flight._camera.global_transform.is_equal_approx(station * head):
					_check("camera follows only the supplied pose at tick %d" % tick, false)
					return
				if tick in [720, TICKS]:
					var target: Vector3 = flight._last_render_pose.pos - flight._camera.global_position
					var alignment: float = -flight._camera.global_basis.z.dot(target.normalized())
					_check("look away and reacquire at tick %d" % tick, alignment < 0.0 if tick == 720 else alignment > 0.95)
		var frame := numeric_frame(sim)
		digest.update(frame)
		if not vr:
			_baseline.append(frame)
		elif _baseline[tick - 1] != frame:
			_check("identical accepted inputs and state at tick %d" % tick, false)
			return
	_check("crossing complete with one raw sample per tick and the same solver",
		crossed and _reads == TICKS and session.stage_backend_identity() == _backend)
	print("VR=", vr, " backend=", _backend.backend, " ticks=", sim.tick, " final NED=", sim.state.slice(0, 3))
	print("VR_FLIGHT numeric_sha256=", digest.finish().hex_encode())
	if vr:
		_pause_restart(flight, start)


func _run() -> void:
	SceneDetail.set_preference("low")
	for vr: bool in [false, true]:
		var flight := Main.new()
		flight.vr_pilot = vr
		flight.vr_simulated = vr
		flight.external_controller_selection = true
		flight.accident_reports_enabled = false
		flight.set_user_args(PackedStringArray(["--quick-flight", "--start=runway",
			"--soundscape=off", "--smoke=off", "--crash-effects=off"]))
		root.add_child(flight)
		if flight.startup_complete and flight.startup_error.is_empty() and flight.session != null \
				and flight.session.is_flyable() and (not vr or flight.vr_view != null):
			_fly(flight)
		else:
			_check("flight startup: " + flight.startup_error, false)
		flight.free()
		await process_frame
		if _failed > 0:
			break
	print("VR flight: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)
