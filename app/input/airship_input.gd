## BL-10: pilot input for the RC blimp. Reuses the shared RC reader (radio, joystick, gamepad with calibrated
## profiles) and the Mode 2 keyboard layout, and returns semantic sticks [roll, pitch, yaw, throttle]:
## roll = differential side thrust, pitch > 0 (stick back) = vector up / nose up, yaw > 0 = nose right,
## throttle 0..1 = main thrust. Throttle is unidirectional with a low-end neutral, matching the existing radio
## arming endpoint; the reversible stern thruster is driven only by the spring-centred yaw stick.
extends RefCounted

const ControllerActions := preload("res://input/controller_actions.gd")
const RcInput = preload("res://input/rc_input.gd")
const RcCalibration = preload("res://input/rc_calibration.gd")
const ControllerStore = preload("res://input/controller_profile_store.gd")
const Commands = preload("res://input/commands.gd")
const Keyboard = preload("res://input/keyboard.gd")

const ARM_THROTTLE := 0.05

var radio: RefCounted = RcInput.new()
var profiles_path := "user://rc_calibration.cfg"
var read_axis: Callable = Input.get_joy_axis
var read_button: Callable = Input.is_joy_button_pressed
var read_keys: Callable = Keyboard.read_raw
var keyboard_commands: Dictionary = {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
var message := ""
var source_generation := 0


## A raw transmitter supplies a Pause action only when the pilot assigned one.
static func pause_binding(profile: Dictionary) -> Dictionary:
	if not bool(profile.get("configured", false)):
		return {}
	if profile.get("kind", "") != "gamepad" and not profile.get("actions", {}).has("pause"):
		return {}
	return ControllerActions.effective_bindings(profile, {}).get("pause", {})


func confirmed_direct_gamepad(id: int, host: Node) -> bool:
	if not host.is_inside_tree() or not host.get_window().has_focus() or not radio.connected \
			or id != int(radio.device_id) or not Input.get_connected_joypads().has(id) or not Input.is_joy_known(id):
		return false
	var info: Dictionary = Input.get_joy_info(id)
	info.merge({name = Input.get_joy_name(id), guid = Input.get_joy_guid(id), known = true})
	return RcInput.key_for(id, info) == str(radio.device_key)


## Shared by the airship and boat. A held control consumes repeats without
## toggling Pause twice. Uncalibrated raw inputs must first be observed off.
enum Edge { NONE, PRESS, HELD }


static func binding_edge(event: InputEvent, entry: Dictionary, action: String, held: Dictionary, off_seen: Dictionary) -> Edge:
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and event.device != int(entry.id):
		return Edge.NONE
	var binding: Dictionary = entry.binding
	var kind := str(binding.get("type", ""))
	if kind == "button":
		if not event is InputEventJoypadButton or event.button_index != int(binding.get("button", -1)):
			return Edge.NONE
	elif kind == "axis":
		if not event is InputEventJoypadMotion or event.axis != int(binding.get("axis", -1)) or not is_finite(event.axis_value):
			return Edge.NONE
	elif kind == "key":
		if not event is InputEventKey or event.echo:
			return Edge.NONE
		var physical := int(binding.get("physical_keycode", 0))
		if (event.physical_keycode != physical if physical != 0 else event.keycode != int(binding.get("keycode", 0))):
			return Edge.NONE
	else:
		return Edge.NONE
	var key := "%d:%d:%s" % [int(entry.id), int(entry.generation), var_to_str(binding)] if action == "pause" else action
	var was_held := bool(held.get(key, false))
	var active := ControllerActions.matches_binding(binding, event, int(entry.id), was_held)
	if kind == "button":
		active = (event as InputEventJoypadButton).pressed
	elif kind == "key":
		active = (event as InputEventKey).pressed and active
	if not active:
		held.erase(key)
		if kind in ["axis", "button"]:
			off_seen[key] = true
		return Edge.NONE
	var needs_off: bool = kind == "axis" or (kind == "button" and str(entry.get("kind", "")) in ["radio", "joystick"])
	if needs_off and not bool(off_seen.get(key, false)):
		return Edge.NONE
	if was_held:
		return Edge.HELD
	held[key] = true
	return Edge.PRESS


func connect_first_device() -> void:
	for id: int in Input.get_connected_joypads():
		if not radio.connected:
			on_connection_changed(id, true)


func on_connection_changed(id: int, connected: bool) -> void:
	if connected and not radio.connected:
		var info: Dictionary = Input.get_joy_info(id)
		info.merge({name = Input.get_joy_name(id), guid = Input.get_joy_guid(id), known = Input.is_joy_known(id)})
		var device_info := func(other: int) -> Dictionary:
			var record: Dictionary = Input.get_joy_info(other)
			record.merge({name = Input.get_joy_name(other), guid = Input.get_joy_guid(other), known = Input.is_joy_known(other)})
			return record
		var unique: bool = ControllerStore.legacy_identity_is_unique_for_ids(id, info, Input.get_connected_joypads(), device_info)
		var saved: Dictionary = RcCalibration.load_profile(profiles_path, RcInput.key_for(id, info)) if unique else {}
		connect_device(id, info, saved)
	elif not connected and radio.connected and id == radio.device_id:
		radio.disconnect_device()
		source_generation += 1
		keyboard_commands = {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
		message = "Controller disconnected. Keyboard is selected; return Home to select a controller again."


## The managed activity supplies the selected connection and the service-resolved profile.
func connect_device(id: int, info: Dictionary, profile: Dictionary = {}) -> void:
	radio.connect_device(id, info, profile)
	source_generation += 1
	keyboard_commands = {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
	message = "%s connected: lower the throttle to arm." % radio.device_name


func use_keyboard() -> void:
	if not radio.connected:
		return
	radio.disconnect_device()
	radio.confirmed_gamepad_connection = Callable()
	source_generation += 1
	keyboard_commands = {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
	message = "Keyboard selected: flight paused."


func use_profile(profile: Dictionary) -> bool:
	if not radio.use_profile(profile, "calibrated"):
		return false
	source_generation += 1
	message = "Controller profile changed: lower the throttle to arm."
	return true


func on_event(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		radio.on_motion(event.device, event.axis, event.axis_value)
	elif event is InputEventJoypadButton:
		radio.on_button(event.device, event.button_index, event.pressed)


## Pause clears only virtual commands. Absolute throttle and physical yaw remain
## visible to the resume gate; no paused sample may increase virtual throttle.
func reset_virtual_for_pause() -> void:
	keyboard_commands = {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
	if radio.connected and radio.is_rate_throttle():
		radio.set_rate_throttle_for_start(0.0)


## A spring-centred gamepad keeps a virtual throttle; restarting returns it to zero.
func reset_throttle() -> void:
	reset_virtual_for_pause()
	if radio.connected:
		radio.require_neutral(false)


func source() -> String:
	if radio.connected:
		return "gamepad" if radio.is_gamepad() else "radio"
	return "keyboard"


## Sample once per physics tick. Returns {sticks, armed, source, error}.
func sample(dt: float, integrate: bool) -> Dictionary:
	if radio.connected:
		radio.poll(read_axis, dt, read_button, integrate)
		var error := str(radio.input_error) if not str(radio.input_error).is_empty() else str(radio.profile_error)
		var s: Dictionary = radio.sticks()
		return {sticks = PackedFloat64Array([s.roll, s.pitch, s.yaw, s.throttle]), armed = bool(radio.armed) and error.is_empty(),
			source = source(), error = error, throttle_low = float(s.throttle) <= ARM_THROTTLE}
	var raw: Dictionary = read_keys.call()
	if integrate:
		keyboard_commands = Commands.step_commands(keyboard_commands, raw, dt)
	var k := keyboard_commands
	return {sticks = PackedFloat64Array([k.roll, k.pitch, k.yaw, k.throttle]), armed = true, source = "keyboard", error = "",
		throttle_low = float(k.throttle) <= ARM_THROTTLE}
