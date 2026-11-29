## Camera-side cabin liner for the TT r2 CAD visual. Model coordinates are metres.
## The delivered glazing is seven separate solids on a one-sided exterior foam shell.
## Side windows end at Y -.002/.066 and meet at Z .015, .077/.084 and .151.
## The curved windscreen reaches Y .0893 at Z .008; its lower lip is at Z -.042/-.060.
## The inside finish, thicknesses and panel are estimated RC presentation fittings.
extends RefCounted

const Fittings := preload("res://aircraft/cockpit_fittings.gd")
const LINER := Color(0.40, 0.39, 0.35)
const TRIM := Color(0.235, 0.23, 0.21)
const DASH := Color(0.14, 0.145, 0.14)
const FASCIA := Color(0.25, 0.255, 0.24)
const PIPING := Color(0.32, 0.31, 0.28)


## Cross-section from the windscreen lip, around the padded edge, down the fascia.
static func _dash_section(t: float) -> PackedVector3Array:
	var x := 0.052 * t
	var fall := 0.007 * t * t
	return PackedVector3Array([
		Vector3(x, 0.020 - fall, -0.058 + 0.015 * t * t),
		Vector3(x, 0.018 - fall, -0.0214),
		Vector3(x, 0.0178 - fall, -0.0202),
		Vector3(x, 0.0170 - fall, -0.0193),
		Vector3(x, 0.0159 - fall, -0.0191),
		Vector3(x, 0.0153 - fall, -0.0197),
		Vector3(0.048 * t, -0.018, -0.0197),
	])


static func _dash(surface: SurfaceTool) -> void:
	var finishes: Array[Color] = [DASH, TRIM, PIPING, TRIM, DASH, FASCIA]
	var left := _dash_section(-1.0)
	for i in range(1, 17):
		var right := _dash_section(-1.0 + i / 8.0)
		for j in finishes.size():
			Fittings.quad(surface, left[j], left[j + 1], right[j + 1], right[j], finishes[j])
		left = right
	# Scale fittings on the flat aft face. Printed markings sit inside the bezels.
	const FACE_Z := -0.01955
	Fittings.dial(surface, Vector3(-0.019, 0.0075, FACE_Z), 0.0056, 2.25)
	Fittings.dial(surface, Vector3(0.0, 0.0081, FACE_Z), 0.0067, 1.07)
	Fittings.dial(surface, Vector3(0.018, 0.0077, FACE_Z), 0.0052, 2.72, Color(0.74, 0.40, 0.21))
	for x: float in [-0.044, 0.044]:
		for y: float in [0.0045, -0.0135]:
			Fittings.fastener(surface, Vector3(x, y, FACE_Z), 0.00115)
	# A short flared, oxide-red pull knob beside the gauges.
	var center := Vector3(0.035, 0.0056, FACE_Z)
	var front := center + Vector3.BACK * 0.0032
	var knob := Color(0.62, 0.235, 0.14)
	for i in 12:
		var a := Vector3(cos(TAU * i / 12.0), sin(TAU * i / 12.0), 0.0)
		var b := Vector3(cos(TAU * (i + 1) / 12.0), sin(TAU * (i + 1) / 12.0), 0.0)
		Fittings.quad(surface, center + a * 0.0018, center + b * 0.0018,
			front + b * 0.0026, front + a * 0.0026, knob.darkened(0.25))
		Fittings.triangle(surface, front, front + a * 0.0026, front + b * 0.0026, knob)


## Match the slope of the side liner. A positive inset projects into the cabin.
static func _wall_point(side: float, y: float, z: float, inset := 0.0) -> Vector3:
	return Vector3(side * (lerpf(0.044, 0.057, (y + 0.034) / 0.032) - inset), y, z)


static func _door_pocket(surface: SurfaceTool, side: float) -> void:
	# A flared storage pocket with closed ends and a visible dark inner wall.
	var bottom_front := _wall_point(side, -0.026, 0.038, 0.0006)
	var bottom_back := _wall_point(side, -0.026, 0.104, 0.0006)
	var lip_front := _wall_point(side, -0.011, 0.035, 0.0043)
	var lip_back := _wall_point(side, -0.011, 0.107, 0.0043)
	var wall_front := _wall_point(side, -0.011, 0.035)
	var wall_back := _wall_point(side, -0.011, 0.107)
	Fittings.quad(surface, bottom_front, bottom_back, lip_back, lip_front, TRIM)
	Fittings.triangle(surface, bottom_front, lip_front, wall_front, DASH)
	Fittings.triangle(surface, bottom_back, wall_back, lip_back, DASH)
	var inside := Vector3(side * 0.0008, 0.0, 0.0)
	Fittings.quad(surface, lip_front, lip_back, lip_back + inside, lip_front + inside, PIPING)
	Fittings.quad(surface, lip_front + inside, lip_back + inside, bottom_back, bottom_front, DASH)


## Left/right interior panels and narrow returns follow each measured opening.
static func _side(surface: SurfaceTool, side: float) -> void:
	var floor_front := Vector3(0.044 * side, -0.034, -0.038)
	var floor_back := Vector3(0.044 * side, -0.034, 0.158)
	var lower_front := Vector3(0.057 * side, -0.002, 0.013)
	var lower_back := Vector3(0.057 * side, -0.002, 0.154)
	Fittings.quad(surface, floor_front, floor_back, lower_back, lower_front, LINER)
	_door_pocket(surface, side)
	var ledge := Vector3(-0.0026 * side, 0.0, 0.0)
	Fittings.quad(surface, lower_front, lower_back, lower_back + ledge, lower_front + ledge, TRIM)
	var hem := ledge + Vector3.DOWN * 0.0018
	Fittings.quad(surface, lower_front + ledge, lower_back + ledge,
		lower_back + hem, lower_front + hem, PIPING)
	for z: float in [0.0135, 0.0805, 0.1535]:
		var half := 0.0015 if z < 0.02 else 0.003
		var bottom := Vector3(0.057 * side, -0.002, z)
		var top := Vector3(0.051 * side, 0.066, z)
		var dz := Vector3.BACK * half
		Fittings.quad(surface, bottom - dz, bottom + dz, top + dz, top - dz, TRIM)
	var roof_front := Vector3(0.039 * side, 0.080, 0.012)
	var roof_back := Vector3(0.039 * side, 0.080, 0.155)
	Fittings.quad(surface, Vector3(0.051 * side, 0.066, 0.013), Vector3(0.051 * side, 0.066, 0.155),
		roof_back, roof_front, LINER)
	Fittings.quad(surface, roof_front, roof_back, Vector3(0.0, 0.085, 0.155), Vector3(0.0, 0.085, 0.009), LINER)
	var section := _dash_section(side)
	var base := section[-1]
	for i in range(section.size() - 2):
		Fittings.triangle(surface, base, section[i], section[i + 1], TRIM)
	Fittings.quad(surface, lower_front, floor_front, base, section[0], LINER)


static func build() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_dash(surface)
	_side(surface, -1.0)
	_side(surface, 1.0)
	Fittings.quad(surface, Vector3(-0.044, -0.034, -0.038), Vector3(0.044, -0.034, -0.038),
		Vector3(0.044, -0.034, 0.158), Vector3(-0.044, -0.034, 0.158), DASH)
	surface.index()
	return surface.commit()
