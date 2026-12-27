## MP-PUB-01b. One stock visual driven exclusively by detached, full-rate replay samples.
## The owner provides a monotonic playback clock in the capture time domain.
extends Node3D

const Builder := preload("res://render/airplane.gd")
const Frames := preload("res://render/frames.gd")
const M3 := preload("res://physics/math3d.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")
const ROLES := ["aileron_right", "aileron_left", "elevator", "rudder"]
const HISTORY_LIMIT := 32
const DELAY_USEC := 250_000
const BUFFERED_DELAY_USEC := 280_000
const HALF_TICK_USEC := 2_083 # Half the 240 Hz accepted step, rounded to microseconds.
const STALE_USEC := 500_000
const FADE_USEC := 500_000
# A missed 20 Hz update plus jitter can exceed 100 ms. For a wider
# bracket require a small observed arc and cap the simulated interval too.
# At the trial's 12 rad/s limit 48 ticks span 2.4 radians, below half a turn.
const MAX_GAP_USEC := 190_000
const MAX_GAP_TICKS := 48

var view: Dictionary = {}
var stale := false
var pilot_label: Label3D
var display_usec := -1
var target_usec := -1
var _delay_usec: int
var _live := false
var _cg_model := Vector3.ZERO
var _history: Array[Dictionary] = []
var _prop_angle := 0.0
var _last_present := -1
var _last_surfaces: Dictionary = {}
var _geometry: Array[Node] = []
var _fade := 0.0


func _init(delay_usec := DELAY_USEC) -> void:
	_delay_usec = delay_usec


func configure(aircraft_id: String, cg_le: PackedFloat64Array) -> bool:
	if not view.is_empty() or aircraft_id not in [Builder.STIK_ID, "extra-300-electric"]:
		return false
	if cg_le.size() != 3:
		return false
	for component in cg_le:
		if not is_finite(component) or absf(component) > 10.0:
			return false
	view = Builder.build(aircraft_id)
	if view.is_empty():
		return false
	var datum := Builder.datum(aircraft_id)
	_cg_model = Frames.cg_in_model_frame(cg_le, datum.x, datum.y)
	visible = false
	add_child(view.root)
	# Only Forward+ supports per-instance transparency. Other renderers hide
	# at the same deadline without changing shared materials.
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		_geometry = view.root.find_children("*", "GeometryInstance3D", true, false)
	return true


## A new epoch replaces all history. A final hold/crash can close the active
## epoch at the same accepted tick, even between normal motion samples.
func baseline(sample: Dictionary, room_usec := -1) -> bool:
	if view.is_empty() or not _valid(sample):
		return false
	if not _history.is_empty():
		var last := _history.back() as Dictionary
		if sample.epoch < last.epoch or sample.capture_usec < last.capture_usec:
			return false
		if sample.epoch == last.epoch:
			if last.status != "active" or sample.status == "active" or sample.tick < last.tick:
				return false
			# Close this epoch to new packets immediately. Play its last
			# segment up to the exact stop time instead of jumping ahead.
			if sample.capture_usec == last.capture_usec:
				_history.pop_back()
			_append(sample)
			return true
	_history.clear()
	_history.append(_to_render(sample))
	# A resume is the first fresh observation of the path from the sender.
	# Never size the buffer from a retained hold or change it mid-flight.
	_live = room_usec >= 0 and sample.status == "active"
	if _live:
		_delay_usec = BUFFERED_DELAY_USEC if room_usec - sample.capture_usec > 25_000 else DELAY_USEC
	stale = false
	visible = false
	display_usec = -1
	target_usec = -1
	_last_present = -1
	return true


func push(sample: Dictionary) -> bool:
	if _history.is_empty() or not _valid(sample):
		return false
	var last := _history.back() as Dictionary
	if last.status != "active" or sample.status != "active" or sample.epoch != last.epoch \
			or sample.tick <= last.tick or sample.capture_usec <= last.capture_usec:
		return false
	_append(sample)
	return true


