## Original metre-scale meshes for the two internal Club pass studies.
extends RefCounted

const GRAPHITE := Color(.038,.045,.057)
const NACELLE := Color(.026,.032,.041)
const COCKPIT := Color(.073,.11,.13)


static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color,
		uv_a := Vector2.ZERO, uv_b := Vector2.ZERO, uv_c := Vector2.ZERO) -> void:
	var normal := (b-a).cross(c-a).normalized()
	if normal.length_squared() < .99:
		return
	st.set_color(tint)
	st.set_normal(normal)
	st.set_uv(uv_a)
	st.add_vertex(a)
	st.set_color(tint)
	st.set_normal(normal)
	st.set_uv(uv_b)
	st.add_vertex(b)
	st.set_color(tint)
	st.set_normal(normal)
	st.set_uv(uv_c)
	st.add_vertex(c)


## The input vertices turn anticlockwise about the outward normal. Godot
## expects clockwise front faces, so emit the last two vertices in reverse.
static func _facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 0.00000001:
		return
	st.set_color(tint)
	st.set_normal(normal.normalized())
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)


## Each station contains fore/aft distance, vertical center, half-width and half-height.
## The forebody's flattened outer sections meet at a sharp longitudinal chine.
static func _loft(st: SurfaceTool, stations: Array[Vector4], offset_z: float, tint: Color,
		sides: int, chines := false) -> void:
	var section := PackedVector2Array()
	for i in sides:
		var angle := TAU * i / sides
		var lateral := sin(angle)
		var height := cos(angle)
		if chines:
			height *= 1.0 - 0.76 * lateral * lateral
		section.append(Vector2(lateral, height))
	for j in range(stations.size() - 1):
		var a := stations[j]
		var b := stations[j + 1]
		for i in sides:
			var u := section[i]
			var v := section[(i + 1) % sides]
			var p := Vector3(a.x, a.y + a.w * u.y, offset_z + a.z * u.x)
			var q := Vector3(a.x, a.y + a.w * v.y, offset_z + a.z * v.x)
			var r := Vector3(b.x, b.y + b.w * v.y, offset_z + b.z * v.x)
			var s := Vector3(b.x, b.y + b.w * u.y, offset_z + b.z * u.x)
			_facet(st, p, q, r, tint)
			_facet(st, p, r, s, tint)


static func _panel(st: SurfaceTool, corners: PackedVector3Array, thickness: Vector3) -> void:
	if (corners[1] - corners[0]).cross(corners[2] - corners[0]).dot(thickness) < 0.0:
		corners.reverse()
	var top := thickness * 0.5
	for i in range(1, corners.size() - 1):
		_facet(st, corners[0] + top, corners[i] + top, corners[i + 1] + top, GRAPHITE)
		_facet(st, corners[0] - top, corners[i + 1] - top, corners[i] - top, NACELLE)
	for i in corners.size():
		var a := corners[i]
		var b := corners[(i + 1) % corners.size()]
		_facet(st, a - top, b - top, b + top, NACELLE)
		_facet(st, a - top, b + top, a + top, NACELLE)


static func blackbird() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_loft(st, [Vector4(-14.9, 0, 0, 0), Vector4(-12.1, 0, 1.06, 0.52),
		Vector4(-7, 0, 2.05, 0.92), Vector4(1.8, 0, 2.40, 1.07),
		Vector4(7.7, 0.03, 1.82, 0.86), Vector4(11.8, 0.02, 1.08, 0.52),
		Vector4(16.365, 0, 0, 0)], 0.0, GRAPHITE, 16, true)
	# Tandem canopy rises above the chine line, with a low fairing aft.
	_loft(st, [Vector4(3.3, 0.79, 0, 0), Vector4(4.8, 0.88, 0.59, 0.49),
		Vector4(7.5, 0.83, 0.74, 0.65), Vector4(9.0, 0.77, 0.65, 0.59),
		Vector4(10.4, 0.60, 0, 0)], 0.0, COCKPIT, 10)
	for side: float in [-1.0, 1.0]:
		_panel(st, PackedVector3Array([Vector3(6.6, 0, 1.12 * side),
			Vector3(-8.36, 0.02, 8.47 * side), Vector3(-10.26, 0.02, 8.08 * side),
			Vector3(-12.15, 0, 4.58 * side), Vector3(-10.74, 0, 1.12 * side)]),
			Vector3.UP * 0.20)
		# Recessed exhaust and intake faces sit inside their lips. The spike
		# protrudes ahead of the wing and leaves the dark inlet annulus open.
		var z := 4.52 * side
		_loft(st, [Vector4(-15.90, 0.16, 0, 0), Vector4(-16.365, 0.16, 0.75, 0.77),
			Vector4(-16.365, 0.16, 0.84, 0.86), Vector4(-14.45, 0.16, 1.01, 1.03),
			Vector4(-7.2, 0.17, 1.11, 1.12), Vector4(-2.80, 0.18, 0.96, 0.99),
			Vector4(-1.34, 0.18, 0.88, 0.91), Vector4(-1.34, 0.18, 0.77, 0.80),
			Vector4(-1.84, 0.18, 0.71, 0.73), Vector4(-1.84, 0.18, 0, 0)],
			z, NACELLE, 14)
		_loft(st, [Vector4(-1.89, 0.18, 0.64, 0.66), Vector4(1.46, 0.18, 0, 0)],
			z, GRAPHITE, 14)
		_panel(st, PackedVector3Array([Vector3(-6.25, 0.80, z), Vector3(-11.35, 3.75, 3.57 * side),
			Vector3(-13.25, 3.66, 3.60 * side), Vector3(-13.23, 0.77, z)]), Vector3.BACK * 0.16)
	st.index()
	return st.commit()


static func disc() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := PackedVector2Array([Vector2(0,-1.08),Vector2(1.65,-1.08),Vector2(2.2,-.76),
		Vector2(4,-.54),Vector2(5.52,-.29),Vector2(5.94,-.12),Vector2(6,0),
		Vector2(5.94,.16),Vector2(5.2,.38),Vector2(3.4,.70),Vector2(2.35,.85),
		Vector2(1.82,1.72),Vector2(0,2.03)])
	for j in range(profile.size()-1):
		var a := profile[j]
		var b := profile[j+1]
		var tint := COCKPIT if j>=10 else Color(.21,.23,.25)
		var mask := 1. if j==6 else 0.
		for i in 64:
			var u := float(i)/64.
			var v := float(i+1)/64.
			var r := Vector3(cos(TAU*u),0.,sin(TAU*u))
			var s := Vector3(cos(TAU*v),0.,sin(TAU*v))
			var p1 := r*a.x+Vector3.UP*a.y
			var p2 := r*b.x+Vector3.UP*b.y
			var p3 := s*b.x+Vector3.UP*b.y
			var p4 := s*a.x+Vector3.UP*a.y
			_triangle(st,p1,p2,p3,tint,Vector2(u,mask),Vector2(u,mask),Vector2(v,mask))
			_triangle(st,p1,p3,p4,tint,Vector2(u,mask),Vector2(v,mask),Vector2(v,mask))
	return st.commit()
