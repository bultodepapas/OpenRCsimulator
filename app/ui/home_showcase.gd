## UI-25-R3. Only the camera moves. All dimensions are in the parked model's render space.
extends RefCounted

const PERIOD := 128.0
const QUIET := 1.5
const FOV := 40.0
const INSPECTIONS := [16.0, 80.0, 112.0, 0.0]

var phase := 0.0
var moving := false
var manual := false
var isolated := false
var _quiet := 0.0
var _ramp := 0.0
var _inspection := -1
var _site := ""
var _opening := 32.0
var _center := Vector3.ZERO
var _axes := Basis.IDENTITY
var _inverse := Basis.IDENTITY
var _half := Vector3.ZERO
var _floor := 1.5
var _area := Rect2(0.36, 0.15, 0.58, 0.70)
var _viewport := Vector2.ZERO
var _dirty := true
var _clearance := Rect2()
var _in_pits := false
var _ground := 0.0
var _layout_dirty := true
var _rail_arc := false
var _rail_heading := PI * 0.5
var _arc_limit := 0.0
var _focus_id := 0
var _angles := Vector2.ZERO
var _zoom := 1.0
var _dragging := false


func set_runway(surface: Dictionary, height: float) -> void:
	var size := Vector2(surface.length_east_west, surface.width_north_south)
	_in_pits = false
	_clearance = Rect2(Vector2(surface.center_east, -surface.center_north) - size * 0.5, size)
	_ground = height
	_layout_dirty = true


## Both the eye and the target stay inside the same flat, unobstructed area.
func set_pit(area: Rect2, height: float) -> void:
	_in_pits = true
	_clearance = area
	_ground = height
	_layout_dirty = true


func bind(model: Transform3D, bounds: AABB, site: String, opening: float, minimum: float) -> void:
	cancel_drag()
	_center = model * bounds.get_center()
	_axes = model.basis.transposed()
	_inverse = model.basis.inverse()
	_half = bounds.size * 0.5
	_floor = minimum
	_site = site
	_opening = opening
	_layout_dirty = true
	_dirty = true
	hold()


func track_focus(control: Control) -> void:
	var id := control.get_instance_id() if control != null else 0
	if id != _focus_id:
		_focus_id = id
		_quiet = 0.0


