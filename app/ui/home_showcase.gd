## UI-25-R3. Only the camera moves. All dimensions are in the parked model's render space.
extends RefCounted

const PERIOD := 128.0
const QUIET := 1.5
const FOV := 40.0
const INSPECTIONS := [16.0, 80.0, 112.0, 0.0]

var phase := 0.0
var moving := false
var _quiet := 0.0
var _ramp := 0.0
var _inspection := -1
var _site := ""
var _opening := 32.0
var _center := Vector3.ZERO
var _axes := Basis.IDENTITY
var _half := Vector3.ZERO
var _floor := 1.5
var _area := Rect2(0.36, 0.15, 0.58, 0.70)
var _dirty := true


func bind(model: Transform3D, bounds: AABB, site: String, opening: float, minimum: float) -> void:
	_center = model * bounds.get_center()
	_axes = model.basis.transposed()
	_half = bounds.size * 0.5
	_floor = minimum
	_site = site
	_opening = opening
	_dirty = true
	hold()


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


func seek(seconds: float) -> void:
	phase = fposmod(seconds, PERIOD)
	_dirty = true
	hold()


## Hidden time never enters the integration. A stalled frame cannot jump ahead on resume.
func advance(delta: float, allowed: bool) -> void:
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


## Solve the four off-centre frustum planes in closed form. No mesh reads, lookups or path cache.
func pose(camera: Camera3D, viewport: Vector2, area: Rect2, force := false) -> bool:
	if not force and not _dirty and area == _area:
		return false
	if viewport.x <= 0.0 or viewport.y <= 0.0 or not area.has_area():
		return false
	_area = area
	_dirty = false
	var u := TAU * phase / PERIOD
	var azimuth := _opening - rad_to_deg(u) + 8.0 * sin(2.0 * u)
	var pitch := atan(0.16) + deg_to_rad(3.0 * sin(2.0 * u) + 1.3 * (1.0 - cos(u)))
	if _site == "kyoto_pontocho":
		azimuth = _opening + 20.0 * sin(u)
	elif _site == "green_paradise":
		azimuth = _opening - 65.0 * sin(u)
		pitch = lerpf(atan(0.16), pitch, 0.65)
	var angle := deg_to_rad(azimuth)
	var forward := Vector3(-sin(angle), -tan(pitch), cos(angle)).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward)
	var ty := tan(deg_to_rad(FOV * 0.5))
	var tx := ty * viewport.x / viewport.y
	var offset := (area.get_center() * 2.0 - Vector2.ONE) * Vector2(tx, -ty)
	var half_width := area.size.x * tx
	var half_height := area.size.y * ty
	var x := right - offset.x * forward
	var y := up - offset.y * forward
	var horizontal := _upper(_extent(x - half_width * forward), _extent(x + half_width * forward)) / half_width
	var vertical := _upper(_extent(y - half_height * forward), _extent(y + half_height * forward)) / half_height
	var distance := _upper(_upper(horizontal, vertical), _upper(_floor, _extent(forward) + camera.near))
	distance *= 1.03 * (1.0 + 0.05 * (1.0 - cos(u)))
	camera.transform = Transform3D(Basis(right, up, -forward), _center - (forward + right * offset.x + up * offset.y) * distance)
	return true
