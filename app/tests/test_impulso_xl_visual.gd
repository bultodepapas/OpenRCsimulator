## Exercise the stock import, Workshop paint targets and parked Home placement.
extends SceneTree

const Home := preload("res://ui/home_scene.gd")
const Airplane := preload("res://render/airplane.gd")
const Importer := preload("res://aircraft/imported_model.gd")
const Linkage := preload("res://aircraft/impulso_xl_linkage.gd")
const Customization := preload("res://render/aircraft_customization.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")
const ID := "impulso-xl"
const PAINT := {"cowl": "red", "trim": "navy", "wing": "Print • upper", "tail": "Print • tail"}
var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var model := Airplane.build(ID)
	_check(not model.is_empty() and model.has(Linkage.KEY), "production builder binds animated linkages")
	if not model.is_empty():
		_paint(model)
		if model.has(Linkage.KEY): _controls(model)
		_park(model)
	print("Impulso XL visual %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _paint(model: Dictionary) -> void:
	var paint := []
	var targets := 0
	for slot: Dictionary in model.customization_bindings.paint_slots:
		paint.append({slot = slot.id, color = "#A13BCCFF", pattern = "solid", accent = "none"})
		for target: Dictionary in slot.targets:
			var part := model.root.get_node_or_null(target.node_path) as MeshInstance3D
			var index := int(target.surface)
			var mat: StandardMaterial3D
			if part != null and index < part.mesh.get_surface_count():
				mat = part.get_active_material(index) as StandardMaterial3D
			_check(mat != null and mat.resource_name == PAINT.get(slot.id)
				and (slot.id not in ["wing", "tail"] or mat.albedo_texture != null), str(target.node_path))
			targets += 1
	_check(paint.size() == 4 and targets == 8, "all eight authored paint targets")
	_check(Customization.apply(model, {paint = paint}).ok, "Workshop applies all four slots")
	_check(Customization.apply(model, {}).ok, "Workshop restores factory paint")


func _controls(model: Dictionary) -> void:
	var max_error := 0.0
	var max_angle_error := 0.0
	# Same range as the Blender rig audit. The flight installation sets its own limits.
	for step in range(-55, 56):
		var angles := {aileron_left = -step, aileron_right = step, elevator = step, rudder = step}
		Airplane.apply_surfaces(model, Surfaces.hinge_rotations_from_surfaces(angles))
		for role: String in angles:
			var track: Dictionary = model[Linkage.KEY][role]
			var aft: Vector3 = track.hinge.basis * Vector3.BACK
			var angle := atan2(aft.x if role == "rudder" else aft.y, aft.z)
			max_angle_error = maxf(max_angle_error, absf(rad_to_deg(angle) - angles[role]))
			if role == "rudder":
				var rudder: Basis = track.hinge.basis * track.inverse
				for cable: Dictionary in track.cables:
					var stud: Vector3 = cable.pivot + rudder * (cable.rest - cable.pivot)
					max_error = maxf(max_error, stud.distance_to(cable.eye.position))
					max_error = maxf(max_error, stud.distance_to(cable.wire.position))
					var end: Vector3 = cable.wire.transform * cable.span
					max_error = maxf(max_error, end.distance_to(cable.guide))
			else:
				var end: Vector3 = track.rod.transform * track.span
				max_error = maxf(max_error, end.distance_to(track.hinge.transform * track.horn))
				max_error = maxf(max_error, track.rod.position.distance_to(track.servo.transform * track.arm))
	_check(max_angle_error < 0.0001, "signed travel on all four surfaces")
	_check(max_error < 0.000005, "three rigid pushrods and four free cable spans meet their endpoints")
	Airplane.apply_surfaces(model, Surfaces.hinge_rotations_from_surfaces(
		{aileron_left = 0, aileron_right = 0, elevator = 0, rudder = 0}))


func _park(model: Dictionary) -> void:
	# Use the Home seating path without constructing the field or a renderer.
	var scene := Home.new(ID, Home.FieldLoader.DEFAULT_PATH, {}, {}, {}, "club_field", "", true)
	scene.showcase = Home.Showcase.new()
	scene.airplane = model
	scene.add_child(model.root)
	scene._presentation = scene._parked_pose(ID, model, {})
	scene._seat_preview()
	var table := scene.get_node_or_null("PitTable") as Home.Workbench
	var pose: Dictionary = scene._presentation
	var bounds: AABB = pose.bounds
	_check(absf(bounds.size.x - 1.50) < 0.001 and absf(bounds.size.z - 1.585) < 0.001, "scale and spinner-to-tail length")
	_check(table != null and table.visible and pose.grounded and pose.contacts.size() == 3, "three-point stance on PitTable")
	if table != null:
		for contact: Vector3 in pose.contacts:
			var p: Vector3 = table.transform.affine_inverse() * (model.root.transform * contact)
			_check(absf(p.y - Home.Workbench.HEIGHT) < 0.001 and absf(p.x) < table.deck_size.x / 2
				and absf(p.z) < table.deck_size.y / 2, "wheel on the tabletop")
		var hub := Importer.relative(model.root, model.propeller)
		var radial_extent := 0.0
		var blades := model.propeller.find_child("*_blades", true, false) as MeshInstance3D
		if blades != null:
			var local := Importer.relative(model.propeller, blades)
			for index in blades.mesh.get_surface_count():
				for vertex: Vector3 in blades.mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]:
					var v := local * vertex
					radial_extent = maxf(radial_extent, Vector2(v.x, v.y).length())
		_check(absf(radial_extent - 0.2032) < 0.0001, "actual blade tips match the stated radius")
		var center: Vector3 = table.transform.affine_inverse() * (model.root.transform * hub.origin)
		_check(hub.basis.z.is_equal_approx(Vector3.FORWARD) and absf(model.propeller_diameter_m - 0.4064) < 0.0001
			and center.y - model.propeller_diameter_m * 0.5 > Home.Workbench.HEIGHT, "16-inch propeller clears the deck")
	scene.free()
