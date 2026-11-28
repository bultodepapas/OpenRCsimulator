## Camera-side cabin liner for the TT r2 CAD visual. Model coordinates are metres.
## The delivered glazing is seven separate solids on a one-sided exterior foam shell.
## Side windows end at Y -.002/.066 and meet at Z .015, .077/.084 and .151.
## The curved windscreen reaches Y .0893 at Z .008; its lower lip is at Z -.042/-.060.
## The inside finish, thicknesses and panel are estimated RC presentation fittings.
extends RefCounted

const LINER := Color(0.33, 0.36, 0.36)
const TRIM := Color(0.17, 0.18, 0.18)
const DASH := Color(0.075, 0.09, 0.095)


static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a).normalized()
	for point: Vector3 in [a, c, b, a, d, c]:
		surface.set_color(color)
		surface.set_normal(normal)
		surface.add_vertex(point)


## Left/right interior panels and narrow returns follow each measured opening.
static func _side(surface: SurfaceTool, side: float) -> void:
	var floor_front := Vector3(0.044 * side, -0.034, -0.038)
	var floor_back := Vector3(0.044 * side, -0.034, 0.158)
	var lower_front := Vector3(0.057 * side, -0.002, 0.013)
	var lower_back := Vector3(0.057 * side, -0.002, 0.154)
	_quad(surface, floor_front, floor_back, lower_back, lower_front, LINER)
	for z: float in [0.0135, 0.0805, 0.1535]:
		var half := 0.0015 if z < 0.02 else 0.003
		var bottom := Vector3(0.057 * side, -0.002, z)
		var top := Vector3(0.051 * side, 0.066, z)
		var dz := Vector3.BACK * half
		_quad(surface, bottom - dz, bottom + dz, top + dz, top - dz, TRIM)
	var roof_front := Vector3(0.039 * side, 0.080, 0.012)
	var roof_back := Vector3(0.039 * side, 0.080, 0.155)
	_quad(surface, Vector3(0.051 * side, 0.066, 0.013), Vector3(0.051 * side, 0.066, 0.155),
		roof_back, roof_front, LINER)
	_quad(surface, roof_front, roof_back, Vector3(0.0, 0.085, 0.155), Vector3(0.0, 0.085, 0.009), LINER)
	# Instrument hood follows the bowed lower lip up to the windscreen.
	var sill := Vector3(0.052 * side, 0.013, -0.043)
	var center := Vector3(0.0, 0.020, -0.058)
	var panel_side := Vector3(0.052 * side, 0.011, -0.020)
	var panel_mid := Vector3(0.0, 0.018, -0.020)
	_quad(surface, sill, center, panel_mid, panel_side, DASH)
	_quad(surface, panel_side, panel_mid, Vector3(0.0, -0.018, -0.018),
		Vector3(0.048 * side, -0.018, -0.018), TRIM)
	_quad(surface, lower_front, floor_front, Vector3(0.048 * side, -0.018, -0.018), sill, LINER)


static func build() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_side(surface, -1.0)
	_side(surface, 1.0)
	_quad(surface, Vector3(-0.044, -0.034, -0.038), Vector3(0.044, -0.034, -0.038),
		Vector3(0.044, -0.034, 0.158), Vector3(-0.044, -0.034, 0.158), DASH)
	surface.index()
	return surface.commit()
