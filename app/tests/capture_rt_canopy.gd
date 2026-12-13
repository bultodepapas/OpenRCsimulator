## VQ-RTL-M2. Low-sun direct response of the real ground under a hidden fence.
extends "capture_rt_film.gd"

const Ground := preload("res://render/ground.gd")
const Soil := preload("res://render/rc_ground_material.gd")
var _traced := false


func _run() -> void:
	if _out.is_empty() or FileAccess.file_exists(_out) or DirAccess.make_dir_recursive_absolute(_out.get_base_dir()) != OK:
		quit(2)
		return
	_traced = OS.get_cmdline_user_args().has("--queries")
	if root.size != Vector2i(1920, 1080) or (_traced and not RenderingServer.has_method(&"openrc_rt_set_engine_scene")):
		quit(2)
		return
	_report.step = "VQ-RTL-M2"
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.driver = RenderingServer.get_current_rendering_driver_name()
	_report.queries = _traced
	root.msaa_3d = Viewport.MSAA_4X
	ShaderClock.register()
	root.add_child(_world)
	root.add_child(_camera)
	_camera.current = true
	_camera.fov = 45
	_camera.cull_mask = 1
	Atmosphere.engine_shadows = true
	if not Atmosphere.configure_appearance(SkyConfig.for_preset("clear")):
		quit(2)
		return
	var terrain := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	terrain.mesh = plane
	var mat := Ground.grass_material()
	terrain.material_override = mat
	root.add_child(terrain)
	var fence := MeshInstance3D.new()
	var board := BoxMesh.new()
	board.size = Vector3(2, 1.5, 0.08)
	fence.mesh = board
	fence.position = Vector3(0, 0.75, -2)
	fence.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _traced else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	root.add_child(fence)
	if _traced:
		fence.layers = 2
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
		RenderingServer.call(&"instance_set_openrc_rt_caster", fence.get_instance(), true)
	for angle in [65.0, 12.0, 6.0, -4.0]:
		_light(angle)
		Atmosphere.update_ground_material(mat)
		for side in [-1, 1]:
			_camera.look_at_from_position(Vector3(0, 4.0, side * 7.0), Vector3.ZERO, Vector3.UP)
			await _pair("%d_%d" % [roundi(angle), side], mat)
	# All vertices at full dirt coverage. The grass change must disappear.
	_light(6.0)
	Atmosphere.update_ground_material(mat)
	Soil.configure(mat)
	mat.set_shader_parameter("rc_track_surface", true)
	var arrays := plane.get_mesh_arrays()
	var colors := PackedColorArray()
	colors.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	colors.fill(Color(1, 1, 1, 0))
	arrays[Mesh.ARRAY_COLOR] = colors
	var track := ArrayMesh.new()
	track.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	terrain.mesh = track
	await _pair("dirt", mat)
	if _traced:
		RenderingServer.call(&"instance_set_openrc_rt_caster", fence.get_instance(), false)
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	terrain.free()
	fence.free()
	_world.environment = null
	_world.free()
	_sun.free()
	_camera.free()
	for frame in 3:
		await RenderingServer.frame_post_draw
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(_report, "  ") + "\n")
	file.close()
	print("VQ-RTL-M2 ", _report.captures.size(), " pairs, ", _report.errors)
	quit(0 if _report.errors.is_empty() else 1)


func _pair(label: String, mat: ShaderMaterial) -> void:
	var row := {}
	var control: Image
	for mode in ["matte", "canopy", "restore"]:
		mat.set_shader_parameter("canopy_fraction", 0.3 if mode == "canopy" else 0.0)
		for frame in 18:
			if _traced:
				RenderingServer.call(&"openrc_rt_set_scene", RID(), Atmosphere.sun_direction(), 0.004625, 4, PackedVector4Array(), 0)
			await RenderingServer.frame_post_draw
		if _traced:
			var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
			if status.get("tlas_instances") != 1:
				_report.errors.append("missing blocker " + label)
		var image := root.get_texture().get_image()
		if image == null or image.get_size() != Vector2i(1920, 1080):
			_report.errors.append("no image " + label)
			return
		var crop := image.get_region(Rect2i(400, 480, 1120, 120))
		if mode == "matte":
			control = crop
		var file := _out.get_base_dir().path_join(label + "_" + mode + ".png")
		if crop.save_png(file) != OK:
			_report.errors.append("no capture " + label)
		row[mode] = {"shadow": _mean(crop, 560), "lit": _mean(crop, 100), "sha256": FileAccess.get_sha256(file),
				"unchanged": crop.get_data() == control.get_data()}
	_report.captures[label] = row


static func _mean(image: Image, x0: int) -> float:
	var total := 0.0
	for x in range(x0 - 40, x0 + 40):
		for y in range(20, 100):
			total += image.get_pixel(x, y).srgb_to_linear().get_luminance()
	return total / 6400.0