func activity(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if event.relative.length_squared() < 9.0:
			return
	elif event is InputEventJoypadMotion:
		# Radio axes include resting throttle and switches. UI actions are routed separately.
		return
	elif not event.is_pressed() and not event is InputEventScreenDrag:
		return
	_quiet = 0.0


func hold() -> void:
	_quiet = 0.0
	_ramp = 0.0
	moving = false


func inspect() -> void:
	_inspection = (_inspection + 1) % INSPECTIONS.size()
	seek(INSPECTIONS[_inspection])


func reset_view() -> void:
	seek(phase)


func seek(seconds: float) -> void:
	cancel_drag()
	manual = false
	_zoom = 1.0
	phase = fposmod(seconds, PERIOD)
	_dirty = true
	hold()


func cancel_drag() -> void:
	_dragging = false


## GUI capture owns the gesture. Pick once in the parked box, then accumulate
## pointer deltas until the next draw, even when the cursor leaves the model.
func pointer(camera: Camera3D, event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not _dragging or (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			cancel_drag()
			return
		if event.relative.is_zero_approx():
			return
		manual = true
		var pixels := _viewport * _area.size
		_angles.x = wrapf(_angles.x + event.relative.x * TAU / maxf(480.0, pixels.x), -PI, PI)
		_angles.y = clampf(_angles.y + event.relative.y * PI / maxf(360.0, pixels.y), -PI / 2, PI / 2)
		_dirty = true
		return
	if not event is InputEventMouseButton:
		return
	if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		cancel_drag()
		return
	if not event.pressed or event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	if _viewport.x <= 0 or not _area.has_point(event.position / _viewport):
		return
	var origin := _inverse * (camera.project_ray_origin(event.position) - _center)
	var direction := _inverse * camera.project_ray_normal(event.position)
	if AABB(-_half, _half * 2.0).intersects_ray(origin, direction) == null:
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			reset_view()
			return
		_dragging = true
	else:
		var steps: float = event.factor if event.factor > 0 else 1.0
		var scale := 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88
		_zoom = clampf(_zoom * pow(scale, steps), 0.45, 1.5)
		_dirty = true
		manual = true
	hold()


## Hidden time never enters the integration. A stalled frame cannot jump ahead on resume.
func advance(delta: float, allowed: bool) -> void:
	if manual or _dragging:
		moving = _dirty
		return
	if not allowed:
		hold()
		return
	var dt := clampf(delta, 0.0, 0.05)
	_quiet += dt
	var rate := 1.0 / 1.2 if _quiet >= QUIET else -1.0 / 0.4
	_ramp = clampf(_ramp + dt * rate, 0.0, 1.0)
	moving = _ramp > 0.0
	if moving:
		var speed := _ramp * _ramp * _ramp * (10.0 + _ramp * (-15.0 + 6.0 * _ramp))
		phase = fposmod(phase + dt * speed, PERIOD)
		_dirty = true


## Smooth upper bound on the eight corners' furthest projection on a plane normal.
## Soft absolute values keep the camera velocity continuous as the leading corner changes.
func _extent(normal: Vector3) -> float:
	var v := _axes * normal
	return _half.dot(Vector3(sqrt(v.x * v.x + 0.003), sqrt(v.y * v.y + 0.003), sqrt(v.z * v.z + 0.003)))


static func _upper(a: float, b: float) -> float:
	var width := 0.12 * maxf(a, b)
	var overlap := maxf(0.0, width - absf(a - b))
	return maxf(a, b) + overlap * overlap / maxf(4.0 * width, 0.00001)


## Bound the complete sweep once per layout. A long model or a narrow space beside
## a panel can put the eye outside the clearing. In that case orbit within
## an arc along its length instead. Include the near plane and model alignment.
func _plan(offset: Vector2, width: float, height: float, near: float) -> void:
	_layout_dirty = false
	_rail_arc = false
	if not _clearance.has_area():
		return
	var radius := _half.length()
	var vertical := _extent(Vector3.UP)
	# Maximum pitch is below 15 degrees. The softened corners add at most 0.10 radii.
	var side_bound := radius * sqrt(1.009 + pow(absf(offset.x) + width, 2)) / width
	var top_bound := (vertical + (0.26 + absf(offset.y) + height) * radius) / height
	var boom := _upper(_upper(side_bound, top_bound), _upper(_floor, 1.01 * radius + near))
	# Include the smooth max's 3% corner overlap, pullback and the near-plane corners.
	var reach := boom * 1.17 * sqrt(1.0 + offset.length_squared())
	var inset := 0.25 + near * sqrt(1.0 + (1.0 + _viewport.aspect() ** 2) * tan(deg_to_rad(FOV * 0.5)) ** 2)
	var across := _clearance.size.y * 0.5 - absf(_center.z - _clearance.get_center().y) - inset
	var east := _clearance.end.x - _center.x - inset
	var west := _center.x - _clearance.position.x - inset
	if reach > minf(across, minf(east, west)):
		_rail_arc = true
		_rail_heading = -PI * 0.5 if reach > east and west > east else PI * 0.5
		_arc_limit = asin(clampf(across / reach, 0.0, 0.95))


func _shot(u: float, offset: Vector2, area: Rect2) -> Vector2:
	var azimuth := _opening - rad_to_deg(u) + 8.0 * sin(2.0 * u)
	var pitch := atan(0.16) + deg_to_rad(3.0 * sin(2.0 * u) + 1.3 * (1.0 - cos(u)))
	if _site == "kyoto_pontocho":
		azimuth = _opening + 20.0 * sin(u)
	elif _site == "green_paradise":
		azimuth = _opening - 65.0 * sin(u)
		pitch = lerpf(atan(0.16), pitch, 0.65)
	if _rail_arc:
		if _in_pits and _site == "club_field":
			# See over the parked fleet behind the model in the narrow Hangar view.
			pitch = lerpf(deg_to_rad(14.5), pitch, smoothstep(0.25, 0.4, area.size.x))
		# Compensate for the off-centre subject before limiting the eye bearing.
		var shift := atan2(offset.x, cos(pitch) + offset.y * sin(pitch))
		azimuth = rad_to_deg(_rail_heading - shift + _arc_limit * sin(u))
	return Vector2(deg_to_rad(azimuth), pitch)


## Solve the four off-centre frustum planes in closed form. No mesh reads, lookups or path cache.
func pose(camera: Camera3D, viewport: Vector2, area: Rect2) -> bool:
	if not _dirty and area == _area and viewport == _viewport:
		return false
	if viewport.x <= 0.0 or viewport.y <= 0.0 or not area.has_area():
		return false
	_dirty = false
	var u := TAU * phase / PERIOD
	var ty := tan(deg_to_rad(FOV * 0.5))
	var tx := ty * viewport.x / viewport.y
	var offset := (area.get_center() * 2.0 - Vector2.ONE) * Vector2(tx, -ty)
	var half_width := area.size.x * tx
	var half_height := area.size.y * ty
	if _layout_dirty or area != _area or viewport != _viewport:
		_viewport = viewport
		_plan(offset, half_width, half_height, camera.near)
		_area = area
	if not manual:
		_angles = _shot(u, offset, area)
	var angle := _angles.x
	var pitch := _angles.y
	# Analytic right stays defined at both poles. Above the cinematic range,
	# rotate the off-centre subject ray onto the requested vertical at the pole.
	var right := Vector3(-cos(angle), 0, -sin(angle))
	var forward := Vector3(right.z, 0, -right.x) * cos(pitch) - Vector3.UP * sin(pitch)
	var up := right.cross(forward)
	if manual and absf(pitch) > deg_to_rad(15.0):
		var ray := Vector3(offset.x, offset.y, -1).normalized()
		var correction := Quaternion(ray, Vector3.FORWARD)
		var weight := smoothstep(deg_to_rad(15.0), PI / 2, absf(pitch))
		var frame := Basis(right, up, -forward) * Basis(Quaternion.IDENTITY.slerp(correction, weight))
		right = frame.x
		up = frame.y
		forward = -frame.z
	var x := right - offset.x * forward
	var y := up - offset.y * forward
	var horizontal := _upper(_extent(x - half_width * forward), _extent(x + half_width * forward)) / half_width
	var vertical := _upper(_extent(y - half_height * forward), _extent(y + half_height * forward)) / half_height
	var depth := _extent(forward) + camera.near
	var distance := _upper(_upper(horizontal, vertical), _upper(_floor, depth))
	distance *= 1.03 * (1.0 + 0.05 * (1.0 - cos(u)))
	if manual:
		distance = maxf(distance * _zoom, depth + camera.near)
	var eye := _center - (forward + right * offset.x + up * offset.y) * distance
	var outside := _clearance.has_area() and not _clearance.grow(-0.25).has_point(Vector2(eye.x, eye.z))
	var low := eye.y < _ground + camera.near * 2.0
	isolated = manual and (outside or low)
	if not manual and (outside or low):
		return false
	camera.transform = Transform3D(Basis(right, up, -forward), eye)
	return true
