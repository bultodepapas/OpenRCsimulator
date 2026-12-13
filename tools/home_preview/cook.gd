## Build compact parked-view derivatives from the normal accepted fleet builders.
## Use a disposable imported checkout. Each committed record serves every admitted
## stock appearance with the same measured geometry, caster set and mount inputs.
extends SceneTree

const Home := preload("res://ui/home_scene.gd")
const Descriptor := preload("res://ui/home_preview_descriptor.gd")
const Sources := preload("res://addons/home_preview_export/source_digest.gd")
const Presentation := preload("res://ui/home_presentation.gd")
const Geometry := preload("res://ui/home_preview_geometry.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Paint := preload("res://render/vehicle_paint.gd")
const Detail := preload("res://render/scene_detail.gd")
const Builder := preload("res://render/airplane.gd")
const Field := preload("res://data/field_loader.gd")
const Landscapes := preload("res://landscapes/catalog.gd")
var output := Descriptor.ROOT
var appearances := {}
var digests := {}
var models := 0
var fallback := 0
var reused := 0
var previous := ""
var reusable_records := {}
var costs := {}
var dev_approved := {}
var startup := {}
var compact_output := ""
const COMPACT_BUDGET := 8 * 1024 * 1024


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var requested := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
		elif arg.begins_with("--compact-output="): compact_output = arg.trim_prefix("--compact-output=")
		elif arg.begins_with("--reuse="): previous = arg.trim_prefix("--reuse=")
		elif arg.begins_with("--vehicles="): requested = arg.trim_prefix("--vehicles=").split(",", false)
		elif not arg.begins_with("--scene_detail="):
			printerr("Unknown Home cook argument: ", arg)
			quit(1)
			return
	if not _new_directory(output) or (not compact_output.is_empty() and
			(compact_output == output or not _new_directory(compact_output))):
		printerr("Home cook requires a new output directory")
		quit(1)
		return
	for id in requested:
		if not Roster.has(id):
			printerr("Unknown stock vehicle: ", id)
			quit(1)
			return
	if not previous.is_empty() and ResourceLoader.exists(previous.path_join("catalog.res")):
		var old := load(previous.path_join("catalog.res")) as Resource
		if old != null and old.get_meta("recipe", "") == Descriptor.format_key() and old.get_meta("platform", "") == Descriptor.platform_key() and old.get_meta("derive_code", "") == Sources.derive_digest():
			reusable_records = old.get_meta("records", {})
			costs = old.get_meta("costs", {}).duplicate()
	var home := Home.new(Builder.STIK_ID, Field.DEFAULT_PATH, {}, {}, {}, Landscapes.DEFAULT_ID, "", true)
	var success := home.field_errors.is_empty()
	for id in Roster.ids():
		if not success: break
		if not requested.is_empty() and not requested.has(id): continue
		var activity := Roster.is_activity(id)
		var paints: Array = Roster.skin_choices(id) if activity else Builder.stock_livery_choices(id)
		var choices := PackedStringArray([Roster.resolve_skin(id, "") if activity else ""])
		for entry: Dictionary in paints:
			var paint := Roster.resolve_skin(id, str(entry.id)) if activity else Builder.resolve_livery_choice(paints, str(entry.id))
			if not choices.has(paint):
				choices.append(paint)
		for paint in choices:
			var cpu_before := OS.get_static_memory_usage()
			var high_water := OS.get_static_memory_peak_usage()
			var video_before := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
			var started := Time.get_ticks_usec()
			var built := Home._build_model(id, paint)
			var build_usec := Time.get_ticks_usec() - started
			if built.is_empty():
				success = false
				break
			success = _cook(home, id, paint, built)
			var key := id + "#" + paint
			var manifest: Dictionary = built.get("model_manifest", {})
			if appearances.has(key) and manifest.get("asset", {}).get("kind", "") == "procedural":
				var signature: String = appearances[key].values()[0]
				var sources := _procedural_proofs(id, paint, manifest)
				if not sources.is_empty() and DisplayServer.get_name() != "headless":
					# Sample while the model is still held, after the render thread has
					# accounted for new buffers and textures. Include a new CPU high water mark.
					await RenderingServer.frame_post_draw
					var video := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
					var cpu := OS.get_static_memory_usage()
					var peak := OS.get_static_memory_peak_usage()
					if peak > high_water: cpu = maxi(cpu, peak)
					if cpu_before > 0 and video_before > 0 and cpu > 0 and video > 0:
						var charge := Descriptor.startup_charge(maxi(0, cpu - cpu_before), maxi(0, video - video_before))
						print("Startup reserve ", key, " bytes=", charge)
						if charge > 0:
							startup[key] = {usec = build_usec + int(costs[signature].day_us), sources = sources, bytes = charge}
			built.root.free()
			if not success: break
			await process_frame
	home.free()
	if success:
		var source := Sources.digest()
		success = not source.is_empty() and _write_index(output, appearances, digests, source)
		if success and not compact_output.is_empty(): success = _compact(source)
	if success:
		print("Home preview cook: %d appearances, %d unique records, %d reused, %d live fallbacks" % [models, digests.size(), reused, fallback])
	else:
		printerr("Home preview cook failed")
	quit(0 if success else 1)


func _cook(home: Node, id: String, paint: String, built: Dictionary) -> bool:
	if not built.has("vehicle"): Presentation.extend_gear(built)
	var rotor := Catalog.is_rotorcraft(id)
	Descriptor._verified_meshes.clear() # measure an unretained source checkout
	var start := Time.get_ticks_usec()
	var signature := Descriptor.geometry_key(built, rotor)
	if signature.is_empty():
		fallback += 1
		return true
	var key := id + "#" + paint
	var structure := Descriptor.geometry_key(built, rotor, false)
	var proof_us := Time.get_ticks_usec() - start
	# The expression here is a computed structural digest, never a literal field name.
	var mapping := {}
	mapping[structure] = signature
	if digests.has(signature):
		_admit(key, mapping, signature, proof_us)
		models += 1
		return true
	var path := output.path_join(signature + ".res")
	if reusable_records.has(signature) and costs.has(signature):
		var old_path := previous.path_join(signature + ".res")
		if FileAccess.file_exists(old_path) and FileAccess.get_sha256(old_path) == reusable_records[signature]:
			if DirAccess.copy_absolute(ProjectSettings.globalize_path(old_path), ProjectSettings.globalize_path(path)) != OK:
				return false
			_admit(key, mapping, signature, proof_us)
			digests[signature] = reusable_records[signature]
			models += 1
			reused += 1
			return true
	start = Time.get_ticks_usec()
	var pose: Dictionary = home._parked_pose(id, built, {})
	var geometry: Dictionary = home._parked_geometry(built, pose, {})
	var day_us := Time.get_ticks_usec() - start
	if geometry.shape.is_empty() or geometry.shape.triangles > Descriptor.MAX_TRIANGLES:
		fallback += 1
		return true
	if not rotor and not built.has("vehicle"):
		var snapshot := Geometry.Snapshot.new(built.root)
		while not snapshot.advance(100000):
			pass
		if not snapshot.failed:
			var layout: Dictionary = Geometry.compute(snapshot.data).layout
			if not layout.is_empty():
				geometry.prepared_light_layout = layout
	var record := Resource.new()
	record.set_meta("signature", signature)
	record.set_meta("geometry", geometry)
	if ResourceSaver.save(record, path, ResourceSaver.FLAG_COMPRESS) != OK: return false
	var bytes := FileAccess.open(path, FileAccess.READ)
	if bytes == null: return false
	var length := bytes.get_length()
	bytes.close()
	if length > Descriptor.MAX_RECORD_BYTES:
		DirAccess.remove_absolute(path)
		fallback += 1
		return true
	start = Time.get_ticks_usec()
	digests[signature] = FileAccess.get_sha256(path)
	var restored := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Resource
	if restored == null or restored.get_meta("signature", "") != signature: return false
	var load_us := Time.get_ticks_usec() - start
	costs[signature] = {bytes = length, day_us = day_us, load_us = load_us}
	_admit(key, mapping, signature, proof_us)
	models += 1
	print("Prepared ", key, " (", length, " bytes)")
	return true


func _admit(key: String, mapping: Dictionary, signature: String, proof_us: int) -> void:
	appearances[key] = mapping
	var cost: Dictionary = costs[signature]
	# Source must prove vertices and digest the file. Use the daytime case,
	# which receives no additional credit for the avoided fitting work at night.
	if cost.day_us > (proof_us + cost.load_us) * 1.25 + 1000:
		dev_approved[key] = true


func _new_directory(directory: String) -> bool:
	return not directory.is_empty() and DirAccess.make_dir_recursive_absolute(directory) == OK and not FileAccess.file_exists(directory.path_join("catalog.res"))


func _compact(source: String) -> bool:
	var priorities := {}
	for mapping: Dictionary in appearances.values():
		var signature: String = mapping.values()[0]
		var cost: Dictionary = costs[signature]
		var saved := maxi(0, int(cost.day_us) - int(cost.load_us))
		priorities[signature] = float(priorities.get(signature, 0.0)) + float(saved) / float(cost.bytes)
	var order := priorities.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return priorities[a] > priorities[b])
	var kept := {}
	var included := {}
	var bytes := 0
	for signature: String in order:
		var size := int(costs[signature].bytes)
		if priorities[signature] <= 0.0 or bytes + size > COMPACT_BUDGET: continue
		var filename := signature + ".res"
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(output.path_join(filename)), ProjectSettings.globalize_path(compact_output.path_join(filename))) != OK:
			return false
		bytes += size
		kept[signature] = digests[signature]
	for key: String in appearances:
		if kept.has(appearances[key].values()[0]): included[key] = appearances[key]
	print("Compact Home preview: ", included.size(), " appearances, ", kept.size(), " records, ", bytes, " bytes")
	return _write_index(compact_output, included, kept, source)


