## P2 frozen linear film. Ten orthographic cards in a 1920x1080 frame.
extends "l5a_volume_probe.gd"

const WIDTH := 1920
const ROWS := 16
const STEP := 32
var _rows := ROWS
var _resolve := false
var _identity: Dictionary = {}
var _accepted: Dictionary = {}
var _samples := 0
var _seed := 0


func _run() -> void:
	await process_frame
	_report.fixture = "VQ-RTL-P2"
	_report.checks = {}
	_report.crop = [0,532,WIDTH,ROWS]
	if not RenderingServer.has_method(&"openrc_rt_get_status"):
		_report.errors.append("Missing scene queries")
		_finish()
		return
	if "--film" in OS.get_cmdline_user_args():
		_rows = 1080
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.6
	root.add_child(camera)
	camera.look_at_from_position(Vector3(0,4,0),Vector3.ZERO,Vector3.FORWARD)
	camera.current = true
	var roof := _wall(Vector3(-2.56,0.61,0),Vector3(1.28,0.02,2))
	_wall(Vector3(-3.19,0.3,0),Vector3(0.02,0.6,2))
	_wall(Vector3(0.32,0.51,0),Vector3(0.04,0.02,1))
	_wall(Vector3(1.6,0.81,0),Vector3(0.24,0.02,1))
	RenderingServer.call(&"openrc_rt_set_engine_scene",root.get_world_3d().scenario,true)
	RenderingServer.call(&"openrc_rt_set_debug_flags",8)
	RenderingServer.call(&"openrc_rt_set_scene",RID(),Vector3.UP,0.0,1,PackedVector4Array(),0)
	RenderingServer.call_on_render_thread(_setup_gpu)
	RenderingServer.force_sync()
	await _settle()
	_identity = {"camera": camera.global_transform,"lighting": Color.WHITE,"material": 1,
			"weather": 1,"tick": 360,"geometry": roof.global_transform,"world": 1,"pose": 0}
	if _report.errors.is_empty():
		var first := _expose(37,1)
		_expose(37,7)
		if _rows == 1080 and _report.errors.is_empty():
			_export_film()
		_expose(109,8)
		var repeat := _expose(37,1)
		_check("independent_restart",not first.is_empty() and first == repeat)
		var snapshot := _identity.duplicate(true)
		for field: String in ["material","weather","tick","world","pose"]:
			_identity[field] += 1
			var reset := _expose(37,1)
			_check(field,reset == first and _samples == STEP)
		_identity.lighting = Color.BLACK
		var dark := _expose(37,1)
		if not dark.is_empty():
			_check("lighting",_samples == STEP and dark[1][0] == 0 and dark[28][0] == 2.0)
		_identity.lighting = Color.WHITE
		camera.position.x = 0.08
		_identity.camera = camera.global_transform
		var moved := _expose(37,1)
		if not moved.is_empty():
			_check("camera",_samples == STEP and moved[16][0] > 0.99)
		camera.position.x = 0.0
		_identity = snapshot
		_expose(37,1)
		roof.position.y += 3.0
		_identity.geometry = roof.global_transform
		await _settle()
		var uncovered := _expose(37,1)
		if not uncovered.is_empty() and not first.is_empty():
			_check("geometry",_samples == STEP and uncovered[4][0] > first[4][0]+0.2)
	_finish()


func _setup_gpu() -> void:
	_rd = RenderingServer.get_rendering_device()
	var source := RDShaderSource.new()
	source.source_compute = FileAccess.get_file_as_string("res://realism/p2_frozen.glslinc")
	var spirv := _rd.shader_compile_spirv_from_source(source,false)
	if not spirv.compile_error_compute.is_empty():
		_report.errors.append(spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv,"P2 linear film")
	if _shader.is_valid():
		_pipeline = _rd.compute_pipeline_create(_shader)
	_hits = _rd.storage_buffer_create(WIDTH*_rows*16)
	if not _pipeline.is_valid() or not _hits.is_valid():
		_report.errors.append("Missing film resources")


func _dispatch(result: Dictionary) -> void:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var tlas: RID = status.get("material_probe_tlas",RID())
	var generation := int(status.get("material_probe_generation",0))
	if not tlas.is_valid() or generation <= 0 or generation != status.get("material_probe_attempt") \
			or status.get("material_probe_count") != _blocks:
		result.error = "Missing current scene"
		return
	var bindings: Array[RDUniform] = [
			_uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE,0,tlas),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,1,_hits)]
	var group := _rd.uniform_set_create(bindings,_shader,0)
	if not group.is_valid():
		result.error = "Missing film bindings"
		return
	var params := PackedInt32Array([_samples,0 if _resolve else STEP,_seed,540-(_rows >> 1)]).to_byte_array()
	var light: Color = _accepted.lighting
	params.append_array(PackedFloat32Array([light.r,light.g,light.b,_accepted.camera.origin.x]).to_byte_array())
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list,_pipeline)
	_rd.compute_list_bind_uniform_set(list,group,0)
	_rd.compute_list_set_push_constant(list,params,32)
	_rd.compute_list_dispatch(list,240,_rows >> 3,1)
	_rd.compute_list_end()
	if _resolve:
		result.image = _rd.buffer_get_data(_hits)
	else:
		result.film = _rd.buffer_get_data(_hits,(_rows-ROWS)*8*WIDTH,ROWS*WIDTH*16).to_float32_array()
	_rd.free_rid(group)


func _expose(seed_value: int, batches: int) -> Array:
	if not _report.errors.is_empty():
		return []
	if _accepted != _identity or _seed != seed_value:
		_samples = 0
		_seed = seed_value
		_accepted = _identity.duplicate(true)
	var pixels: PackedFloat32Array
	for batch in batches:
		var data := _read_gpu()
		if data.has("error"):
			_report.errors.append(data.error)
			return []
		_samples += STEP
		pixels = data.film
	var patches := []
	for i in 10:
		for offset in [48,96,144]:
			var x: int = i*192 + offset
			var rgb := [0.0,0.0,0.0]
			for row in range(4,12):
				for column in range(x-8,x+8):
					var start := 4*(row*WIDTH+column)
					if pixels[start+3] != _samples:
						_report.errors.append("Film count mismatch")
						return []
					for c in 3:
						rgb[c] += pixels[start+c] / (128.0*_samples)
			patches.append(rgb)
	if _report.captures.size() < 3:
		_report.captures.append({"seed": _seed,"samples": _samples,"patches": patches})
	return patches


func _export_film() -> void:
	var path := _out.get_basename() + ".exr"
	if FileAccess.file_exists(path):
		_report.errors.append("Film destination already exists")
		return
	_resolve = true
	var data := _read_gpu()
	_resolve = false
	_samples = 0
	if data.has("error") or data.image.size() != WIDTH*_rows*16:
		_report.errors.append("Missing resolved film")
		return
	var image := Image.create_from_data(WIDTH,_rows,false,Image.FORMAT_RGBAF,data.image)
	if image.save_exr(path) != OK:
		_report.errors.append("Cannot write film")
		return
	_report.film_sha256 = FileAccess.get_sha256(path)
	_report.film_pixels = [WIDTH,_rows]
	_check("hdr",image.get_pixel(1824,540).r == 2 and image.get_pixel(1008,540).r == 1)
