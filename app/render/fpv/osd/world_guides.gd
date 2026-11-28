## Conformal guides for the active onboard Camera3D, in the displayed image rectangle.
extends Control

const Frames := preload("res://render/frames.gd")
const Painter := preload("res://vehicles/multirotor/osd_painter.gd")
const CORNERS := [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]

var video := Rect2()
var _last_pose := Transform3D.IDENTITY
var _last_projection := Projection()
var _last_video := Rect2()
var _last_target := Vector3.INF
var _last_name := ""
var _camera_id := 0
var _horizon := PackedVector2Array()
var _marker: Dictionary = {}
var target := Vector3.INF
var target_name := ""


func _init() -> void:
	name = "WorldGuides"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	# All activities have finished writing the active camera before these guides sample it.
	process_priority = 100
	visibility_changed.connect(_visibility)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_visibility()


func _visibility() -> void:
	set_process(is_visible_in_tree())
	_camera_id = 0
	_horizon.clear()
	_marker.clear()
	queue_redraw()


static func _finite_projection(p: Projection) -> bool:
	return p.x.is_finite() and p.y.is_finite() and p.z.is_finite() and p.w.is_finite()


static func _pixel(ndc: Vector2, rect: Rect2) -> Vector2:
	return rect.position + (Vector2(ndc.x, -ndc.y) + Vector2.ONE) * 0.5 * rect.size


## Intersect the horizontal plane through the eye with the four image edges.
## Scale each view ray to the same forward depth so edge interpolation is linear.
static func level_line(pose: Transform3D, projection: Projection, rect: Rect2) -> PackedVector2Array:
	var points := PackedVector2Array()
	if not rect.has_area() or not rect.is_finite() or not pose.is_finite() or not _finite_projection(projection) or is_zero_approx(projection.determinant()):
		return points
	var inverse := projection.inverse()
	var heights := PackedFloat64Array()
	for corner: Vector2 in CORNERS:
		var ray := inverse * Vector4(corner.x, corner.y, 0.5, 1.0)
		if not ray.is_finite() or is_zero_approx(ray.z):
			return points
		heights.append((pose.basis * (Vector3(ray.x, ray.y, ray.z) / -ray.z)).y)
	for i in 4:
		var next := (i + 1) % 4
		var a := heights[i]
		var b := heights[next]
		if is_zero_approx(a):
			points.append(_pixel(CORNERS[i], rect))
		elif signf(a) != signf(b) and not is_zero_approx(b):
			var corner: Vector2 = CORNERS[i]
			points.append(_pixel(corner.lerp(CORNERS[next], a / (a - b)), rect))
	return points if points.size() == 2 else PackedVector2Array()


static func landmark(pose: Transform3D, projection: Projection, rect: Rect2, world: Vector3) -> Dictionary:
	if not rect.has_area() or not rect.is_finite() or not pose.is_finite() or is_zero_approx(pose.basis.determinant()) or not _finite_projection(projection) or not world.is_finite():
		return {}
	var point := pose.affine_inverse() * world
	if point.length_squared() < 0.000001:
		return {}
	var clip := projection * Vector4(point.x, point.y, point.z, 1.0)
	if not clip.is_finite():
		return {}
	var front := clip.w > 0.00001
	var direction := Vector2(clip.x, clip.y)
	var ndc := direction / clip.w if front else direction
	if front and absf(ndc.x) <= 0.92 and absf(ndc.y) <= 0.92:
		return {kind = "visible", pixel = _pixel(ndc, rect)}
	var edge := maxf(absf(ndc.x), absf(ndc.y))
	ndc = ndc / edge if edge > 0.00001 else Vector2(0.0, -1.0)
	return {kind = "offscreen" if front else "behind", pixel = _pixel(ndc * 0.92, rect)}


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not video.has_area() or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		if _camera_id != 0:
			_visibility()
		return
	var pose := camera.get_camera_transform()
	var projection := camera.get_camera_projection()
	var marker_world := target
	var marker_name := target_name
	if not marker_world.is_finite() and camera.has_meta("pilot_station"):
		var station: Array = camera.get_meta("pilot_station")
		if station.size() == 3:
			marker_world = Frames.ned_to_render([station[0], station[1], float(station[2]) - float(camera.get_meta("pilot_eye_height", 0.0))])
			marker_name = tr("Pilot")
	if camera.get_instance_id() == _camera_id and pose == _last_pose and projection == _last_projection and video == _last_video \
			and marker_world == _last_target and marker_name == _last_name:
		return
	_camera_id = camera.get_instance_id()
	_last_pose = pose
	_last_projection = projection
	_last_video = video
	_last_target = marker_world
	_last_name = marker_name
	_horizon = level_line(pose, projection, video)
	_marker = landmark(pose, projection, video, marker_world)
	queue_redraw()


func _draw() -> void:
	var center := video.get_center()
	var scale_factor := clampf(video.size.y / 720.0, 0.6, 2.5)
	if _horizon.size() == 2:
		var line := _horizon[1] - _horizon[0]
		# Two short segments at the horizon midpoint keep the centre of the view clear.
		for side: float in [-1.0, 1.0]:
			var mid := (_horizon[0] + _horizon[1]) * 0.5
			var a := mid + line * (side * 0.035)
			var b := mid + line * (side * 0.12)
			draw_line(a, b, Color.BLACK, 3.0 * scale_factor)
			draw_line(a, b, Color.WHITE, scale_factor)
	if _marker.is_empty():
		return
	var dot: Vector2 = _marker.pixel
	var radius := 4.0 * scale_factor
	draw_circle(dot, radius + scale_factor, Color.BLACK)
	draw_circle(dot, radius, Color.WHITE, false, scale_factor)
	var text := _last_name
	if _marker.kind == "behind":
		text += " " + tr("Behind")
	var align := 1 if dot.x > center.x else -1
	Painter.text(self, dot + Vector2(-align * radius * 2.0, 0.0), text, maxi(10, roundi(12.0 * scale_factor)), Color.WHITE, align)
