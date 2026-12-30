extends SceneTree

const Registry := preload("res://aircraft/model_registry.gd")
const ExportProofs := preload("res://addons/aircraft_contract/export_plugin.gd")
const OverlayProof := preload("res://aircraft/overlay_source_proof.gd")
const OverlayCustomization := preload("res://aircraft/customization_overlay.gd")
const PresentationSources := preload("res://render/presentation_sources.gd")
const ElectricSkin := preload("res://aircraft/stik_electric_skin.gd")
const SharedSkin := preload("res://aircraft/procedural_skin.gd")
const CustomSkin := preload("res://aircraft/custom_skin.gd")
const PACKAGE_PROOF_PATH := "res://data/aircraft_models/package_proofs.json"
const PACKAGE_PROOF_FORMAT := "openrc-aircraft-model-package v2"
const TEMP_ROOT := "user://aircraft-package-proof-tests"

var _checks := 0
var _failures := 0
var _created_files: PackedStringArray = []
var _created_dir := ""


class SceneLoadSpy extends ResourceFormatLoader:
	var imported_path := ""
	var loads := 0
	func _get_recognized_extensions() -> PackedStringArray:
		return PackedStringArray(["scn", "glb"])
	func _recognize_path(path: String, _type: StringName) -> bool:
		return path == imported_path
	func _exists(path: String) -> bool:
		return path == imported_path
	func _get_resource_type(path: String) -> String:
		return "PackedScene" if path == imported_path else ""
	func _handles_type(type: StringName) -> bool:
		return type == &"PackedScene"
	func _load(_path: String, _original_path: String, _use_sub_threads: bool, _cache_mode: int) -> Variant:
		loads += 1
		return PackedScene.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var case_name := _argument_value(args, "--case=")
	if not case_name.is_empty():
		_run_case(case_name, _argument_value(args, "--pack="))
		print("Aircraft package proof child: %s, %d failures" % [case_name, _failures])
		quit(1 if _failures > 0 else 0)
		return
	_run_parent()


