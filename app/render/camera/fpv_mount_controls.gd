## Camera-only controls for an activity with its own Camera3D. The family supplies
## its accepted tick, drawn frame fraction and current input ownership.
extends RefCounted

signal observer_changed(active: bool)

const Gimbal := preload("res://render/camera/fpv_gimbal.gd")
const Settings := preload("res://render/camera/camera_settings.gd")
const Orbit := preload("res://render/camera/orbit_view.gd")
const ControllerAxes := preload("res://input/fpv_controller_axes.gd")
const Radio := preload("res://input/rc_input.gd")

var manual := true
var joints: Gimbal
var _travel: Vector2
var _gain := Vector2.ONE
var _rate := false
var _axes: ControllerAxes
var _mappings := {}
var _bound_device := ""
var _bound_caps := {}


func _init(travel: Vector2) -> void:
	_travel = travel


func configure(preferences: Dictionary) -> void:
	Settings.apply_gimbal(self, preferences)
	var mappings: Dictionary = preferences.get("camera_gimbal_devices", {})
	if mappings != _mappings:
		_release_radio()
		_mappings = mappings.duplicate(true)


func set_fpv_gimbal_controls(mode: String, axis_mode: String, sensitivity := 1.0,
		invert_yaw := false, invert_pitch := false) -> bool:
	if mode not in ["manual", "fixed"] or axis_mode not in ["angle", "rate"] or not is_finite(sensitivity) \
			or sensitivity < 0.1 or sensitivity > 4.0:
		return false
	var gain := Vector2(-sensitivity if invert_yaw else sensitivity, -sensitivity if invert_pitch else sensitivity)
	if mode == "fixed":
		reset()
	elif gain != _gain or _rate != (axis_mode == "rate"):
		hold()
	manual = mode == "manual"
	_gain = gain
	_rate = axis_mode == "rate"
	return true


func _engage() -> void:
	if joints == null:
		joints = Gimbal.new(_travel)
		observer_changed.emit(true)


func pointer(event: InputEvent) -> bool:
	if not manual:
		return false
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		var pixels: Vector2 = event.relative
		if not pixels.is_finite() or pixels == Vector2.ZERO:
			return false
		_engage()
		joints.aim_by(Vector2(pixels.x, -pixels.y) * Orbit.DEGREES_PER_PIXEL * _gain)
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_BACKSPACE \
			and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed):
		if joints != null:
			joints.recenter()
		return true
	return false


## Only families already owning an RcInput can supply radio axes. Reconnection
## and actual channel reservation stay with the existing flight input helper.
func poll_radio(radio: Radio, capabilities: Dictionary) -> void:
	if not manual or _mappings.is_empty():
		return
	var device := radio.device_key if radio != null and radio.connected else ""
	if _bound_device != device or _bound_caps != capabilities:
		_release_radio()
		_bound_device = device
		_bound_caps = capabilities
		if not device.is_empty() and _mappings.has(device):
			_axes = ControllerAxes.new()
			_axes.bind(radio, capabilities, _mappings[device])
	if _axes == null:
		return
	var sample := _axes.poll(radio)
	if sample.active and sample.changed:
		_engage()
		var calibrated: Vector2 = (Vector2(sample.axes) * _gain).clamp(-Vector2.ONE, Vector2.ONE)
		joints.submit_axes(calibrated, device, _rate, sample.mask)
	elif not sample.active and joints != null and joints.source == device:
		joints.hold()


func _release_radio() -> void:
	if not _bound_device.is_empty() and joints != null and joints.source == _bound_device:
		joints.hold()
	_axes = null
	_bound_device = ""
	_bound_caps = {}


func hold() -> void:
	_release_radio()
	if joints != null:
		joints.hold()


func reset() -> void:
	_release_radio()
	if joints != null:
		joints = null
		observer_changed.emit(false)
