extends SceneTree
const Shell := preload("res://app_root.gd")
const Registry := preload("res://input/controller_registry.gd")
const Profile := preload("res://input/controller_profile.gd")
const Actions := preload("res://input/controller_actions.gd")
var failures := 0
var checks := 0

class RestartShell extends Shell:
	var restarts := 0
	func open_pause() -> void: pass
	func _request_flight_restart() -> void: restarts += 1

class FakeSession extends Node:
	var calibration: Variant = null
	var cut := false
	func set_controller_cut(held: bool) -> void: cut = held

class FakeFlight extends Node:
	var session: Node
	var capabilities := {gear = true, smoke = false, flaps = false}
	var received: Array[String] = []
	func controller_capabilities() -> Dictionary: return capabilities.duplicate()
	func controller_action(action: String) -> bool:
		received.append(action)
		return false

class FakeService extends Node:
	var registry = Registry.new()
	var profile: Dictionary = Profile.defaults()
	func profile_for_device(_id: int) -> Dictionary: return profile.duplicate(true)

func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	var shell := RestartShell.new()
	var service := FakeService.new()
	service.registry.update_devices([{"id": 1, "known": true, "name": "Synthetic Xbox"}])
	service.registry.select_device("flight", 1)
	service.profile.actions = {"throttle_cut": {"type": "key", "keycode": KEY_K}}
	var flight := FakeFlight.new()
	var session := FakeSession.new()
	flight.session = session
	shell.flight = flight
	shell.controllers = service
	var key := InputEventKey.new()
	key.keycode = KEY_K
	key.pressed = true
	shell._input(key)
	check("logical-only key holds cut", session.cut)
	key = InputEventKey.new()
	key.keycode = KEY_L
	key.pressed = true
	shell._input(key)
	check("another logical-only key cannot release held cut", session.cut)
	key.keycode = KEY_K
	key.pressed = false
	shell._input(key)
	check("matching release clears hold and empty source", not session.cut and shell._controller_action_edges.is_empty())
	for id in range(2, 100):
		var other := InputEventJoypadButton.new()
		other.device = id
		other.button_index = JOY_BUTTON_A
		other.pressed = true
		shell._input(other)
	check("foreign devices cannot accumulate empty action state", shell._controller_action_edges.is_empty())
	shell._controller_action_edges = {"key:75": PackedStringArray(["throttle_cut"]), "1:button:6": PackedStringArray(["pause"])}
	session.cut = true
	shell._release_controller_holds()
	check("menu transition releases flight holds while retaining their physical edge", not session.cut \
		and shell._controller_action_edges.has("key:75") and shell._controller_action_require_off.has("1:throttle_cut"))
	check("menu transition retains pause edge against held repeat", shell._controller_action_edges["1:button:6"] == PackedStringArray(["pause"]))
	shell._input(key)
	check("a real key release clears the retained hold edge", not shell._controller_action_edges.has("key:75") and not shell._controller_action_require_off.has("1:throttle_cut"))
	flight.received.clear()
	var equipment := InputEventJoypadButton.new()
	equipment.device = 1
	equipment.button_index = JOY_BUTTON_B
	equipment.pressed = true
	shell._input(equipment)
	shell._input(equipment)
	check("automatic jet gear dispatches once per press through the shell", flight.received == ["gear_toggle"])
	equipment.pressed = false
	shell._input(equipment)
	flight.capabilities = {gear = false, smoke = true}
	equipment.pressed = true
	shell._input(equipment)
	check("changing to fixed gear removes the automatic action", flight.received == ["gear_toggle"])
	equipment.button_index = JOY_BUTTON_RIGHT_SHOULDER
	equipment.pressed = false
	shell._input(equipment) # the capability change installed a new binding; establish its OFF state
	equipment.pressed = true
	shell._input(equipment)
	check("installed smoke picks up the standard shoulder button", flight.received == ["gear_toggle", "smoke_toggle"])
	equipment.pressed = false
	shell._input(equipment)
	flight.capabilities = {}
	equipment.pressed = true
	shell._input(equipment)
	check("unsupported activities never inherit automatic equipment", flight.received == ["gear_toggle", "smoke_toggle"])
	flight.capabilities = {toy_bomb = true, toy_rocket = true, toy_release = true}
	flight.received.clear()
	var trigger := InputEventJoypadMotion.new()
	trigger.device = 1
	for axis in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT]:
		trigger.axis = axis
		for amount in [0.0, 0.8, 1.0, 0.64, 0.66, 0.0]:
			trigger.axis_value = amount
			shell._input(trigger)
	equipment.button_index = JOY_BUTTON_X
	for down in [false, true, true, false]:
		equipment.pressed = down
		shell._input(equipment)
	check("held triggers and face button dispatch once per fitted toy, without cycling overlays",
		flight.received == ["toy_rocket", "toy_bomb", "toy_release"])
	flight.capabilities = {gear = true, smoke = false}
	flight.received.clear()
	equipment.pressed = true
	equipment.button_index = JOY_BUTTON_B
	shell._controller_action_edges[Actions.event_source(equipment)] = PackedStringArray(["back"])
	shell._input(equipment)
	check("held menu Back cannot turn into a gear toggle after resume", flight.received.is_empty())
	equipment.pressed = false
	shell._input(equipment)
	equipment.pressed = true
	shell._input(equipment)
	check("gear works after releasing and pressing Back again in flight", flight.received == ["gear_toggle"])
	flight.received.clear()
	flight.capabilities = {flaps = true}
	equipment.button_index = JOY_BUTTON_A
	shell._controller_action_edges[Actions.event_source(equipment)] = PackedStringArray(["accept"])
	shell._input(equipment)
	check("held menu Accept cannot deploy flaps after launch", flight.received.is_empty())
	equipment.pressed = false
	shell._input(equipment)
	equipment.pressed = true
	shell._input(equipment)
	check("A cycles flaps after release and a new press", flight.received == ["flaps_cycle"])
	equipment.button_index = JOY_BUTTON_BACK
	check("new restart mapping waits for its own OFF", shell._route_controller_restart(equipment) and shell.restarts == 0)
	equipment.pressed = false
	shell._route_controller_restart(equipment)
	equipment.pressed = true
	check("default restart is handled by flight owner", shell._route_controller_restart(equipment) and shell.restarts == 1)
	check("held restart cannot repeat", shell._route_controller_restart(equipment) and shell.restarts == 1)
	equipment.pressed = false
	shell._route_controller_restart(equipment)
	equipment.device = 2
	equipment.pressed = true
	check("other device cannot restart", not shell._route_controller_restart(equipment) and shell.restarts == 1)
	service.profile.kind = "radio"
	service.profile.actions.restart_flight = {type = "axis", axis = 9, sign = 1, threshold = 0.65}
	var motion := InputEventJoypadMotion.new()
	motion.device = 1
	motion.axis = 9
	motion.axis_value = 0.8
	check("new radio mapping cannot inherit an armed edge", shell._route_controller_restart(motion) and shell.restarts == 1)
	motion.axis_value = 0.0
	shell._route_controller_restart(motion)
	for value in [0.7, 0.64, 0.66]:
		motion.axis_value = value
		shell._route_controller_restart(motion)
	check("radio channel jitter causes exactly one restart", shell.restarts == 2)
	motion.axis_value = 0.4
	shell._route_controller_restart(motion)
	motion.axis_value = 0.7
	shell._route_controller_restart(motion)
	check("radio channel rearms after returning OFF", shell.restarts == 3)
	motion.axis_value = 0.0
	shell._route_controller_restart(motion)
	session.calibration = RefCounted.new()
	motion.axis_value = 0.8
	check("calibration consumes no restart", not shell._route_controller_restart(motion) and shell.restarts == 3)
	session.calibration = null
	shell._route_controller_restart(motion)
	check("held calibration channel cannot queue a reset", shell.restarts == 3)
	# Exit decisions must observe releases/presses while suppressing every flight action.
	service.profile = Profile.defaults()
	flight.capabilities = {gear = true, smoke = false}
	flight.received.clear()
	shell._controller_action_edges.clear()
	equipment.device = 1
	equipment.button_index = JOY_BUTTON_B
	equipment.pressed = false
	shell._input(equipment) # the profile changed from radio to gamepad; require a new OFF
	equipment.pressed = true
	shell._input(equipment)
	check("departure fixture begins with one gear action", flight.received == ["gear_toggle"])
	shell._exit_request_active = true
	equipment.pressed = false
	shell._input(equipment)
	check("release during departure clears the old action edge", not shell._controller_action_edges.has(Actions.event_source(equipment)))
	equipment.pressed = true
	shell._input(equipment)
	check("press during departure cannot dispatch an action", flight.received.size() == 1)
	shell._exit_request_active = false
	shell._input(equipment)
	check("button held through Stay cannot become a fresh command", flight.received.size() == 1)
	equipment.pressed = false
	shell._input(equipment)
	equipment.pressed = true
	shell._input(equipment)
	check("release and fresh press after Stay acts exactly once", flight.received.size() == 2)
	shell._exit_request_active = true
	equipment.button_index = JOY_BUTTON_BACK
	equipment.pressed = false
	shell._route_controller_restart(equipment)
	equipment.pressed = true
	check("restart is observed but refused during departure", not shell._route_controller_restart(equipment) and shell.restarts == 3)
	shell._exit_request_active = false
	check("restart held through Stay remains consumed", shell._route_controller_restart(equipment) and shell.restarts == 3)
	shell.free()
	flight.free()
	session.free()
	service.free()
	print("controller routing audit: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
