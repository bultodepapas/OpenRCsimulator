## VQ-RT-S3/S7/S8. Held diagnostics in the regular Full chase or Green bank replay.
## The controller still submits High on every draw. Override just the test draw
## after that submission, then repeat the untouched baseline before resuming.
extends RefCounted

const Lights := preload("res://render/ray_tracing/light_selection.gd")
const TERMS := ["high", "no_ambient", "no_gloss", "sun_only", "half_ambient", "raster_sun", "no_bounds", "repeat"]
var records := {}


static func _override(term: String, sun: Vector3, radius: float) -> void:
	if term in ["no_ambient", "sun_only", "half_ambient"]:
		RenderingServer.call(&"openrc_rt_set_ambient", 4 if term == "half_ambient" else 0, 5.0,
			0.5 if term == "half_ambient" else 1.0)
	if term in ["no_gloss", "sun_only", "raster_sun"]:
		RenderingServer.call(&"openrc_rt_set_specular", 0, 2.5, 0.25, 1.0, true)
	if term == "raster_sun":
		# Leave the caster scene available to ambient rays. Match no directional
		# light, so the actual sun keeps the ordinary shadow map (patch 0011).
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Lights.decoy_direction([sun]),
			radius, 16, PackedVector4Array(), 0)


func capture(flight: Node, tick: int, folder: String) -> String:
	var tree := flight.get_tree()
	var sun: Vector3 = flight._sun.global_basis.z.normalized()
	var radius := tan(deg_to_rad(maxf(flight._sun.light_angular_distance, 0.01) * 0.5))
	var terms := TERMS if tick in [160, 2400] else ["high", "no_bounds", "repeat"]
	for term: String in terms:
		if term == "no_bounds":
			RenderingServer.call(&"openrc_rt_set_debug_flags", 1)
		elif term == "repeat":
			RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
		for draw in 4:
			if term not in ["high", "repeat", "no_bounds"]:
				RenderingServer.frame_pre_draw.connect(_override.bind(term, sun, radius), CONNECT_ONE_SHOT)
			await RenderingServer.frame_post_draw
		var engine: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		if flight.session.sim.tick != tick or not engine.active or not engine.engine_scene \
				or not engine.engine_shadow_ownership or engine.pending_builds or engine.blas_failed \
				or not engine.engine_error.is_empty() or engine.has("surface_table_available"):
			return "Unsettled Club shadow diagnostic at " + term
		var label := "%d_%s" % [tick, term]
		var path := folder.path_join(label + ".png")
		var image := flight.get_viewport().get_texture().get_image()
		if image == null or FileAccess.file_exists(path) or image.save_png(path) != OK:
			return "Cannot save " + label
		var row := {"sha256": FileAccess.get_sha256(path),
			"camera": var_to_bytes(flight._camera.global_transform).hex_encode(), "fov": flight._camera.fov,
			"state": flight.session.sim.state.to_byte_array().hex_encode(), "exposure": flight._env.tonemap_exposure,
			"sun_dot": sun.dot(engine.sun_direction), "shadow_opacity": flight._sun.shadow_opacity}
		for key in ["samples", "frame_index", "ambient_samples", "ambient_range", "ambient_strength",
				"specular_samples", "specular_range", "specular_strength", "specular_max_roughness",
				"tlas_instances", "traced_instances", "excluded_from_shadow_maps", "debug_flags", "tan_angular_radius"]:
			row[key] = engine[key]
		records[label] = row
	return ""
