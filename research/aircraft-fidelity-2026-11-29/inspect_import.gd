extends SceneTree
## AS-VF-00: inspect packed geometry in an isolated, headless import project.
## This does not measure rendering, GPU memory, FPS, or visual quality.

var manifest_path := ""
var output_path := ""
var failures: Array[String] = []


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--manifest="):
			manifest_path = argument.trim_prefix("--manifest=")
		elif argument.begins_with("--out="):
			output_path = argument.trim_prefix("--out=")
	if manifest_path.is_empty() or output_path.is_empty() or FileAccess.file_exists(output_path):
		printerr("Pass --manifest=<file.json> and --out=<new file.json>")
		quit(2)
		return
	call_deferred("_run")


func _surface(mesh: ArrayMesh, index: int) -> Dictionary:
	var data: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), index)
	var vertices := int(data.get("vertex_count", 0))
	var indices := int(data.get("index_count", 0))
	if int(data.get("primitive", -1)) != Mesh.PRIMITIVE_TRIANGLES:
		failures.append("Probe requires triangle-list surfaces; found primitive " + str(data.get("primitive", -1)))
	var index_width := 2 if vertices <= 65536 else 4
	var triangles := int((indices if indices > 0 else vertices) / 3.0)
	var lods: Array = []
	var lod_bytes := 0
	var minimum := triangles
	for raw_lod: Dictionary in data.get("lods", []):
		var bytes: PackedByteArray = raw_lod.get("index_data", PackedByteArray())
		var count := int(bytes.size() / float(index_width))
		if bytes.size() % index_width != 0 or count % 3 != 0:
			failures.append("Invalid triangle LOD packed index length")
		var lod_triangles := int(count / 3.0)
		minimum = mini(minimum, lod_triangles)
		lod_bytes += bytes.size()
		lods.append({"edge_length": raw_lod.get("edge_length", 0.0),
			"triangles": lod_triangles, "index_bytes": bytes.size()})
	var vertex_data: PackedByteArray = data.get("vertex_data", PackedByteArray())
	var attribute_data: PackedByteArray = data.get("attribute_data", PackedByteArray())
	var skin_data: PackedByteArray = data.get("skin_data", PackedByteArray())
	var index_data: PackedByteArray = data.get("index_data", PackedByteArray())
	return {"surface": index, "primitive": data.get("primitive", -1),
		"vertices": vertices, "triangles": triangles, "format": data.get("format", 0),
		"vertex_bytes": vertex_data.size(), "attribute_bytes": attribute_data.size(),
		"skin_bytes": skin_data.size(), "base_index_bytes": index_data.size(),
		"lod_index_bytes": lod_bytes, "index_width": index_width,
		"minimum_lod_triangles": minimum, "lods": lods}


func _mesh_summary(mesh: ArrayMesh) -> Dictionary:
	var surfaces: Array = []
	var totals := {"surfaces": mesh.get_surface_count(), "triangles": 0, "vertices": 0,
		"surfaces_with_lods": 0, "minimum_lod_triangles": 0, "packed_geometry_bytes": 0,
		"vertex_attribute_skin_bytes": 0, "base_index_bytes": 0, "lod_index_bytes": 0}
	for index in mesh.get_surface_count():
		var row := _surface(mesh, index)
		surfaces.append(row)
		for key in ["triangles", "vertices", "minimum_lod_triangles", "base_index_bytes", "lod_index_bytes"]:
			totals[key] += row[key]
		totals.surfaces_with_lods += int(not row.lods.is_empty())
		totals.vertex_attribute_skin_bytes += row.vertex_bytes + row.attribute_bytes + row.skin_bytes
		totals.packed_geometry_bytes += row.vertex_bytes + row.attribute_bytes + row.skin_bytes + row.base_index_bytes + row.lod_index_bytes
	return {"totals": totals, "surfaces": surfaces}


func _collect(node: Node, records: Array, seen: Dictionary, seen_shadows: Dictionary) -> void:
	if node is MeshInstance3D:
		var instance := node as MeshInstance3D
		if instance.mesh is ArrayMesh:
			var mesh := instance.mesh as ArrayMesh
			var first := not seen.has(mesh.get_instance_id())
			seen[mesh.get_instance_id()] = true
			var record := _mesh_summary(mesh)
			record["node"] = str(instance.name)
			record["first_resource_use"] = first
			record["first_shadow_resource_use"] = false
			if mesh.shadow_mesh != null:
				record.first_shadow_resource_use = not seen_shadows.has(mesh.shadow_mesh.get_instance_id())
				seen_shadows[mesh.shadow_mesh.get_instance_id()] = true
			record["shadow"] = _mesh_summary(mesh.shadow_mesh) if mesh.shadow_mesh != null else {}
			records.append(record)
		else:
			failures.append("Unexpected non-ArrayMesh: " + str(instance.name))
	for child in node.get_children():
		_collect(child, records, seen, seen_shadows)


