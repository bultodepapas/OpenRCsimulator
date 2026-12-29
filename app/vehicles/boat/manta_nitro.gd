## A short expansion pipe and its world-space exhaust hang from the outboard.
## Home builds only the pipe. The ride samples engine speed independently of
## the clutch and propeller, so an idling engine still sounds and smokes.
extends MeshInstance3D

const SMOKE := "res://assets/crash/smoke.png"
const PUFF_COUNT := 18
const LIFE_S := 0.45
const OUTLET := Vector3(0.0, 0.0, 0.037)

static var _pipe: ArrayMesh
var _exhaust: MultiMeshInstance3D
var _birth := PackedFloat64Array()
var _origins: Array[Transform3D] = []
var _power := PackedFloat32Array()
var _next := 0
var _last_birth := -1.0
var _last_time := -1.0


func _init() -> void:
	name = "NitroPipe"
	position = Vector3(0.0, 0.050, 0.063)
	if _pipe == null:
		_pipe = _make_pipe()
	mesh = _pipe


## Radius and distance aft from the flange, in mm. The last two steps
## turn inward to make a dark, recessed outlet rather than a solid cap.
static func _make_pipe() -> ArrayMesh:
	var profile := [Vector2(8, 0), Vector2(12, 7), Vector2(12, 21), Vector2(5, 28),
			Vector2(5, 37), Vector2(3.7, 37), Vector2(3.7, 29), Vector2(0, 29)]
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.metallic = 0.82
	metal.roughness = 0.29
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(metal)
	for j in range(profile.size() - 1):
		var a: Vector2 = profile[j]
		var b: Vector2 = profile[j + 1]
		var colour := Color("e6aa6a") if j == 1 else Color("adb5ca")
		if j >= 5:
			colour = Color("191523")
		var normal := Vector2(b.y - a.y, a.x - b.x).normalized()
		# The last ring closes at the centre. Add just the first triangle.
		var corners := [0, 2, 1] if b.x == 0.0 else [0, 2, 1, 1, 2, 3]
		for i in 20:
			for corner: int in corners:
				var point := a if corner < 2 else b
				var radial := Vector2.from_angle(TAU * (i + corner % 2) / 20.0)
				surface.set_normal(Vector3(radial.x * normal.x, radial.y * normal.x, normal.y))
				surface.set_color(colour)
				surface.add_vertex(Vector3(radial.x * point.x, radial.y * point.x, point.y) * 0.001)
	surface.index()
	return surface.commit()


func _create_exhaust() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = load(SMOKE)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var quad := QuadMesh.new()
	quad.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = quad
	batch.instance_count = PUFF_COUNT
	batch.visible_instance_count = 0
	_exhaust = MultiMeshInstance3D.new()
	_exhaust.top_level = true
	_exhaust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exhaust.name = "NitroExhaust"
	_exhaust.multimesh = batch
	add_child(_exhaust)
	_exhaust.global_transform = Transform3D.IDENTITY
	_birth.resize(PUFF_COUNT)
	_origins.resize(PUFF_COUNT)
	_power.resize(PUFF_COUNT)


func reset() -> void:
	_last_time = -1.0
	_last_birth = -1.0
	_next = 0
	if _exhaust != null:
		_exhaust.multimesh.visible_instance_count = 0


## A bounded ring of billboards follows simulation time, including slow
## replay and pauses. Each puff retains the outlet pose at its birth.
func present(time_s: float, power: float) -> void:
	if _last_time == time_s:
		return
	_last_time = time_s
	if power <= 0.0 and _exhaust == null:
		return
	if _exhaust == null:
		_create_exhaust()
	var batch := _exhaust.multimesh
	if power > 0.0 and time_s - _last_birth >= LIFE_S / PUFF_COUNT:
		_birth[_next] = time_s
		_origins[_next] = global_transform.translated_local(OUTLET)
		_power[_next] = power
		_last_birth = time_s
		_next = (_next + 1) % PUFF_COUNT
		batch.visible_instance_count = mini(PUFF_COUNT, batch.visible_instance_count + 1)
	elif time_s - _last_birth >= LIFE_S:
		reset()
		return
	for i in batch.visible_instance_count:
		var t := time_s - _birth[i]
		var fraction := clampf(t / LIFE_S, 0.0, 1.0)
		var origin := _origins[i]
		var source := _power[i]
		var position_m := origin.origin + origin.basis.z * (0.18 + 0.78 * source) * t
		position_m.y += 0.16 * t + 0.4 * t * t
		var size := 0.022 + (0.16 + 0.13 * source) * fraction
		var alpha := (0.19 + 0.20 * source) * (1.0 - fraction)
		batch.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), position_m))
		batch.set_instance_color(i, Color(0.79, 0.86, 0.96, alpha))
