## Camera-only controls for an activity with its own Camera3D. The family supplies
## its accepted tick, drawn frame fraction and current input ownership.
extends RefCounted

signal observer_changed(active: bool)

const Gimbal := preload("res://render/camera/fpv_gimbal.gd")
const Stabilizer := preload("res://render/camera/fpv_stabilization.gd")
const Settings := preload("res://render/camera/camera_settings.gd")
const Orbit := preload("res://render/camera/orbit_view.gd")
const ControllerAxes := preload("res://input/fpv_controller_axes.gd")
const Radio := preload("res://input/rc_input.gd")

var manual := true
var joints: Gimbal
var mode := "manual"
var cut_pending := false
var _three_axis := false
var _onboard := false
var _stabilizer: Stabilizer
var _travel: Vector2
var _gain := Vector2.ONE
var _rate := false
var _axes: ControllerAxes
var _mappings := {}
var _bound_device := ""
var _bound_caps := {}


func _init(travel: Vector2, three_axis := false) -> void:
	_travel = travel
	_three_axis = three_axis


func configure(preferences: Dictionary) -> void:
	var vehicle_mode: String = preferences.get("camera_vehicle_gimbal_mode", "inherit")
	if _three_axis and vehicle_mode != "inherit":
		var local := preferences.duplicate()
		local.camera_gimbal_mode = vehicle_mode
		Settings.apply_gimbal(self, local)
	else:
		Settings.apply_gimbal(self, preferences)
	var mappings: Dictionary = preferences.get("camera_gimbal_devices", {})
	if mappings != _mappings:
		_release_radio()
		_mappings = mappings.duplicate(true)


func set_fpv_gimbal_controls(requested: String, axis_mode: String, sensitivity := 1.0,
		invert_yaw := false, invert_pitch := false) -> bool:
	var stabilized := requested in ["stabilized_follow", "stabilized_lock"]
	if (requested not in ["manual", "fixed"] and not (_three_axis and stabilized)) or axis_mode not in ["angle", "rate"] or not is_finite(sensitivity) \
			or sensitivity < 0.1 or sensitivity > 4.0:
		return false
	var gain := Vector2(-sensitivity if invert_yaw else sensitivity, -sensitivity if invert_pitch else sensitivity)
	if requested != mode:
		cut_pending = _onboard
		var seed := Vector3.ZERO
		if _stabilizer != null:
			seed = _stabilizer.status().achieved_deg
		elif joints != null:
			var angles: Vector2 = joints.status().achieved_deg
			seed = Vector3(angles.x, angles.y, 0)
		mode = requested
		_release_radio()
		if stabilized and _onboard:
			_stabilizer = Stabilizer.new(mode == "stabilized_lock", seed)
			_engage()
			joints.reset()
		else:
			reset()
	elif gain != _gain or _rate != (axis_mode == "rate"):
		hold()
	manual = mode != "fixed"
	_gain = gain
	_rate = axis_mode == "rate"
	return true


func _engage() -> void:
	if joints == null:
		joints = Gimbal.new(_travel)
		observer_changed.emit(true)


func set_onboard(active: bool) -> void:
	if active != _onboard:
		_onboard = active
		reset()


func accept(tick: int, time_s: float, step_s: float, body: PackedFloat64Array, mount := Basis.IDENTITY) -> void:
	if _stabilizer != null:
		_stabilizer.accept(tick, time_s, step_s, Stabilizer.accepted_attitude(body), mount, joints)
	elif joints != null:
		joints.accept(tick, time_s, step_s)


func orientation(fraction: float) -> Basis:
	if _stabilizer != null:
		return _stabilizer.orientation(fraction)
	return joints.orientation(fraction) if joints != null else Basis.IDENTITY


func stabilization_status() -> Dictionary:
	var state := _stabilizer.status() if _stabilizer != null else {}
	state.mode = mode
	return state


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
	if _stabilizer != null:
		_stabilizer.hold()
	if joints != null:
		joints.hold()


func reset() -> void:
	_release_radio()
	if _onboard and mode in ["stabilized_follow", "stabilized_lock"]:
		_stabilizer = Stabilizer.new(mode == "stabilized_lock")
		_engage()
		joints.reset()
		return
	_stabilizer = null
	if joints != null:
		joints = null
		observer_changed.emit(false)
