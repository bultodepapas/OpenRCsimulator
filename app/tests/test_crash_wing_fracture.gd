## CR-09: material-specific root detail follows the real detached section.
extends SceneTree

const Builder := preload("res://render/airplane.gd")
const WreckScript := preload("res://render/crash/wreck.gd")
const ScuffCache := preload("res://render/crash/airframe_scuffs.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for fixture: Array in [
		[Builder.STIK_ID, "wood"], ["gp-extra-300s-60", "wood"],
		["p51d-mustang-120", "wood"],
		["moonrunner-x99", "foam"], [Builder.AVANTI_ID, "composite"], ["a10-thunderbolt", "composite"],
	]:
		_exercise(fixture[0], fixture[1])
	print("CR-09 wing roots: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _exercise(id: String, construction: String) -> void:
	var plane: Node3D = Builder.build(id).root
	root.add_child(plane)
	var wreck := WreckScript.new()
	root.add_child(wreck)
	_check(id + " prepared", wreck.prepare(plane))
	if id == Builder.AVANTI_ID:
		_avanti_fillets(wreck, plane)
	if id == "p51d-mustang-120":
		for side: String in ["left", "right"]:
			var frame := wreck._twin.get_node("wing/wing_frame_" + side)
			_check("Mustang trim follows " + side, frame.has_node("nav_light_" + side)
				and frame.has_node("fuel_cap_" + side) and frame.has_node("gun_port_" + side + "_2"))
		_check("Mustang pitot stays on the right and flight nodes stay put",
			wreck._twin.has_node("wing/wing_frame_right/pitot_tube") and plane.has_node("pitot_tube"))
	var scuffs := ScuffCache.new()
	var authored := wreck._reveal_nodes.size()
	wreck.prepare_fractures("", scuffs)
	_check(id + " unknown construction adds nothing", wreck._reveal_nodes.size() == authored)
	scuffs.prepare(plane)
	wreck.prepare_fractures(construction, scuffs)
	wreck.prepare_fractures(construction, scuffs)
	scuffs.clear()
	if id == Builder.STIK_ID:
		_check("Stik keeps only its authored breaks", authored > 0 and wreck._reveal_nodes.size() == authored)
	elif id == "a10-thunderbolt":
		_check("A-10 uses its own section meshes without extra root surfaces",
			plane.get_meta("premium_crash_parts", false) and wreck._reveal_nodes.size() == authored)
		var pose := Transform3D(Basis.IDENTITY, Vector3(0, 4, 0))
		wreck.start(pose, Vector3.DOWN * 10.0, Vector3.ZERO, {"class": 3, "component": "left_wing_tip"})
		var panels := {}
		for group: Dictionary in wreck._groups:
			if group.kind in ["wing_left", "wing_right"]:
				panels[group.kind] = group.detached
		_check("A-10 separates only the struck wing", panels == {"wing_left": true, "wing_right": false})
		wreck.reset()
	else:
		_check(id + " single pair of hidden surfaces", wreck._reveal_nodes.size() == authored + 2)
		_check(id + " leaves the live aircraft untouched", plane.find_child("fracture_wing_left", true, false) == null)
		var left := wreck.find_child("fracture_wing_left", true, false) as MeshInstance3D
		var right := wreck.find_child("fracture_wing_right", true, false) as MeshInstance3D
		if left != null and right != null:
			_validate_cut(wreck, id, construction, left, right)
		else:
			_check(id + " provides both actual root faces", false)
	wreck.free()
	plane.free()


func _avanti_fillets(wreck: WreckScript, plane: Node3D) -> void:
	var original := plane.find_child("wing_left_fixed", true, false) as MeshInstance3D
	var left := wreck.find_child("wing_left_fixed_section_wing_left", true, false) as MeshInstance3D
	var right := wreck.find_child("wing_left_fixed_section_wing_right", true, false) as MeshInstance3D
	_check("Avanti still has its stock flight mesh", original != null and original.get_aabb().end.x > 0.1)
	_check("Avanti separates the right fillet from the left wing", left != null and right != null
		and left.get_aabb().end.x < 0.0 and right.get_aabb().position.x > 0.0)
	if left != null and right != null:
		_check("Avanti keeps all triangles and the painted finish", left.mesh.get_faces().size()
			+ right.mesh.get_faces().size() == original.mesh.get_faces().size()
			and right.get_active_material(0) == original.get_active_material(6))
		for group: Dictionary in wreck._prepared_groups:
			if right in group.members:
				_check("Avanti right fillet travels with the right panel", group.kind == "wing_right"
					and wreck.find_child("wing_right_fixed", true, false) in group.members)
				return
		_check("Avanti assigned the right fillet to a section", false)


func _validate_cut(wreck: WreckScript, id: String, construction: String, left: MeshInstance3D, right: MeshInstance3D) -> void:
	var bounds := left.mesh.get_aabb()
	var arrays := left.mesh.surface_get_arrays(0)
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	_check(id + " roots are hidden at rest", not left.visible and not right.visible)
	_check(id + " bounded coloured facets", not colours.is_empty() and colours.size() <= 720
		and left.mesh.get_surface_count() == 1 and bounds.size.z > 0.1 and bounds.size.y > 0.01)
	var sample := colours[0]
	match construction:
		"wood": _check(id + " warm wood with long spar stubs", sample.r > sample.b + 0.2 and bounds.size.x > 0.04)
		"foam": _check(id + " pale foam with short tears", sample.b > 0.6 and bounds.size.x < 0.04)
		"composite": _check(id + " graphite laminate", sample.r < 0.4)
	var pose := Transform3D(Basis(Vector3.UP, 0.4), Vector3(5, 2, -3))
	wreck.start(pose, Vector3.DOWN, Vector3.ZERO, {"class": 2, "component": "left_wing_tip"})
	_check(id + " C2 leaves both roots covered", not left.visible and not right.visible)
	wreck.start(pose, Vector3.DOWN, Vector3.ZERO, {"class": 3, "component": "left_wing_tip"})
	_check(id + " exposes only the separated wing", left.is_visible_in_tree() and not right.visible)
	var local := pose.affine_inverse() * left.global_transform
	_check(id + " cut stays registered through reparenting", local.is_equal_approx(Transform3D.IDENTITY))
	var follows := false
	for i in range(1, wreck._groups.size()):
		if wreck._groups[i].kind == "wing_left" and wreck._bodies[i].is_ancestor_of(left):
			follows = true
	_check(id + " follows the left section body", follows)
	if id == "p51d-mustang-120":
		var leg := wreck.find_child("main_gear_left_pivot", true, false)
		var other := wreck.find_child("main_gear_right_pivot", true, false)
		_check("Mustang detached panel takes only its own retract", leg.get_parent() is RigidBody3D
			and leg.get_parent().is_ancestor_of(left) and wreck._core_body.is_ancestor_of(other))
		wreck.start(pose, Vector3.DOWN, Vector3.ZERO, {"class": 4, "component": "nose"})
		wreck._process(0.5)
		_check("C4 releases the leg independently", leg.get_parent() is RigidBody3D
			and leg.get_parent() != wreck._core_body and not leg.get_parent().is_ancestor_of(left))
	wreck.reset()
	_check(id + " reset hides both without rebuilding", not left.visible and not right.visible)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL " + label)
