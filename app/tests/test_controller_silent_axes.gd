extends SceneTree
## D6-GP-09: controls learned on a raw controller that nobody has touched since it was plugged in. Every axis reads
## 0.0 until its first event, which carries the resting value and arrives together with the movement (godot#105676).
const Service := preload("res://input/controller_service.gd")
const Profile := preload("res://input/controller_profile.gd")
const Setup := preload("res://ui/controller_setup.gd")
const Actions := preload("res://input/controller_actions.gd")
const PauseMenu := preload("res://ui/pause_menu.gd")
const RcInput := preload("res://input/rc_input.gd")
const PATH := "user://controller_silent_axes_test.cfg"
const DEVICE := 5
var checks := 0
var failures := 0
var axes := PackedFloat64Array()
var service: Service
var setup: Setup


func check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label, " ", detail)


func _initialize() -> void: _run.call_deferred()


func open(preset: String) -> void:
	axes.resize(10)
	axes.fill(0.0)
	service = Service.new()
	service.store = Service.Store.new(PATH, PATH + ".legacy")
	service.enumerate_devices = func() -> Array: return [{"id": DEVICE, "guid": "silent", "name": "Raw controller",
		"raw_name": "Raw controller", "known": false, "kind": "radio", "vendor_id": 1, "product_id": 2}]
	root.add_child(service)
	service.set_process(false)
	var profile := Profile.defaults("radio", preset)
	profile.configured = true
	check("fixture profile saves", service.save_settings_from_setup(profile, DEVICE, -1).ok)
	setup = Setup.new()
	setup.axis_preview_provider = func(_id: int, axis: int) -> float: return axes[axis]
	setup.button_preview_provider = func(_id: int, _button: int) -> bool: return false
	setup.configure(service.registry, service.store, DEVICE, -1, Actions.AIRPLANE_CAPABILITIES)
	root.add_child(setup)
	for _i in 4: await process_frame


func close() -> void:
	setup.free()
	service.free()
	for suffix in ["", ".tmp", ".rollback"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH + suffix))
	await process_frame


func send(axis: int, value: float) -> void:
	axes[axis] = value
	var motion := InputEventJoypadMotion.new()
	motion.device = DEVICE
	motion.axis = axis as JoyAxis
	motion.axis_value = value
	setup._input(motion)


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	# Remap: a switch resting at OFF (-1) is flipped to ON. Its first event must not be taken for the choice.
	await open("radio_custom")
	check("remap starts", setup.start_capture_for("restart_flight"))
	send(6, -1.0)
	send(6, 1.0)
	var binding: Dictionary = setup.current_profile().actions.get("restart_flight", {})
	check("an untouched switch binds to its ON side", binding.get("axis", -1) == 6 and binding.get("sign", 0) == 1, str(binding))
	await close()

	# "Move the control": the measurement works on the first try, with the real OFF position.
	await open("edgetx_airplane")
	check("switch measurement starts", setup.start_capture_for("aux:gear"))
	setup._confirm_axis_off()
	send(4, -1.0)
	send(4, 1.0)
	for _i in 4: setup._sample_axis_capture(0.1)
	send(4, -1.0)
	for _i in 4:
		if setup._axis_capture != null: setup._sample_axis_capture(0.1)
	var gear: Dictionary = setup._draft_aux("gear")
	check("an untouched switch is measured on the first try", gear.get("off", 0.0) == -1.0 and gear.get("on", 0.0) == 1.0, str(gear))
	await close()

	# Detect: a throttle lever pushed slowly from LOW, starting at the end of its travel.
	for low: float in [-1.0, 1.0]:
		var detector := Setup.AxisDetector.new()
		var reading := PackedFloat64Array()
		reading.resize(10)
		detector.begin(reading)
		var result := {}
		for step in 121:
			reading[2] = lerpf(low, -low, step / 120.0)
			if step == 0: detector.set_rest(2, low)
			result = detector.sample(reading, 1.0 / 60.0)
			if result.has("axis") or result.has("error"): break
		check("a lever pushed slowly keeps its direction, LOW at %s" % low, result.get("axis", -1) == 2 and result.negative == (low > 0.0), str(result))
	_pause_text()
	print("Controller silent axes: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


class FlightStub extends Node:
	var external_controller_selection := true
	var _controller_lost := false
	var radio := RcInput.new()
	var crash := {}
	var crash_auto_restart := false
	var pause_reason := ""
	func is_flyable() -> bool: return true


## A radio at LOW that has sent nothing reads 50 %: the menu asks for a movement instead of showing that number.
func _pause_text() -> void:
	var session := FlightStub.new()
	var menu := PauseMenu.new()
	session.radio.connect_device(DEVICE, {"name": "EdgeTX", "known": false}, RcInput.DEFAULT_PROFILE)
	var axis: int = RcInput.DEFAULT_PROFILE.throttle.axis
	check("an unreported throttle has no percentage", menu.controller_value_text(session).is_empty())
	check("and the pilot is asked to move it", "Raise it a little" in menu._session_status_text(session))
	session.radio.on_motion(DEVICE, axis, 1.0)
	check("a reported high throttle is asked to go down", menu._session_status_text(session).begins_with("Lower the throttle")
		and "100%" in menu.controller_value_text(session))
	menu.free()
	session.free()
