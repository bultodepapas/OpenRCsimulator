extends SceneTree

const Ground := preload("res://vehicles/ground/ground_scene.gd")

class FakeRegistry extends RefCounted:
	signal selection_changed(role: String, id: int)
	var selected := {"flight": -1, "ui": -1}
	var devices := {}

	func selected_device_id(role: String) -> int:
		return int(selected.get(role, -1))

	func device_for_id(device_id: int) -> Dictionary:
		return devices.get(device_id, {}).duplicate(true)

	func select(role: String, device_id: int) -> void:
		selected[role] = device_id
		selection_changed.emit(role, device_id)

var checks := 0
var failures := 0
var polled_ids: Array[int] = []
var axis_values := {}
var reverse_held := false

func check(label: String, condition: bool) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label)

func gamepad(device_id: int, generation := 1) -> Dictionary:
	return {"id": device_id, "connected": true, "known": true, "kind": "gamepad", "generation": generation}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var registry := FakeRegistry.new()
	registry.devices[7] = gamepad(7)
	registry.devices[8] = gamepad(8)
	registry.devices[9] = {"id": 9, "connected": true, "known": false, "kind": "radio", "generation": 1}
	registry.devices[10] = {"id": 10, "connected": true, "known": false, "kind": "joystick", "generation": 1}
	registry.devices[11] = {"id": 11, "connected": true, "known": false, "kind": "gamepad", "generation": 1}
	var ground := Ground.new()
	ground.controller_registry = registry
	ground.joy_axis_reader = func(device_id: int, axis: JoyAxis) -> float:
		polled_ids.append(device_id)
		return float(axis_values.get(axis, 0.0))
	ground.joy_button_reader = func(device_id: int, button: JoyButton) -> bool:
		polled_ids.append(device_id)
		return reverse_held and button == JOY_BUTTON_B
	ground._connect_controller_registry()
	registry.select("ui", 8)
	registry.select("flight", 7)
	check("selection captures only the flight gamepad", ground._controller_device_id == 7 and not ground._controller_requires_selection)
	axis_values[JOY_AXIS_LEFT_X] = 0.5
	axis_values[JOY_AXIS_TRIGGER_RIGHT] = 0.7
	axis_values[JOY_AXIS_TRIGGER_LEFT] = 0.3
	polled_ids.clear()
	var axes: Dictionary = ground._registry_joy_controls()
	check("ground sampler reads RT/LT and left-stick values", axes.right_trigger == 0.7 and axes.left_trigger == 0.3 and axes.left_x == 0.5)
	check("selected flight handle alone is polled", not polled_ids.is_empty() and polled_ids.all(func(id: int) -> bool: return id == 7))
	check("selected UI handle can send Start", ground._accept_controller_button(8))
	check("selected flight handle can send Start", ground._accept_controller_button(7))
	check("menu handle is excluded from driving-only shortcuts", not ground._accept_driving_controller_button(8))
	check("selected flight handle owns driving-only shortcuts", ground._accept_driving_controller_button(7))
	registry.select("ui", 11)
	check("selected connected UI gamepad can send Start", ground._accept_controller_button(11))
	registry.select("ui", 8)
	axis_values[JOY_AXIS_LEFT_X] = 0.0
	axis_values[JOY_AXIS_TRIGGER_RIGHT] = 0.0
	axis_values[JOY_AXIS_TRIGGER_LEFT] = 0.0
	var neutral_controls: Dictionary = ground._read_controls()
	check("ground drive sampler requires neutral gamepad sample", neutral_controls.source == "gamepad" and neutral_controls.throttle == 0.0)
	axis_values[JOY_AXIS_LEFT_X] = 0.5
	axis_values[JOY_AXIS_TRIGGER_RIGHT] = 0.7
	var drive_controls: Dictionary = ground._read_controls()
	check("RT accelerates and left stick steers using ground profile", is_equal_approx(drive_controls.throttle, (0.7 - 0.04) / 0.96) and is_equal_approx(drive_controls.steering, (0.5 - 0.12) / (1.0 - 0.12)))
	axis_values[JOY_AXIS_TRIGGER_LEFT] = 0.3
	var brake_controls: Dictionary = ground._read_controls()
	check("LT brakes and overrides RT throttle", is_equal_approx(brake_controls.brake, (0.3 - 0.04) / 0.96) and brake_controls.throttle == 0.0)
	_check_reversal(ground)

	registry.select("flight", 9)
	var radio_controls: Dictionary = ground._registry_joy_controls()
	check("radio selection blocks driving", ground._controller_requires_selection and not radio_controls.get("connected", true))
	check("radio Start is filtered", not ground._accept_controller_button(9))
	registry.select("flight", 10)
	var unknown_controls: Dictionary = ground._registry_joy_controls()
	check("unknown joystick cannot drive", ground._controller_requires_selection and not unknown_controls.get("connected", true))

	registry.devices[7] = gamepad(7)
	registry.select("flight", 7)
	check("valid explicit gamepad selection clears block", not ground._controller_requires_selection and ground._controller_device_id == 7)
	registry.devices[7].connected = false
	registry.select("flight", -1)
	var blocked := ground._read_controls()
	check("loss pauses input and forbids keyboard fallback", ground._controller_requires_selection and blocked.source == "none")
	check("explicit keyboard choice clears a prior loss", ground.apply_controller_selection(-1) and not ground._controller_requires_selection)
	check("keyboard transition starts neutral", ground._read_controls().source == "none")
	check("keyboard is available after explicit neutral transition", ground._read_controls().source == "keyboard")

	registry.devices[7] = gamepad(7, 1)
	registry.select("flight", 7)
	registry.devices[7] = gamepad(7, 2)
	var generation_controls: Dictionary = ground._registry_joy_controls()
	check("generation change pauses and requires reselection", not generation_controls.get("connected", true) and ground._controller_requires_selection)
	check("same handle can be explicitly reselected after generation change", ground.apply_controller_selection(7) and not ground._controller_requires_selection)
	registry.select("ui", 8)
	check("selected UI device can send Start but cannot control the car", ground._accept_controller_button(8) and not ground._accept_driving_controller_button(8))
	check("unselected handle is rejected for Start", not ground._accept_controller_button(99))

	ground.controller_registry = null
	check("uninitialized activity rejects unowned controller buttons", not ground._accept_controller_button(99))
	ground.free()
	print("Ground controller integration: %d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures else 0)


func _check_reversal(ground: Ground) -> void:
	var live := Ground.Session.new()
	ground.session = live
	axis_values.clear()
	check("electric session arms", live.prepare_default() and live.tick_once(ground._read_controls()) and live.resume())
	axis_values[JOY_AXIS_TRIGGER_RIGHT] = 0.7
	for i in 96:
		ground._physics_process(Ground.Session.DT)
	check("electric truck is moving forward", live.forward_speed_m_per_s() > 0.5)
	live.pause()
	axis_values.clear()
	reverse_held = true
	ground._physics_process(Ground.Session.DT)
	check("held direction alone blocks resume", not ground._controls_ready(ground._read_controls()) and not live.resume())
	reverse_held = false
	check("neutral re-arms without advancing", live.tick_once(ground._read_controls()) and live.resume() and live.tick == 96)
	axis_values[JOY_AXIS_TRIGGER_RIGHT] = 1.0
	reverse_held = true
	ground._physics_process(Ground.Session.DT)
	check("reverse while moving records brake", live.control_tape_snapshot().slice(-4) == PackedFloat64Array([0, 0, 1, 0]))
	for i in 240:
		ground._physics_process(Ground.Session.DT)
		if live.forward_speed_m_per_s() < -0.2:
			break
	check("holding reverse drives backward after braking", live.forward_speed_m_per_s() < -0.2)
	var replay := Ground.Session.new()
	check("recorded direction change replays without the controller",
		replay.prepare_default() and replay.replay(live.control_tape_snapshot()) and
		replay.state_snapshot().to_byte_array() == live.state_snapshot().to_byte_array())
	replay.free()
	ground.session = null
	live.free()
	reverse_held = false
	axis_values.clear()
