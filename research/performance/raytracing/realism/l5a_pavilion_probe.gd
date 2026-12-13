## Direct visibility on the current Club pavilion. Use l5a_pavilion_mesh.gd first.
extends "l5a_volume_probe.gd"


func _run() -> void:
	await process_frame
	_report.fixture = "VQ-RTL-L5a pavilion"
	_report.checks = {}
	_report.probe_count = COUNT
	_report.volume_bytes = COUNT * STRIDE
	_report.rays_per_probe = 64
	if not RenderingServer.has_method(&"openrc_rt_get_status") or not FileAccess.file_exists("res://pavilion.res"):
		_report.errors.append("Expected scene ray queries and the pavilion fixture")
		_finish()
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 1.7, -12)
	camera.look_at(Vector3(0, 1.5, 0))
	camera.current = true
	var pavilion := MeshInstance3D.new()
	pavilion.mesh = load("res://pavilion.res")
	root.add_child(pavilion)
	_report.mesh_sha256 = FileAccess.get_sha256("res://pavilion.res")
	_report.triangles = floori(pavilion.mesh.surface_get_array_len(0) / 3.0)
	RenderingServer.call(&"instance_set_openrc_rt_caster", pavilion.get_instance(), true)
	_blocks = 1
	_first = Vector3(-2, 0.25, -7)
	_sun_axis = Vector3.UP
	_points = [
		["apron", Vector3(0, 0.35, -6.9), Vector3.UP],
		["edge", Vector3(0, 0.35, -6.0), Vector3.UP],
		["porch", Vector3(0, 0.35, -4.55), Vector3.UP],
		["wall", Vector3(0, 1.25, -3.35), Vector3.FORWARD],
		["post", Vector3(1.1, 1.25, -5.75), Vector3.RIGHT],
		["eaves", Vector3(0, 2.15, -4.55), Vector3.UP],
	]
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	RenderingServer.call(&"openrc_rt_set_debug_flags", 8)
	RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	RenderingServer.call_on_render_thread(_setup_gpu)
	RenderingServer.force_sync()
	await _settle()
	var day := _sample("day")
	_sun_axis = Vector3.FORWARD
	_epoch = 2
	_gather_epoch = 2
	var low := _sample("low")
	_sun_axis = Vector3.UP
	_epoch = 3
	_gather_epoch = 3
	var repeat := _sample("repeat")
	if _report.errors.is_empty():
		_check("porch_shade", day.apron[0] > day.porch[0] and day.apron[4] > day.porch[4])
		_check("low_sun", low.wall[0] > day.wall[0] and low.wall[4] > day.wall[4])
		for point in _points:
			var name: String = point[0]
			_check(name, day[name][3] > 0.0 and day[name] == repeat[name])
	_finish()
