## VQ-RTL-S4. A shadow-only slat separates directional shafts from the extra fog.
extends "capture_rt_film.gd"


func _run() -> void:
	if _out.is_empty() or FileAccess.file_exists(_out) or DirAccess.make_dir_recursive_absolute(_out.get_base_dir()) != OK:
		quit(2)
		return
	if not HighGraphics.active() or root.size != Vector2i(1920, 1080):
		quit(2)
		return
	OS.set_environment("OPENRC_CLOUD_SHADOW_MAP_SKY", "0")
	ShaderClock.register()
	_report.step = "VQ-RTL-S4"
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.driver = RenderingServer.get_current_rendering_driver_name()
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(_world)
	root.add_child(_camera)
	_camera.current = true
	_camera.fov = 18.0
	if not Atmosphere.configure_appearance(SkyConfig.for_preset("clear")):
		quit(2)
		return
	Atmosphere.engine_shadows = true
	Atmosphere.shaft_experiment = true
	_light(12.0)
	var env := _world.environment
	if not env.volumetric_fog_enabled or not _sun.shadow_enabled or env.volumetric_fog_temporal_reprojection_enabled:
		_report.errors.append("missing shadow map or spatial volume")
	var model: Node3D = Stik.build().root
	root.add_child(model)
	_film = Finish.covering()
	var slat := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.7, 4.0, 0.2)
	slat.mesh = bar
	slat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	slat.position = Vector3(1.5, 4.0, -8.0)
	root.add_child(slat)
	# The sky is intentionally unaffected. A dark receiver behind the slat
	# gives the intervening volume a visible, constant background.
	var backdrop := MeshInstance3D.new()
	var wall := BoxMesh.new()
	wall.size = Vector3(32, 40, 0.2)
	backdrop.mesh = wall
	var matte := StandardMaterial3D.new()
	matte.albedo_color = Color(0.16, 0.16, 0.16)
	matte.roughness = 1.0
	backdrop.material_override = matte
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	backdrop.position = Vector3(17.25, 0.0, -24.0)
	root.add_child(backdrop)
	for distance in [20, 50, 100]:
		_camera.look_at_from_position(Vector3(0, -0.08, 1).normalized() * distance, Vector3.ZERO, Vector3.UP)
		for mode in ["control", "volume", "open", "restore"]:
			slat.visible = mode != "open"
			var enabled: bool = mode in ["volume", "open"]
			HighGraphics.apply_shafts(env, enabled)
			var label := "%d_%s" % [distance, mode]
			await _capture(label)
			if _report.captures.has(label):
				_report.captures[label].density = env.volumetric_fog_density if enabled else 0.0
				_report.captures[label].shadow = _sun.shadow_enabled
	_light(-4.0)
	if _world.environment.volumetric_fog_enabled:
		_report.errors.append("retained after sunset")
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(_report, "  ") + "\n")
	file.close()
	print("VQ-RTL-S4 ", _report.captures.size(), " captures, ", _report.errors)
	quit(0 if _report.errors.is_empty() else 1)
