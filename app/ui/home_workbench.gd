## UI-25-R3. A timber pit table in Home's render space. Local +X points towards the nose.
extends MeshInstance3D

const Shelf := preload("res://ui/home_shelf.gd")
const Kit := preload("res://scenery/mesh_kit.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const Projected := preload("res://render/projected_shadow.gd")
const CoreMap := preload("res://render/shadow_core_field.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const Finish := preload("res://ui/home_workbench.gdshader")
const Lamps := preload("res://render/lighting/lamp_table.gd")
const Dusk := preload("res://render/lighting/dusk.gd")
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const Exposure := preload("res://render/world/exposure.gd")
# Render X/Z in metres. Keep the Club table in line with the shelters, past the
# last parked model. Kyoto has a narrow verge between the strip and towpath.
const PITS := {
	"club_field": Vector2(56, 17),
	"green_paradise": Vector2(7, 17),
	"kyoto_pontocho": Vector2(-36, -5),
}
const HEIGHT := 0.82
const STEEL := Color("#afb6b9", 0.9)
# The wrench and driver have a brushed finish. Keep polished screw heads
# and the baked shelf hardware in their original vertex-alpha range.
const TOOL_STEEL := Color("#afb6b9", 0.84)
const BLACK := Color("#23292d")
var _shelf: Shelf
var _bolt_mesh := Kit.new()
var _screw_mesh := Kit.new()
var _previous_size := Vector2.ZERO
var _previous_mesh: Mesh
var _blades := 0
var deck_size := Vector2.ZERO
var _finish := ShaderMaterial.new()
var _carrier: MeshInstance3D
var _sun := Vector3.UP
var _light := 0.0
var _shade := MeshInstance3D.new()
var _shade_offset := Vector3.INF
var _core: CoreMap
var _mapped_mesh: Mesh
var _mapped_basis: Basis
var _traced := false
var _shade_wanted := false
var _lantern: Node3D
var _work_light: OmniLight3D
var _task_light: SpotLight3D
var _rim_light: SpotLight3D
var _diffuser: StandardMaterial3D
var _work_gain := 0.0
var _lamps_lit := false


## Six metres around the model, with a longer eastward view beside narrow panels.
static func camera_area(site: String) -> Rect2:
	return Rect2(PITS[site] - Vector2(6, 6), Vector2(36, 12))


func _init(site: String) -> void:
	_shelf = load(Shelf.PATH)
	_make_bolt(_bolt_mesh)
	_make_screw(_screw_mesh)
	if site != "kyoto_pontocho":
		_blades = 64 if SceneDetail.level() == "low" else 112
	name = "PitTable"
	_finish.shader = Finish
	_finish.set_shader_parameter("timber", load("res://assets/landscape/pilot-station/Wood050_1K-JPG_Color.jpg"))
	# One caster for boards and hardware. Wood050's linear mean, converted to sRGB
	# and tinted by the mean board cut (0.9355), avoids reading the atlas back.
	_finish.set_meta(&"openrc_rt_albedo", Color("#c79876"))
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
	if is_instance_valid(_carrier):
		# A retained Home can re-enter after a different settings draft.
		_carrier.get_meta("shadow_cue_policy").apply_shadow_policy()
		apply_shadow_policy()


func _exit_tree() -> void:
	if _core != null:
		_core.queue_free()
		_core = null
		_mapped_mesh = null
	request_ready()


## Use only the committed pose. Prepared neighbours must never move this table.
func place(model: Node3D, pose: Dictionary, yaw: Basis, ground: Vector3) -> void:
	var level: Basis = pose.alignment
	var box: AABB = Transform3D(level, Vector3.ZERO) * (pose.bounds as AABB)
	var center := -box.get_center().z
	var width := 0.88
	# Keep the hand tools clear of the propeller disc even on a wide scale model.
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
	_finish.set_shader_parameter("engine_x", box.size.z * 0.5 - 0.10)
	transform = Transform3D(Basis(-yaw.z, Vector3.UP, yaw.x), ground - yaw.z * center)
	model.position = ground + Vector3.UP * (HEIGHT - low)
	var size := Vector2(ceilf(length * 10.0) * 0.1, ceilf(width * 10.0) * 0.1)
	if size != deck_size:
		# Keep one alternate size for A/B comparisons. The material, grass tier
		# and shelf belong to this one Home scene, independent of the model cache.
		var reuse := _previous_mesh if size == _previous_size else null
		_previous_size = deck_size
		_previous_mesh = mesh
		deck_size = size
		_finish.set_shader_parameter("half_deck", deck_size * 0.5)
		mesh = reuse if reuse != null else _build()
		_shade_offset = Vector3.INF
	visible = true


func light(carrier: MeshInstance3D, sun: Vector3, strength: float) -> void:
	_carrier = carrier
	_sun = sun.normalized()
	_light = strength
	apply_shadow_policy()


## After dark the table has its own light in every renderer, or the player picks an airplane without seeing it. Low
## detail keeps the one overhead lamp. Call it again when the hour or the exposure changes.
func light_table(options: Dictionary, sun_elevation_deg: float) -> void:
	_prepare_lamps(options, sun_elevation_deg)
	_lamps_lit = _work_gain > 0.0
	_show_lamps()


func _show_lamps() -> void:
	if _lantern != null:
		_lantern.visible = (_traced or _lamps_lit) and _work_gain > 0.0


func prepare_tracing(options: Dictionary, sun_elevation_deg: float) -> void:
	if _finish.get_shader_parameter("grain_normal") == null:
		_finish.set_shader_parameter("grain_normal", load("res://assets/landscape/pilot-station/Wood050_1K-JPG_NormalGL.jpg"))
	_prepare_lamps(options, sun_elevation_deg)


func _prepare_lamps(options: Dictionary, sun_elevation_deg: float) -> void:
	_work_gain = 0.0
	if _rim_light != null:
		_rim_light.hide()
	if options.field_lighting == "off" or options.field_activation == "off":
		return
	_work_gain = 1.0 if options.field_activation == "on" else Dusk.share("field", sun_elevation_deg)
	if _work_gain <= 0.0:
		return
	if _lantern == null:
		_build_lantern()
	# The nose margin keeps the lantern beyond the propeller. Offset it from the
	# centreline so both tyres remain visible in the opening view, even on a wide deck.
	_lantern.position = Vector3(deck_size.x * 0.5 - 0.12, HEIGHT, 0.25)
	_work_light.omni_range = clampf(deck_size.x * 1.5, 2.6, 5.5)
	var bulb := Lamps.Lamp.new()
	bulb.id = "home_work_light"
	bulb.pool_m = 0.25
	bulb.apply_falloff(_work_light)
	# Estimated 1000 lm portable lantern, spread over a sphere.
	_work_light.visible = ScenePolicy.admits_detail(3)
	_work_light.light_energy = _work_gain * bulb.energy_of(80.0, Exposure.last)
	_diffuser.emission_energy_multiplier = 1.3 * _work_gain / maxf(Exposure.last, 0.001)
	# Cross the two beams over the deck, independent of camera rotation.
	# The high lamp reaches the far wheel. The low one lights the lettering
	# below a high wing. Keep it beyond the side rail for every deck length.
	var long_deck := smoothstep(2.0, 3.3, deck_size.x)
	var night := 1.0 - smoothstep(-12.0, -6.0, sun_elevation_deg) if ScenePolicy.admits_detail(4) else 0.0
	var key := Vector3(1.16, 1.95, -0.8).lerp(Vector3(1.85, 1.85, -0.52), long_deck)
	var overhead := Vector3(1.85, 1.65, 1.25).lerp(key, night)
	var aim := Vector3.UP * (HEIGHT + 0.18)
	var batten := Lamps.lamp("club_work_light")
	batten.apply_falloff(_task_light)
	# Compensate for the closer lamp on short decks without changing the
	# fill or the original blue-hour and lower-detail overhead lighting.
	var power := _work_gain * batten.energy(Exposure.last)
	var key_gain := lerpf(0.81, 1.03, long_deck)
	_task_light.light_energy = power * lerpf(1.0, key_gain, night)
	_task_light.position = overhead + Vector3.UP * HEIGHT - _lantern.position
	_task_light.basis = Basis.looking_at(aim - (_lantern.position + _task_light.position), Vector3.UP)
	# Fade in cool light between civil and nautical twilight.
	if night <= 0.0:
		return
	if _rim_light == null:
		_rim_light = SpotLight3D.new()
		_rim_light.name = "WorkLightRim"
		_rim_light.spot_angle = 36.0
		_rim_light.spot_range = 4.5
		_rim_light.light_size = 0.09
		_rim_light.light_color = Color("#e6edff")
		batten.apply_falloff(_rim_light)
		ScenePolicy.bind_fixture(_rim_light, "home/rim")
		_lantern.add_child(_rim_light)
	var source := Vector3(-0.45, HEIGHT + 0.19, 1.67).lerp(Vector3(-1.0, HEIGHT + 0.24, 1.8), long_deck)
	_rim_light.position = source - _lantern.position
	_rim_light.basis = Basis.looking_at(aim - source, Vector3.UP)
	_rim_light.light_energy = power * lerpf(0.25, 0.34, long_deck) * night
	_rim_light.show()


## Turned parts share smooth sides and a flat cap. Socket flats stay faceted.
static func _turned(kit: Kit, bottom: float, top: float, height: float, sides: int, y: float, color: Color) -> void:
	kit.cylinder(bottom, top, height, sides, Vector3.UP * y, color, true, null, false, true)


func _build_lantern() -> void:
	_lantern = Node3D.new()
	_lantern.name = "PitLantern"
	_lantern.hide()
	add_child(_lantern)
	var kit := Kit.new()
	var amber := Color("#ec991f")
	_turned(kit, 0.043, 0.04, 0.02, 40, 0.0, BLACK)
	_turned(kit, 0.04, 0.032, 0.022, 40, 0.02, amber)
	_turned(kit, 0.035, 0.034, 0.008, 40, 0.042, BLACK)
	_turned(kit, 0.036, 0.032, 0.015, 40, 0.14, BLACK)
	_turned(kit, 0.032, 0.027, 0.005, 40, 0.155, amber)
	for side in [-1.0, 1.0]:
		kit.box(Vector3(0.005, 0.1, 0.009), Vector3(side * 0.032, 0.095, 0.0), BLACK)
	var housing := MeshInstance3D.new()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.48
	housing.mesh = kit.to_mesh(paint)
	housing.cast_shadow = SHADOW_CASTING_SETTING_OFF
	_lantern.add_child(housing)
	var globe := MeshInstance3D.new()
	var glass := CylinderMesh.new()
	glass.top_radius = 0.029
	glass.bottom_radius = 0.029
	glass.height = 0.09
	globe.position.y = 0.095
	globe.mesh = glass
	globe.cast_shadow = SHADOW_CASTING_SETTING_OFF
	_diffuser = StandardMaterial3D.new()
	_diffuser.emission_enabled = true
	_diffuser.emission = Color("#ffdaaa")
	# The caps shade the ends of the diffuser. CylinderMesh uses the upper
	# half of its UVs for the wall. Leave the bulb's light output unchanged.
	var profile := GradientTexture2D.new()
	profile.width = 2
	profile.height = 64
	profile.fill_to = Vector2(0.0, 0.5)
	profile.gradient = Gradient.new()
	profile.gradient.offsets = PackedFloat32Array([0.0, 0.12, 0.5, 0.88, 1.0])
	var end := Color(0.58, 0.52, 0.46)
	var inner := Color(0.94, 0.91, 0.88)
	profile.gradient.colors = PackedColorArray([end, inner, Color.WHITE, inner, end])
	_diffuser.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_diffuser.emission_texture = profile
	globe.material_override = _diffuser
	_lantern.add_child(globe)
	_work_light = OmniLight3D.new()
	_work_light.name = "WorkLight"
	_work_light.position = globe.position
	_work_light.light_color = _diffuser.emission
	_work_light.light_size = 0.028
	ScenePolicy.bind_fixture(_work_light, "home/workbench")
	_lantern.add_child(_work_light)
	_task_light = SpotLight3D.new()
	_task_light.name = "WorkLightOverhead"
	_task_light.spot_angle = 42.0
	_task_light.spot_range = 6.0
	_task_light.light_size = 0.12
	_task_light.light_color = Color("#fff2dd")
	ScenePolicy.bind_fixture(_task_light, "home/overhead")
	_lantern.add_child(_task_light)


func set_traced(active: bool) -> void:
	if active == _traced:
		return
	_traced = active
	# Mutating the material here invalidates its RT instance on the next draw.
	set_instance_shader_parameter("traced", active)
	_shade.visible = _shade_wanted and not active
	_show_lamps()


func apply_shadow_policy() -> void:
	_finish.set_shader_parameter("shadow_strength", 0.0)
	_finish.set_shader_parameter("silhouette", null)
	# Vertical remains a separate height cue on the deck, even with a depth table.
	var depth := _update_map()
	_shade_wanted = not depth and visible and _light > 0.0 and ShadowSettings.projected_enabled()
	_shade.visible = _shade_wanted and not _traced
	if _shade_wanted:
		var slope := basis.inverse() * _sun / maxf(_sun.y, 0.05)
		var offset := Vector3(-slope.x, 0, -slope.z) * HEIGHT
		if offset != _shade_offset:
			_shade_offset = offset
			_ground_shade(deck_size * 0.5, offset)
		(_shade.material_override as StandardMaterial3D).albedo_color = Color(0, 0, 0, _light * 0.42)
	if not visible or not is_instance_valid(_carrier):
		return
	var projector := _carrier.get_node_or_null("ProjectedShadow") as Projected
	if projector == null or projector.shadow_core != null or not projector.receiver.visible:
		return
	var plane := projector.receiver
	var direction := Vector3.UP if ShadowSettings.aircraft_cue() == "vertical" else _sun
	var shift := direction * ((position.y + HEIGHT - projector.projection_height()) / maxf(direction.y, 0.05))
	var center := plane.position + shift
	_finish.set_shader_parameter("shadow_center", Vector2(center.x, center.z))
	_finish.set_shader_parameter("shadow_scale", 1.0 / plane.basis.x.x)
	_finish.set_shader_parameter("silhouette", projector.viewport.get_texture())
	_finish.set_shader_parameter("shadow_strength", (_carrier.material_override as StandardMaterial3D).albedo_color.a)


func _update_map() -> bool:
	if visible and _light > 0.0 and is_instance_valid(_carrier) and ShadowSettings.shadow_core_enabled():
		var options := ShadowSettings.core_profile()
		if _core != null and (mesh != _mapped_mesh or global_basis != _mapped_basis or _core.profile.player != options.player):
			_release_map()
		if _core == null:
			_core = CoreMap.new()
			add_child(_core)
			_core.setup_prop(self, _carrier, options)
			_mapped_mesh = mesh
			_mapped_basis = global_basis
		_core.profile = options
		if _core.update(_sun, _light * 0.42):
			return true
	_release_map()
	return false


func _release_map() -> void:
	if _core != null:
		remove_child(_core) # Relinquish the shared receiver before installing another map.
		_core.queue_free()
		_core = null
		_mapped_mesh = null


func _build() -> ArrayMesh:
	var k := Kit.new()
	var half := deck_size * 0.5
	var leg_x := half.x - 0.19
	var leg_z := half.y - 0.12
	var stretcher := leg_x + 0.062
	# The centre plank supports the nosewheel clear of the drainage gaps.
	var count := 2 * roundi((deck_size.y / 0.14 - 1.0) * 0.5) + 1
	var pitch := deck_size.y / count
	for i in count:
		var z := (i + 0.5) * pitch - half.y
		# Leave a drainage gap. Tiny end offsets break the perfectly flush saw cut.
		var length := deck_size.x - 0.001 * (i * 3 % 4)
		_timber(k, Vector3(0, HEIGHT - 0.0205, z), Vector3(length, 0.041, pitch - 0.003), 0, i)
		for x: float in [-stretcher, 0.0, stretcher]:
			for side: float in [-1.0, 1.0]:
				_screw(k, Vector3(x, HEIGHT, z + side * pitch * 0.28))
	# End bearers butt against the posts. The apron runs outside both.
	for side: float in [-1.0, 1.0]:
		var z := side * (leg_z + 0.062)
		_timber(k, Vector3(0, 0.732, z), Vector3(stretcher * 2 + 0.038, 0.094, 0.038), 0, 3)
		for x: float in [-leg_x, leg_x]:
			for d: float in [-1.0, 1.0]:
				_bolt(k, Vector3(x + d * 0.018, 0.732 + d * 0.02, z + side * 0.019), Vector3.BACK * side)
	for x: float in [-stretcher, 0.0, stretcher]:
		_timber(k, Vector3(x, 0.732, 0), Vector3(leg_z * 2 + 0.086, 0.094, 0.038), 2, 4)
	for side: float in [-1.0, 1.0]:
		var x := side * leg_x
		# Cleats sit against the inside of the leg, directly below the shelf screws.
		_timber(k, Vector3(x - side * 0.062, 0.195, 0), Vector3(leg_z * 2 + 0.086, 0.07, 0.038), 2, 6)
		for z: float in [-leg_z, leg_z]:
			_timber(k, Vector3(x, 0.4015, z), Vector3(0.755, 0.086, 0.086), 1, 2 if z < 0 else 5)
			_brace(k, x, z)
			# A screw at the foot of the diagonal and one through the apron at its top.
			var outward := Vector3.BACK * signf(z)
			var offset := Vector3(x - side * 0.043, 0.779, z)
			_screw(k, offset + Vector3(-side * 0.034, -0.315, 0) + outward * 0.027, outward)
			_screw(k, offset + Vector3(-side * 0.304, -0.045, 0) + outward * 0.081, outward)
			k.box(Vector3(0.094, 0.024, 0.094), Vector3(x, 0.012, z), BLACK)
			k.box(Vector3(0.096, 0.006, 0.096), Vector3(x, 0.024, z), Color("#484b46"))
			_bolt(k, Vector3(x + side * 0.081, 0.732, z), Vector3.RIGHT * side)
			_bolt(k, Vector3(x + side * 0.043, 0.195, z), Vector3.RIGHT * side)
			_tufts(k, x, z)
	for i in 3:
		var z := (i - 1) * 0.145
		_timber(k, Vector3(0, 0.246, z), Vector3(deck_size.x - 0.14, 0.032, 0.14), 0, i + 4)
		for side: float in [-1.0, 1.0]:
			_screw(k, Vector3(side * (leg_x - 0.062), 0.262, z))
	k.append_arrays(_shelf.positions, _shelf.normals, _shelf.colors,
		Transform3D(Basis.IDENTITY, Vector3.UP * 0.262))
	_tools(k, Vector3(half.x - 0.162, HEIGHT, -half.y + 0.17))
	return k.to_mesh(_finish)


## Alpha carries the grain axis and source cut through MeshKit. Slots 5–7 are end grain.
static func _wood(axis: int, cut: int) -> Color:
	var t := 0.97 - 0.023 * (cut * 5 % 4)
	return Color(t, t, t, (axis * 8 + cut % 8 + 0.5) / 96.0)


## Stock dimensions follow the grain. Ease all twelve edges, including the exposed ends.
static func _timber(k: Kit, center: Vector3, stock: Vector3, axis: int, cut: int) -> void:
	var rot := Basis.IDENTITY
	if axis == 1:
		rot = Basis(Vector3.BACK, PI * 0.5)
	elif axis == 2:
		rot = Basis(Vector3.UP, -PI * 0.5)
	k.xf = Transform3D(rot, center)
	var half := stock * 0.5
	var wood := _wood(axis, cut)
	var bevel := 0.0025
	var previous := PackedVector3Array()
	for j in 4:
		var cap := j == 0 or j == 3
		var x := (half.x if cap else half.x - bevel) * (1 if j < 2 else -1)
		var h := half.y - (bevel if cap else 0.0)
		var w := half.z - (bevel if cap else 0.0)
		var b := 0.001 if cap else bevel
		var ring := PackedVector3Array([
			Vector3(x, -h, -w+b), Vector3(x, -h, w-b), Vector3(x, -h+b, w), Vector3(x, h-b, w),
			Vector3(x, h, w-b), Vector3(x, h, -w+b), Vector3(x, h-b, -w), Vector3(x, -h+b, -w)])
		if j > 0:
			for i in 8:
				var next := (i + 1) % 8
				var face := wood if j == 2 and i % 2 == 0 else wood.lightened(0.42)
				k.quad(previous[i], previous[next], ring[next], ring[i], face)
		if cap:
			var end := ring.duplicate()
			if j == 0: end.reverse()
			k.poly(end, _wood(axis + 5, cut).darkened(0.13))
		previous = ring
	k.xf = Transform3D.IDENTITY


## A mitred knee lands flat against the inner post face and the underside of the deck.
static func _brace(k: Kit, x: float, z: float) -> void:
	var side := signf(x)
	k.xf = Transform3D(Basis.IDENTITY.scaled(Vector3(side, 1, 1)), Vector3(x - side * 0.043, 0.779, z))
	var wood := _wood(4 if side > 0 else 3, 3)
	var face := PackedVector3Array([Vector3(-0.393, 0, 0.027), Vector3(0, -0.393, 0.027),
		Vector3(0, -0.305, 0.027), Vector3(-0.305, 0, 0.027)])
	var back := Vector3.FORWARD * 0.054
	k.poly(face, wood)
	for i in 4:
		var a := face[i]
		var b := face[(i + 1) % 4]
		k.quad(a, a + back, b + back, b, wood)
	face.reverse()
	k.poly(Transform3D(Basis.IDENTITY, back) * face, wood)
	k.xf = Transform3D.IDENTITY


func _bolt(k: Kit, base: Vector3, axis: Vector3) -> void:
	k.append_arrays(_bolt_mesh.verts, _bolt_mesh.norms, _bolt_mesh.cols,
		Transform3D(Basis(Quaternion(Vector3.UP, axis)), base))


static func _make_bolt(k: Kit) -> void:
	k.cylinder(0.016, 0.015, 0.0025, 12, Vector3.ZERO, STEEL)
	k.cylinder(0.009, 0.008, 0.007, 6, Vector3.UP * 0.0025, Color("#747f86", 0.90))
	k.cylinder(0.005, 0.004, 0.003, 8, Vector3.UP * 0.0095, STEEL)


func _screw(k: Kit, base: Vector3, axis := Vector3.UP) -> void:
	var rot := Basis(Quaternion(Vector3.UP, axis)) * Basis(Vector3.UP, base.z * 27 + base.x * 5)
	k.append_arrays(_screw_mesh.verts, _screw_mesh.norms, _screw_mesh.cols, Transform3D(rot, base))


static func _make_screw(k: Kit) -> void:
	k.cylinder(0.0075, 0.006, 0.0006, 8, Vector3.ZERO, Color("#624632"), false)
	k.cylinder(0.006, 0.0055, 0.0005, 8, Vector3.UP * 0.0006, STEEL)
	for i in 2:
		k.box(Vector3(0.007, 0.0004, 0.0017), Vector3.UP * (0.0012 + i * 0.0001), BLACK)
		k.xf.basis = Basis(Vector3.UP, PI * 0.5) * k.xf.basis
	k.xf = Transform3D.IDENTITY


## The mower misses irregular pockets tight against the feet. Fixed seeds keep them still on paint swaps.
func _tufts(k: Kit, x: float, z: float) -> void:
	if _blades == 0: return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7301 + (12 if x > 0 else 0) + (64 if z > 0 else 0)
	for i in _blades:
		var angle := rng.randf_range(0.0, TAU)
		var out := Vector3(cos(angle), 0, sin(angle))
		var spread := rng.randf()
		var root := Vector3(x, 0, z) + out * (0.049 / maxf(absf(out.x), absf(out.z)) + 0.042 * spread)
		var h := rng.randf_range(0.055, 0.13) * (0.92 + 0.12 * cos(3.0 * angle) - 0.51 * spread)
		var lean := out.rotated(Vector3.UP, rng.randf_range(-0.9, 0.9)) * rng.randf_range(0.012, 0.029)
		var stem := root + Vector3.UP * (h * 0.56) + lean * 0.16
		var tip := root + lean + Vector3.UP * h
		var span := out.cross(Vector3.UP) * rng.randf_range(0.002, 0.0045)
		var blade := Color("#576327").lerp(Color("#a1ab49"), rng.randf())
		for face in 2:
			k.quad(root - span, root + span, stem + span * 0.65, stem - span * 0.65, blade)
			for j in [3, 4, 6]:
				k.cols[k.cols.size() - j] = blade.darkened(0.46)
			k.tri(stem - span * 0.65, stem + span * 0.65, tip, blade)
			k.cols[k.cols.size() - 2] = blade.lightened(0.12)
			span = -span


## Rolled edge of a folded shop towel, a nut driver and a four-way glow plug wrench.
static func _tools(k: Kit, at: Vector3) -> void:
	k.xf = Transform3D(Basis(Vector3.UP, -0.17), at)
	k.box(Vector3(0.214, 0.006, 0.195), Vector3.UP * 0.003, Color("#405766"))
	k.box(Vector3(0.215, 0.005, 0.187), Vector3(0.004, 0.008, -0.002), Color("#657f90"))
	for x: float in [-0.085, -0.079]:
		k.box(Vector3(0.003, 0.001, 0.186), Vector3(x, 0.0105, -0.002), Color("#cbd1c7"))
	var towel := k.xf
	# The rubber collar and the smaller socket both rest on the cloth.
	k.xf = towel * Transform3D(Basis(Vector3.FORWARD, PI * 0.5 + 0.073), Vector3(-0.088, 0.031, 0.049))
	k.cylinder(0.009, 0.013, 0.007, 10, Vector3.ZERO, BLACK, false, null, true)
	k.cylinder(0.013, 0.014, 0.057, 10, Vector3.UP * 0.007, Color("#bc4926"), false)
	for i in 3:
		k.cylinder(0.0137, 0.0137, 0.002, 10, Vector3.UP * (0.014 + i * 0.006), BLACK, false)
	k.cylinder(0.014, 0.014, 0.023, 10, Vector3.UP * 0.064, BLACK)
	_turned(k, 0.009, 0.007, 0.006, 10, 0.087, TOOL_STEEL)
	_turned(k, 0.004, 0.004, 0.079, 8, 0.087, TOOL_STEEL)
	k.cylinder(0.007, 0.007, 0.016, 8, Vector3.UP * 0.166, TOOL_STEEL, true, BLACK)
	for angle: float in [0.36, 0.36 + PI * 0.5]:
		k.xf = towel * Transform3D(Basis(Vector3.UP, angle) * Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.018, 0.020, -0.034))
		_turned(k, 0.005, 0.005, 0.094, 8, -0.047, TOOL_STEEL)
		for side: float in [-1.0, 1.0]:
			k.cylinder(0.01, 0.01, 0.015, 6, Vector3.UP * (side * 0.052 - 0.0075), TOOL_STEEL, true, BLACK, true)
	k.xf = Transform3D.IDENTITY


## One feathered projection of the deck, shelf and leg posts, rebuilt only as the light or size changes.
func _ground_shade(half: Vector2, offset: Vector3) -> void:
	var k := Kit.new()
	_shade.position.y = 0.009
	_patch(k, offset, half)
	_patch(k, offset * (0.26 / HEIGHT), Vector2(half.x - 0.07, 0.215))
	for x: float in [0.19 - half.x, half.x - 0.19]:
		for z: float in [0.12 - half.y, half.y - 0.12]:
			k.xf = Transform3D(Basis.IDENTITY, Vector3(x, 0, z))
			_patch(k, Vector3.ZERO, Vector2(0.055, 0.055))
			k.xf.basis = Basis(Vector3.UP, atan2(-offset.z, offset.x))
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
