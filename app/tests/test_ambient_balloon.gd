extends SceneTree

const Balloon := preload("res://scenery/ambient/balloon.gd")
const AmbientSky := preload("res://scenery/ambient_sky.gd")
const Route := preload("res://scenery/ambient/balloon_route.gd")
const Layers := preload("res://scenery/ambient/layers.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	assert(AmbientSky._sun_elevation({solar = {elevation_deg = -18.0}}, {sun_dir = Vector3.UP}) == -18.0)
	var flowing_sun := Vector3(cos(deg_to_rad(-2.0)), sin(deg_to_rad(-2.0)), 0.0)
	assert(is_equal_approx(AmbientSky._sun_elevation({}, {sun_dir = flowing_sun, sun_elevation_deg = 0.0}), -2.0))
	var field := FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	var result := CollisionSetup.build(field.field)
	assert(result.ok and Route.clear(result.world), "Stock Club corridor obstructed")
	assert(not Route.clear({}))
	# An obstacle crossing only the swept side margin blocks the entire pass.
	assert(not Route.clear({identity = "fixture", proxies = [{bounds_north_min = 664,
		bounds_north_max = 666, bounds_east_min = -506, bounds_east_max = -498, bounds_down_min = -25.1}]}))
	var view := Balloon.new()
	view.configure(Layers.PRIMARY)
	assert(view.get_child_count() == 1 and not view.visible)
	var draw := view.get_child(0) as MeshInstance3D
	var material := draw.material_override as ShaderMaterial
	assert(draw.layers == Layers.PRIMARY and draw.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert(draw.gi_mode == GeometryInstance3D.GI_MODE_DISABLED)
	for level in range(1, 4):
		for skin in 6:
			view.publish(Vector3(245, 105, -520), Vector2.ZERO, 0.5, 1.0, 1.0, skin, level)
			assert(view.visible and draw.mesh.get_surface_count() == 1 and view.get_child_count() == 1)
			assert(material.get_shader_parameter("panels") is Texture2D)
		var bounds := draw.mesh.get_aabb()
		assert(absf(bounds.size.y - 21.34) < 0.02 and bounds.size.x >= 16.18 and bounds.size.x <= 16.31)
	view.publish(Vector3.ZERO, Vector2.ZERO, 0.0, 0.0, 0.0, 0, 1)
	assert(not view.visible)
	view.publish(Vector3(NAN, 0, 0), Vector2.ZERO, 0.0, 0.0, 1.0, 0, 1)
	assert(not view.visible)
	view.free()
	# A tier only retains the meshes its native director can request.
	for limit in [1, 2]:
		var capped := Balloon.new(limit)
		capped.configure(Layers.PRIMARY)
		assert(capped._meshes.size() == limit)
		capped.publish(Vector3.ZERO, Vector2.ZERO, 0.0, 0.0, 1.0, 0, limit)
		assert(capped.visible)
		capped.publish(Vector3.ZERO, Vector2.ZERO, 0.0, 0.0, 1.0, 0, limit + 1)
		assert(not capped.visible)
		capped.free()
	var detailed := Balloon.new(3, true)
	detailed.configure(Layers.PRIMARY)
	root.add_child(detailed)
	var detailed_draw := detailed.get_child(0) as MeshInstance3D
	# A private world must not draw the flight's Sky: the reflection map belongs to the first world that builds it.
	var flight_environment := Environment.new()
	flight_environment.background_mode = Environment.BG_SKY
	flight_environment.sky = Sky.new()
	flight_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var detached: Environment = Layers._detached_environment(flight_environment)
	assert(detached != flight_environment and detached.sky == null and detached.background_mode == Environment.BG_COLOR)
	assert(detached.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED)
	assert(flight_environment.sky != null and flight_environment.background_mode == Environment.BG_SKY)
	assert(Layers._detached_environment(null) == null)
	var prepared := detailed.prepare_draw(null, 8, -1)
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus":
		assert(prepared != null and not detailed.visible)
		assert(prepared.world_3d != root.world_3d and prepared.msaa_3d == root.msaa_3d)
		var samples := prepared.find_children("*", "MeshInstance3D", true, false)
		assert(samples.size() == 1 and samples[0].mesh == detailed_draw.mesh and detailed_draw.mesh == detailed._meshes[0])
		assert(samples[0].material_override == detailed_draw.material_override)
		var prepared_panels: Texture2D = detailed_draw.material_override.get_shader_parameter("panels")
		assert(prepared_panels.resource_path.ends_with("detailed_lago.png"))
		await RenderingServer.frame_post_draw
		assert(prepared.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) > 0)
		await process_frame
		assert(not is_instance_valid(prepared) and not detailed.visible and detailed.get_child_count() == 1)
		detailed.publish(Vector3.ZERO, Vector2.ZERO, .7, 1.0, 1.0, 2, 1)
		assert(detailed.visible and detailed_draw.material_override.get_shader_parameter("panels") == prepared_panels)
	else:
		assert(prepared == null and detailed._skin == -1 and detailed_draw.mesh == null)
	for level in range(1, 4):
		for skin in 6:
			detailed.publish(Vector3.ZERO, Vector2.ZERO, .7, 1.0, 1.0, skin, level)
			assert(detailed.visible and detailed_draw.mesh.get_surface_count() == 1)
			var panels: Texture2D = detailed_draw.material_override.get_shader_parameter("panels")
			assert(panels.resource_path.ends_with("detailed_" + Balloon.SKINS[skin] + ".png"))
		var indices := (detailed_draw.mesh as ArrayMesh).surface_get_array_index_len(0)
		assert(indices > 540 * 3 and indices <= 3 * [1800, 6000, 14000][level-1])
		var bounds := detailed_draw.mesh.get_aabb()
		assert(bounds.size.x > 16.0 and bounds.size.x <= 16.31 and absf(bounds.size.y - 21.34) < .02)
	detailed.free()
	print("SC-BAL installed corridor, imported LOD, skin and draw checks passed")
	quit()
