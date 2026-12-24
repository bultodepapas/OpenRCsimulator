## LU-25: one bounded cubemap, refreshed by lighting changes or explicit sky edits.
extends ReflectionProbe
const FieldReflection := preload("res://render/field_reflection.gd")
const PlanarReflection := preload("res://render/lake/lake_planar_reflection.gd")
var water_material: ShaderMaterial
var _signature := PackedByteArray()
var _offset_sign := 1.0
var _static_layers_ready := false


## Mobile cannot use a probe under this sky (4.8-beta2). It stores the picture whole but doubles it on reading, so the
## lake was twice too bright by day. The picture is also taken without the night storage factor (world/stored_light.gd)
## yet read with it, so light that carries the factor gets it twice: white water from sunset to night.
static func usable(method: String) -> bool:
	return method != "mobile"


func _ready() -> void:
	if not usable(RenderingServer.get_current_rendering_method()):
		hide()


## Without a probe the water mirrors the sky map. Where the world has no sky reflections, it mirrors the haze.
func _sync_mirror(environment: Environment) -> void:
	var haze := not visible and environment != null \
		and environment.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED
	if water_material.get_shader_parameter("mirror_haze") != haze:
		water_material.set_shader_parameter("mirror_haze", haze)


## A paused sky edit can change clouds without changing any lighting uniform.
## Coalesce explicit edits with the ordinary lighting refresh on the next process.
func request_refresh() -> void:
	_signature = PackedByteArray()

func _process(_delta: float) -> void:
	sync_capture()


## The loading cover can hold the whole activity with processing disabled.
## Prepare exactly the same layers and lighting as the first live update.
func sync_capture() -> void:
	if water_material == null:
		return
	_sync_color_ambient(get_world_3d().environment,
		RenderingServer.get_current_rendering_method() == "gl_compatibility")
	_sync_mirror(get_world_3d().environment)
	if not _static_layers_ready:
		FieldReflection.mark_field(get_parent().get_parent(), get_parent().get_node("Water"))
		_static_layers_ready = true
		if PlanarReflection.requested():
			var planar := PlanarReflection.new()
			planar.name = "PlanarReflection"
			get_parent().add_child(planar)
			planar.configure(self, get_parent().get_node("Water"))
	var signature := var_to_bytes([water_material.get_shader_parameter("sun_dir"),
		water_material.get_shader_parameter("sun_lin"), water_material.get_shader_parameter("haze_lin"),
		water_material.get_shader_parameter("lobe_lin")])
	if signature == _signature:
		return
	_signature = signature
	# Godot UPDATE_ONCE refreshes on a transform change; no per-frame cube capture.
	position.x += _offset_sign * 0.001
	_offset_sign = -_offset_sign
	set_meta("refreshes", int(get_meta("refreshes", 0)) + 1)


## Cull from inside the probe so the renderer queues its real UPDATE_ONCE cube
## even when the pilot is looking away. Keep the main camera and its LOD intact.
func prepare_capture() -> SubViewport:
	if water_material == null or not is_visible_in_tree() or reflection_mask == 0 or PlanarReflection.requested():
		return null
	sync_capture()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(16, 16)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var camera := Camera3D.new()
	camera.far = 0.25
	camera.cull_mask = layers
	viewport.add_child(camera)
	camera.global_position = global_position
	return viewport


## Compatibility's environment-ambient probe path bypasses the world's color-only
## night policy. Reuse that world's accepted ambient instead of its exposed sky cube.
## Reflection intensity, masks and cube refresh cadence remain independently owned.
func _sync_color_ambient(environment: Environment, compatibility: bool) -> void:
	var use_color := compatibility and environment != null \
		and environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR
	var wanted_mode := ReflectionProbe.AMBIENT_COLOR if use_color else ReflectionProbe.AMBIENT_ENVIRONMENT
	if ambient_mode != wanted_mode:
		ambient_mode = wanted_mode
	if not use_color:
		return
	if ambient_color != environment.ambient_light_color:
		ambient_color = environment.ambient_light_color
	if not is_equal_approx(ambient_color_energy, environment.ambient_light_energy):
		ambient_color_energy = environment.ambient_light_energy


## M3b is a paired engine and shader experiment for one frozen capture.
## Never supply screen colour to the stock irradiance path.
static func split_capture(field_root: Node, status: Dictionary) -> bool:
	const FLAGS := 524288 | 32768
	if not is_instance_valid(field_root) or not status.get("active", false) or (int(status.get("debug_flags", 0)) & FLAGS) != FLAGS:
		return false
	var water := field_root.get_node_or_null("Lake/Water") as MeshInstance3D
	if water == null or water.layers != 2 or not water.material_override is ShaderMaterial:
		return false
	var material := water.material_override as ShaderMaterial
	if material.shader == null:
		return false
	var variant := Shader.new()
	variant.code = "#define OPENRC_LAKE_CAPTURE\n#define OPENRC_LAKE_SPLIT\n" + material.shader.code
	material.shader = variant
	material.set_shader_parameter("lake_term", 5)
	material.set_shader_parameter("water_specular", 0.357)
	water.set_meta("split_capture", true)
	return true


## M3a. A cold UPDATE_ONCE cube can darken the water on draws 2–8.
## Allow 16 draws before starting a still capture's reconstruction interval.
## This is a bounded warm-up measured on Forward+, not a GPU completion signal.
static func capture_warmup(field_root: Node, camera: Camera3D) -> int:
	if not is_instance_valid(field_root) or not is_instance_valid(camera):
		return 0
	var probe := field_root.get_node_or_null("Lake/Reflection") as ReflectionProbe
	var water := field_root.get_node_or_null("Lake/Water") as MeshInstance3D
	if probe == null or water == null or water.mesh == null or not water.is_visible_in_tree() \
			or (camera.cull_mask & water.layers & probe.reflection_mask) == 0:
		return 0
	var bounds := water.custom_aabb if water.custom_aabb.has_surface() else water.mesh.get_aabb()
	var world_bounds := water.global_transform * bounds
	for plane in camera.get_frustum():
		# The lake is entirely outside this plane when even its nearest corner is outside.
		if plane.distance_to(world_bounds.get_center()) > plane.normal.abs().dot(world_bounds.size) * 0.5:
			return 0
	return 16


## End-of-collection evidence only; installation and current activity are distinct.
## Return plain values so a saved report cannot retain any scene resources.
static func describe(field_root: Node) -> Dictionary:
	var result := {
		requested = OS.get_environment(PlanarReflection.ENVIRONMENT_KEY).strip_edges().to_lower(),
		mode = "absent", planar_active_at_report = false, capture_size_at_report = [0, 0],
	}
	if not is_instance_valid(field_root):
		return result
	var lake := field_root.get_node_or_null("Lake")
	if lake == null or lake.get_node_or_null("Water") == null \
			or not lake.get_node_or_null("Reflection") is ReflectionProbe:
		return result
	if lake.get_node("Water").get_meta("split_capture", false):
		result.split_capture = true
	result.mode = "probe"
	var planar := lake.get_node_or_null("PlanarReflection") as PlanarReflection
	if planar == null:
		return result
	result.mode = "planar"
	if is_instance_valid(planar.reflect_viewport):
		var size: Vector2i = planar.reflect_viewport.size
		result.capture_size_at_report = [size.x, size.y]
		result.planar_active_at_report = planar.reflect_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS
	return result
