## VQ-RT-F6 (CPU half): caster streams of stock aircraft as the ray-traced scene would receive them.
## Headless: run with the application as project,
##   <godot> --headless --path app --audio-driver Dummy --script <absolute path to this file> -- [--out=<json>]
## It reports triangle counts, stream bytes and CPU extraction time per aircraft. No GPU work.
extends SceneTree

const Airplane = preload("res://render/airplane.gd")
const Projected = preload("res://render/projected_shadow.gd")
const SceneGeometry = preload("res://render/ray_tracing/scene_geometry.gd")

const FLEET := ["jensen-das-ugly-stik-60", "extra-300-electric", "p51d-mustang-120", "sebart-avanti-s-a200-p100rx",
	"turbo-lumber-evolution", "f4u-corsair-250", "guaro3d-twin-porter"]


func _initialize() -> void:
	var out := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	var rows := []
	for id: String in FLEET:
		var airplane: Dictionary = Airplane.build(id)
		if airplane.is_empty() or airplane.get("root") == null:
			rows.append({"id": id, "ok": false, "error": "build failed"})
			continue
		var model := airplane.root as Node3D
		Projected.tag_articulation(airplane)
		var start := Time.get_ticks_usec()
		var shape := Projected.collect(model)
		var collected := Time.get_ticks_usec()
		var set := SceneGeometry.from_shape(shape)
		var done := Time.get_ticks_usec()
		var bytes := 0
		var largest := 0
		for caster: Dictionary in set.casters:
			bytes += (caster.geometry.positions as PackedByteArray).size() + (caster.geometry.indices as PackedByteArray).size()
			largest = maxi(largest, int(caster.geometry.triangles))
		var row := {"id": id, "ok": set.ok, "error": set.error, "casters": set.casters.size(), "triangles": set.triangles,
			"largest_caster_triangles": largest, "stream_bytes": bytes, "representation": shape.get("representation", "full"),
			"collect_ms": (collected - start) / 1000.0, "intake_ms": (done - collected) / 1000.0}
		rows.append(row)
		print("F6-GEOMETRY ", JSON.stringify(row))
		model.free()
	if out != "":
		var file := FileAccess.open(out, FileAccess.WRITE)
		file.store_string(JSON.stringify({"step": "VQ-RT-F6 fleet geometry", "engine": Engine.get_version_info().string, "rows": rows}, "\t"))
		file.close()
	quit(0)
