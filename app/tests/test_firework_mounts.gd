## Fit the actual shared meshes to the selectable fleet. Optional --all-paints also
## checks every additional imported Corsair paint against the folding panels.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Builder := preload("res://render/airplane.gd")
const Kit := preload("res://render/toy_fireworks.gd")
const CORSAIR := "f4u-corsair-250"

var _depths: Array[float] = []
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id in Catalog.airplane_flyable_ids():
		_check(Kit.Choice.offered(id), id + " needs a fireworks fit")
	for id in Catalog.airplane_visual_families():
		_check_airframe(id, Builder.build(id))
		if id == CORSAIR and "--all-paints" in OS.get_cmdline_user_args():
			var manifest: Dictionary = preload("res://aircraft/model_registry.gd").describe(id).manifest
			for paint: Dictionary in manifest.liveries.slice(1):
				_check_airframe(id, Builder.build(id, NAN, {}, paint.id))
		await process_frame
	_check_rack("xcell-60-research", Builder.build("xcell-60-research"))
	for skin: String in ["tiburon-blanco", "historico", "cromo-carbono-azul"]:
		_check_rack("rc-blimp-5m", preload("res://ui/home_vehicle_preview.gd").build("rc-blimp-5m", skin))
	if _depths.is_empty():
		quit(1)
		return
	print("Firework mounts: %d failed, %d samples, %.3f to %.3f mm" % [
		_failed, _depths.size(), _depths.min(), _depths.max()
	])
	quit(int(_failed > 0))


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL ", label)


## Check the rigid crossbar against each distinct chassis, including the landing gear.
func _check_rack(id: String, aircraft: Dictionary) -> void:
	var label := id + " " + str(aircraft.get("livery", ""))
	var model: Node3D = aircraft.root
	root.add_child(model)
	var faces := PackedVector3Array()
	var floor_mm := INF
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		var points := part.global_transform.scaled(Vector3.ONE * 1000.0) * part.mesh.get_faces()
		faces.append_array(points)
		for point in points:
			floor_mm = minf(floor_mm, point.y)
	var chassis := TriangleMesh.new()
	chassis.create_from_faces(faces)
	for choice: String in ["both", "bombs"]:
		var carrier := Node3D.new()
		model.add_child(carrier)
		_check_support(label + " " + choice, id, choice, carrier, chassis, floor_mm)
		carrier.free()
	model.free()


func _check_support(label: String, id: String, choice: String, carrier: Node3D, chassis: TriangleMesh, floor_mm: float) -> void:
	var kit := Kit.new()
	if not kit.setup(id, choice, carrier) or kit._toys.size() != (6 if choice == "both" else 2):
		_check(false, label + " missing toys")
		return
	var rack: MeshInstance3D = carrier.get_node("FireworkRack")
	var panel := TriangleMesh.new()
	var transform_mm := rack.global_transform.scaled(Vector3.ONE * 1000.0)
	panel.create_from_faces(transform_mm * rack.mesh.get_faces())
	var tips := transform_mm.basis.x * rack.get_aabb().size.x * 0.5
	var centre := transform_mm * Vector3(0, rack.get_aabb().position.y + 0.01, 0)
	if id == Kit.Choice.BLIMP:
		# The gondola is 156 mm across and its windows reach down to -575 mm.
		for side in [-1, 1]:
			var window := Vector3(side * 78, -575, centre.z)
			_check(panel.intersect_segment(window, window + Vector3.UP * 100).is_empty(),
				label + " clear of cabin glass")
	_check(not chassis.intersect_segment(centre - tips, centre + tips).is_empty(), label + " rack anchored")
	var last_shoe := kit._toys.back() as MeshInstance3D
	var pad_end := absf(last_shoe.global_position.x) * 1000.0
	_check(tips.length() > pad_end and tips.length() < pad_end + 55.0, label + " trimmed to load")
	for toy in kit._toys:
		_check_shoe(label, toy.get_parent(), panel)
		_check_clearance(label, toy, chassis)
		_check_clearance(label, toy, panel)
		var box := toy.global_transform * toy.get_aabb()
		_check(box.position.y * 1000.0 > floor_mm + 10.0, label + " ground clearance")


