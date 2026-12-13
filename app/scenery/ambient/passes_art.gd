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


## Each station contains fore/aft distance, vertical center, horizontal radius and vertical radius.
static func _loft(st: SurfaceTool, stations: Array[Vector4], offset_z: float, tint: Color,
		sides: int) -> void:
	for j in range(stations.size() - 1):
		var a := stations[j]
		var b := stations[j + 1]
		for i in sides:
			var ang := TAU * i / sides
			var nxt := TAU * (i + 1) / sides
			var p := Vector3(a.x, a.y+a.w*cos(ang), offset_z+a.z*sin(ang))
			var q := Vector3(a.x, a.y+a.w*cos(nxt), offset_z+a.z*sin(nxt))
			var r := Vector3(b.x, b.y+b.w*cos(nxt), offset_z+b.z*sin(nxt))
			var s := Vector3(b.x, b.y+b.w*cos(ang), offset_z+b.z*sin(ang))
			_triangle(st,p,q,r,tint)
			_triangle(st,p,r,s,tint)


static func _panel(st: SurfaceTool, corners: PackedVector3Array, thickness: Vector3) -> void:
	var top := thickness*.5
	for i in range(1,corners.size()-1):
		_triangle(st,corners[0]+top,corners[i]+top,corners[i+1]+top,GRAPHITE)
		_triangle(st,corners[0]-top,corners[i+1]-top,corners[i]-top,NACELLE)
	for i in corners.size():
		var a := corners[i]
		var b := corners[(i+1)%corners.size()]
		_triangle(st,a-top,b-top,b+top,NACELLE)
		_triangle(st,a-top,b+top,a+top,NACELLE)


static func blackbird() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_loft(st,[Vector4(-14.9,0,0,0),Vector4(-12.4,0,.75,.46),Vector4(-3.5,0,1.67,.84),
		Vector4(5.7,.06,1.4,.83),Vector4(10.6,.03,.84,.55),Vector4(16.365,0,0,0)],
		0.,GRAPHITE,12)
	_loft(st,[Vector4(4.6,.75,0,0),Vector4(6.2,.73,.62,.45),Vector4(8.1,.67,.57,.4),
		Vector4(9.7,.49,0,0)],0.,COCKPIT,8)
	for side: float in [-1.,1.]:
		_panel(st,PackedVector3Array([Vector3(13.9,0,.25*side),Vector3(-2.5,0,4.0*side),
			Vector3(-9.8,.11,8.47*side),Vector3(-12.4,.03,7.6*side),Vector3(-10.1,0,1.*side)]),
			Vector3.UP*.20)
		_loft(st,[Vector4(-16.365,.04,0,0),Vector4(-16.365,.05,.55,.56),
			Vector4(-14.7,.04,.78,.80),Vector4(-7.4,.1,.90,.92),Vector4(-2.8,.1,.78,.79),
			Vector4(-1.85,.13,.74,.76),Vector4(-1.85,.13,0,0)],4.52*side,NACELLE,12)
		_loft(st,[Vector4(-2.1,.13,0,0),Vector4(-1.82,.13,.54,.56),Vector4(.82,.13,0,0)],
			4.52*side,GRAPHITE,10)
		_panel(st,PackedVector3Array([Vector3(-5.8,.56,4.52*side),Vector3(-11.4,3.26,3.58*side),
			Vector3(-13.3,3.22,3.61*side),Vector3(-13.1,.54,4.52*side)]),Vector3.BACK*.16)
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
