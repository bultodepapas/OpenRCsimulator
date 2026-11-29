## CAM-FPV-05e. Independent screen-space expectations for the drawn lens.
extends SceneTree

const Guides := preload("res://render/fpv/osd/world_guides.gd")
const FlightOsd := preload("res://render/fpv/osd/flight_osd.gd")
var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", label)


func _initialize() -> void:
	var image := Rect2(30, 50, 800, 400)
	var lens := Projection.create_perspective(90.0, 2.0, 0.05, 1000.0, false)
	var eye := Transform3D.IDENTITY
	var horizon := Guides.level_line(eye, lens, image)
	_check(horizon.size() == 2 and is_equal_approx(horizon[0].y, 250.0)
		and is_equal_approx(horizon[1].y, 250.0) and is_equal_approx(absf(horizon[0].x - horizon[1].x), 800.0),
		"level horizon crosses both edges of the letterboxed image")
	eye.basis = Basis(Vector3.BACK, PI / 2)
	horizon = Guides.level_line(eye, lens, image)
	_check(horizon.size() == 2 and is_equal_approx(horizon[0].x, 430.0)
		and is_equal_approx(horizon[1].x, 430.0) and is_equal_approx(absf(horizon[0].y - horizon[1].y), 400.0),
		"rolled camera puts the world horizon on the vertical centre line")
	eye.basis = Basis(Vector3.RIGHT, PI / 2)
	_check(Guides.level_line(eye, lens, image).is_empty(), "level horizon is outside the image when looking upward")
	eye = Transform3D(Basis(Vector3.UP, PI), Vector3(2, 3, 4))
	var seen := Guides.landmark(eye, lens, image, eye * Vector3(0, 0, -10))
	_check(seen.get("kind") == "visible" and image.get_center().is_equal_approx(seen.pixel), "looking backward centres a world target behind the vehicle")
	var right := Guides.landmark(eye, lens, image, eye * Vector3(1, 0, -1))
	_check(right.get("kind") == "visible" and Vector2(630, 250).is_equal_approx(right.pixel), "horizontal scale accounts for the rectangular viewport")
	var outside := Guides.landmark(eye, lens, image, eye * Vector3(5, 0, -1))
	_check(outside.get("kind") == "offscreen" and image.has_point(outside.pixel) and outside.pixel.x > right.pixel.x, "offscreen target remains inside the safe margin")
	var behind := Guides.landmark(eye, lens, image, eye * Vector3.BACK)
	_check(behind.get("kind") == "behind" and behind.pixel.y > image.get_center().y, "a directly rearward target has a distinct edge marker")
	_check(Guides.landmark(eye, lens, image, Vector3.INF).is_empty() and Guides.landmark(eye, lens, Rect2(), Vector3.ZERO).is_empty(), "missing reference or video clears the mark")
	var osd := FlightOsd.new()
	_check(osd.get_child_count() == 0, "disabled guides allocate no node")
	osd.set_world_guides(true)
	osd.set_world_guides(true)
	_check(osd.get_child_count() == 1, "reapplying guides reuses the same control")
	osd.set_world_guides(false)
	_check(osd._guides == null, "turning guides off retires their camera sampler")
	osd.free()
	print("FPV world guides: %d failed" % failures)
	quit(1 if failures else 0)
