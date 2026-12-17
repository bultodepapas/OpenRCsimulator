## A render-only diorama. The hull and the water mesh share an orthonormal
## pond frame, with XZ tangent to the free surface and Y against gravity.
extends RefCounted

const WATER := preload("res://assets/vehicle-paints/rc-blimp-5m/pond_surface.gdshader")
const DETAIL := preload("res://render/scene_detail.gd")
var velocity := Vector3.ZERO
var _root: Node3D
var _surface: ShaderMaterial
var _pad := Node3D.new()
var _eyes := Node3D.new()
var _throat := Node3D.new()
var _tongue := Node3D.new()
var _duck: MeshInstance3D
var _fly: MeshInstance3D
var _fish: Array[MeshInstance3D] = []
var _fans: Array[MeshInstance3D] = []
var _wings: Array[MeshInstance3D] = []
var _skin := StandardMaterial3D.new()
var _sphere: Array
var _builder := SurfaceTool.new()
var _offset := 0
var _last_tick := -1
var _previous := Vector3.ZERO
var _tilt := Vector3.ZERO
var _rate := Vector3.ZERO


func _init(model: Node3D) -> void:
	_root = model.get_parent()
	var fine := DETAIL.level() != "low"
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.06, 5.16)
	plane.subdivide_width = 12 if fine else 6
	plane.subdivide_depth = 96 if fine else 48
	_surface = ShaderMaterial.new()
	_surface.shader = WATER
	_surface.render_priority = 3
	_surface.set_shader_parameter("fine_detail", fine)
	plane.material = _surface
	var water := _mesh(model, plane, "Water")
	# Rotation happens in the vertex shader, including steep banks.
	water.custom_aabb = AABB(Vector3(-0.55,-0.55,-2.58), Vector3(1.1,1.1,5.16))
	model.add_child(_pad)
	_pad.name = "Lotus"
	_skin.vertex_color_use_as_albedo = true
	_skin.vertex_color_is_srgb = true
	_skin.roughness = 0.32
	_skin.emission_enabled = true
	_skin.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_skin.emission = Color.WHITE
	_skin.emission_energy_multiplier = 0.25
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 16 if fine else 10
	sphere.rings = 9 if fine else 6
	_sphere = sphere.get_mesh_arrays()
	_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_leaf()
	_build_frog()
	_build_life(model)
	_sphere.clear()
	_builder = null


