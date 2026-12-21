## Two instanced batches share a deterministic flight path and one paint clock.
extends RefCounted

const WINGS := preload("res://assets/vehicle-paints/rc-blimp-5m/flutter_wings.gdshader")
const GLOW := preload("res://assets/vehicle-paints/rc-blimp-5m/flutter_glow.gdshader")
const WING_STEPS := {"low": 16, "medium": 20, "high": 28}
var _wings := ShaderMaterial.new()
var _glow := ShaderMaterial.new()


func _init(model: Node3D, tier: String) -> void:
	_wings.shader = WINGS
	_glow.shader = GLOW
	_glow.render_priority = 2
	var count := 44 if tier == "low" else 68
	var wings := _batch(model, "Butterflies", _butterfly(WING_STEPS[tier]), _wings, count)
	var glow := _batch(model, "Aureoles", QuadMesh.new(), _glow, count)
	# Medium keeps High's exact flight paths. Each halo follows one wing
	# instance, so generate its station, phase, hue and size just once.
	var rng := RandomNumberGenerator.new()
	rng.seed = 48153
	for i in count:
		var seed := Color((i+0.5)/count, fposmod(i*0.381966 + rng.randf_range(-0.12,0.12),1.0),
			fposmod(0.52+i*0.271828,1.0), rng.randf())
		wings.set_instance_custom_data(i, seed)
		glow.set_instance_custom_data(i, seed)


func _batch(model: Node3D, label: String, mesh: Mesh, material: ShaderMaterial, count: int) -> MultiMesh:
	var swarm := MultiMesh.new()
	swarm.transform_format = MultiMesh.TRANSFORM_3D
	swarm.use_custom_data = true
	swarm.mesh = mesh
	swarm.instance_count = count
	swarm.custom_aabb = AABB(Vector3(-0.55,-0.55,-2.48), Vector3(1.1,1.1,4.96))
	for i in count:
		swarm.set_instance_transform(i, Transform3D.IDENTITY)
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = swarm
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(batch)
	return swarm


# An intermediate ring lets the tips flex independently of the wing roots.
# UV encodes angle times radius so the vein pattern stays continuous.
# Every segment count samples the narrow swallowtail at u = 0.25.
func _butterfly(steps: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for side: float in [-1.0,1.0]:
		for lobe: int in 2:
			st.set_uv(Vector2.ZERO)
			st.add_vertex(Vector3.ZERO)
			for j in steps + 1:
				var u := float(j)/steps
				var angle := lerpf(0.01,1.38,u) if lobe == 0 else lerpf(-1.32,0.01,u)
				var span := 0.39 + (0.83 if lobe == 0 else 0.46)*pow(sin(PI*u),0.65)
				span *= 1.0 - 0.043*cos(14.0*PI*u)
				if lobe == 1:
					span += 0.42 * exp(-380.0 * pow(u - 0.25, 2.0))
				var tip := Vector3(0,sin(angle),side*cos(angle))*span
				for radius: float in [0.56,1.0]:
					st.set_uv(Vector2(u,1)*radius)
					st.add_vertex(tip*radius)
				if j > 0:
					var inner := base + 2*j - 1
					for index: int in [base,inner,inner+2, inner,inner+1,inner+2, inner+2,inner+1,inner+3]:
						st.add_index(index)
			base += 1 + 2*(steps + 1)
		# Tapered body and paired feelers.
		st.set_uv(Vector2(-1,0))
		for point: Vector2 in [Vector2(0,-0.58),Vector2(0.063,0.12),Vector2(0,0.44),
				Vector2(0,0.34),Vector2(0.037,0.34),Vector2(0.2,0.62)]:
			st.add_vertex(Vector3(-0.012,point.y,side*point.x))
			st.add_index(base)
			base += 1
	return st.commit()


func update(glass: ShaderMaterial, _tick: int, _driver: RefCounted) -> void:
	var phase: Vector4 = glass.get_shader_parameter("motion")
	_wings.set_shader_parameter("motion", phase)
	_glow.set_shader_parameter("motion", phase)