func _scene_summary(scene: Node) -> Dictionary:
	var meshes: Array = []
	var seen := {}
	var seen_shadows := {}
	_collect(scene, meshes, seen, seen_shadows)
	var totals := {"mesh_instances": meshes.size(), "unique_mesh_resources": seen.size(),
		"surfaces": 0, "triangles": 0, "vertices": 0, "surfaces_with_lods": 0,
		"minimum_lod_triangles": 0, "unique_packed_geometry_bytes": 0,
		"unique_vertex_attribute_skin_bytes": 0, "unique_lod_index_bytes": 0,
		"shadow_mesh_instances": 0, "unique_shadow_mesh_resources": seen_shadows.size(), "unique_shadow_packed_bytes": 0}
	for record: Dictionary in meshes:
		for key in ["surfaces", "triangles", "vertices", "surfaces_with_lods", "minimum_lod_triangles"]:
			totals[key] += record.totals[key]
		if record.first_resource_use:
			totals.unique_packed_geometry_bytes += record.totals.packed_geometry_bytes
			totals.unique_vertex_attribute_skin_bytes += record.totals.vertex_attribute_skin_bytes
			totals.unique_lod_index_bytes += record.totals.lod_index_bytes
		if not record.shadow.is_empty():
			totals.shadow_mesh_instances += 1
			if record.first_shadow_resource_use:
				totals.unique_shadow_packed_bytes += record.shadow.totals.packed_geometry_bytes
	return {"totals": totals, "meshes": meshes}


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	var records: Array = []
	for entry: Dictionary in manifest.get("cases", []):
		var record := {"case": entry.id, "source": entry.source, "route": entry.route}
		var scene: Node
		var begin := Time.get_ticks_usec()
		if entry.route == "editor_import":
			var packed := ResourceLoader.load(entry.resource) as PackedScene
			if packed == null:
				failures.append("Could not load " + str(entry.resource))
				continue
			scene = packed.instantiate()
		else:
			var document := GLTFDocument.new()
			var state := GLTFState.new()
			var error := document.append_from_file(ProjectSettings.globalize_path(entry.resource), state)
			if error != OK:
				failures.append("Runtime GLTF parse failed: %s (%s)" % [entry.resource, error])
				continue
			if entry.route == "runtime_explicit_lods":
				var simplify_begin := Time.get_ticks_usec()
				for gltf_mesh: GLTFMesh in state.get_meshes():
					var importer_mesh := gltf_mesh.get_mesh()
					if importer_mesh != null:
						importer_mesh.generate_lods(20.0, 0.0, [])
				record["synchronous_generate_lods_ms"] = (Time.get_ticks_usec() - simplify_begin) / 1000.0
			scene = document.generate_scene(state)
		if scene == null:
			failures.append("No scene for " + str(entry.id))
			continue
		record["single_observation_load_and_build_ms"] = (Time.get_ticks_usec() - begin) / 1000.0
		record.merge(_scene_summary(scene))
		records.append(record)
		scene.free()
	var result := {"schema": "openrc-aircraft-import-census-v1", "source_commit": manifest.source_commit,
		"engine": Engine.get_version_info(), "os": OS.get_name(), "architecture": Engine.get_architecture_name(),
		"display_driver": DisplayServer.get_name(), "gpu_performance_measured": false,
		"notes": ["Packed buffer bytes in headless storage; not GPU residency.",
			"Minimum LOD is a sum of each surface's smallest stored index list, not a camera-selected draw count.",
			"Load/build observations are single sequential samples, not a benchmark or a platform qualification.",
			"Runtime GLTFDocument probes are generic engine capability probes, not the custom Creator admission/build path."],
		"cases": records, "failures": failures}
	var output := FileAccess.open(output_path, FileAccess.WRITE)
	if output == null:
		printerr("Could not write " + output_path)
		quit(2)
		return
	output.store_string(JSON.stringify(result, "\t") + "\n")
	output.close()
	print("Aircraft import census: %d cases, %d failed" % [records.size(), failures.size()])
	quit(0 if failures.is_empty() and records.size() == manifest.cases.size() else 1)
