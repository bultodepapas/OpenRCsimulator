extends "paint_preview.gd"
## Airship articulation/shaft-speed authoring views using the production visual adapter.
## Same options as paint_preview.gd, plus --vector-deg=0..120, --fin-deg=-20..20,
## --rotor-speed=0..1 and --paint-tick=0..N. A posed still is visual QA, not a simulation or flight test.


func _build(vehicle: String, skin: String) -> Node3D:
	if vehicle != "rc-blimp-5m":
		push_error("airship_paint_preview: use --vehicle=rc-blimp-5m")
		return null
	var node := super._build(vehicle, skin)
	if node == null:
		return null
	var visual: RefCounted = node.get_meta("airship_visual", null)
	var tick := _option("paint-tick", "0")
	var vector_deg := float(_option("vector-deg", "0"))
	var fin_deg := float(_option("fin-deg", "0"))
	var shaft_speed := float(_option("rotor-speed", "0"))
	if visual == null or not tick.is_valid_int() or int(tick) < 0 or not is_finite(vector_deg) or vector_deg < 0.0 or vector_deg > 120.0 \
			or not is_finite(fin_deg) or absf(fin_deg) > 20.0 \
			or not is_finite(shaft_speed) or shaft_speed < 0.0 or shaft_speed > 1.0:
		node.free()
		push_error("airship_paint_preview: invalid visual pose")
		return null
	var body := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var continuous := PackedFloat64Array([shaft_speed, shaft_speed, shaft_speed, shaft_speed,
		deg_to_rad(vector_deg), deg_to_rad(vector_deg), deg_to_rad(minf(vector_deg, 90.0)),
		deg_to_rad(fin_deg), deg_to_rad(fin_deg), deg_to_rad(fin_deg)])
	visual.pose(body, continuous, 0.003)
	if visual.paint_motion != null:
		visual.paint_motion.seek(int(tick))
		print("Paint tick %s (%s)" % [tick, "native" if visual.paint_motion._native != null else "reference"])
	print("Airship paint preview: viewport=%s renderer=%s detail=%s vector=%s fin=%s shaft=%s" % [
		_viewport.size, RenderingServer.get_current_rendering_method(),
		visual.VehiclePaint.SceneDetail.level(), vector_deg, fin_deg, shaft_speed])
	return node
