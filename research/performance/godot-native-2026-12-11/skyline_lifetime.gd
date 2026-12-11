## Audit characterization of SUN-09 source ownership and task retirement on the pinned build.
## Calls the actual prior directly. No frame-time, memory allocator or GPU measurements.
extends SceneTree

const Glare := preload("res://render/landscape_upgrade/sun_glare.gd")
const Skyline := preload("res://render/sun/skyline.gd")
const DIR := Vector3.FORWARD
const RADIUS := 0.005

var _failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for mode: String in ["lens_only", "resume", "exit_during_lens"]:
		var refs := await _case(mode)
		await process_frame
		var live := 0
		for ref: WeakRef in refs:
			if ref.get_ref() != null:
				live += 1
		_check(live == 0, mode + " mesh lifetime after dropping the field")
		print("LIFETIME_RELEASE ", mode, " ", live)
	if _failures.is_empty():
		print("SKYLINE_LIFETIME_OK")
	else:
		print("LIFETIME_MISMATCH ", JSON.stringify(_failures))
	quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures.append(label)


func _obstacle(field: Node3D, height: float, subdivisions: int) -> BoxMesh:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2, height, 2)
	box.subdivide_width = subdivisions
	box.subdivide_height = subdivisions
	box.subdivide_depth = subdivisions
	node.mesh = box
	node.position = Vector3(0, height * 0.5, -10)
	field.add_child(node)
	_check(Skyline.capture_source(node, node.global_transform), "source captured")
	return box


func _sources(meshes: Array[BoxMesh]) -> Array:
	var count := 0
	var vertices := 0
	var indices := 0
	for mesh: BoxMesh in meshes:
		if mesh.has_meta(Skyline.SOURCE_META):
			var source: Array = mesh.get_meta(Skyline.SOURCE_META)
			count += 1
			vertices += source[0].size()
			indices += source[1].size()
	return [count, vertices, indices]


func _case(mode: String) -> Array[WeakRef]:
	var scene := Node3D.new()
	root.add_child(scene)
	var field := Node3D.new()
	field.name = "Field"
	scene.add_child(field)
	var camera := Camera3D.new()
	camera.position = Vector3.UP * 1.6
	scene.add_child(camera)
	var glare := Glare.new()
	scene.add_child(glare)
	glare.set_process(false)
	# The low box qualifies at preload and is skipped at the pilot's eye height.
	var meshes: Array[BoxMesh] = [_obstacle(field, 1.0, 0), _obstacle(field, 4.0, 10)]
	var refs: Array[WeakRef] = [weakref(meshes[0]), weakref(meshes[1])]
	var initial := _sources(meshes)
	var record := {"mode": mode, "preload": initial}
	for i in 60:
		glare._skyline_prior(camera, DIR, RADIUS, false)
	record["lens"] = _sources(meshes)
	_check(initial[0] == 2 and record.lens == initial and glare.skyline() == null, mode + " lens start")
	var sky: Skyline
	if mode != "lens_only":
		glare._skyline_prior(camera, DIR, RADIUS, true)
		sky = glare.skyline()
		_check(sky != null and sky._task >= 0 and not sky.done, mode + " eye submission")
		if sky != null and sky._task >= 0:
			var first := sky._task
			# Observe completion without reaping the task from the probe.
			for i in 60:
				glare._skyline_prior(camera, DIR, RADIUS, false)
				await process_frame
			var held := glare.skyline() == sky and sky._task == first and not sky.done
			record["completed_unreaped"] = held and WorkerThreadPool.is_task_completed(first)
			record["interrupted"] = _sources(meshes)
			_check(record.completed_unreaped and record.interrupted == initial, mode + " interrupted")
			if mode == "resume":
				var batches := 1
				for i in 300:
					var before := sky._task
					glare._skyline_prior(camera, DIR, RADIUS, true)
					if sky.done:
						break
					if sky._task >= 0 and sky._task != before:
						batches += 1
					await process_frame
				record["task_ids_seen"] = batches
				record["resumed"] = _sources(meshes)
				_check(glare.skyline() == sky and sky.done and sky._task == -1 and batches > 1, "same build completed")
				_check(meshes[0].has_meta(Skyline.SOURCE_META) and not meshes[1].has_meta(Skyline.SOURCE_META), "selective cleanup")
	glare.free()
	record["task_after_exit"] = sky._task if sky != null else -1
	record["after_glare_exit"] = _sources(meshes)
	_check(record.task_after_exit == -1, mode + " task reaped")
	_check(record.after_glare_exit == (record.resumed if mode == "resume" and record.has("resumed") else initial), mode + " exit")
	print("LIFETIME_CASE ", JSON.stringify(record))
	scene.free()
	return refs
