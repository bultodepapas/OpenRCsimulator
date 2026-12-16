## UI-25-R3. A timber pit table in Home's render space. Local +X points towards the nose.
extends MeshInstance3D

const Kit := preload("res://scenery/mesh_kit.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const Projected := preload("res://render/projected_shadow.gd")
const Finish := preload("res://ui/home_workbench.gdshader")
# Render X/Z in metres. Keep the Club table in line with the shelters, past the
# last parked model. Kyoto has a narrow verge between the strip and towpath.
const PITS := {
	"club_field": Vector2(56, 17),
	"green_paradise": Vector2(7, 17),
	"kyoto_pontocho": Vector2(-36, -5),
}
const HEIGHT := 0.82
const STEEL := Color("#929997")
const BLACK := Color("#23292d")
const TIMBER := Color(0.82, 0.81, 0.79, 0.8)
var deck_size := Vector2.ZERO
var _finish := ShaderMaterial.new()
var _carrier: MeshInstance3D
var _sun := Vector3.UP
var _light := 0.0
var _shade := MeshInstance3D.new()
var _shade_offset := Vector3.INF


## Six metres around the model, with a longer eastward view beside narrow panels.
static func camera_area(site: String) -> Rect2:
	return Rect2(PITS[site] - Vector2(6, 6), Vector2(36, 12))


func _init() -> void:
	name = "PitTable"
	_finish.shader = Finish
	_finish.set_shader_parameter("timber", load("res://assets/landscape/pilot-station/Wood050_1K-JPG_Color.jpg"))
	_shade.name = "TableShade"
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shade_material := StandardMaterial3D.new()
	shade_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade_material.vertex_color_use_as_albedo = true
	_shade.material_override = shade_material
	add_child(_shade)


func _ready() -> void:
	add_to_group(&"shadow_policy_consumers")


## Use only the committed pose. Prepared neighbours must never move this table.
func place(model: Node3D, pose: Dictionary, yaw: Basis, ground: Vector3) -> void:
	var level: Basis = pose.alignment
	var box: AABB = Transform3D(level, Vector3.ZERO) * (pose.bounds as AABB)
	var center := -box.get_center().z
	var width := 0.88
	# Keep the radio clear of the propeller disc even on a wide scale model.
	var length := maxf(1.88, box.size.z + 0.64)
	var low := INF
	var supports := PackedVector2Array()
	for point: Vector3 in pose.contacts:
		var p := level * point
		width = maxf(width, absf(p.x) * 2.0 + 0.14)
		length = maxf(length, absf(-p.z - center) * 2.0 + 0.16)
		low = minf(low, p.y)
		if supports.size() < 4:
			supports.append(Vector2(-p.z - center, p.x))
	while supports.size() < 4:
		supports.append(Vector2(100, 100))
	_finish.set_shader_parameter("contacts", supports)
	transform = Transform3D(Basis(-yaw.z, Vector3.UP, yaw.x), ground - yaw.z * center)
	model.position = ground + Vector3.UP * (HEIGHT - low)
	var size := Vector2(ceilf(length * 10.0) * 0.1, ceilf(width * 10.0) * 0.1)
	if size != deck_size:
		deck_size = size
		mesh = _build()
		_shade_offset = Vector3.INF
	visible = true


func light(carrier: MeshInstance3D, sun: Vector3, strength: float) -> void:
	_carrier = carrier
	_sun = sun.normalized()
	_light = strength
	apply_shadow_policy()


func apply_shadow_policy() -> void:
	_finish.set_shader_parameter("shadow_strength", 0.0)
	_finish.set_shader_parameter("silhouette", null)
	_shade.visible = visible and _light > 0.0 and ShadowSettings.projected_enabled()
	if _shade.visible:
		var slope := basis.inverse() * _sun / maxf(_sun.y, 0.05)
		var offset := Vector3(-slope.x, 0, -slope.z) * HEIGHT
		if offset != _shade_offset:
			_shade_offset = offset
			_ground_shade(deck_size * 0.5, offset)
		(_shade.material_override as StandardMaterial3D).albedo_color = Color(0, 0, 0, _light * 0.42)
	if not visible or not is_instance_valid(_carrier):
		return
	var projector := _carrier.get_node_or_null("ProjectedShadow") as Projected
	if projector == null or not projector.receiver.visible:
		return
	var plane := projector.receiver
	var direction := Vector3.UP if ShadowSettings.aircraft_cue() == "vertical" else _sun
	var shift := direction * ((position.y + HEIGHT - projector.receiver_height) / maxf(direction.y, 0.05))
	var center := plane.position + shift
	_finish.set_shader_parameter("shadow_center", Vector2(center.x, center.z))
	_finish.set_shader_parameter("shadow_scale", 1.0 / plane.basis.x.x)
	_finish.set_shader_parameter("silhouette", projector.viewport.get_texture())
	_finish.set_shader_parameter("shadow_strength", (_carrier.material_override as StandardMaterial3D).albedo_color.a)


func _build() -> ArrayMesh:
	var k := Kit.new()
	var half := deck_size * 0.5
	var leg_x := half.x - 0.19
	var leg_z := half.y - 0.12
	var count := roundi(deck_size.y / 0.15)
	var pitch := deck_size.y / count
	for i in count:
		var z := (i + 0.5) * pitch - half.y
		var tone := 0.96 - 0.04 * (i * 5 % 3)
		_board(k, half.x, z, pitch * 0.5 - 0.0015, Color(tone, tone, tone, (i % 8 + 0.5) / 8.0))
		for x: float in [-leg_x, leg_x]:
			k.cylinder(0.008, 0.007, 0.0015, 8, Vector3(x, HEIGHT, z), STEEL)
	for x: float in [-leg_x, leg_x]:
		k.box(Vector3(0.087, 0.094, deck_size.y - 0.07), Vector3(x, 0.732, 0), TIMBER, true)
		for z: float in [-leg_z, leg_z]:
			k.block(Vector3(0.086, 0.685, 0.086), Vector3(x, 0, z), TIMBER)
			k.beam(Vector3(x, 0.39, z), Vector3(x * 0.56, 0.72, z), 0.055, TIMBER)
			k.box(Vector3(0.094, 0.032, 0.094), Vector3(x, 0.016, z), BLACK)
		k.box(Vector3(0.055, 0.07, deck_size.y - 0.15), Vector3(x, 0.195, 0), TIMBER, true)
	for z: float in [-leg_z, leg_z]:
		k.box(Vector3(leg_x * 2.0 + 0.18, 0.09, 0.036), Vector3(0, 0.73, z + signf(z) * 0.063), TIMBER, true)
		for x: float in [-leg_x, leg_x]:
			k.xf = Transform3D(Basis(Vector3.RIGHT, signf(z) * PI * 0.5), Vector3(x, 0.73, z + signf(z) * 0.081))
			k.cylinder(0.016, 0.016, 0.002, 10, Vector3.ZERO, STEEL)
			k.cylinder(0.01, 0.01, 0.008, 6, Vector3.ZERO, BLACK)
		k.xf = Transform3D.IDENTITY
	for z: float in [-0.145, 0.0, 0.145]:
		k.box(Vector3(deck_size.x - 0.14, 0.032, 0.14), Vector3(0, 0.246, z), TIMBER, true)
	_case(k)
	k.xf = Transform3D(Basis(Vector3.UP, -0.24), Vector3(half.x - 0.18, HEIGHT, -half.y + 0.17))
	_radio(k)
	return k.to_mesh(_finish)


## Three millimetre eased edges catch the sun between separate planks.
static func _board(k: Kit, x: float, z: float, w: float, color: Color) -> void:
	var ring := PackedVector3Array([
		Vector3(x, HEIGHT - 0.041, z - w), Vector3(x, HEIGHT - 0.041, z + w),
		Vector3(x, HEIGHT - 0.003, z + w), Vector3(x, HEIGHT, z + w - 0.003),
		Vector3(x, HEIGHT, z - w + 0.003), Vector3(x, HEIGHT - 0.003, z - w)])
	var offset := Vector3.LEFT * (2.0 * x)
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		k.quad(a, b, b + offset, a + offset, color)
	ring.reverse()
	k.poly(ring, color.darkened(0.16))
	ring.reverse()
	for i in ring.size():
		ring[i] += offset
	k.poly(ring, color.darkened(0.16))


static func _case(k: Kit) -> void:
	k.xf = Transform3D(Basis.IDENTITY, Vector3(-0.28, 0.262, 0))
	k.block(Vector3(0.46, 0.178, 0.28), Vector3.ZERO, BLACK)
	k.block(Vector3(0.47, 0.04, 0.29), Vector3(0, 0.178, 0), Color("#9a4328"))
	for side: float in [-1.0, 1.0]:
		for x: float in [-0.14, 0.14]:
			k.box(Vector3(0.036, 0.058, 0.012), Vector3(x, 0.169, side * 0.144), STEEL)
		k.beam(Vector3(side * 0.08, 0.218, 0), Vector3(side * 0.08, 0.26, 0), 0.018, BLACK)
	k.beam(Vector3(-0.089, 0.26, 0), Vector3(0.089, 0.26, 0), 0.018, BLACK)


static func _radio(k: Kit) -> void:
	k.block(Vector3(0.18, 0.044, 0.154), Vector3.ZERO, BLACK)
	k.block(Vector3(0.178, 0.006, 0.15), Vector3.UP * 0.044, Color("#747d81"))
	k.box(Vector3(0.098, 0.004, 0.037), Vector3(0, 0.051, 0.045), BLACK)
	k.box(Vector3(0.089, 0.002, 0.03), Vector3(0, 0.053, 0.045), Color("#42606a"))
	for side: float in [-1.0, 1.0]:
		k.box(Vector3(0.021, 0.049, 0.14), Vector3(side * 0.095, 0.025, 0.009), BLACK)
		k.box(Vector3(0.018, 0.004, 0.075), Vector3(side * 0.095, 0.05, -0.02), Color("#b74523"))
		var pivot := Vector3(side * 0.054, 0.05, -0.013)
		k.cylinder(0.031, 0.03, 0.004, 16, pivot, STEEL)
		k.cylinder(0.027, 0.027, 0.005, 16, pivot, BLACK)
		k.cylinder(0.003, 0.003, 0.032, 8, pivot, STEEL)
		k.cylinder(0.006, 0.005, 0.009, 8, pivot + Vector3.UP * 0.03, Color("#b74523"))
		k.beam(Vector3(side * 0.078, 0.046, -0.06), Vector3(side * 0.08, 0.07, -0.066), 0.004, STEEL)
		k.beam(Vector3(side * 0.06, 0.024, -0.08), Vector3(side * 0.06, 0.024, -0.112), 0.008, STEEL)
	k.beam(Vector3(-0.064, 0.024, -0.112), Vector3(0.064, 0.024, -0.112), 0.008, STEEL)


## One feathered projection of the deck, shelf and leg posts, rebuilt only as the light or size changes.
func _ground_shade(half: Vector2, offset: Vector3) -> void:
	var k := Kit.new()
	_shade.position.y = 0.009
	_patch(k, offset, half)
	_patch(k, offset * (0.26 / HEIGHT), Vector2(half.x - 0.07, 0.215))
	for x: float in [0.19 - half.x, half.x - 0.19]:
		for z: float in [0.12 - half.y, half.y - 0.12]:
			k.xf = Transform3D(Basis(Vector3.UP, atan2(-offset.z, offset.x)), Vector3(x, 0, z))
			_patch(k, Vector3.RIGHT * offset.length() * 0.5, Vector2(offset.length() * 0.5 + 0.045, 0.046))
	_shade.mesh = k.to_mesh(null)


static func _patch(k: Kit, center: Vector3, half: Vector2) -> void:
	var inner := PackedVector3Array()
	for corner in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
		inner.append(Vector3(corner.x * half.x, 0, corner.y * half.y))
	var saved := k.xf
	k.xf = saved.translated_local(center)
	k.poly(inner, Color.WHITE)
	for i in 4:
		var a := inner[i]
		var b := inner[(i + 1) % 4]
		k.quad(a, a + a.sign() * 0.033, b + b.sign() * 0.033, b, Color.WHITE)
		for j in [1, 2, 5]:
			k.cols[k.cols.size() - 6 + j] = Color(1, 1, 1, 0)
	k.xf = saved
