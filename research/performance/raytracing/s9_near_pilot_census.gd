extends SceneTree
## VQ-RT-S9: what the ray-traced scene does with every object near the pilot on the Club field. Builds the field
## headless (as test_rt_static.gd's census does), runs the collector under the engine rules with the whole field, and
## lists every geometry instance within --radius metres (default 80) of the pilot station: traced (with its ownership),
## refused (with the collector's reason) or never seen by the collector. Headless; no GPU, no physics.
## Args (after `--`): [--radius=80] [--technique=auto|native] [--out=<json path>]

const StaticCasters := preload("res://render/ray_tracing/static_casters.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const Spec := preload("res://spec.gd")
const FieldBuilder := preload("res://render/field.gd")
const FieldLoader := preload("res://data/field_loader.gd")


func _initialize() -> void:
	var args := {}
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	var radius := float(args.get("radius", "80"))
	OS.set_environment("OPENRC_SCENERY", "on")
	ShadowSettings.apply({"shadow_technique": str(args.get("technique", "auto"))})
	var loaded := FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	if not bool(loaded.get("ok", false)):
		printerr("S9 census: the Club field does not load")
		quit(1)
		return
	var field: Node3D = FieldBuilder.build(loaded.field, Spec.ATMOSPHERE.duplicate(true))
	root.add_child(field)
	await process_frame
	await process_frame
	var pilot: Dictionary = loaded.field.pilot
	var observer := Vector3(float(pilot.east), float(pilot.get("eye_height", 1.7)), -float(pilot.north))
	StaticCasters.coverage_api = true
	var collected := StaticCasters.collect(field, true, true, true)
	var verdict := {}
	for entry: Dictionary in collected.candidates:
		verdict[entry.node] = "traced:" + ["shared", "exclusive", "traced_only"][int(entry.ownership)]
	for entry: Dictionary in collected.refused:
		verdict[entry.node] = "refused:" + str(entry.reason)
	for entry: Dictionary in collected.get("multimesh", []):
		verdict[entry.node] = "traced_batch:" + ["shared", "exclusive", "traced_only"][int(entry.get("ownership", 2))]
	for entry: Dictionary in collected.get("multimesh_refused", []):
		verdict[entry.node] = "refused_batch:" + str(entry.reason)
	var rows: Array[Dictionary] = []
	for node: Node in field.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if not geometry.is_visible_in_tree():
			continue
		var box := geometry.global_transform * geometry.get_aabb()
		var centre := box.get_center()
		var distance := Vector2(centre.x - observer.x, centre.z - observer.z).length()
		if distance > radius:
			continue
		rows.append({"path": str(field.get_path_to(geometry)), "type": geometry.get_class(),
			"distance_m": snappedf(distance, 0.1), "height_m": snappedf(box.size.y, 0.01),
			"cast": int(geometry.cast_shadow), "verdict": str(verdict.get(geometry, "unseen"))})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.distance_m) < float(b.distance_m))
	var counts := {}
	for row: Dictionary in rows:
		var key := str(row.verdict).split(":")[0] + ":" + str(row.verdict).split(":")[1] if str(row.verdict).contains(":") else str(row.verdict)
		counts[key] = int(counts.get(key, 0)) + 1
		print("%6.1f m  h %5.2f  cast %d  %-34s %s" % [row.distance_m, row.height_m, row.cast, row.verdict, row.path])
	print("S9-RESULT %d objects within %.0f m: %s" % [rows.size(), radius, JSON.stringify(counts)])
	if args.has("out"):
		var file := FileAccess.open(str(args.out), FileAccess.WRITE)
		file.store_string(JSON.stringify({"radius_m": radius, "observer": [observer.x, observer.y, observer.z],
			"counts": counts, "rows": rows}, "  "))
		file.close()
	quit(0)