func _run_parent() -> void:
	var families: Array = ExportProofs._model_families_for_export()
	_check("export includes current and historical MoonRunner families", families.has("moonrunner-x99") and families.has("skywalker-x8"))
	_check("each export model family is unique", families.count("moonrunner-x99") == 1 and families.count("skywalker-x8") == 1)
	_check("export includes the electric overlay exactly once", families.count("stik-electric-6s") == 1)
	_check("export includes the A-10 family exactly once", families.count("a10-thunderbolt") == 1)
	_check("export includes the Impulso XL family exactly once", families.count("impulso-xl") == 1)
	_check("export includes the Twin Porter family exactly once", families.count("guaro3d-twin-porter") == 1)
	var scratch := OS.get_environment("OPENRC_MODEL_PROOF_SCRATCH")
	var temp_dir := (scratch.path_join("aircraft-package-proof-tests") if not scratch.is_empty() else TEMP_ROOT) + "-" + str(Time.get_ticks_usec())
	_created_dir = ProjectSettings.globalize_path(temp_dir)
	var cases: Array[Dictionary] = [
		{"name": "invalid_json", "marker": "{"},
		{"name": "empty_files", "marker": JSON.stringify({"format": PACKAGE_PROOF_FORMAT, "files": {}})},
		{"name": "unsafe_source", "marker": _marker({"../outside": "res://data/aircraft_models/proofs/unused.bin"})},
		{"name": "wrong_destination", "marker": _marker({"res://aircraft/model_registry.gd": "res://data/aircraft_models/proofs/wrong.bin"})},
		{"name": "missing_proof", "marker": _marker({"res://aircraft/model_registry.gd": _expected_proof_path("res://aircraft/model_registry.gd")})},
	]
	for test_case: Dictionary in cases:
		var pack_path := _build_pack(temp_dir, str(test_case.name), str(test_case.marker), true)
		_run_child(str(test_case.name), pack_path)
	var lazy_pack := _build_pack(temp_dir, "deferred_glb", "", true)
	_run_child("deferred_glb", lazy_pack)
	var porter_pack := _build_pack(temp_dir, "deferred_porter_glb", "", true)
	_run_child("deferred_porter_glb", porter_pack)
	for case_name: String in ["electric_proofs", "electric_missing_proof", "electric_missing_skin_proof", "electric_missing_mapping_proof", "electric_changed_skin_proof"]:
		var electric_pack := _build_pack(temp_dir, case_name, "", true)
		_run_child(case_name, electric_pack)
	# Keep this last: it mounts an exported-project sentinel without a marker in a fresh process.
	var missing_pack := _build_pack(temp_dir, "missing_marker", "", true)
	_run_child("missing_marker", missing_pack)
	_cleanup()
	print("Aircraft package proofs: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _run_child(case_name: String, pack_path: String) -> void:
	var output: Array = []
	var child_log_path := _created_dir.path_join("child-%s.log" % case_name)
	_created_files.append(child_log_path)
	var command := PackedStringArray([
		"--headless",
		"--path",
		ProjectSettings.globalize_path("res://"),
		"--log-file",
		child_log_path,
		"--script",
		"res://tests/test_aircraft_package_proofs.gd",
		"--",
		"--case=" + case_name,
		"--pack=" + pack_path,
	])
	var exit_code := OS.execute(OS.get_executable_path(), command, output, true)
	var detail := "\n".join(output)
	if exit_code != 0 and FileAccess.file_exists(child_log_path):
		var log_file := FileAccess.open(child_log_path, FileAccess.READ)
		if log_file != null:
			detail += "\n" + log_file.get_as_text()
	_check("isolated marker case runs: " + case_name, exit_code == 0, detail)


func _run_case(case_name: String, pack_path: String) -> void:
	if pack_path.is_empty() or not ProjectSettings.load_resource_pack(pack_path, true):
		_check("test PCKPacker overlay mounts: " + case_name, false, pack_path)
		return
	_check("export sentinel exists in overlay: " + case_name, FileAccess.file_exists("res://project.binary"))
	if case_name in ["deferred_glb", "deferred_porter_glb"]:
		_check_deferred_glb("guaro3d-twin-porter" if case_name == "deferred_porter_glb" else "f4u-corsair-250")
		return
	if case_name in ["electric_proofs", "electric_missing_proof", "electric_missing_skin_proof", "electric_missing_mapping_proof", "electric_changed_skin_proof"]:
		var electric: Dictionary = Registry.describe("stik-electric-6s")
		if case_name == "electric_proofs":
			_check("electric model resolves from packaged source proofs", electric.get("ok", false), str(electric.get("errors", [])))
			var companion: Dictionary = OverlayCustomization.describe("stik-electric-6s")
			_check("electric companion resolves with packaged presentation proofs", companion.get("ok", false), str(companion.get("errors", [])))
			_check("electric paint resolves with packaged adapter proofs", ElectricSkin.identity(ElectricSkin.FAMILY) == CustomSkin.ELECTRIC_STIK_CURRENT_PAINT_IDENTITY
				and CustomSkin.base_identity(ElectricSkin.FAMILY) == CustomSkin.ELECTRIC_STIK_TEMPLATE_IDENTITY)
		elif case_name == "electric_missing_proof":
			_check("electric model rejects an omitted packaged proof", not electric.get("ok", false) and _has_code(electric, "MODEL_PACKAGE_PROOF_MISSING"), str(electric))
		else:
			_check("electric model remains verified in paint-proof mutation", electric.get("ok", false), str(electric.get("errors", [])))
			_check("electric paint rejects the changed or missing adapter proof", CustomSkin.base_identity(ElectricSkin.FAMILY).is_empty(), ElectricSkin.identity(ElectricSkin.FAMILY))
		return
	var result: Dictionary = Registry._read_package_proofs()
	var expected_code := "MODEL_PACKAGE_PROOF_INVALID"
	if case_name in ["missing_marker", "missing_proof"]:
		expected_code = "MODEL_PACKAGE_PROOF_MISSING"
	_check("proof loader rejects " + case_name, not result.get("ok", true) and _has_code(result, expected_code), str(result))


func _build_pack(temp_dir: String, case_name: String, marker: String, include_sentinel: bool) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(temp_dir))
	var pack_path := temp_dir.path_join(case_name + ".pck")
	var packer := PCKPacker.new()
	var error: Error = packer.pck_start(ProjectSettings.globalize_path(pack_path))
	_check("PCKPacker starts " + case_name, error == OK, error_string(error))
	if error != OK:
		return ""
	if include_sentinel:
		var sentinel_source := _write_source(temp_dir, case_name + "-project-binary", "test sentinel")
		if sentinel_source.is_empty():
			return ""
		error = packer.add_file("res://project.binary", sentinel_source)
		_check("PCKPacker adds export sentinel: " + case_name, error == OK, error_string(error))
		if error != OK:
			return ""
	var proof_marker := marker
	if case_name in ["electric_proofs", "electric_missing_proof", "electric_missing_skin_proof", "electric_missing_mapping_proof", "electric_changed_skin_proof"]:
		var packaged := _add_electric_proofs(packer, temp_dir, case_name)
		if not packaged.get("ok", false): return ""
		proof_marker = str(packaged.marker)
	if not proof_marker.is_empty():
		var marker_source := _write_source(temp_dir, case_name + "-marker", proof_marker)
		if marker_source.is_empty():
			return ""
		error = packer.add_file(PACKAGE_PROOF_PATH, marker_source)
		_check("PCKPacker adds marker: " + case_name, error == OK, error_string(error))
		if error != OK:
			return ""
	if case_name in ["deferred_glb", "deferred_porter_glb"]:
		var family := "guaro3d-twin-porter" if case_name == "deferred_porter_glb" else "f4u-corsair-250"
		var asset: Dictionary = _model_asset(family)
		var receipt := Registry.package_receipt(asset.path, FileAccess.get_sha256(asset.path)).get_string_from_utf8()
		error = packer.add_file(_expected_proof_path(asset.path), _write_source(temp_dir, case_name + "-receipt", receipt))
		_check("PCKPacker adds the GLB receipt: " + family, error == OK, error_string(error))
		if error != OK: return ""
	error = packer.flush()
	_check("PCKPacker flushes " + case_name, error == OK, error_string(error))
	if error != OK:
		return ""
	var absolute_pack_path := ProjectSettings.globalize_path(pack_path)
	_created_files.append(absolute_pack_path)
	return absolute_pack_path


