## VQ-RTL-M4. Compare one material at a time on the production geometry.
extends "capture_rt_film.gd"

const Trees := preload("res://render/treeline.gd")
const Vegetation := preload("res://scenery/imported_vegetation.gd")
const Lighting := preload("res://render/landscape_upgrade/airfield_lighting.gd")
const Exposure := preload("res://render/world/exposure.gd")


func _run() -> void:
	if _out.is_empty() or FileAccess.file_exists(_out) or DirAccess.make_dir_recursive_absolute(_out.get_base_dir()) != OK:
		quit(2)
		return
	if not HighGraphics.active() or root.size != Vector2i(1920, 1080):
		quit(2)
		return
	_report.step = "VQ-RTL-M4"
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.driver = RenderingServer.get_current_rendering_driver_name()
	root.msaa_3d = Viewport.MSAA_4X
	ShaderClock.register()
	ShaderClock.update(0.0, Vector3.ZERO)
	root.add_child(_world)
	root.add_child(_camera)
	_camera.current = true
	_camera.fov = 38.0
	if not Atmosphere.configure_appearance(SkyConfig.for_preset("clear")):
		quit(2)
		return
	Atmosphere.engine_shadows = true
	_light(25.0)
	Exposure.set_value(_world.environment.tonemap_exposure)
	var tree := Node3D.new()
	root.add_child(tree)
	var leaves: Array[Material] = []
	var bounds := AABB()
	for part in Vegetation.get_parts("landscapelab_fagus"):
		var mesh := MeshInstance3D.new()
		mesh.mesh = part.mesh
		mesh.transform = part.transform
		tree.add_child(mesh)
		bounds = bounds.merge(mesh.transform * mesh.get_aabb())
		for i in part.materials.size():
			var material := part.materials[i] as StandardMaterial3D
			if material == null:
				continue
			if material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				material = material.duplicate() as StandardMaterial3D
				leaves.append(material)
			mesh.set_surface_override_material(i, material)
	var center := bounds.get_center()
	_camera.look_at_from_position(center + Vector3(0.5, 0, 1.8) * bounds.size.y, center, Vector3.UP)
	await _compare("fagus", leaves, &"roughness", 0.85, 0.72)
	tree.free()
	var grove := Trees.build({"id": "card", "positions": [[2.0, 0.0, 0.0]]}, {"north": 0.0, "east": 0.0, "down": 0.0})
	root.add_child(grove)
	var sector := grove.get_child(0) as MultiMeshInstance3D
	var height := float(Trees.identity(2, 0).height)
	center = Vector3(0, height * 0.5, -2.0)
	_camera.look_at_from_position(center + Vector3(0.5, 0, 1.8) * height, center, Vector3.UP)
	await _compare("treeline", [sector.multimesh.mesh.surface_get_material(0)], &"leaf_roughness", 1.0, 0.72)
	grove.free()
	var lighting := Lighting.new()
	var pavilion := Node3D.new()
	root.add_child(pavilion)
	lighting._window_and_lamp_glow(pavilion)
	var panes := (pavilion.get_child(0) as MultiMeshInstance3D).multimesh
	var window := panes.get_instance_transform(0)
	center = window.origin
	_camera.look_at_from_position(center + window.basis.z.normalized() * 3.0 + Vector3(0, -0.6, 0), center, Vector3.UP)
	await _compare("window", [panes.mesh.surface_get_material(0)], &"pane_roughness", 0.16, 0.08)
	lighting.free()
	pavilion.free()
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(_report, "  ") + "\n")
	file.close()
	print("VQ-RTL-M4 ", _report.captures.size(), " frames, ", _report.errors)
	quit(0 if _report.errors.is_empty() else 1)


func _compare(label: String, materials: Array, parameter: StringName, baseline: float, trial: float) -> void:
	if materials.is_empty():
		_report.errors.append("no material " + label)
		return
	for mode in ["control", "trial", "restore"]:
		var value := trial if mode == "trial" else baseline
		for mat: Material in materials:
			if mat is ShaderMaterial:
				mat.set_shader_parameter(parameter, value)
			else:
				mat.set(parameter, value)
		for frame in 16:
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var key: String = label + "_" + mode
		var png := _out.get_base_dir().path_join(key + ".png")
		if image == null or image.get_size() != Vector2i(1920, 1080) or image.save_png(png) != OK:
			_report.errors.append("image " + key)
			return
		_report.captures[key] = {"sha256": FileAccess.get_sha256(png), "materials": materials.size(), "roughness": value}
