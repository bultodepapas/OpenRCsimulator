## D.3. Use the separate diagnostic patch after the research series.
## Count executed hit lookups on one held draw. Never use this editor for timing.
extends "live_paint_probe.gd"


class AuditFlight extends Flight:
	signal downloaded(result: Dictionary)

	const COUNTER_OFFSET := 14 * 4096 * 4

	func _read_draw() -> Dictionary:
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var count := int(status.get("material_probe_count", 0))
		var generation := int(status.get("material_probe_generation", 0))
		var table: RID = status.get("paint_probe_table", RID())
		if not table.is_valid() or count <= 0 or count > 4096 or count != status.surface_table_count \
				or generation <= 0 or generation != status.material_probe_attempt or not status.hit_data_available:
			return {}
		var rd := RenderingServer.get_rendering_device()
		var rows := rd.buffer_get_data(status.material_probe_table, 0, count * 48 + 8)
		var header := rd.buffer_get_data(table, 0, count * 56)
		var samples := rd.buffer_get_data(table, COUNTER_OFFSET, count * 32)
		if rows.size() != count * 48 + 8 or rows.decode_u64(count * 48) != generation \
				or header.size() != count * 56 or samples.size() != count * 32:
			return {}
		var summary := {"generation": generation, "rows": [], "overflow": [], "array_samples": 0,
			"normal_samples": 0, "roughness_samples": 0, "array_instances": 0, "sampled_instances": 0}
		for i in count:
			if header.decode_u32(i * 20 + 12) != (generation & 0xffffffff):
				return {}
			var binding := header.decode_u32(20 * count + 32 * i)
			var data := header.decode_u32(52 * count + 4 * i)
			var entry := {"index": i, "material": rows.decode_u64(i * 48), "surface": rows.decode_u32(i * 48 + 8),
				"instance": rows.decode_u64(i * 48 + 16), "item": rows.decode_u32(i * 48 + 24),
				"texture": rows.decode_u64(i * 48 + 40), "binding": binding, "data": data,
				"lookups": samples.decode_u32(32 * i + 16), "array": samples.decode_u32(32 * i + 20),
				"normal": samples.decode_u32(32 * i + 24), "roughness": samples.decode_u32(32 * i + 28)}
			if samples.decode_u32(32 * i):
				if binding != 0 or not entry.texture:
					return {}
				entry.origin = [samples.decode_float(32 * i + 4), samples.decode_float(32 * i + 8), samples.decode_float(32 * i + 12)]
				summary.overflow.append(entry)
			if (binding & 3) == 3:
				summary.array_instances += 1
			if entry.array != (entry.lookups if (binding & 3) == 3 else 0) \
					or entry.normal != (entry.array if (data & 65535) else 0) \
					or entry.roughness != (entry.array if (data >> 16) else 0):
				return {}
			summary.sampled_instances += int(entry.array > 0)
			summary.array_samples += entry.array
			summary.normal_samples += entry.normal
			summary.roughness_samples += entry.roughness
			summary.rows.append(entry)
		return summary

	func _download() -> void:
		downloaded.emit.call_deferred(_read_draw())

	func _identify(overflow: Array) -> void:
		for row: Dictionary in overflow:
			row.candidates = []
		for node: GeometryInstance3D in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			var mesh: Mesh
			if node is MeshInstance3D:
				mesh = node.mesh
			elif node is MultiMeshInstance3D and node.multimesh:
				mesh = node.multimesh.mesh
			if not mesh:
				continue
			for row: Dictionary in overflow:
				if row.surface >= mesh.get_surface_count():
					continue
				# The H1 material key precedes resolution of a whole-instance override.
				var base: Material = node.get_surface_override_material(row.surface) if node is MeshInstance3D else null
				if not base:
					base = mesh.surface_get_material(row.surface)
				var material: Material = node.material_override if node.material_override else base
				var texture := material.albedo_texture as Texture2D if material is BaseMaterial3D else null
				var id := base.get_rid().get_id() if base else 0
				if id == row.material and texture and texture.get_rid().get_id() == row.texture:
					row.candidates.append({"path": str(node.get_path()), "name": material.resource_name,
						"source": texture.resource_path, "position": str(node.global_position)})

	func _snapshot(folder: String, label: String, report: Dictionary, expect_layer := true) -> bool:
		if not await super._snapshot(folder, label, report, expect_layer):
			return false
		var row: Dictionary = report.frames[label]
		RenderingServer.call_on_render_thread(_download)
		var hits: Dictionary = await downloaded
		if hits.is_empty() or hits.generation != row.material_probe_generation \
				or hits.overflow.size() != row.albedo_overflow_instances or hits.array_instances != row.baked_albedo_instances:
			_fail("Mismatched draw or missing counters at " + label + " " + str([row.material_probe_generation, hits.get("generation")]))
			return false
		_identify(hits.overflow)
		row.hits = hits
		print("D.3 ", label, " ", hits.array_samples, "/", hits.normal_samples, "/", hits.roughness_samples,
			" overflow ", hits.overflow.size())
		if label == "4" and (hits.array_samples == 0 or hits.normal_samples == 0 or hits.roughness_samples != 0):
			_fail("Unexpected saved Stik sample counts")
			return false
		if label in ["4", "no_layer", "no_normal"]:
			for pattern in [7, 19]:
				_ray_tracing.capture_sample = pattern
				var key := "%s_%d" % [label, pattern]
				if not await _snapshot(folder, key, report, expect_layer):
					return false
				if report.frames[key].frame_index != pattern or report.frames[key].pose != row.pose:
					_fail("Wrong pattern or pose " + key)
					return false
			_ray_tracing.capture_sample = 0
		if label != "4":
			return true
		var inventory := FileAccess.open(folder.path_join("inventory.json"), FileAccess.WRITE)
		if not inventory:
			_fail("Cannot save inventory")
			return false
		inventory.store_string(JSON.stringify(hits))
		inventory.close()
		return await _changes(folder, report)

	func _changes(folder: String, report: Dictionary) -> bool:
		var layers: Variant = _ray_tracing.hero_layers
		var slots := []
		for node: MeshInstance3D in _airplane.root.find_children("*", "MeshInstance3D", true, false):
			if node.mesh:
				for surface in node.mesh.get_surface_count():
					var source := node.get_active_material(surface) as StandardMaterial3D
					if source and layers._bindings.has(source):
						slots.append({"node": node, "surface": surface, "source": source,
							"original": node.get_surface_override_material(surface)})
		var alternate := "" if livery == "silver_ace" else "silver_ace"
		var other := AirplaneBuilder.build(aircraft_id, NAN, {}, alternate)
		if slots.is_empty() or other.is_empty():
			_fail("Missing paint or replacement aircraft")
			return false
		var replacements := {}
		for node: MeshInstance3D in other.root.find_children("*", "MeshInstance3D", true, false):
			if node.mesh:
				for surface in node.mesh.get_surface_count():
					var material := node.get_active_material(surface) as StandardMaterial3D
					if material:
						replacements[material.resource_name] = material
		other.root.free()
		# First isolate the hit array without changing any raster material.
		layers.release()
		if not await _snapshot(folder, "no_layer", report, false):
			return false
		var variants := ["no_albedo", "no_normal"]
		if livery == "silver_ace":
			variants.append_array(["no_roughness", "no_metallic"])
		variants.append_array(["swap", "return"])
		for variant: String in variants:
			layers.release()
			var copies := {}
			var removed := 0
			for slot: Dictionary in slots:
				var source: StandardMaterial3D = slot.source
				if not copies.has(source):
					var material := source.duplicate() as StandardMaterial3D
					if variant == "swap":
						material = replacements.get(source.resource_name)
					elif variant.begins_with("no_"):
						var key := variant.trim_prefix("no_") + "_texture"
						removed += int(material.get(key) != null)
						material.set(key, null)
					if not material:
						_fail("Missing finish " + source.resource_name)
						return false
					copies[source] = material
				slot.node.set_surface_override_material(slot.surface, slot.original if variant == "return" else copies[source])
			var expect_layer := variant != "no_albedo"
			if (variant.begins_with("no_") and removed == 0) or layers.bind_live(_airplane.root) != expect_layer:
				_fail("Unexpected array binding at " + variant)
				return false
			if not await _snapshot(folder, variant, report, expect_layer):
				return false
			var row: Dictionary = report.frames[variant]
			var film: StandardMaterial3D
			for source: StandardMaterial3D in copies:
				if source.resource_name == "classic-covering-v4":
					film = source if variant == "return" else copies[source]
			if not film:
				_fail("Missing covering at " + variant)
				return false
			row.film = film.get_rid().get_id()
			row.removed = removed
			var matching := 0
			for entry: Dictionary in row.hits.rows:
				if entry.material != row.film:
					continue
				matching += 1
				if (variant == "no_albedo" and (entry.texture or (entry.binding & 3))) \
						or (expect_layer and ((entry.binding & 3) != 3 or entry.texture != film.albedo_texture.get_rid().get_id())):
					_fail("Unexpected covering source at " + variant)
					return false
			if matching == 0 or row.pose != report.frames["4"].pose or row.tlas_instances != report.frames["4"].tlas_instances \
					or (variant == "return" and row.sha256 != report.frames["4"].sha256) \
					or (variant == "swap" and row.sha256 == report.frames["4"].sha256) \
					or (variant == "no_normal" and row.normal_map_instances != 0) \
					or (variant == "no_roughness" and row.roughness_map_instances != 0):
				_fail("Unexpected material result at " + variant)
				return false
		return true


func _new_flight() -> Flight:
	return AuditFlight.new()
