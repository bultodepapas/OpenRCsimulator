## Scale-model fittings for close cockpit views. Coordinates and radii are metres.
## The face points aft (+Z) toward the pilot. All fittings share the caller's surface.
extends RefCounted

const FACE := Color(0.042, 0.050, 0.052)
const BEZEL := Color(0.21, 0.225, 0.22)
const GASKET := Color(0.085, 0.090, 0.085)
const INK := Color(0.83, 0.83, 0.73)
const STEEL := Color(0.42, 0.44, 0.43)
const SEGMENTS := 32

static var _finish: StandardMaterial3D


## The same vertex palette is visible through the canopy in ordinary exterior views.
static func material() -> StandardMaterial3D:
	if _finish == null:
		_finish = StandardMaterial3D.new()
		_finish.vertex_color_use_as_albedo = true
		_finish.vertex_color_is_srgb = true
		_finish.roughness = 0.68
	return _finish


## Supply vertices counterclockwise from the finished side. Godot uses clockwise winding.
static func triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a).normalized()
	for vertex: Vector3 in [a, c, b]:
		surface.set_normal(normal)
		surface.set_color(color)
		surface.add_vertex(vertex)


static func quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	triangle(surface, a, b, c, color)
	triangle(surface, a, c, d, color)


## A raised rolled bezel, inset face and printed dial. These are miniature model fittings.
static func dial(surface: SurfaceTool, center: Vector3, radius: float, needle_angle_rad: float,
		accent: Color = Color.TRANSPARENT, markings: Color = INK) -> void:
	var front := Vector3.BACK * radius
	for i in SEGMENTS:
		var u := Vector3(cos(TAU * i / SEGMENTS), sin(TAU * i / SEGMENTS), 0.0) * radius
		var v := Vector3(cos(TAU * (i + 1) / SEGMENTS), sin(TAU * (i + 1) / SEGMENTS), 0.0) * radius
		quad(surface, center + u, center + v, center + v * 0.95 + front * 0.13,
			center + u * 0.95 + front * 0.13, GASKET)
		quad(surface, center + u * 0.95 + front * 0.13, center + v * 0.95 + front * 0.13,
			center + v * 0.83 + front * 0.18, center + u * 0.83 + front * 0.18, BEZEL)
		quad(surface, center + u * 0.83 + front * 0.18, center + v * 0.83 + front * 0.18,
			center + v * 0.79 + front * 0.075, center + u * 0.79 + front * 0.075, GASKET)
		triangle(surface, center + front * 0.075, center + u * 0.79 + front * 0.075,
			center + v * 0.79 + front * 0.075, FACE)
	var printed := center + front * 0.086
	for i in 25:
		var angle := deg_to_rad(225.0 - i * 11.25)
		var radial := Vector3(cos(angle), sin(angle), 0.0) * radius
		var major := i % 3 == 0
		var tangent := Vector3(-radial.y, radial.x, 0.0) * (0.034 if major else 0.017)
		var base := printed + radial * (0.53 if major else 0.63)
		var tip := printed + radial * 0.738
		var ink := accent if accent.a > 0.0 and i >= 21 else markings
		quad(surface, base - tangent, tip - tangent, tip + tangent, base + tangent, ink)
	var axis := Vector3(cos(needle_angle_rad), sin(needle_angle_rad), 0.0) * radius
	var side := Vector3(-axis.y, axis.x, 0.0) * 0.059
	var pivot := center + front * 0.12
	triangle(surface, pivot - axis * 0.16 - side, pivot + axis * 0.66, pivot - axis * 0.16 + side, markings)
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		var hub := pivot + front * 0.012
		triangle(surface, hub, hub + Vector3(cos(a), sin(a), 0.0) * radius * 0.095,
			hub + Vector3(cos(b), sin(b), 0.0) * radius * 0.095, STEEL)


## Domed, slotted screw head for an aft-facing panel.
static func fastener(surface: SurfaceTool, center: Vector3, radius: float) -> void:
	var crown := center + Vector3.BACK * radius * 0.24
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		triangle(surface, crown, center + Vector3(cos(a), sin(a), 0.0) * radius,
			center + Vector3(cos(b), sin(b), 0.0) * radius, STEEL)
	var slot := crown + Vector3.BACK * radius * 0.02
	var length_axis := Vector3(0.53, 0.21, 0.0) * radius
	var cross_axis := Vector3(-0.052, 0.13, 0.0) * radius
	quad(surface, slot - length_axis - cross_axis, slot + length_axis - cross_axis,
		slot + length_axis + cross_axis, slot - length_axis + cross_axis, GASKET)