func _add_electric_proofs(packer: PCKPacker, temp_dir: String, case_name: String) -> Dictionary:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/aircraft_model_overlays/stik-electric-6s.json"))
	var sources := {}
	for record: Dictionary in [manifest.source_registry, manifest.geometry.source]: sources[str(record.path)] = true
	for record: Dictionary in manifest.authoring_sources + manifest.dependencies: sources[str(record.path)] = true
	for source: String in OverlayProof.source_paths("stik-electric-6s"): sources[source] = true
	sources[ElectricSkin.SCRIPT_PATH] = true
	sources[SharedSkin.SCRIPT_PATH] = true
	var files := {}
	for source: String in sources:
		if case_name == "electric_missing_proof" and source == "res://aircraft/stik_electric_model.gd": continue
		if case_name == "electric_missing_skin_proof" and source == ElectricSkin.SCRIPT_PATH: continue
		if case_name == "electric_missing_mapping_proof" and source == SharedSkin.SCRIPT_PATH: continue
		var input := source if source.begins_with("res://") else ProjectSettings.globalize_path("res://").path_join("../" + source)
		if case_name == "electric_changed_skin_proof" and source == ElectricSkin.SCRIPT_PATH:
			input = _write_source(temp_dir, case_name + "-adapter", FileAccess.get_file_as_string(source) + "\n# changed proof\n")
		if Registry.packages_receipt(source):
			input = _write_source(temp_dir, case_name + "-" + source.sha256_text(),
				Registry.package_receipt(source, FileAccess.get_sha256(source)).get_string_from_utf8())
		var proof := Registry._expected_proof_path(source)
		var error := packer.add_file(proof, ProjectSettings.globalize_path(input))
		_check("pack contains electric model proof " + source, error == OK, error_string(error))
		if error != OK: return {"ok": false}
		files[source] = proof
	for family: String in ["moonrunner-x99", "stik-electric-6s"]:
		for folder: String in ["aircraft_model_overlays", "aircraft_customization_overlays"]:
			var path := "res://data/" + folder + "/" + family + ".json"
			var error := packer.add_file(path, ProjectSettings.globalize_path(path))
			_check("pack contains registered overlay " + path, error == OK, error_string(error))
			if error != OK: return {"ok": false}
	var presentation_files := {}
	for source: String in PresentationSources.paths_for_version(3):
		var proof := PresentationSources.expected_proof_path(source)
		var error := packer.add_file(proof, ProjectSettings.globalize_path(source))
		_check("pack contains electric presentation proof " + source, error == OK, error_string(error))
		if error != OK: return {"ok": false}
		presentation_files[source] = proof
	var presentation_marker := JSON.stringify({format = PresentationSources.package_format_for_version(3), files = presentation_files})
	var presentation_source := _write_source(temp_dir, case_name + "-presentation-marker", presentation_marker)
	var marker_error := packer.add_file(PresentationSources.PACKAGE_PATH, presentation_source)
	_check("pack contains presentation proof table", marker_error == OK, error_string(marker_error))
	if marker_error != OK: return {"ok": false}
	return {"ok": true, "marker": _marker(files)}


