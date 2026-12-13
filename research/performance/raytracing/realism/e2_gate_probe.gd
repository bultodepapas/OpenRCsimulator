## E2a. Same real casters and engine, with and without native gate prediction.
extends SceneTree

const Scene := preload("res://render/ray_tracing/engine_scene.gd")
var _scene := Scene.new()
var _entries: Array[Dictionary] = []
var _batches: Array[Dictionary] = []
var _calls := PackedInt64Array()
var _corrupt := false
var _errors := []
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _engine(method: StringName, args: Array) -> Variant:
	if method == Scene.MARK or method == Scene.COVERAGE:
		_calls.append(args[0].get_id())
		if method == Scene.MARK:
			_calls.append(1 if args[1] else -1)
		else:
			_calls.append(2 if args[1] >= 0 else -2)
	var value: Variant = RenderingServer.callv(method, args)
	if _corrupt and method == Scene.PLAN_GATES:
		return PackedInt64Array([-1])
	return value


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if not RenderingServer.has_method(Scene.PLAN_GATES):
		printerr("No native gate API")
		quit(1)
		return
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.5
	camera.cull_mask = 1
	root.add_child(camera)
	camera.look_at_from_position(Vector3.UP * 6.0, Vector3.ZERO, Vector3.FORWARD)
	camera.current = true
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.basis = camera.basis
	var floor_node := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(12.0, 12.0)
	floor_node.mesh = floor_mesh
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type spatial;
	void fragment() { ALBEDO = vec3(1.0); }
	void light() { DIFFUSE_LIGHT = vec3(ATTENUATION); }"""
	floor_node.material_override = mat
	root.add_child(floor_node)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	root.get_world_3d().environment = env
	for i in 3:
		var box := MeshInstance3D.new()
		box.layers = 2
		box.position = Vector3(float(i - 1) * 2.0, 2, 0)
		if i != 2:
			box.mesh = BoxMesh.new()
		root.add_child(box)
		_entries.append({node = weakref(box), exclusive = true, whole_field = i == 1})
	_entries.append(_entries[0])
	var person := MultiMeshInstance3D.new()
	person.multimesh = MultiMesh.new()
	person.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	person.multimesh.mesh = BoxMesh.new()
	person.multimesh.instance_count = 1
	person.multimesh.set_instance_transform(0, Transform3D(Basis.IDENTITY, Vector3(2, 2, 0)))
	person.layers = 2
	person.set_meta("source_asset", "standing")
	root.add_child(person)
	_batches.append({node = weakref(person), exclusive = false, auto_only = true, whole_field = true})
	_scene.engine = _engine
	var reference := await _series(false)
	var reference_calls := _calls.duplicate()
	_calls.clear()
	var trial := await _series(true)
	if _calls != reference_calls or _calls.is_empty():
		_errors.append("Submission changed")
	for i in trial.size():
		if reference[i].get_data() != trial[i].get_data():
			_errors.append("Image changed at step %d" % i)
		if trial[i].save_png(_out.get_base_dir().path_join(str(i) + ".png")) != OK:
			_errors.append("Save failed")
	var audit: Dictionary = _scene.describe({}).gate_audit
	if audit.errors != 0 or audit.comparisons < 5 or audit.actions < 8:
		_errors.append("Comparison failed " + str(audit))
	_corrupt = true
	_scene.enable(root.get_world_3d())
	_scene.mark_all(_entries, true, _batches)
	if _scene.describe({}).gate_audit.errors != 1:
		_errors.append("Undetected corrupt prediction")
	_scene.disable()
	if RenderingServer.call(Scene.PLAN_GATES, PackedInt64Array([1]), false, false) != PackedInt64Array([-1]):
		_errors.append("Accepted incomplete row")
	var report := {"adapter": RenderingServer.get_video_adapter_name(), "audit": audit,
		"errors": _errors, "images": trial.size(), "submitted_actions": reference_calls.size() >> 1}
	print("E2 ", JSON.stringify(report))
	var file := FileAccess.open(_out, FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	file.close()
	quit(0 if _errors.is_empty() else 1)


func _series(audit: bool) -> Array:
	var images := []
	_scene.whole_field = false
	_scene.audit_gates = audit
	_scene.enable(root.get_world_3d())
	for step in 6:
		_scene.whole_field = step in [1, 2, 3, 4]
		if step == 2:
			_scene.invalidate_gates()
		if step == 3:
			_entries[1].node.get_ref().mesh = BoxMesh.new()
			_scene.invalidate_gates()
		_scene.mark_all(_entries, step == 0 or step == 4, _batches)
		for frame in 12:
			RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var expected: Array = [[0, 0, 1], [1, 0, 0], [1, 0, 0], [1, 0, 0], [0, 0, 1], [1, 1, 1]][step]
		for i in 3:
			if absf(image.get_pixel(480 + 480 * i, 540).r - expected[i]) > 0.05:
				_errors.append("Unexpected shadow at %d/%d" % [step, i])
		images.append(image)
	_scene.disable()
	return images
