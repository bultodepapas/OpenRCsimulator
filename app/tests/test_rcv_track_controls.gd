## RCV-53. Exercise the optional belt controls through the real garage and input poll.
extends SceneTree

const Activity := preload("res://vehicles/ground/ground_scene.gd")
const Registry := preload("res://input/controller_registry.gd")
const PAD := {"id": 15, "name": "DualSense", "guid": "belt-test", "known": true, "kind": "gamepad"}
const RADIO := {"id": 13, "name": "RC radio", "known": false, "kind": "radio"}

class TestActivity extends Activity:
	var keys := {}
	func _key(code: Key) -> bool:
		return keys.get(code, false)

var car: TestActivity
var shared := Registry.new()
var axes := {}
var reverse_held := false
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)


func _start(practice: bool) -> bool:
	car = TestActivity.new()
	car.controller_registry = shared
	car.vehicle_id = "neve-360"
	car.use_practice_fixture = practice
	car.enable_audio = false
	car.enable_course_visual = false
	car.joy_axis_reader = func(_id: int, axis: JoyAxis) -> float: return axes.get(axis, 0.0)
	car.joy_button_reader = func(_id: int, index: JoyButton) -> bool: return index == JOY_BUTTON_B and reverse_held
	root.add_child(car)
	car.set_physics_process(false)
	car.set_process(false)
	_check(car.startup_error.is_empty(), "tracked activity starts " + car.startup_error)
	return car.startup_error.is_empty()


func _step(ticks := 1) -> void:
	for i in ticks:
		car._physics_process(1.0 / 240.0)
	car._process(0.0)


func _yaw(x: PackedFloat64Array) -> float:
	return atan2(2.0 * (x[6] * x[9] + x[7] * x[8]), 1.0 - 2.0 * (x[8] * x[8] + x[9] * x[9]))


func _full_turn(split: bool, direction: int) -> void:
	axes.clear()
	reverse_held = false
	car.open_garage()
	car.handle_action("reset")
	car.dashboard.independent_tracks.button_pressed = split
	_step(2)
	car.handle_action("resume")
	var origin: PackedFloat64Array = car.session.state_snapshot()
	var previous := _yaw(origin)
	var swept := 0.0
	var farthest := 0.0
	if split:
		axes = {JOY_AXIS_TRIGGER_RIGHT: 1.0, JOY_AXIS_RIGHT_Y: float(direction)}
		reverse_held = direction < 0
	else:
		axes = {JOY_AXIS_LEFT_X: float(direction)}
	for i in 720:
		car._physics_process(1.0 / 240.0)
		var x: PackedFloat64Array = car.session.state_snapshot()
		var yaw := _yaw(x)
		swept += wrapf(yaw - previous, -PI, PI)
		previous = yaw
		farthest = maxf(farthest, sqrt((x[0] - origin[0]) ** 2 + (x[1] - origin[1]) ** 2))
		if direction * swept >= TAU:
			break
	car._process(0.0)
	var label := ("independent" if split else "classic") + (" right" if direction > 0 else " left")
	var meter: Control = car.dashboard.track_meter
	print("%s · %.2f degrees · %d ticks · maximum drift %.2f mm" % [
		label, rad_to_deg(swept), car.session.tick, 1000.0 * farthest])
	_check(swept * direction >= TAU and farthest < 0.02, label + " completes a stationary turn")
	_check(absf(meter.pivot_angle - swept) < deg_to_rad(0.5), label + " HUD follows unwrapped chassis heading")
	_check(meter.speeds.x * direction > 0.0 and meter.speeds.y * direction < 0.0, label + " belts counter-rotate")
	var final: PackedByteArray = car.session.state_snapshot().to_byte_array()
	_check(car.session.replay(car.session.control_tape_snapshot()) and car.session.state_snapshot().to_byte_array() == final,
		label + " control tape reproduces the turn")
	axes.clear()
	reverse_held = false
	car.open_garage()
	car.handle_action("reset")
	_check(meter.pivot_angle == 0.0, label + " reset clears the turn")