func _model_asset(family: String) -> Dictionary:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/aircraft_models/" + family + ".json"))
	return {path = manifest.asset.path, sha256 = manifest.asset.sha256, hash_mode = "raw"}


func _check_deferred_glb(family: String) -> void:
	var asset := _model_asset(family)
	_check("default scene starts unloaded: " + family, not ResourceLoader.has_cached(asset.path))
	var sidecar := ConfigFile.new()
	_check("import sidecar opens: " + family, sidecar.load(asset.path + ".import") == OK)
	var spy := SceneLoadSpy.new()
	spy.imported_path = str(sidecar.get_value("remap", "path", ""))
	ResourceLoader.add_resource_format_loader(spy, true)
	var proofs := {str(asset.path): _expected_proof_path(asset.path)}
	var errors := PackedStringArray()
	var diagnostics: Array[Dictionary] = []
	Registry._check_resource_record(asset, "$.asset", proofs, errors, diagnostics)
	_check("packaged GLB receipt verifies", errors.is_empty(), str(errors))
	_check("a packaged GLB receipt is not a copy of the model", FileAccess.get_file_as_bytes(proofs[asset.path]).size() < 512)
	_check("a receipt cannot stand in for another model",
		Registry.package_receipt(asset.path + ".glb", asset.sha256) != Registry.package_receipt(asset.path, asset.sha256))
	var text_mode := asset.duplicate()
	text_mode.hash_mode = "lf_text"
	var mode_errors := PackedStringArray()
	Registry._check_resource_record(text_mode, "$.asset", proofs, mode_errors, diagnostics)
	_check("a GLB receipt requires the raw hash mode", not mode_errors.is_empty())
	diagnostics.clear()
	_check("checking provenance does not load an unselected paint", spy.loads == 0)
	asset.sha256 = "0".repeat(64)
	Registry._check_resource_record(asset, "$.asset", proofs, errors, diagnostics)
	_check("deferred GLB still rejects a mismatched hash", _has_code({diagnostics = diagnostics}, "MODEL_HASH_MISMATCH"))
	var intercepted := ResourceLoader.load(asset.path)
	_check("the load spy observes an actual scene request", intercepted != null and spy.loads == 1)
	intercepted = null
	ResourceLoader.remove_resource_format_loader(spy)
	var scene := ResourceLoader.load(asset.path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	_check("the real verified scene loads when selected", scene != null and scene.get_state().get_node_count() > 0)


func _write_source(temp_dir: String, name: String, contents: String) -> String:
	var path := temp_dir.path_join(name + ".txt")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check("scratch source opens: " + name, false, error_string(FileAccess.get_open_error()))
		return ""
	file.store_string(contents)
	file.close()
	_created_files.append(ProjectSettings.globalize_path(path))
	return ProjectSettings.globalize_path(path)


func _marker(files: Dictionary) -> String:
	return JSON.stringify({"format": PACKAGE_PROOF_FORMAT, "files": files})


func _expected_proof_path(source_path: String) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(source_path.to_utf8_buffer())
	return "res://data/aircraft_models/proofs/" + context.finish().hex_encode() + ".bin"


func _argument_value(args: PackedStringArray, prefix: String) -> String:
	for arg: String in args:
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return ""


func _has_code(result: Dictionary, code: String) -> bool:
	for diagnostic: Dictionary in result.get("diagnostics", []):
		if diagnostic.get("code") == code:
			return true
	return false


func _check(label: String, condition: bool, detail := "") -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: ", label, " ", detail)


func _cleanup() -> void:
	for path: String in _created_files:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_created_files.clear()
	if not _created_dir.is_empty() and DirAccess.dir_exists_absolute(_created_dir):
		DirAccess.remove_absolute(_created_dir)
	_created_dir = ""
