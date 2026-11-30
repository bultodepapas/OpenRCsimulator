extends SceneTree

const ENGINE_COMMIT := "cafc17a192acf67903910a68aeb3c076c0907a4b"
const FIXTURE_HASH := "36b46d18b7cd5d1479018d4a773cd70ae6ed2a720b93ce881efc568444939ac2"
const GLASS_NAMES := ["Canopy_PETG_Claro", "Instrumento_Vidrio"]
const OPAQUE := "OpenRC_Opaque_Control"
const BLEND := "OpenRC_Blend_Control"
const EXTENSION := "KHR_materials_transmission"

var errors := PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fixture_path := ""
	var output_path := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="):
			fixture_path = arg.trim_prefix("--fixture=")
		elif arg.begins_with("--out="):
			output_path = arg.trim_prefix("--out=")
		else:
			errors.append("Unexpected argument " + arg)
	if fixture_path.is_empty() or output_path.is_empty():
		printerr("Supply --fixture=<materials.gltf.json> and --out=<fresh JSON output>")
		quit(2)
		return
	if FileAccess.file_exists(output_path):
		printerr("Output exists: " + output_path)
		quit(2)
		return
	var version := Engine.get_version_info()
	var supported := GLTFDocument.get_supported_gltf_extensions()
	var report := {
		"format": "openrc-extra300-material-import-v1",
		"engine": version, "os": OS.get_name(), "display": DisplayServer.get_name(),
		"supported_extensions": Array(supported), "transmission_advertised": supported.has(EXTENSION),
		"fixture_sha256": "", "append_error": null, "mesh_instances": 0, "surfaces": 0,
		"materials": {}, "controls_valid": false, "outcome": "invalid",
	}
	if str(version.get("hash", "")) != ENGINE_COMMIT or str(version.status) != "beta2":
		errors.append("This observation requires the pinned 4.8-beta2 engine commit.")
	if not FileAccess.file_exists(fixture_path):
		errors.append("Fixture is missing.")
	else:
		report.fixture_sha256 = FileAccess.get_sha256(fixture_path)
		if report.fixture_sha256 != FIXTURE_HASH:
			errors.append("Fixture SHA-256 differs from the source-bound control fixture.")
	if errors.is_empty():
		_observe(FileAccess.get_file_as_bytes(fixture_path), report)
	if errors.is_empty():
		_check_observation(report)
	report.errors = Array(errors)
	var out := FileAccess.open(output_path, FileAccess.WRITE)
	if out == null:
		printerr("Could not write report: ", FileAccess.get_open_error())
		quit(2)
		return
	out.store_string(JSON.stringify(report, "\t") + "\n")
	out.close()
	if not errors.is_empty():
		for message: String in errors:
			printerr(message)
		quit(2)
		return
	print("Extra EP material import verified: ", report.outcome)
	quit(0)


func _observe(bytes: PackedByteArray, report: Dictionary) -> void:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	report.append_error = document.append_from_buffer(bytes, "", state)
	if report.append_error != OK:
		errors.append("GLTFDocument.append_from_buffer failed.")
		return
	var scene := document.generate_scene(state)
	if scene == null:
		errors.append("GLTFDocument.generate_scene did not produce a root.")
		return
	var parsed_materials := state.get_materials()
	if parsed_materials.size() != 4:
		errors.append("Expected four material resources in the parser state.")
	var nodes: Array[Node] = [scene]
	nodes.append_array(scene.find_children("*", "MeshInstance3D", true, false))
	for node: Node in nodes:
		if not node is MeshInstance3D:
			continue
		var instance := node as MeshInstance3D
		report.mesh_instances += 1
		if instance.mesh == null:
			errors.append("An emitted MeshInstance3D has no mesh.")
			continue
		for index in instance.mesh.get_surface_count():
			report.surfaces += 1
			var material := instance.get_active_material(index)
			if not material is StandardMaterial3D:
				var class_name_found := material.get_class() if material != null else "null"
				errors.append("Cannot inspect the emitted surface material of class " + class_name_found)
				continue
			var standard := material as StandardMaterial3D
			var key := standard.resource_name
			var expected_index := (GLASS_NAMES + [OPAQUE, BLEND]).find(key)
			if expected_index != index or expected_index >= parsed_materials.size() \
					or parsed_materials[expected_index] != standard:
				errors.append("Emitted surface does not bind its source material resource: " + key)
			if report.materials.has(key):
				errors.append("Duplicate emitted material name: " + key)
				continue
			var c := standard.albedo_color
			if not is_finite(c.r) or not is_finite(c.g) or not is_finite(c.b) \
					or not is_finite(c.a) or not is_finite(standard.roughness):
				errors.append("Non-finite material value for " + key)
				continue
			report.materials[key] = {
				"class": standard.get_class(), "surface": index, "source_material": expected_index,
				"node": str(instance.name),
				"transparency": int(standard.transparency), "refraction_enabled": standard.refraction_enabled,
				"albedo_rgba": [c.r, c.g, c.b, c.a], "roughness": standard.roughness,
			}
	scene.free()


func _check_observation(report: Dictionary) -> void:
	if report.mesh_instances != 1 or report.surfaces != 4 or report.materials.size() != 4:
		errors.append("Expected one emitted mesh with four separately identifiable material surfaces.")
		return
	for name: String in GLASS_NAMES + [OPAQUE, BLEND]:
		if not report.materials.has(name):
			errors.append("Missing emitted source/control material: " + name)
	if not errors.is_empty():
		return
	var opaque: Dictionary = report.materials[OPAQUE]
	var blend: Dictionary = report.materials[BLEND]
	if not _opaque_signature(opaque):
		errors.append("Opaque control did not yield disabled transparency, alpha one and refraction off.")
	if blend.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS \
			or not is_equal_approx(float(blend.albedo_rgba[3]), 0.25) or blend.refraction_enabled:
		errors.append("BLEND control failed its alpha-depth-prepass, alpha 0.25 or refraction oracle.")
	# The importer transforms glTF linear RGB to sRGB when setting its albedo resource.
	var canopy_color := Color(0.93, 0.95, 0.97, 1.0).linear_to_srgb()
	var instrument_color := Color(0.95, 0.96, 0.97, 1.0).linear_to_srgb()
	for name: String in [OPAQUE, BLEND, GLASS_NAMES[0], GLASS_NAMES[1]]:
		var a: Array = report.materials[name].albedo_rgba
		var expected := instrument_color if name == GLASS_NAMES[1] else canopy_color
		if absf(float(a[0]) - expected.r) > 0.0001 or absf(float(a[1]) - expected.g) > 0.0001 \
				or absf(float(a[2]) - expected.b) > 0.0001:
			errors.append("Albedo RGB did not identify the expected material: " + name)
	if not errors.is_empty():
		return
	report.controls_valid = true
	var opaque_count := 0
	for name: String in GLASS_NAMES:
		if _opaque_signature(report.materials[name]):
			opaque_count += 1
	report.source_opaque_signatures = opaque_count
	if opaque_count == 2:
		report.outcome = "both_source_glasses_have_opaque_signature"
	elif opaque_count == 0:
		report.outcome = "neither_source_glass_has_opaque_signature"
	else:
		report.outcome = "mixed_source_glass_signatures"


func _opaque_signature(record: Dictionary) -> bool:
	return record.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
			and is_equal_approx(float(record.albedo_rgba[3]), 1.0) and not record.refraction_enabled