func _check_airframe(id: String, aircraft: Dictionary) -> void:
	if aircraft.is_empty():
		_check(false, "No model for " + id)
		return
	var model: Node3D = aircraft.root
	var kit := Kit.new()
	var label := id + " " + str(aircraft.get("livery_id", ""))
	if not kit.setup(id, "both", model) or kit._toys.size() != 6:
		_check(false, label + " expected six toys")
		model.free()
		return
	var field := Node3D.new()
	root.add_child(field)
	field.add_child(model)
	var wings := TriangleMesh.new()
	var faces := PackedVector3Array()
	# Use the stock film on Mega Sticks. Only fixed panels can support a shoe.
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var name := str(part.name)
		if not (name.begins_with("wing_left_") or name.begins_with("wing_right_")
				or name.begins_with("Film_Ala_") or name.begins_with("film_wing_")
				or (id == "a10-thunderbolt" and name in ["Wing_left", "Wing_right"])
				or name in ["part_body1_7", "part_body1_14"]):
			continue
		if part.mesh == null or name.ends_with("fittings") or name == "film_wing_upper":
			continue
		# Millimetres keep triangle intersection accurate at the shoe corners.
		faces.append_array(part.global_transform.scaled(Vector3.ONE * 1000.0) * part.mesh.get_faces())
	if faces.is_empty():
		_check(false, label + " missing fixed wing meshes")
		field.free()
		return
	wings.create_from_faces(faces)
	for toy in kit._toys:
		_check_shoe(label, toy.get_parent(), wings)
		_check_clearance(label, toy, wings)
	# A scaled airplane must retain its toy size after the body aligns to its path.
	model.scale = Vector3.ONE * 1.2
	var start := kit._toys[0].global_position
	var size := kit._toys[0].global_basis.x.length()
	_check(kit.release(field, false, 0.0, Vector3.ZERO) and kit.release(field, true, 0.0, Vector3.ZERO),
		label + " both release actions")
	kit.present(0.1, func(_x: float, _z: float, _time: float) -> float: return -10.0)
	if kit._active.size() == 2:
		var bomb := kit._active[0]
		var rocket := kit._active[1]
		_check(bomb.global_position.is_equal_approx(start) and is_equal_approx(bomb.body.scale.x, size)
			and is_equal_approx(rocket.body.scale.x, size), label + " preserves release position and scale")
		_check(rocket.velocity.is_equal_approx(Vector3(0, -1.5, -4.0)) and bomb.velocity.is_equal_approx(Vector3.DOWN * 1.5),
			label + " scale does not alter release velocity")
		# The remaining forward speed is delivered over the motor burn, before drag.
		_check(is_equal_approx(rocket.burn_s, 0.4) and (rocket.boost * rocket.burn_s).is_equal_approx(Vector3.FORWARD * 15.0),
			label + " scale does not alter rocket boost")
		_check(is_equal_approx(rocket.trail.material_override.get_shader_parameter("toy_scale"), size),
			label + " exhaust follows toy size")
	kit.reset()
	field.free()


## A shoe can sit correctly while a fin or the wider nose clips a nearby fitting.
func _check_clearance(label: String, toy: MeshInstance3D, panel: TriangleMesh) -> void:
	var vertices := toy.global_transform.scaled(Vector3.ONE * 1000.0) * toy.mesh.get_faces()
	for i in range(0, vertices.size(), 3):
		for edge in 3:
			var a := vertices[i + edge]
			var b := vertices[i + (edge + 1) % 3]
			if not panel.intersect_segment(a, b).is_empty():
				_check(false, "%s %s touches the carrier near %s mm" % [label, toy.name, a])
				return


func _check_shoe(paint: String, shoe: MeshInstance3D, panel: TriangleMesh) -> void:
	var top := shoe.mesh.get_aabb().end.y
	var points: Array[Vector3] = []
	for vertex in shoe.mesh.get_faces():
		if is_equal_approx(vertex.y, top) and vertex not in points:
			points.append(vertex)
	if points.size() != 4:
		push_error("Expected centre and four corners on " + str(shoe.name))
		_failed += 1
	var centre := Vector3.ZERO
	for corner in points:
		centre += corner * 0.25
	points.append(centre)
	for point in points:
		var p := shoe.global_transform * point * 1000.0
		var hit := panel.intersect_segment(p - Vector3.UP * 15, p + Vector3.UP * 15)
		var depth: float = p.y - hit.position.y if not hit.is_empty() else NAN
		if not (depth >= 0.2 and depth <= 8.0):
			printerr("FAIL %s shoe at %s mm overlaps mount by %.3f mm" % [paint, p, depth])
			_failed += 1
		_depths.append(depth)
