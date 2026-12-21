extends SceneTree
## Studio renders of a vehicle with a stock paint, built through the game's own builders.
## Run windowed (a real renderer is needed), from the repository root:
##   .tools/Godot_v4.8-beta2_win64_console.exe --path app --audio-driver Dummy --windowed --resolution 320x200 \
##     --script ../tools/skins/paint_preview.gd -- --vehicle=sebart-avanti-s-a200-p100rx --skin=verde_neon_carbono \
##     --out=<absolute dir> [--views=front34,right,left,top,below,rear34] [--zoom=1.0] [--env=flight|sky]
## --env=flight (default) lights like the Compatibility flight and Home scenes: constant ambient colour and no sky
## reflections (atmosphere.gd), so bare metal shows its diffuse share. --env=sky adds sky reflections (High profile).
## --focus=x,y,z aims at a point in the vehicle's model space (glTF axes) for decal close-ups; combine with --zoom.
## Ids: aircraft catalog ids (the HX-700 is xcell-60-research) or RC cars (mt8-bisonte, monster-car-2).
## --skin-quality=scene|low|medium|high and --aircraft-detail=low|balanced|full are independent.
## Output: <out>/<vehicle>_<skin>_<view>.png at 1600x1000,
## or at --size=WxH (for example --size=1920x1080 for native 1080p review).

const AirplaneBuilder := preload("res://render/airplane.gd")
const GroundCatalog := preload("res://vehicles/ground/vehicle_catalog.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const AircraftDetail := preload("res://render/aircraft_detail.gd")
const VIEW_DIRECTIONS := {
	"front34": Vector3(-0.9, 0.55, -1.0), "right": Vector3(1.0, 0.12, 0.0), "left": Vector3(-1.0, 0.12, 0.0),
	"top": Vector3(0.15, 1.0, 0.35), "below": Vector3(0.6, -0.8, -0.4), "rear34": Vector3(1.0, 0.45, 1.1),
	"front": Vector3(0.0, 0.15, -1.0), "rear": Vector3(0.0, 0.25, 1.0),
}
var _viewport: SubViewport
var _camera: Camera3D
var _environment: Environment


func _init() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1600, 1000)
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	var environment := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.30, 0.48, 0.78)
	sky_material.sky_horizon_color = Color(0.72, 0.79, 0.88)
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_environment = environment
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	var world := WorldEnvironment.new()
	world.environment = environment
	_viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	_viewport.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor_mesh.mesh = plane
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.47, 0.47, 0.45)
	floor_material.roughness = 0.92
	floor_mesh.material_override = floor_material
	_viewport.add_child(floor_mesh)
	_camera = Camera3D.new()
	_camera.fov = 35
	_camera.near = 0.01
	_viewport.add_child(_camera)
	_run.call_deferred()


func _option(name: String, fallback: String) -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--" + name + "="):
			return argument.trim_prefix("--" + name + "=")
	return fallback


func _build(vehicle: String, skin: String) -> Node3D:
	if GroundCatalog.contains(vehicle):
		var builder := load(str(GroundCatalog.entry(vehicle).model_path)) as Script
		var visual: Dictionary = builder.call("build", skin)
		return visual.root if visual.get("ok", false) else null
	var built: Dictionary = AirplaneBuilder.build(vehicle, NAN, {}, skin)
	return built.get("root") as Node3D


func _bounds(node: Node) -> AABB:
	var result := AABB()
	var first := true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if not mesh.is_visible_in_tree():
			continue
		var box := mesh.global_transform * mesh.get_aabb()
		result = box if first else result.merge(box)
		first = false
	return result


func _run() -> void:
	var tier := _option("skin-quality", SkinQuality.FOLLOW)
	var detail := _option("aircraft-detail", AircraftDetail.level())
	if (tier != SkinQuality.FOLLOW and tier not in SkinQuality.TIERS) or detail not in ["low", "balanced", "full"]:
		push_error("paint_preview: invalid skin quality or aircraft detail")
		quit(2)
		return
	SkinQuality.mode = tier
	AircraftDetail.apply(self, {aircraft_detail = detail})
	var vehicle := _option("vehicle", "")
	var skin := _option("skin", "")
	var out := _option("out", "")
	var views := _option("views", "front34,right,left,top,below,rear34").split(",")
	var zoom := float(_option("zoom", "1.0"))
	var size := _option("size", "").split("x")
	if size.size() == 2 and size[0].is_valid_int() and size[1].is_valid_int():
		_viewport.size = Vector2i(int(size[0]), int(size[1]))
	if vehicle.is_empty() or not out.is_absolute_path() or DisplayServer.get_name() == "headless":
		push_error("paint_preview: use a renderer, --vehicle=<id> and --out=<absolute dir>")
		quit(2)
		return
	for view: String in views:
		if not VIEW_DIRECTIONS.has(view):
			push_error("paint_preview: unknown view " + view)
			quit(2)
			return
	print("Paint preview: viewport=%s renderer=%s adapter=%s skin_quality=%s aircraft_detail=%s" % [
		_viewport.size, RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(),
		SkinQuality.signature(), AircraftDetail.level()])
	if _option("env", "flight") == "flight":
		_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_environment.ambient_light_color = Color(0.60, 0.66, 0.74)
		_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	DirAccess.make_dir_recursive_absolute(out)
	var node := _build(vehicle, skin)
	if node == null:
		push_error("paint_preview: could not build %s with skin '%s'" % [vehicle, skin])
		quit(1)
		return
	_viewport.add_child(node)
	await process_frame
	node.position.y -= _bounds(node).position.y
	await process_frame
	var box := _bounds(node)
	var centre := box.get_center()
	var focus := _option("focus", "").split(",")
	if focus.size() == 3:
		centre = node.to_global(Vector3(float(focus[0]), float(focus[1]), float(focus[2])))
	var distance := box.size.length() * 1.25 / zoom
	for view: String in views:
		var direction: Vector3 = (VIEW_DIRECTIONS[view] as Vector3).normalized()
		var lift := 0.0
		if view == "below":
			lift = box.size.length() * 0.6  # raise the model so the camera can look up at it from above the floor
		node.position.y += lift
		_camera.position = centre + Vector3(0, lift, 0) + direction * distance
		_camera.look_at(centre + Vector3(0, lift, 0), Vector3.UP if absf(direction.y) < 0.95 else Vector3.BACK)
		# Warm the view and then read the completed frame at the same pose.
		for i in 2:
			_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
		var path := out.path_join("%s_%s_%s.png" % [vehicle, skin if not skin.is_empty() else "default", view])
		var image := _viewport.get_texture().get_image()
		if image == null or image.get_size() != _viewport.size or image.save_png(path) != OK:
			push_error("paint_preview: could not save " + path)
			node.queue_free()
			quit(1)
			return
		print("saved ", path)
		node.position.y -= lift
	node.queue_free()
	await process_frame
	quit(0)
