extends SceneTree
## D6-GP-10: the throttle cut and the helicopter's arm, hold, mode and trainer follow the position of a radio switch,
## through menus and restarts. Buttons of a gamepad or joystick keep toggling.
const Airplane := preload("res://sim/flight_session.gd")
const Helicopter := preload("res://sim/helicopter_flight_session.gd")
const Activity := preload("res://helicopter_main.gd")
const Profile := preload("res://input/controller_profile.gd")
const Actions := preload("res://input/controller_actions.gd")
const Field := preload("res://data/field_loader.gd")
const PauseMenu := preload("res://ui/pause_menu.gd")
const DEVICE := 3
const INFO := {"guid": "switch-test", "name": "EdgeTX RadioMaster TX16S", "vendor_id": 0x1209, "product_id": 0x4f54}
const ARM := 4
const HOLD := 5
const MODE := 6
const CUT := 7
const BUTTON := 20
var checks := 0
var failures := 0
var axes := PackedFloat64Array()
var buttons := {}


func check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label, " ", detail)


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func switch(axis: int) -> Dictionary: return {"type": "axis", "axis": axis, "sign": 1, "threshold": 0.65}


func profile(kind := "radio") -> Dictionary:
	var result: Dictionary = Profile.defaults(kind, "radio_custom")
	result.configured = true
	result.actions = {"helicopter_arm": switch(ARM), "helicopter_hold": switch(HOLD), "helicopter_mode": switch(MODE),
		"throttle_cut": switch(CUT), "helicopter_trainer": {"type": "button", "button": BUTTON}}
	return result


## Every switch at OFF and the throttle at its lowest; `silent` axes have sent nothing since the radio was connected.
func connect_radio(session: Node, chosen: Dictionary, silent: Array = []) -> void:
	axes.resize(10)
	axes.fill(-1.0)
	for axis in [0, 1, 3] + silent: axes[axis] = 0.0
	buttons.clear()
	session.read_axis = func(_device: int, axis: int) -> float: return axes[axis] if axis < axes.size() else 0.0
	session.read_button = func(_device: int, button: int) -> bool: return buttons.has(button)
	session.external_controller_selection = true
	check("radio accepted", session.apply_controller_selection(DEVICE, INFO, chosen), session.pause_reason)
	for axis in 10:
		if axis not in silent: session.radio.on_motion(DEVICE, axis, axes[axis])
	poll(session)


func poll(session: Node) -> void:
	session.input_enabled = true
	session._physics_process(session.sim.dt())
	session.input_enabled = false


func move(session: Node, axis: int, value: float) -> void:
	axes[axis] = value
	session.radio.on_motion(DEVICE, axis, value)
	poll(session)


func pause(session: Node) -> void:
	session.hold("menu")
	poll(session)


func resume(session: Node) -> void:
	session.release("menu")
	session.resume()
	poll(session)


