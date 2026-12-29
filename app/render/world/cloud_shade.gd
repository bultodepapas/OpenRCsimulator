## LGT-24: the ground's cloud shade on everything else the sun lights: trees, buildings, people, props and vehicles.
## Godot has no input for it. A second sun or a dimmed one would shade the whole field at once, so each lit surface needs
## the lookup in its own light(). The game has about 120 lit shaders and hundreds of StandardMaterial3Ds, so
## cloud_shade_shaders.gd adds the lookup to the renderer's copy of each shader. This script finds the materials of a
## world, and sends the values of its ground just before each draw, so that one cloud edge crosses grass, roof and wing
## together.
extends RefCounted

const SkyLight := preload("res://render/world/sky_light.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Shaders := preload("res://render/world/cloud_shade_shaders.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const SunBlend := preload("res://render/world/sun_blend.gd")
const Air := preload("res://render/world/air.gd")
const ThinCovers := preload("res://render/world/thin_covers.gd")
## Known objects looked at again in each frame. It finds new materials on old nodes within a few seconds.
const REVISIT := 8
## What a ridge needs to draw the sky behind it (clear_sky.gdshaderinc).
const SKY_KEYS: Array[StringName] = [&"zenith_lin", &"gradient_curve", &"column_view", &"column_scale", &"column_weight", &"daylight_relief", &"dusk"]
const NO_CLOUD := {&"openrc_shade_sun": Shaders.OFF, &"openrc_shade_tile": null, &"openrc_shade_analytic": false}
const NO_SUN := {Shaders.TOWARD: Vector4(0.0, 1.0, 0.0, 0.0)}

var _owner: WeakRef
var _ground: WeakRef
var _ridges: Array[WeakRef] = []
var _looking := false
var _new: Array[int] = []
var _known: Array[int] = []
var _next := 0
var _ear: Shaders.Ear

## The values are global: what was sent last, and by which world. While one world replaces another both are here, and the
## one that leaves, or has no ground yet, must not switch off the other's shade.
static var _sent: Dictionary = {}
static var _holder := 0


func attach(owner: WorldEnvironment) -> void:
	if not Shaders.enabled or not SkyLight.enabled or RenderingServer.frame_pre_draw.is_connected(_before_draw):
		return
	Shaders.register()
	Shaders.release()
	_owner = weakref(owner)
	_ear = Shaders.Ear.new()
	_ear.answered.connect(Shaders.dress)
	owner.add_child(_ear, false, Node.INTERNAL_MODE_BACK)
	_add(owner.get_tree().root)
	for node: Node in owner.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		_add(node)
	owner.get_tree().node_added.connect(_add)
	RenderingServer.frame_pre_draw.connect(_before_draw)


func detach() -> void:
	if not RenderingServer.frame_pre_draw.is_connected(_before_draw):
		return
	RenderingServer.frame_pre_draw.disconnect(_before_draw)
	var owner := _owner.get_ref() as WorldEnvironment
	if owner != null and owner.get_tree().node_added.is_connected(_add):
		owner.get_tree().node_added.disconnect(_add)
	if is_instance_valid(_ear):
		_ear.queue_free()
	_new.clear()
	_known.clear()
	_ridges.clear()
	_ground = null
	_let_go()


func _add(node: Node) -> void:
	if node is GeometryInstance3D:
		_new.append(node.get_instance_id())
		if not _looking: # once the code that builds the scene is done, and before the draw
			_looking = true
			_look.call_deferred()


func _look() -> void:
	_looking = false
	for id: int in _new:
		_visit(id)
	_known.append_array(_new)
	_new.clear()


## Runs just before each draw, so an object and the ground under it use the same sky.
func _before_draw() -> void:
	_look()
	for i in mini(REVISIT, _known.size()):
		_next = _next % _known.size()
		if _visit(_known[_next]):
			_next += 1
		else: # gone: the last one takes its place
			_known[_next] = _known[-1]
			_known.pop_back()
			if _known.is_empty():
				break
	Shaders.catch_up()
	_follow_ground()
	_follow_sky()


func _visit(id: int) -> bool:
	var node := instance_from_id(id) as GeometryInstance3D
	if node == null:
		return false
	if not node.is_inside_tree():
		return true
	_material(node.material_override)
	_material(node.material_overlay)
	var mesh: Mesh = null
	if node is GPUParticles3D:
		for i: int in node.draw_passes:
			_mesh(node.get_draw_pass_mesh(i))
	elif node is CPUParticles3D:
		mesh = node.mesh
	elif node is MeshInstance3D:
		mesh = node.mesh
		for surface in node.get_surface_override_material_count():
			_material(node.get_surface_override_material(surface))
	elif node is MultiMeshInstance3D and node.multimesh != null:
		mesh = node.multimesh.mesh
	_mesh(mesh)
	return true


func _mesh(mesh: Mesh) -> void:
	if mesh != null:
		for surface in mesh.get_surface_count():
			_material(mesh.surface_get_material(surface))


func _material(material: Material) -> void:
	while material != null:
		if material is ShaderMaterial:
			if material.shader != null:
				if material.shader == Atmosphere.GROUND_SHADER:
					_ground = weakref(material)
				elif material.shader == Atmosphere.RIDGE_SHADER and not _ridges.any(func(ridge: WeakRef) -> bool: return ridge.get_ref() == material):
					material.set_shader_parameter(&"sky_behind", true)
					_ridges.append(weakref(material))
				ThinCovers.apply(material)
				Shaders.dress(material, material.shader.get_rid())
		elif material is BaseMaterial3D and material.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL:
			ThinCovers.apply(material)
			_ear.ask(material)
		material = material.next_pass


## Sends what the ground material holds, whoever set it: the sky card, the clock, or the Cloud shadows choice. With it go
## the values that let Compatibility add sun and sky correctly (sun_blend.gd), and the haze of this sky (air.gd).
func _follow_ground() -> void:
	var ground := (_ground.get_ref() if _ground != null else null) as ShaderMaterial
	var values := values_of(ground) if ground != null else {}
	var owner := (_owner.get_ref() if _owner != null else null) as WorldEnvironment
	var blend := {}
	var air := {}
	var toward := NO_SUN
	if owner != null and owner.is_inside_tree():
		air = Air.values_of(owner.environment)
		var world := owner.get_viewport().find_world_3d()
		blend = SunBlend.values_of(owner.environment, ShadowSettings.casting_sun(world))
		var sun := ShadowSettings.casting_sun(world, true) # it shines through film with or without shadow maps
		if sun != null:
			var direction := sun.global_basis.z.normalized()
			toward = {Shaders.TOWARD: Vector4(direction.x, direction.y, direction.z, smoothstep(0.0, 0.02, sun.light_energy))}
	if values.is_empty() and blend.is_empty() and air.is_empty():
		_let_go()
		return
	if values.is_empty() and _holder != 0 and _holder != get_instance_id(): # the other world has a ground, this one not yet
		return
	_holder = get_instance_id()
	for key: StringName in (values if not values.is_empty() else NO_CLOUD):
		_send(key, values.get(key, NO_CLOUD.get(key)))
	for key: StringName in SunBlend.OFF:
		_send(key, blend.get(key, SunBlend.OFF[key]))
	for key: StringName in air:
		_send(key, air[key])
	_send(Shaders.TOWARD, toward[Shaders.TOWARD])


## Ridges fade into the sky behind them, so they get what it is drawn with.
func _follow_sky() -> void:
	var owner := (_owner.get_ref() if _owner != null else null) as WorldEnvironment
	if _ridges.is_empty() or owner == null or owner.environment == null or owner.environment.sky == null:
		return
	var sky := owner.environment.sky.sky_material as ShaderMaterial
	if sky == null:
		return
	for reference: WeakRef in _ridges:
		var ridge := reference.get_ref() as ShaderMaterial
		if ridge != null:
			for key: StringName in SKY_KEYS:
				var value: Variant = sky.get_shader_parameter(key)
				if ridge.get_shader_parameter(key) != value:
					ridge.set_shader_parameter(key, value)


func _let_go() -> void:
	if _holder == get_instance_id():
		_holder = 0
		for off: Dictionary in [NO_CLOUD, NO_SUN, SunBlend.OFF, Air.SHARED, Air.OBJECT]:
			for key: StringName in off:
				_send(key, off[key])


## Match cloud_shadow_density() on the ground, including the interval before a new seed's tile is ready.
static func values_of(ground: ShaderMaterial) -> Dictionary:
	var get_value := func(key: StringName, fallback: Variant) -> Variant:
		var value: Variant = ground.get_shader_parameter(key)
		return fallback if value == null else value
	var layered: bool = get_value.call(&"appearance_cloud_shadow", false)
	var strength: float = get_value.call(&"cloud_shadow_strength", 0.0)
	var sun: Vector3 = get_value.call(&"sun_dir", Vector3.ZERO)
	var seed_value: int = get_value.call(&"appearance_shadow_seed" if layered else &"cloud_seed", 1253)
	if strength <= 0.0 or sun.y <= 0.01 or float(get_value.call(&"cloud_coverage", 0.0)) <= 0.0:
		return {}
	var tile: Texture2D
	if get_value.call(&"cloud_shadow_map_enabled", false) and get_value.call(&"cloud_shadow_map_ground_enabled", true) \
			and int(get_value.call(&"cloud_shadow_map_seed", 0)) == seed_value:
		tile = ground.get_shader_parameter(&"cloud_shadow_map")
	var height: float = get_value.call(&"cloud_deck_m", 1500.0)
	var per_metre: float = 1.0 / maxf(get_value.call(&"appearance_shadow_scale_m", 250.0), 1.0) if layered \
		else float(get_value.call(&"cloud_scale", 6.0)) / height
	var cover: float = get_value.call(&"appearance_shadow_coverage" if layered else &"cloud_coverage", 0.35)
	var clusters: float = get_value.call(&"appearance_shadow_cluster" if layered else &"cluster_strength", 0.0)
	var stratus: bool = layered and get_value.call(&"appearance_shadow_stratus", false)
	var density: float = get_value.call(&"appearance_shadow_density", 1.0) if layered else 1.0
	# A selected deck can be clear even while another deck covers the sky.
	# Reject it before the tile's clustering can raise zero coverage.
	if cover <= 0.0 or density <= 0.0:
		return {}
	var drift := Atmosphere.last_cloud_offset + Vector2(Atmosphere.cloud_phase.x, Atmosphere.cloud_phase.y)
	return {
		&"openrc_shade_sun": Vector4(sun.x, sun.y, sun.z, strength),
		&"openrc_shade_deck": Vector4(height, per_metre, clampf(cover, 0.0, 1.0), clusters),
		&"openrc_shade_look": Vector4(drift.x, drift.y, 1.0 if stratus else 0.0, density),
		&"openrc_shade_seed": seed_value,
		&"openrc_shade_tile": tile,
		&"openrc_shade_analytic": tile == null,
	}


static func _send(key: StringName, value: Variant) -> void:
	if not _sent.has(key) or _sent[key] != value:
		_sent[key] = value
		RenderingServer.global_shader_parameter_set(key, value.get_rid() if value is Texture2D else value)