func _append(sample: Dictionary) -> void:
	if _history.size() == HISTORY_LIMIT:
		_history.pop_front()
	_history.append(_to_render(sample))


## Keep the number upright through rolls. It inherits the replica's visibility
## but does not rotate with the animated aircraft model.
func identify(subject: int) -> void:
	pilot_label = Label3D.new()
	pilot_label.text = "#%d" % subject
	pilot_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pilot_label.fixed_size = true
	pilot_label.font_size = 18
	pilot_label.outline_size = 5
	pilot_label.pixel_size = 0.0015
	add_child(pilot_label)


func latest_status() -> String:
	return "" if _history.is_empty() else _history.back().status


## A new baseline can replace the path between two draws without an invisible frame.
func latest_epoch() -> int:
	return -1 if _history.is_empty() else _history.back().epoch


func latest_usec() -> int:
	return -1 if _history.is_empty() else _history.back().capture_usec


func delay_usec() -> int:
	return _delay_usec


static func _can_interpolate(left: Dictionary, right: Dictionary, gap: int) -> bool:
	if right.tick - left.tick > MAX_GAP_TICKS:
		return false
	var alignment := absf(left.rotation.dot(right.rotation))
	if gap <= MAX_GAP_USEC:
		return alignment > (0.707107 if gap > 100_000 else 0.000001)
	# Four 20 Hz intervals can span exactly 48 ticks. Limit the extra
	# 10 ms to short displacements and at most two degrees of rotation.
	return gap <= 200_000 and alignment >= cos(deg_to_rad(1.0)) \
		and left.position.distance_squared_to(right.position) <= 4.0 * 4.0


func present(now_usec: int, delta: float) -> void:
	if _history.is_empty() or now_usec <= _last_present or not is_finite(delta) or delta < 0.0:
		return
	_last_present = now_usec
	var target := now_usec - _delay_usec
	if _live:
		# The accepted tick is current until the next step. Center a smooth
		# reconstruction on that interval. Reach an exact stop on schedule
		# by removing the half-step over the last four ticks.
		var shift := HALF_TICK_USEC
		if _history.back().status != "active":
			var remaining: int = _history.back().capture_usec - target
			shift = clampi(roundi(remaining * 0.125), 0, shift)
		target -= shift
	target_usec = target
	# Keep the preceding sample for isolated losses within the same epoch.
	while _history.size() > 2 and _history[2].capture_usec <= target:
		_history.pop_front()
	var index := 1 if _history.size() > 1 and _history[1].capture_usec <= target else 0
	var left := _history[index]
	var right := left
	var weight := 0.0
	if _history.size() > index + 1 and target > left.capture_usec:
		var next := _history[index + 1]
		var gap: int = next.capture_usec - left.capture_usec
		if _can_interpolate(left, next, gap):
			right = next
			weight = float(target - left.capture_usec) / gap
	# On a long gap keep the old pose stale until the delayed playhead reaches
	# the new sample. A late packet alone must not revive a vanished aircraft.
	display_usec = target if weight > 0.0 else left.capture_usec
	var age: int = now_usec - right.capture_usec
	var active: bool = left.status == "active"
	stale = active and age >= STALE_USEC
	var fade := clampf(float(age - STALE_USEC) / FADE_USEC, 0.0, 1.0) if stale else 0.0
	if fade != _fade:
		_fade = fade
		for mesh: GeometryInstance3D in _geometry:
			mesh.transparency = fade
	visible = fade < 1.0
	if not visible:
		return
	var pose: Vector3 = left.position.lerp(right.position, weight)
	var orientation: Quaternion = _orientation(index, weight) if weight > 0.0 else left.rotation
	view.root.transform = Frames.root_transform(Basis(orientation), pose, _cg_model)
	if active and not stale:
		var rpm := lerpf(left.rpm, right.rpm, weight)
		_prop_angle = fposmod(_prop_angle + TAU * rpm / 60.0 * minf(delta, 0.1), TAU)
		view.propeller.rotation.z = _prop_angle * float(view.get("propeller_spin_sign", 1.0))
	var surfaces := {}
	for role: String in ROLES:
		surfaces[role] = lerpf(left.surfaces[role], right.surfaces[role], weight)
	if surfaces != _last_surfaces:
		Builder.apply_surfaces(view, Surfaces.hinge_rotations_from_surfaces(surfaces))
		_last_surfaces = surfaces