func _mesh(parent: Node3D, mesh: Mesh, title: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


# Batch coloured ellipsoids into one indexed mesh per independently moving part.
func _part(center: Vector3, radii: Vector3, color: Color, rotation := Basis.IDENTITY) -> void:
	var base := _offset
	var vertices: PackedVector3Array = _sphere[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = _sphere[Mesh.ARRAY_NORMAL]
	for i in vertices.size():
		_builder.set_color(color)
		_builder.set_normal((rotation * (normals[i] / radii)).normalized())
		_builder.add_vertex(center + rotation * (vertices[i] * radii))
	for i: int in _sphere[Mesh.ARRAY_INDEX]:
		_builder.add_index(base + i)
	_offset += vertices.size()


func _finish(parent: Node3D, title: String) -> void:
	_builder.set_material(_skin)
	_mesh(parent, _builder.commit(), title)
	_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	_offset = 0


func _build_leaf() -> void:
	_part(Vector3.ZERO, Vector3(0.295,0.019,0.31), Color("128451"))
	for i in 14:
		var turn := Basis(Vector3.UP, TAU*i/14.0)
		_part(turn.z*0.175 + Vector3.UP*0.01, Vector3(0.071,0.012,0.146), Color("4abc47") if i%2 else Color("68ce43"), turn)
		_part(turn.z*0.161 + Vector3.UP*0.021, Vector3(0.003,0.002,0.124), Color("c2e85d"), turn)
	# Pink lotus behind one shoulder.
	var flower := Vector3(-0.18,0.042,0.135)
	for i in 10:
		var turn := Basis(Vector3.UP, TAU*i/10.0)
		_part(flower + turn.z*0.047, Vector3(0.026,0.013,0.063), Color("ff5892"), turn * Basis(Vector3.RIGHT,-0.36))
		_part(flower + turn.z*0.024 + Vector3.UP*0.018, Vector3(0.019,0.011,0.046), Color("ffc4ce"), turn * Basis(Vector3.RIGHT,-0.85))
	_part(flower + Vector3.UP*0.041, Vector3(0.028,0.019,0.028), Color("ffb51b"))
	_finish(_pad, "Leaf")


# Sweep a dark line along the rounded muzzle in the same batch as the head.
func _smile() -> void:
	const SIDES := 8
	const STEPS := 20
	for j in STEPS + 1:
		var u := 2.0*j/STEPS - 1.0
		var center := Vector3(0.078*u, 0.207 + 0.018*u*u, -0.182 + 0.022*u*u)
		var tangent := Vector3(0.078, 0.036*u, 0.044*u).normalized()
		var side := tangent.cross(Vector3.UP).normalized()
		for k in SIDES:
			var normal := side.rotated(tangent, TAU*k/SIDES)
			_builder.set_color(Color("19112b"))
			_builder.set_normal(normal)
			_builder.add_vertex(center + normal*0.0045)
			if j > 0:
				var a := _offset + (j-1)*SIDES + k
				var b := _offset + (j-1)*SIDES + (k+1)%SIDES
				for index: int in [a, a+SIDES, b, b, a+SIDES, b+SIDES]:
					_builder.add_index(index)
	_offset += SIDES * (STEPS+1)
	for s in [-1.0, 1.0]:
		_part(Vector3(0.078*s, 0.225, -0.16), Vector3.ONE*0.005, Color("19112b"))


func _build_frog() -> void:
	var green := Color("86de26")
	var dark := Color("279344")
	var gold := Color("ff9219")
	var ink := Color("19112b")
	_part(Vector3(0,0.13,0.031),Vector3(0.134,0.117,0.133),dark)
	_part(Vector3(0,0.228,-0.028),Vector3(0.18,0.109,0.149),green)
	_part(Vector3(0,0.197,-0.123),Vector3(0.123,0.051,0.059),Color("fff6ad"))
	_smile()
	for s in [-1.0,1.0]:
		_part(Vector3(s*0.115,0.281,-0.072),Vector3(0.081,0.09,0.086),green)
		_part(Vector3(s*0.039,0.239,-0.173),Vector3(0.007,0.006,0.005),dark)
		_part(Vector3(s*0.129,0.206,-0.129),Vector3(0.027,0.012,0.014),Color("ff7945"))
		_part(Vector3(s*0.131,0.087,0.06),Vector3(0.094,0.066,0.095),dark)
		_part(Vector3(s*0.122,0.101,-0.07),Vector3(0.032,0.078,0.036),green,Basis(Vector3.RIGHT,0.52))
		for j in range(-1,2):
			_part(Vector3(s*(0.122+j*0.029),0.039,-0.143+absf(j)*0.009),Vector3(0.018,0.014,0.031),gold)
			_part(Vector3(s*(0.172+j*0.025),0.038,0.012),Vector3(0.016,0.012,0.034),gold)
		for j in 3:
			_part(Vector3(s*(0.1+0.025*j),0.301,0.049-0.028*j),Vector3(0.014,0.008,0.015),dark)
	_finish(_pad,"Frog")
	_pad.add_child(_throat)
	_throat.position = Vector3(0,0.123,-0.066)
	_part(Vector3.ZERO,Vector3(0.097,0.082,0.068),Color("fff291"))
	_finish(_throat,"Throat")
	# More segments on the glossy eye contours than on the small toe pads.
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24 if DETAIL.level() != "low" else 16
	sphere.rings = 13
	_sphere = sphere.get_mesh_arrays()
	_pad.add_child(_eyes)
	_eyes.position = Vector3(0,0.288,-0.13)
	for s in [-1.0,1.0]:
		var eye := Vector3(0.119*s,0,0)
		_part(eye,Vector3(0.068,0.071,0.05),ink)
		_part(eye + Vector3(0,0,-0.009),Vector3(0.063,0.065,0.048),Color("ffbd24"))
		_part(eye + Vector3(0,0,-0.032),Vector3(0.048,0.054,0.036),ink)
		_part(eye + Vector3(-0.016,0.022,-0.064),Vector3.ONE*0.013,Color.WHITE)
		_part(eye + Vector3(0.017,-0.012,-0.066),Vector3.ONE*0.006,Color.WHITE)
	_finish(_eyes,"Eyes")
	_pad.add_child(_tongue)
	_tongue.position = Vector3(0,0.208,-0.18)
	_part(Vector3(0,0,-0.127),Vector3(0.012,0.012,0.138),Color("ff346a"))
	_part(Vector3(0,0,-0.263),Vector3(0.02,0.016,0.019),Color("ff6590"))
	_finish(_tongue,"Tongue")


func _fallback(tick: int) -> Vector3:
	var steps := tick - _last_tick
	if steps == 0:
		return _tilt
	if _last_tick < 0 or steps < 0 or steps > 60:
		_rate = Vector3.ZERO
		_tilt = Vector3.ZERO
	else:
		var drive := (velocity - _previous) * (240.0 / (9.81 * steps))
		drive.y = 0
		drive = drive.limit_length(0.24)
		for i in steps:
			_rate += ((drive - _tilt)*36.0 - _rate*4.8)/240.0
			_tilt += _rate/240.0
	_previous = velocity
	_last_tick = tick
	return _tilt


func update(glass: ShaderMaterial, tick: int, driver: RefCounted) -> void:
	var tilt: Vector3 = driver.slosh(velocity, tick) if driver != null and driver.has_method("slosh") else _fallback(tick)
	var up := _root.basis.inverse() * (Vector3.UP + tilt).normalized()
	var across := up.cross(Vector3.BACK)
	if across.length_squared() < 0.0001:
		across = Vector3.RIGHT
	across = across.normalized()
	var frame := Basis(across, up, across.cross(up))
	glass.set_shader_parameter("pond_basis",frame)
	_pose(glass.get_shader_parameter("motion"),frame)


func _build_life(model: Node3D) -> void:
	var source := (load("res://assets/vehicle-paints/rc-blimp-5m/pond_life.glb") as PackedScene).instantiate()
	_duck = _mesh(model, source.get_node("Duck").mesh, "Duck")
	_fly = _mesh(_pad, source.get_node("Fly").mesh, "Fly")
	for i in 2:
		var wing := _mesh(_fly, source.get_node("Wing").mesh, "Wing%d" % i)
		wing.position.y = 0.014
		_wings.append(wing)
	for i in 3:
		var koi := _mesh(model, source.get_node("Koi").mesh, "Koi%d" % i)
		var fan := _mesh(koi, source.get_node("Fan").mesh, "Fan")
		fan.position.z = 0.09
		_fish.append(koi)
		_fans.append(fan)
	source.free()


# Match the vertex displacement in pond.gdshaderinc and its analytical gradient.
func _float_at(x: float, z: float, yaw: float, phase: float, frame: Basis) -> Transform3D:
	var a := 5.0*z + phase*2.0
	var b := 9.0*x - 3.0*z - phase*3.0
	var y := -0.076 + 0.018*sin(a) + 0.009*sin(b)
	var normal := Vector3(-0.081*cos(b), 1, -0.09*cos(a)+0.027*cos(b)).normalized()
	var bank := Basis(Quaternion(Vector3.UP, normal))
	return Transform3D(frame * bank * Basis(Vector3.UP, yaw), frame * Vector3(x, y+0.008, z))


func _pose(m: Vector4, frame: Basis) -> void:
	_surface.set_shader_parameter("pond_basis", frame)
	_surface.set_shader_parameter("motion", m)
	var phase := TAU * m.w
	var pitch := absf(frame.z.y)
	var span := 1.0 / (1.0 + 3.5 * pitch)
	_pad.transform = _float_at(0.055*m.z, 0.23*m.y*span, 1.04 + 0.38*m.x, phase, frame)
	_duck.transform = _float_at(-0.06 + 0.109*m.y, (1.04 + 0.205*m.x)*span,
		0.52 + 0.42*m.z, phase, frame)
	# Three independent patrols. Shorten them when the hull pitches into the water.
	for i in _fish.size():
		var t := phase + 2.1*i
		var size := 0.86 + 0.11*i
		var x := 0.108*cos(t)
		var z := (-0.31 + (i-1)*0.93 + 0.305*sin(t))*span
		var y := -0.233 - 0.035*i + 0.028*sin(2.0*t)
		var direction := Vector3(-0.108*sin(t), 0.056*cos(2.0*t), 0.305*cos(t)*span)
		var turn := Basis.looking_at(direction, Vector3.UP)
		_fish[i].transform = Transform3D(frame * turn.scaled(Vector3.ONE*size), frame * Vector3(x,y,z))
		_fans[i].rotation.y = 0.59*sin(phase*9.0 + i)
	_throat.scale = Vector3.ONE * (1.0 + 0.084*m.z)
	_eyes.scale.y = 0.08 + 0.92*smoothstep(0.0,0.032,minf(absf(m.w-0.22),absf(m.w-0.64)))
	_eyes.position.z = -0.13 + 0.036*(1.0 - _eyes.scale.y)
	_hunt(phase, m.w)


func _hunt(phase: float, t: float) -> void:
	# Both endpoints are in leaf space. The insect rides the tip back to the mouth.
	var target := Vector3(0.355 - 0.048*cos(phase*3.0) + 0.043*cos(phase), 0.275 + 0.037*sin(phase*5.0),
		-0.284 + 0.029*sin(phase*4.0))
	var reach := smoothstep(0.423,0.486,t) * (1.0-smoothstep(0.505,0.576,t))
	var delta := target - _tongue.position
	_tongue.visible = reach > 0.01
	_tongue.basis = Basis.looking_at(delta, Vector3.UP)
	_tongue.scale.z = maxf(0.01, reach * delta.length() / 0.263)
	_fly.position = target if t < 0.5 else _tongue.position + delta*reach
	if t > 0.65:
		_fly.position = target + Vector3(0.12,0.024,0.03) * (1.0-smoothstep(0.70,0.97,t))
	var fade := 1.0 - smoothstep(0.532,0.566,t) + smoothstep(0.73,0.82,t)
	_fly.visible = fade > 0.01
	_fly.scale = Vector3.ONE * maxf(0.01, fade)
	_fly.position.y += 0.033 * reach
	_fly.rotation.y = 2.7 + 0.45*sin(phase*3.0)
	var flap := 0.64 + 0.58*sin(phase*42.0)
	_wings[0].rotation.z = flap
	_wings[1].rotation.z = PI - flap
