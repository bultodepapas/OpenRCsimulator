## MGS-04/08/16. Test the assembled presentation, including the swept axes
## and upper plane that a check of the source GLB alone cannot exercise.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Builder := preload("res://render/airplane.gd")
const Imported := preload("res://aircraft/imported_model.gd")
const Detail := preload("res://render/aircraft_detail.gd")
const Paint := preload("res://render/vehicle_paint.gd")
const Shadow := preload("res://render/projected_shadow.gd")
const Costs := preload("res://ui/home_preview_costs.gd")
const Wreck := preload("res://render/crash/wreck.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	var variants := Catalog.variants("mega-stick")
	_expect(variants.size() == 6, "six airframes")
	for id: String in variants:
		_variant(id)
	print("Mega Stick covering: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _variant(id: String) -> void:
	_expect(Builder.stock_livery_choices(id).size() == 3 and Builder.resolve_livery(id, "azure_circuit") == "azure_circuit"
		and Builder.resolve_livery(id, "solar_racer") == "solar_racer", id + " stock picker")
	Detail.apply(self, {aircraft_detail = "low"})
	var model := Builder.build(id, NAN, {}, "azure_circuit")
	_expect(not model.is_empty(), id + " builds")
	if model.is_empty(): return
	var plane: Node3D = model.root
	root.add_child(plane)
	var wing := plane.find_child("film_wing_left", true, false) as MeshInstance3D
	var atlas := plane.find_child("mesh_wing_left", true, false) as MeshInstance3D
	_expect(wing.visible and not atlas.visible and not plane.has_meta("frame_library")
		and Shadow.surface_casts(wing, 0), id + " low uses only opaque film")
	_expect(Paint.resource_paths(id, "azure_circuit").size() == 2, id + " low preloads no wood")
	var paint_transform: Transform3D = wing.get_active_material(0).get_shader_parameter("paint_to_model")
	_expect(absf(paint_transform.origin.y + model.model_manifest.datum.model_y_thrust) < 0.0001, id + " stripe datum")
	var low_identity: String = plane.get_meta("covering_sha256")
	Detail.apply(self, {aircraft_detail = "balanced"})
	for path in Paint.resource_paths(id, "solar_racer"):
		_expect(Costs.estimate_source(path, {}) > 0, id + " Home charge " + path)
	var frame := plane.find_child("frame_wing_left", true, false) as MeshInstance3D
	_expect(frame != null and frame.visible and frame.visibility_range_end == 18.0
		and frame.get_meta("extras") == atlas.get_meta("extras") and Shadow.surface_casts(frame, 0)
		and not Shadow.surface_casts(wing, 0), id + " clear film keeps structural shadows")
	_expect(wing.get_active_material(0).get_shader_parameter("fine_detail") == true, id + " restores trim")
	_expect(low_identity != plane.get_meta("covering_sha256"), id + " cache knows assembly")
	var count := 16 if id == "mega-stick-biplane" else 11
	_expect(plane.find_children("film_*", "MeshInstance3D", true, false).size() == count
		and plane.find_children("frame_*", "MeshInstance3D", true, false).size() == count, id + " batches")
	Detail.apply(self, {aircraft_detail = "full"})
	_expect(frame.visibility_range_end == 0.0, id + " full retains detail")
	var ruby := Builder.build(id)
	var second := ruby.root.find_child("film_wing_left", true, false) as MeshInstance3D
	_expect(second.mesh == wing.mesh and second.get_active_material(0) is StandardMaterial3D
		and not Shadow.surface_casts(second, 0), id + " immutable geometry, independent paint")
	_expect(Paint.apply(plane, id, "solar_racer").ok and wing.get_active_material(0).get_shader_parameter("part") == 1
		and not Shadow.surface_casts(wing, 0), id + " solar")
	_expect(Paint.apply(plane, id).ok and wing.get_active_material(0) is StandardMaterial3D
		and wing.get_active_material(0) != second.get_active_material(0)
		and not Shadow.surface_casts(wing, 0), id + " factory restore after detail change")
	ruby.root.free()
	_geometry(model, id)
	if id == "mega-stick-biplane":
		var wreck := Wreck.new()
		root.add_child(wreck)
		_expect(wreck.prepare(plane), id + " crash sections")
		wreck.free()
	Detail.apply(self, {aircraft_detail = "low"})
	_expect(not frame.visible and Shadow.surface_casts(wing, 0), id + " live return to opaque")
	plane.free()


func _geometry(model: Dictionary, id: String) -> void:
	var angle := float({"mega-stick-forward-sweep": -5.0, "mega-stick-aft-sweep": 7.5}.get(id, 0.0))
	var slope := tan(deg_to_rad(angle))
	var plane: Node3D = model.root
	var tail := plane.find_child("film_horizontal_tail", true, false) as MeshInstance3D
	for side: String in ["left", "right"]:
		var direction := -1.0 if side == "left" else 1.0
		var fixed := plane.find_child("film_wing_" + side, true, false) as MeshInstance3D
		var reach := 1.53 if id == "mega-stick-glider" else 1.03
		_expect(absf(fixed.get_aabb().size.x - reach) < 0.001, id + " source span " + side)
		for x: float in [0.19, 0.47, reach - 0.26, reach - 0.05]:
			for z: float in [0.06, 0.17, 0.28]:
				_expect(_covered(fixed.mesh, direction * x, z + slope * x), id + " wing " + side)
		for x: float in [0.11, 0.23, 0.30]:
			_expect(_covered(tail.mesh, direction * x, 0.99), id + " stabilizer " + side)
	Imported.apply_surfaces(model, {aileron_left = 15.0, aileron_right = 15.0})
	Imported.set_visual_surfaces(model, {flap_left = 15.0, flap_right = 15.0})
	Imported.set_flaps(model, 15.0)
	for key: String in model.hinges:
		if not (key.begins_with("aileron") or key.begins_with("flap")): continue
		var sheet := plane.find_child("film_" + key, true, false) as MeshInstance3D
		var hinge: Dictionary = model.hinges[key]
		var axis: Vector3 = hinge.axis
		var motion: Transform3D = hinge.node.transform * sheet.transform
		var leading := INF
		var trailing := -INF
		for point: Vector3 in sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var chord := point.z - absf(point.x) * slope
			leading = minf(leading, chord)
			trailing = maxf(trailing, chord)
		_expect(absf(trailing - leading - 0.10218) < 0.002, id + " Blender chord " + key)
		var box := sheet.get_aabb()
		for x: float in [box.position.x, box.end.x]:
			var nose := Vector3(x, hinge.pivot.y, leading + absf(x) * slope)
			var edge := nose + Vector3.BACK * 0.10218
			var rise := ((motion * edge).y - edge.y) * (1.0 if key.begins_with("aileron") else -1.0)
			_expect(nose.distance_to(motion * nose) < 0.001 and rise > 0.023 and absf(axis.y) < 0.001,
				id + " leading edge holds through travel " + key)


func _covered(mesh: Mesh, x: float, z: float) -> bool:
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		if Geometry3D.ray_intersects_triangle(Vector3(x, 1, z), Vector3.DOWN, faces[i], faces[i+1], faces[i+2]) != null:
			return true
	return false
