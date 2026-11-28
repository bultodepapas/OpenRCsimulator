## Read-only camera input from the flight activity's already selected controller.
## No input event is consumed or synthesized and no flight calibration is changed.
extends RefCounted

const RcInput := preload("res://input/rc_input.gd")
const Actions := preload("res://input/controller_actions.gd")
const Profile := preload("res://input/controller_profile.gd")
const Aux := preload("res://input/smoke_aux.gd")

## Ignore small centered-stick noise and require deliberate movement before taking
## control from a mouse or a fresh device connection. Both scales are raw [-1,1].
const QUIET := 0.02

var _device_key := ""
var _handle := -1
var _radio_id := 0
var _joints := Vector2i(-1, -1)
var _capabilities := {}
var _profile_ref := {}
var _profile_snapshot := {}
var _permitted := false
var _active := false
var _previous := Vector2.INF


## Settings lists only axes that produced events on this connected device.
static func available(radio: RcInput, capabilities: Dictionary) -> Array[int]:
	var offered: Array[int] = []
	if not _usable(radio):
		return offered
	var reserved := _reserved(radio.profile, capabilities)
	for axis in RcInput.AXES:
		if not reserved.has(axis) and radio.has_axis_sample(axis):
			offered.append(axis)
	return offered


## Family activities have one local installation, so no aircraft catalog selection
## accompanies their global controls. A device can be named before it moves an axis.
static func vehicle_context(radio: RcInput, capabilities: Dictionary, steerable: bool) -> Dictionary:
	return {aircraft = "", revision = "", mounts = [], selected = "", steerable = steerable,
		device = radio.device_key if radio != null and radio.connected else "", axes = available(radio, capabilities)}


## No per-frame reader or radio polling is needed on a route without saved mappings.
static func for_rig(current: RefCounted, rig: RefCounted, preferences: Dictionary) -> RefCounted:
	if preferences.get("camera_gimbal_devices", {}).is_empty():
		if current != null:
			current.release_rig(rig)
		return null
	return current if current != null else new()


## Submit spare axes to a shared CameraRig. Re-establish the motion baseline
## on mapping changes and release only this device's command on loss of evidence.
func update_rig(rig: RefCounted, radio: RcInput, capabilities: Dictionary, mappings: Dictionary) -> void:
	var key := radio.device_key if radio != null and radio.connected else ""
	if key.is_empty() or not mappings.has(key):
		release_rig(rig)
		return
	var mapping: Variant = mappings[key]
	if not mapping is Dictionary or (mapping.get("yaw") == -1 and mapping.get("pitch") == -1):
		release_rig(rig)
		return
	if key != _device_key or capabilities != _capabilities \
			or _joints.x != mapping.get("yaw") or _joints.y != mapping.get("pitch"):
		release_rig(rig)
		if not bind(radio, capabilities, mapping):
			return
	var sample := poll(radio)
	if sample.active and sample.changed:
		rig.submit_fpv_axes(sample.axes, key, "", sample.mask)
	elif not sample.active:
		rig.release_fpv_axes(key)


func release_rig(rig: RefCounted) -> void:
	if not _device_key.is_empty():
		rig.release_fpv_axes(_device_key)
		clear()


## The caller looks up mapping by radio.device_key. Bind can precede hardware motion:
## no axis is used until its own fresh event is present. -1 explicitly disables a joint.
func bind(radio: RcInput, capabilities: Dictionary, mapping: Dictionary) -> bool:
	clear()
	if radio == null or not radio.connected or radio.device_key.is_empty() or mapping.size() != 2:
		return false
	for joint: String in ["yaw", "pitch"]:
		var axis: Variant = mapping.get(joint)
		if typeof(axis) != TYPE_INT or axis < -1 or axis >= RcInput.AXES:
			return false
	if mapping.yaw == mapping.pitch:
		return false
	_joints = Vector2i(mapping.yaw, mapping.pitch)
	_device_key = radio.device_key
	_capabilities = capabilities.duplicate()
	poll(radio)
	return _permitted