func _pad() -> void:
	var hud: CanvasLayer = car.dashboard
	_check(hud.controller_choice.item_count == 2 and car._controller_device_id == PAD.id, "exclude raw radio")
	var standard: String = hud.control_hint.text
	axes[JOY_AXIS_RIGHT_Y] = -1.0
	_step()
	_check(not hud.independent_tracks.button_pressed and car._controls_ready(car._last_controls),
		"classic controls ignore the right stick")
	hud.independent_tracks.button_pressed = true
	car.handle_action("resume")
	_check(car.session.paused and car.session.tick == 0, "mode switch requires neutral right stick")
	_check(hud.control_hint.text != standard and hud.control_hint.text.contains("R2")
		and hud.control_hint.text.contains("L2"), "independent help preserves controller glyphs")
	axes = {JOY_AXIS_RIGHT_Y: 0.10, JOY_AXIS_LEFT_Y: -0.10, JOY_AXIS_TRIGGER_RIGHT: 0.02}
	_step(2)
	_check(car._controls_ready(car._last_controls), "stick and trigger noise stay neutral")
	reverse_held = true
	car.handle_action("resume")
	_check(car.session.paused, "reverse button alone prevents a stale neutral resume")
	reverse_held = false
	car.handle_action("resume")
	axes = {JOY_AXIS_TRIGGER_RIGHT: 1.0}
	_step(90)
	_check(car.session.tick == 90 and car._last_controls.steering > 0.0
		and hud.track_meter.speeds.x > absf(hud.track_meter.speeds.y), "trigger drives the left belt")
	axes = {JOY_AXIS_RIGHT_Y: -1.0}
	_step(90)
	_check(car._last_controls.steering < 0.0 and hud.track_meter.speeds.y > absf(hud.track_meter.speeds.x),
		"right stick up drives the right belt")
	axes = {JOY_AXIS_LEFT_Y: -1.0, JOY_AXIS_RIGHT_Y: 1.0}
	_step()
	_check(car._last_controls.steering > 0.0 and car._last_controls.throttle == 0.0, "opposing sticks pivot right")
	axes[JOY_AXIS_TRIGGER_RIGHT] = 0.05
	_step()
	_check(car._last_controls.track_left == 1.0, "resting on the trigger does not take over the left stick")
	axes.clear()
	_step()
	reverse_held = true
	axes = {JOY_AXIS_TRIGGER_RIGHT: 1.0, JOY_AXIS_RIGHT_Y: -1.0}
	_step()
	_check(car._last_controls.steering < 0.0 and car._last_controls.throttle == 0.0, "reverse trigger pivots left")
	axes[JOY_AXIS_TRIGGER_LEFT] = 0.52
	_step()
	_check(is_equal_approx(car._last_controls.brake, 0.5) and car._last_controls.throttle == 0.0,
		"shared analogue brake takes priority")
	reverse_held = false
	axes = {JOY_AXIS_RIGHT_Y: NAN}
	var tick: int = car.session.tick
	_step()
	_check(car.session.paused and hud.menu_visible and car.session.tick == tick, "invalid stick pauses without a tick")
	axes.clear()
	_step()
	car.handle_action("resume")
	_check(not car.session.paused, "explicit neutral resume after invalid input")
	shared.update_devices([RADIO])
	_check(car.session.paused and car._controller_requires_selection, "loss of the selected controller pauses")


func _keyboard() -> void:
	car.select_driving_device(-1)
	_step(3)
	_check(car.dashboard.independent_tracks.button_pressed and car.dashboard.control_hint.text.contains("W")
		and not car.dashboard.control_hint.text.contains("R2"), "keyboard refresh keeps the layout")
	car.keys = {KEY_UP: true, KEY_DOWN: true}
	car.handle_action("resume")
	_check(car.session.paused, "opposing keys do not count as a neutral keyboard")
	car.keys.clear()
	_step()
	car.handle_action("resume")
	car.keys = {KEY_W: true, KEY_DOWN: true, KEY_SHIFT: true}
	_step()
	var fine: float = car._last_controls.steering
	_check(fine > 0.0 and fine < 1.0 and car._last_controls.throttle == 0.0, "precision scales both sides equally")
	car.keys = {KEY_S: true, KEY_UP: true}
	_step()
	_check(car._last_controls.steering < -fine and car._last_controls.throttle == 0.0, "opposite keyboard pivot")
	car.keys[KEY_SPACE] = true
	_step()
	_check(car._last_controls.brake == 1.0, "Space brakes both tracks")
	car.open_garage()
	car.keys.clear()
	car.dashboard.independent_tracks.button_pressed = false
	_step(2)
	for pair: Dictionary in [{KEY_W: true, KEY_S: true}, {KEY_A: true, KEY_D: true}]:
		car.keys = pair
		car.handle_action("resume")
		_check(car.session.paused, "conventional drive also requires both opposing keys up")
	car.keys.clear()
	car.handle_action("resume")
	car.keys = {KEY_UP: true}
	_step()
	_check(car._last_controls.throttle == 1.0 and car._last_controls.steering == 0.0, "restore conventional throttle")


