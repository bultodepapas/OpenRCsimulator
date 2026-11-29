## CAM-FPV-04: spare-axis admission, source handover and simultaneous release
## through the production RcInput motion/connection path; no hardware is required.
extends SceneTree

const Reader := preload("res://input/fpv_controller_axes.gd")
const RcInput := preload("res://input/rc_input.gd")
const Profile := preload("res://input/controller_profile.gd")
const AIRFRAME := {gear = true, smoke = false, rates = true}
const FIRST := {name = "Example USB radio", kind = "radio", guid = "test-one"}
const OTHER := {name = "Second USB radio", kind = "radio", guid = "test-two"}

var failures := 0


func _check(passed: bool, message: String) -> void:
	if not passed:
		failures += 1
		printerr("FAIL FPV controller axes ", message)


func _initialize() -> void:
	var radio := RcInput.new()
	var profile := Profile.defaults("radio", "radio_custom")
	profile.aux = {gear = _aux(4), smoke = _aux(5), rates = _aux(6), arm = _aux(8)}
	profile.actions.trim_left = {type = "axis", axis = 7, sign = -1, threshold = 0.65}
	radio.connect_device(3, FIRST, profile)
	_check(radio.profile_error.is_empty(), "calibrated radio admitted")
	var reader := Reader.new()
	_check(Reader.available(radio, AIRFRAME).is_empty(), "unobserved axes absent from the picker")
	_check(not reader.poll(radio).active and not reader.bind(radio, AIRFRAME, {}), "no automatic mapping")
	var mapping := {yaw = 8, pitch = 9}
	_check(reader.bind(radio, AIRFRAME, mapping), "saved free pair waits for fresh observations")
	radio.on_motion(4, 9, 0.4)
	radio.on_motion(3, 8, 0.3)
	_check(not reader.poll(radio).active and Reader.available(radio, AIRFRAME) == [8],
		"motion on a different physical device does not establish the second axis")
	for axis in RcInput.AXES:
		radio.on_motion(3, axis, 0.5 if axis == 8 else 0.0)
	_check(Reader.available(radio, AIRFRAME) == [5, 6, 8, 9],
		"pilot channels, gear and the whole signed-action axis are reserved; unused vehicle AUX can be chosen")
	_check(not reader.poll(radio).active, "first observed position holds the last camera target")
	var source_sticks := radio.sticks()
	var source_profile := radio.profile.duplicate(true)
	radio.on_motion(3, 8, 0.503)
	_check(not reader.poll(radio).active, "small noise cannot claim the camera")
	radio.on_motion(3, 8, 0.6)
	radio.on_motion(3, 9, -0.7)
	var sample := reader.poll(radio)
	_check(sample.active and sample.changed and sample.axes.is_equal_approx(Vector2(0.6, -0.7))
		and sample.source == radio.device_key, "both selected signed axes move with the observed source identity")
	_check(not reader.poll(radio).changed, "stationary control does not overwrite another source")
	radio.on_motion(3, 8, 0.009)
	radio.on_motion(3, 9, -0.012)
	sample = reader.poll(radio)
	_check(sample.active and sample.changed and sample.axes == Vector2.ZERO, "both rate commands release together")
	_check(radio.sticks() == source_sticks and radio.profile == source_profile, "camera reads leave the flight mapping and sticks alone")
	radio.require_neutral(true, true)
	_check(not reader.poll(radio).active, "focus loss clears both channels")
	radio.on_motion(3, 8, 0.8)
	radio.on_motion(3, 9, -0.3)
	_check(not reader.poll(radio).active, "fresh evidence initially holds on focus recovery")
	radio.on_motion(3, 9, -0.6)
	_check(reader.poll(radio).changed, "a deliberate new motion can reclaim the camera")
	radio.disconnect_device()
	_check(not reader.poll(radio).active, "unplug stops a held rate")
	radio.connect_device(3, OTHER, profile)
	radio.on_motion(3, 8, 0.0)
	radio.on_motion(3, 9, 0.3)
	_check(not reader.poll(radio).active, "a different radio reusing the handle cannot drive the saved pair")
	radio.connect_device(7, FIRST, profile)
	radio.on_motion(7, 8, 0.4)
	radio.on_motion(7, 9, 0.4)
	_check(not reader.poll(radio).active, "reconnected original radio establishes a new baseline")
	radio.on_motion(7, 8, -0.4)
	_check(reader.poll(radio).active, "original persistent key survives handle reassignment")
	var remapped := radio.profile.duplicate(true)
	remapped.aux.gear = _aux(9)
	_check(radio.use_profile(remapped, "calibrated"), "live profile remap accepted")
	_check(not reader.poll(radio).active, "newly occupied gear axis invalidates an active pair")
	for bad: Dictionary in [{yaw = 8, pitch = 8}, {yaw = -2, pitch = 8}, {yaw = 8, pitch = 10},
			{yaw = "8", pitch = 9}, {yaw = -1, pitch = -1}, {yaw = 1, pitch = 8},
			{yaw = 7, pitch = 8}, {yaw = 9, pitch = 8}]:
		_check(not reader.bind(radio, AIRFRAME, bad) and not reader.poll(radio).active,
			"invalid or reserved mapping refused %s" % [bad])
	_check(reader.bind(radio, AIRFRAME, {yaw = -1, pitch = 8}), "one joint can explicitly stay off")
	radio.on_motion(7, 8, 0.8)
	sample = reader.poll(radio)
	_check(sample.changed and sample.mask == Vector2i(0, 1) and sample.axes.is_equal_approx(Vector2(0.0, 0.8)),
		"single-axis sample identifies the assigned pitch and never reads yaw")
	radio.on_motion(7, 8, NAN)
	_check(not reader.poll(radio).active and Reader.available(radio, AIRFRAME).is_empty(), "invalid observation clears the live source")
	reader.clear()
	_check(reader.poll(radio).source == "", "clear releases the source identity")
	print("FPV controller axes: %d failed" % failures)
	quit(1 if failures else 0)


func _aux(axis: int) -> Dictionary:
	return {type = "axis", axis = axis, off = -1.0, on = 1.0, invert = false}
