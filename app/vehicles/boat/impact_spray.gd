## RCB-07. One seekable splash at the accepted contact, independent of the hull.
extends Node3D

const SPRAY := preload("res://vehicles/boat/impact_spray.gdshader")
const WATER_DETAIL := "res://assets/vehicles/boat/water_detail.png"
const LIFETIME_S := 1.2

var _batch: MultiMesh
var _material: ShaderMaterial
var _launch_y := 0.0
var _strength := 0.0


func configure(point: Vector3, normal: Vector3, speed: float, low: bool, buoy: bool) -> void:
	if _batch == null:
		_build()
	var back := Vector3(normal.x, 0.0, normal.z)
	if back.length_squared() < 0.000001:
		back = Vector3.BACK
	# Local +Z faces open water. A moving float absorbs part of the impulse.
	top_level = true
	transform = Transform3D(Basis.looking_at(-back.normalized()), point)
	_launch_y = point.y
	_strength = clampf(speed / 8.0, 0.0, 1.0) * (0.84 if buoy else 1.0)
	var sheets := 5 if low else 12
	var drops := roundi((16 if low else 80) * _strength)
	_batch.visible_instance_count = 1 + sheets + drops
	_material.set_shader_parameter("sheets", sheets)
	_material.set_shader_parameter("strength", _strength)
	_material.set_shader_parameter("buoy", buoy)
	present(0.0)


func present(age: float, water_y: float = NAN) -> void:
	visible = age >= 0.0 and age < LIFETIME_S and _strength > 0.0
	if visible:
		# The surface moves under the spray. Droplets keep their launch height.
		var offset := water_y - _launch_y if is_finite(water_y) else 0.0
		_material.set_shader_parameter("phase", Vector2(age, offset))


func _build() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_material = ShaderMaterial.new()
	_material.shader = SPRAY
	_material.render_priority = 5
	_material.set_shader_parameter("froth", load(WATER_DETAIL))
	_batch = MultiMesh.new()
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.mesh = QuadMesh.new()
	_batch.instance_count = 1 + 12 + 80
	for i in _batch.instance_count:
		_batch.set_instance_transform(i, Transform3D.IDENTITY)
	var spray := MultiMeshInstance3D.new()
	spray.multimesh = _batch
	spray.material_override = _material
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.extra_cull_margin = 1.5
	add_child(spray)