## A missing sample at a roll reversal can flatten the turn. Only blend
## curvature inside the bracket when both adjacent intervals are healthy.
## Bound the correction from the shortest arc, even with sharp rate changes.
func _orientation(index: int, weight: float) -> Quaternion:
	var left := _history[index]
	var right := _history[index + 1]
	var a: Quaternion = left.rotation
	var b: Quaternion = right.rotation
	var arc := a.slerp(b, weight).normalized()
	var gap: int = right.capture_usec - left.capture_usec
	if gap < 75_000 or gap > 100_000 or index == 0 or _history.size() <= index + 2:
		return arc
	var before := _history[index - 1]
	var after := _history[index + 2]
	var pre: int = before.capture_usec - left.capture_usec
	var post: int = after.capture_usec - left.capture_usec
	if -pre < 25_000 or -pre > 75_000 or post - gap < 25_000 or post - gap > 75_000:
		return arc
	if minf(absf(a.dot(before.rotation)), minf(absf(a.dot(b)), absf(b.dot(after.rotation)))) < 0.707107:
		return arc
	var curve := a.spherical_cubic_interpolate_in_time(b, before.rotation, after.rotation,
		weight, gap, pre, post).normalized()
	if not curve.is_finite():
		return arc
	var correction := arc.angle_to(curve)
	var limit := deg_to_rad(5.0)
	return curve if correction <= limit else arc.slerp(curve, limit / correction).normalized()


static func _to_render(sample: Dictionary) -> Dictionary:
	var basis := Frames.quat_to_render(M3.q_normalized(sample.attitude))
	return {epoch = sample.epoch, tick = sample.tick, capture_usec = sample.capture_usec,
		status = sample.status, position = Frames.ned_to_render(Array(sample.position)),
		rotation = basis.get_rotation_quaternion().normalized(), rpm = sample.rpm,
		surfaces = sample.surfaces.duplicate()}


## Protect the render boundary even for locally supplied tapes. Transport
## identity, clock and per-aircraft motion checks belong to the network owner.
static func _valid(sample: Dictionary) -> bool:
	if not sample.get("epoch") is int or sample.epoch <= 0 \
			or not sample.get("tick") is int or sample.tick < 0 \
			or not sample.get("capture_usec") is int or sample.capture_usec < 0 \
			or sample.get("status") not in ["active", "held", "crashed"] \
			or not sample.get("position") is PackedFloat64Array or sample.position.size() != 3 \
			or not sample.get("attitude") is PackedFloat64Array or sample.attitude.size() != 4 \
			or not sample.get("rpm") is float or not is_finite(sample.rpm) or sample.rpm < 0.0 or sample.rpm > 65535.0 \
			or not sample.get("surfaces") is Dictionary or sample.surfaces.size() != ROLES.size():
		return false
	for component: float in sample.position:
		if not is_finite(component) or absf(component) > 2147483.647:
			return false
	var norm_sq := 0.0
	for component: float in sample.attitude:
		norm_sq += component * component
	if not is_finite(norm_sq) or absf(sqrt(norm_sq) - 1.0) > 0.001:
		return false
	for role: String in ROLES:
		var angle: Variant = sample.surfaces.get(role)
		if not angle is float or not is_finite(angle) or absf(angle) > 63.5:
			return false
	return true