func clear() -> void:
	_device_key = ""
	_handle = -1
	_radio_id = 0
	_joints = Vector2i(-1, -1)
	_capabilities = {}
	_profile_ref = {}
	_profile_snapshot = {}
	_permitted = false
	_reset_motion()


## First live position is only a baseline. A parked knob cannot reacquire a rate after
## disconnect, loss of axis evidence, profile reassignment or rebinding.
func poll(radio: RcInput) -> Dictionary:
	if _device_key.is_empty() or not _usable(radio) or radio.device_key != _device_key:
		_reset_motion()
		return _sample(false, Vector2.ZERO)
	# RcInput replaces its profile on reactivation, even if the device and mapping
	# are identical. Detect in-place calibration changes before accepting them too.
	if radio.device_id != _handle or radio.get_instance_id() != _radio_id or not is_same(_profile_ref, radio.profile) \
			or _profile_snapshot != radio.profile:
		_handle = radio.device_id
		_radio_id = radio.get_instance_id()
		_profile_ref = radio.profile
		_profile_snapshot = radio.profile.duplicate(true)
		var reserved := _reserved(radio.profile, _capabilities)
		_permitted = not reserved.has(_joints.x) and not reserved.has(_joints.y)
		_reset_motion()
	if not _permitted or (_joints.x >= 0 and not radio.has_axis_sample(_joints.x)) \
			or (_joints.y >= 0 and not radio.has_axis_sample(_joints.y)):
		_reset_motion()
		return _sample(false, Vector2.ZERO)
	var axes := Vector2(_axis(radio, _joints.x), _axis(radio, _joints.y))
	if not axes.is_finite() or absf(axes.x) > 1.0 or absf(axes.y) > 1.0:
		_reset_motion()
		return _sample(false, Vector2.ZERO)
	if not _previous.is_finite():
		_previous = axes
		return _sample(false, axes)
	var delta := (axes - _previous).abs()
	# Always publish a release to zero, including the simultaneous release of both
	# axes. Compare other movements to the last submitted value so slow pans add up.
	var released := (axes.x == 0.0 and _previous.x != 0.0) or (axes.y == 0.0 and _previous.y != 0.0)
	var changed := released or maxf(delta.x, delta.y) >= QUIET
	if changed:
		_previous = axes
		_active = true
	return _sample(changed, axes)


func _reset_motion() -> void:
	_previous = Vector2.INF
	_active = false


func _sample(changed: bool, axes: Vector2) -> Dictionary:
	return {active = _active, changed = changed, axes = axes,
		mask = Vector2i(int(_joints.x >= 0), int(_joints.y >= 0)), source = _device_key}


static func _axis(radio: RcInput, axis: int) -> float:
	if axis == -1:
		return 0.0
	var value := radio.axes[axis]
	return 0.0 if absf(value) <= QUIET else value


static func _usable(radio: RcInput) -> bool:
	return radio != null and radio.connected and radio.device_id >= 0 and not radio.device_key.is_empty() \
		and radio.axes.size() == RcInput.AXES and radio.profile.get("configured", false) \
		and radio.profile_error.is_empty() and radio.input_error.is_empty()


static func _reserved(profile: Dictionary, capabilities: Dictionary) -> Array:
	# Public calibration drafts can be edited in place before the input owner's
	# next poll. Fail closed until a complete valid mapping is available.
	if not Profile.validate(profile).ok:
		return range(RcInput.AXES)
	var reserved := Aux.flight_axes(profile)
	for binding: Dictionary in Actions.effective_bindings(profile, capabilities).values():
		if binding.get("type") == "axis":
			reserved.append(binding.axis)
	var aux: Dictionary = profile.get("aux", {})
	for channel: String in Actions.AUX_CHANNEL_IDS:
		if not Actions.aux_applies(channel, capabilities):
			continue
		if channel == "rates" and Profile.rates_owner(profile) == "transmitter":
			continue
		var binding: Dictionary = aux.get(channel, {})
		if binding.get("type") == "axis":
			reserved.append(binding.axis)
	return reserved