func _one_side(key: Key, scale: float) -> void:
	car.open_garage()
	car.keys.clear()
	car.handle_action("reset")
	car.dashboard.independent_tracks.button_pressed = true
	var d: PackedFloat64Array = car.session.damage_snapshot()
	d[9] = 1.0 - scale
	_check(car.session._damage.restore_snapshot(d), "drive damage fixture")
	_step(3)
	car.handle_action("resume")
	car.keys = {key: true}
	_step(150)
	var side := 1.0 if key == KEY_W else -1.0
	var worst := 0.0
	for fine in [false, true, false]:
		car.keys[KEY_SHIFT] = fine
		for i in 50:
			var servo: float = car.session.state_snapshot()[29] / car._model.max_steer_angle_rad
			car._physics_process(1.0 / 240.0)
			var drive: float = car.session._last_effective_controls.throttle
			worst = maxf(worst, absf(drive - side * servo * car._model.track_steer_fraction))
	_check(car.session.tick == 300 and car.session._last_effective_controls.throttle > 0.1 and worst < 1e-8,
		"inactive side stays neutral through Shift at drive scale %.2f, error %.8f" % [scale, worst])


func _lesson_release(split: bool, fine: bool, pad: bool) -> void:
	car.open_garage()
	car.handle_action("reset")
	car.select_driving_device(PAD.id if pad else -1)
	car.dashboard.independent_tracks.button_pressed = split
	_step(3)
	car.handle_action("resume")
	_step(10)
	car._trail._es = false
	if pad:
		axes = {JOY_AXIS_LEFT_Y: -0.52, JOY_AXIS_RIGHT_Y: 0.52} if split else {JOY_AXIS_LEFT_X: 0.52}
	else:
		car.keys = {KEY_W: true, KEY_DOWN: true, KEY_SHIFT: fine} if split else {KEY_D: true, KEY_SHIFT: fine}
	for i in 480:
		car._physics_process(1.0 / 240.0)
		if "Release now" in car._trail._guide.text:
			break
	var at_release: int = car.session.tick
	axes.clear()
	car.keys.clear()
	_step(180)
	var angle := rad_to_deg(wrapf(_yaw(car.session.state_snapshot()) - car._trail._heading, -PI, PI))
	print("Release at %d, settled %.2f deg, split %s fine %s pad %s" % [at_release, angle, split, fine, pad])
	_check(at_release < 490 and car._trail.stage == 1, "following the early release cue reaches reverse")


func _run() -> void:
	shared.update_devices([RADIO, PAD])
	shared.select_device("flight", RADIO.id)
	if _start(true):
		_full_turn(false, 1)
		_full_turn(true, -1)
		_full_turn(true, 1)
		car.dashboard.independent_tracks.button_pressed = false
		_pad()
		_keyboard()
		_one_side(KEY_W, 1.0)
		_one_side(KEY_UP, 0.5)
		_check(shared.selected_device_id("flight") == RADIO.id, "flight selection stays with the radio")
	car.free()
	await process_frame
	if _start(false):
		shared.update_devices([RADIO, PAD])
		car.dashboard.independent_tracks.button_pressed = true
		car.dashboard.mode_selected.emit(Activity.PRECISION_MODE)
		_check(car._trail != null and car.dashboard.independent_tracks.button_pressed, "Bridge keeps independent controls")
		car.dashboard.independent_tracks.button_pressed = false
		_check(car.mode == Activity.PRECISION_MODE and car._trail != null, "the control scheme is independent of the lesson")
		if car._trail != null:
			for split in [false, true]:
				_lesson_release(split, false, false)
				_lesson_release(split, true, false)
				_lesson_release(split, false, true)
	car.free()
	print("RCV track controls: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
