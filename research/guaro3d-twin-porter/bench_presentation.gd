extends SceneTree
## Isolated presentation timings; not a full-flight FPS or target GPU benchmark.
const Airplane := preload("res://render/airplane.gd")
const Blur := preload("res://render/propeller_blur.gd")
const ID := "guaro3d-twin-porter"
const ITERATIONS := 30000


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var output := ""
	var blur_script: Script = Blur
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
		if arg.begins_with("--blur-script="): blur_script = load(arg.trim_prefix("--blur-script="))
	if output.is_empty() or FileAccess.file_exists(output):
		push_error("Supply a new --out= report")
		quit(1)
		return
	var report := {format = "openrc-gtp-presentation-bench-v1", iterations = ITERATIONS,
		engine = Engine.get_version_info().string, os = OS.get_name(),
		processor = OS.get_processor_name(), rendering_driver = RenderingServer.get_current_rendering_driver_name(),
		method = "Seven sequential instances; samples 2-7 are warm; no simulation or rendered frame timing",
		sources = {}, disc_geometry = [],
		glb_sha256 = FileAccess.get_sha256("res://assets/aircraft/guaro3d-twin-porter/guaro3d-twin-porter.glb"),
		build_ms = [], blur_attach_ms = [], spin_us_per_operation = [], blur_us_per_operation = []}
	for path: String in ["res://render/airplane.gd", "res://render/propeller_blur.gd", "res://aircraft/synchronized_propeller.gd", get_script().resource_path]:
		report.sources[path] = FileAccess.get_sha256(path)
	report.blur_script = {path = blur_script.resource_path, sha256 = FileAccess.get_sha256(blur_script.resource_path)}
	for sample in 7:
		var start := Time.get_ticks_usec()
		var airplane := Airplane.build(ID)
		var built_us := Time.get_ticks_usec() - start
		if airplane.is_empty():
			push_error("Model did not build")
			quit(1)
			return
		root.add_child(airplane.root)
		var holder := Node3D.new()
		root.add_child(holder)
		start = Time.get_ticks_usec()
		var observer: Node3D = blur_script.attach(airplane, null, holder)
		var attach_us := Time.get_ticks_usec() - start
		var primary: Node3D = airplane.propeller
		for i in 1000: primary.rotation.z = i * .017
		start = Time.get_ticks_usec()
		for i in ITERATIONS: primary.rotation.z = i * .017
		var spin_us := Time.get_ticks_usec() - start
		observer.update(6000)
		start = Time.get_ticks_usec()
		for i in ITERATIONS: observer.update(6000)
		var blur_us := Time.get_ticks_usec() - start
		if not primary.basis.is_equal_approx(airplane.visual_propellers[1].basis):
			push_error("Rotor synchronization changed")
			quit(1)
			return
		report.build_ms.append(built_us / 1000.0)
		report.blur_attach_ms.append(attach_us / 1000.0)
		report.spin_us_per_operation.append(float(spin_us) / ITERATIONS)
		report.blur_us_per_operation.append(float(blur_us) / ITERATIONS)
		if sample == 0:
			for rotor_observer: Node3D in observer._rotor_observers:
				var vertices := 0
				var indices := 0
				var array_bytes := 0
				var mesh: ArrayMesh = rotor_observer._disc.mesh
				for surface in mesh.get_surface_count():
					var arrays := mesh.surface_get_arrays(surface)
					vertices += arrays[Mesh.ARRAY_VERTEX].size()
					if arrays[Mesh.ARRAY_INDEX] != null: indices += arrays[Mesh.ARRAY_INDEX].size()
					for slot: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX]:
						if arrays[slot] != null: array_bytes += arrays[slot].to_byte_array().size()
				report.disc_geometry.append({vertices = vertices, indices = indices, logical_array_bytes = array_bytes,
					surfaces = mesh.get_surface_count()})
		holder.free()
		airplane.root.free()
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write timing report")
		quit(1)
		return
	file.store_string(JSON.stringify(report,"\t") + "\n")
	file.close()
	print("GTP_PRESENTATION_BENCH_OK ", JSON.stringify(report))
	quit(0)