func _write_index(directory: String, entries: Dictionary, records: Dictionary, source: String) -> bool:
	var index := Resource.new()
	index.set_meta("platform", Descriptor.platform_key())
	index.set_meta("rendered", DisplayServer.get_name() != "headless")
	index.set_meta("source", source)
	index.set_meta("recipe", Descriptor.format_key())
	index.set_meta("derive_code", Sources.derive_digest())
	index.set_meta("appearances", entries)
	index.set_meta("records", records)
	index.set_meta("adapter", RenderingServer.get_video_adapter_name())
	index.set_meta("detail", Detail.level())
	var covered := {}
	for key: String in entries:
		if startup.has(key): covered[key] = startup[key]
	index.set_meta("startup", covered)
	print("Measured procedural startup appearances: ", covered.size())
	var useful := {}
	var measurements := {}
	for key: String in entries:
		if dev_approved.has(key): useful[key] = true
	for signature: String in records: measurements[signature] = costs[signature]
	index.set_meta("dev_approved", useful)
	index.set_meta("costs", measurements)
	var catalog_path := directory.path_join("catalog.res")
	if ResourceSaver.save(index, catalog_path, ResourceSaver.FLAG_COMPRESS) != OK: return false
	var receipt := FileAccess.open(directory.path_join("build.json"), FileAccess.WRITE)
	if receipt == null: return false
	receipt.store_string(JSON.stringify({source = source, rendered = index.get_meta("rendered"),
		platform = index.get_meta("platform"), index_sha256 = FileAccess.get_sha256(catalog_path),
		records = records}))
	receipt.flush()
	var error := receipt.get_error()
	receipt.close()
	return error == OK


## Keep source-side admission bounded. The normal builder will validate the whole
## manifest again; these byte proofs protect a timing from an edited procedural input.
func _procedural_proofs(id: String, paint: String, manifest: Dictionary) -> Dictionary:
	var paths := PackedStringArray(["res://render/airplane.gd", "res://render/vehicle_paint.gd",
		"res://data/vehicle_paints.json", "res://aircraft/procedural_skin.gd"])
	var family := Catalog.visual_family(id)
	for directory: String in ["res://data/aircraft_models/", "res://data/aircraft_model_overlays/"]:
		if FileAccess.file_exists(directory + family + ".json"): paths.append(directory + family + ".json")
	for dependency: Dictionary in manifest.dependencies: paths.append(str(dependency.path))
	paths.append_array(Paint.resource_paths(family, paint))
	var sources := {}
	var total := 0
	for path in paths:
		if sources.has(path): continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null: return {}
		total += file.get_length()
		file.close()
		# Includes embedded component scenes and the selected paint, read once at startup.
		if total > 32 * 1024 * 1024: return {}
		sources[path] = FileAccess.get_sha256(path)
	return sources