func _run() -> void:
	_kinds()
	_airplane()
	_helicopter()
	_airborne()
	print("Radio switch positions: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _kinds() -> void:
	var button := {"type": "button", "button": 1}
	check("radio channels are switches", Actions.is_switch("radio", button) and Actions.is_switch("radio", switch(4)))
	check("a joystick lever is a switch and its button is not", Actions.is_switch("joystick", switch(4)) and not Actions.is_switch("joystick", button))
	check("nothing on a gamepad or keyboard is", not Actions.is_switch("gamepad", switch(4)) and not Actions.is_switch("gamepad", button)
		and not Actions.is_switch("radio", {"type": "key", "keycode": KEY_H}) and not Actions.is_switch("radio", {"type": "unbound"}))


func _airplane() -> void:
	var session := Airplane.new()
	session.physics_enabled = false
	session.input_enabled = false
	root.add_child(session)
	session.setup()
	check("airplane ready", session.is_flyable(), session.start_error)
	connect_radio(session, profile())
	session.resume()
	move(session, 2, 0.5)
	check("cut OFF leaves the throttle alone", not session.sim.paused and session.commands.throttle > 0.5 and not session.controller_cut_held)
	pause(session)
	move(session, CUT, 1.0)
	var menu := PauseMenu.new()
	move(session, 2, -1.0) # a radio lowers its throttle before it may continue
	check("Pause says that the cut is on", "Throttle cut is on" in session.switch_warning() and "Throttle cut is on" in menu._session_status_text(session))
	resume(session)
	move(session, 2, 0.5)
	check("a cut switched on in Pause stops the engine", not session.sim.paused and session.controller_cut_held and session.commands.throttle == 0.0)
	pause(session)
	move(session, 2, -1.0)
	resume(session)
	move(session, 2, 0.5)
	check("a cut left on through Pause stays on", session.controller_cut_held and session.commands.throttle == 0.0)
	pause(session)
	move(session, CUT, -1.0)
	move(session, 2, -1.0)
	check("Pause reports ready controls again", session.switch_warning().is_empty() and not "Throttle cut" in menu._session_status_text(session))
	resume(session)
	move(session, 2, 0.5)
	check("a cut switched off in Pause releases the engine", not session.controller_cut_held and session.commands.throttle > 0.5)
	# The switch already stands at cut when the radio is chosen.
	connect_radio(session, profile())
	move(session, CUT, 1.0)
	session.resume()
	check("a cut already on at the start counts", session.controller_cut_held)
	# An axis that has sent nothing reads exactly 0.0: no position is assumed.
	connect_radio(session, profile(), [CUT])
	session.resume()
	check("a silent switch is not taken for ON or OFF", session.radio.switch_position("throttle_cut") == -1 and not session.controller_cut_held)
	# A joystick button springs back, so continuing does not read it as a position.
	var joystick := profile("joystick")
	joystick.actions = {"throttle_cut": {"type": "button", "button": BUTTON}}
	connect_radio(session, joystick)
	buttons[BUTTON] = true
	poll(session)
	session.resume()
	check("a held joystick button does not cut on Resume", not session.sim.paused and not session.controller_cut_held)
	menu.free()
	session.free()


func _helicopter() -> void:
	var session: Node = Helicopter.new()
	session.physics_enabled = false
	session.input_enabled = false
	root.add_child(session)
	check("helicopter ready", session.setup() and session.set_field(Field.load_from().field) and session.set_start_choice("ground") and session.reset(), session.start_error)
	var flight: Node = Activity.new()
	flight.session = session
	var start := func(chosen: Dictionary, silent: Array = []) -> void:
		session.reset()
		connect_radio(session, chosen, silent)
		move(session, 2, 2.0 * session.startup_collective - 1.0)
		session.resume()
		poll(session)
	# The usual start: hold ON, arm, then hold OFF.
	start.call(profile())
	check("flight runs", not session.sim.paused, session.pause_reason)
	move(session, HOLD, 1.0)
	move(session, ARM, 1.0)
	check("arm ON arms in hold", session.power.armed and session.zero_drive_hold, session.pause_reason)
	move(session, HOLD, -1.0)
	check("hold OFF starts the rotor", not session.zero_drive_hold, session.pause_reason)
	for _i in 5: poll(session)
	move(session, HOLD, 0.9)
	check("hold ON stops the drive", session.zero_drive_hold and session.power.armed)
	move(session, HOLD, 0.8)
	check("jitter does not toggle", session.zero_drive_hold)
	check("the same edge from the shell does not toggle either", flight.controller_action("helicopter_hold") and flight.controller_action("helicopter_arm")
		and session.zero_drive_hold and session.power.armed)
	move(session, HOLD, -1.0)
	move(session, ARM, -1.0)
	check("arm OFF stops the motor", not session.power.armed and session.zero_drive_hold)
	move(session, HOLD, 1.0)
	move(session, HOLD, -1.0)
	check("hold OFF cannot start a disarmed motor", session.zero_drive_hold and "disarmed" in session.pause_reason)

	# Switches moved in Pause: nothing starts, and nothing ends up inverted.
	start.call(profile())
	move(session, HOLD, 1.0)
	pause(session)
	move(session, ARM, 1.0)
	move(session, HOLD, -1.0)
	resume(session)
	check("Pause does not arm or release hold", not session.sim.paused and not session.power.armed and session.zero_drive_hold, session.pause_reason)
	move(session, ARM, -1.0)
	move(session, HOLD, 1.0)
	move(session, ARM, 1.0)
	move(session, HOLD, -1.0)
	check("the next movements start it normally", session.power.armed and not session.zero_drive_hold, session.pause_reason)
	pause(session)
	move(session, HOLD, 1.0)
	resume(session)
	check("a driven rotor does not continue with hold ON", session.sim.paused and not session.zero_drive_hold and "Rotor hold is on" in session.pause_reason, session.pause_reason)
	move(session, HOLD, -1.0)
	session.resume()
	poll(session)
	check("hold back to OFF continues with the drive kept", not session.sim.paused and not session.zero_drive_hold and session.power.armed, session.pause_reason)
	pause(session)
	move(session, CUT, 1.0)
	resume(session)
	check("nor with the throttle cut ON", session.sim.paused and "Throttle cut is on" in session.pause_reason, session.pause_reason)
	move(session, CUT, -1.0)
	session.resume()
	poll(session)
	check("cut back to OFF continues", not session.sim.paused and not session.zero_drive_hold)
	pause(session)
	move(session, ARM, -1.0)
	resume(session)
	check("nor with arm moved to OFF", session.sim.paused and session.power.armed and "arm switch is off" in session.pause_reason, session.pause_reason)
	move(session, ARM, 1.0)
	session.resume()
	poll(session)
	check("arm back to ON continues", not session.sim.paused and session.power.armed and not session.zero_drive_hold)
	move(session, HOLD, 1.0)
	pause(session)
	move(session, ARM, -1.0)
	resume(session)
	check("in hold, arm moved to OFF in Pause disarms on continuing", not session.sim.paused and not session.power.armed)

	# Mode and trainer.
	start.call(profile())
	move(session, 2, 1.0) # both curves meet at full collective: no confirmation is needed
	move(session, MODE, 1.0)
	check("mode ON selects idle-up", session.flight_mode == "idle_up", session.pause_reason)
	move(session, MODE, -1.0)
	check("mode OFF selects normal", session.flight_mode == "normal", session.pause_reason)
	session.flight_mode = "idle_up" # as after a keyboard change with the switch at OFF
	move(session, MODE, 1.0)
	check("mode ON never selects normal", session.flight_mode == "idle_up")
	move(session, MODE, -1.0)
	pause(session)
	move(session, MODE, 1.0)
	resume(session)
	check("mode moved in Pause applies on continuing", session.flight_mode == "idle_up", session.pause_reason)
	move(session, MODE, -1.0)
	move(session, 2, 0.0)
	move(session, MODE, 1.0)
	check("a large pitch change asks for the switch", session.flight_mode == "normal" and "Flip the mode switch" in session.pause_reason, session.pause_reason)
	move(session, MODE, -1.0)
	check("going back keeps the question", session.flight_mode == "normal" and session.pending_mode == "idle_up")
	move(session, MODE, 1.0)
	check("the second flip applies it", session.flight_mode == "idle_up" and session.pause_reason.is_empty(), session.pause_reason)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_I
	key.pressed = true
	flight._unhandled_input(key)
	check("a key does not work against the switch", session.flight_mode == "idle_up" and not flight._note.is_empty())
	check("a trainer switch standing at OFF starts without trainer", not session.trainer_enabled)
	buttons[BUTTON] = true
	poll(session)
	check("trainer ON, from a channel sent as a button", session.trainer_enabled)
	buttons.clear()
	poll(session)
	check("trainer OFF", not session.trainer_enabled)

	# A restart with every switch at "run" starts nothing, and asks before changing the pitch.
	move(session, HOLD, 1.0)
	move(session, ARM, 1.0)
	move(session, HOLD, -1.0)
	check("rotor runs before the restart", session.power.armed and not session.zero_drive_hold, session.pause_reason)
	session.reset()
	move(session, 2, -1.0) # the radio arms its input again at low collective
	session.resume()
	poll(session)
	check("restart stays disarmed and in hold", not session.sim.paused and not session.power.armed and session.zero_drive_hold, session.pause_reason)
	check("and idle-up asks for its switch", session.flight_mode == "normal" and "Flip the mode switch" in session.pause_reason, session.pause_reason)
	# Without the radio its switches no longer own the keys.
	check("keyboard selected", session.apply_controller_selection(-1, {}, {}))
	check("a disconnected radio follows nothing", not session.follows_switch("helicopter_arm") and session.switch_warning().is_empty())
	session.resume()
	key.physical_keycode = KEY_G
	var trainer: bool = session.trainer_enabled
	flight._unhandled_input(key)
	check("keys work again", not session.sim.paused and session.trainer_enabled != trainer)
	# Hold stood at ON since the radio was plugged in and has sent nothing; its first movement is OFF.
	start.call(profile(), [HOLD])
	move(session, ARM, 1.0)
	check("arms with a silent hold switch", session.power.armed, session.pause_reason)
	move(session, HOLD, -1.0)
	check("the first movement of a silent switch counts", not session.zero_drive_hold, session.pause_reason)

	# Joystick buttons still toggle through the shell.
	var joystick := profile("joystick")
	joystick.actions = {"helicopter_trainer": {"type": "button", "button": BUTTON}}
	start.call(joystick)
	buttons[BUTTON] = true
	poll(session)
	check("a joystick button is not followed", session.trainer_enabled and not session.follows_switch("helicopter_trainer"))
	flight.controller_action("helicopter_trainer")
	check("its press toggles", not session.trainer_enabled)
	flight.free()
	session.free()


func _airborne() -> void:
	var session: Node = Helicopter.new()
	session.physics_enabled = false
	session.input_enabled = false
	root.add_child(session)
	check("airborne helicopter ready", session.setup() and session.set_field(Field.load_from().field) and session.reset(), session.start_error)
	connect_radio(session, profile())
	move(session, HOLD, 1.0)
	move(session, 2, 2.0 * float(session.commands.throttle) - 1.0)
	session.resume()
	check("an airborne start waits for hold OFF", session.sim.paused and session.power.armed and "Rotor hold is on" in session.pause_reason, session.pause_reason)
	move(session, HOLD, -1.0)
	session.resume()
	poll(session)
	check("and then flies with the arm switch still at OFF", not session.sim.paused and session.power.armed and not session.zero_drive_hold, session.pause_reason)
	session.free()
