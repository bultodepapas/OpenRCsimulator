## Original metre-scale mesh for the Club disc study.
extends RefCounted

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
