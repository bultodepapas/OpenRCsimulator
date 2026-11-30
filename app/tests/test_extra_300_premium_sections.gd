# The Extra EP uses its delivered pieces for the wreck, including posed controls.
extends SceneTree

const Builder := preload("res://render/airplane.gd")
const Importer := preload("res://aircraft/imported_model.gd")
const Registry := preload("res://aircraft/model_registry.gd")
const Sections := preload("res://aircraft/extra_300_electric_crash.gd")
const Skins := preload("res://aircraft/custom_skin.gd")
const Wreck := preload("res://render/crash/wreck.gd")
const ID := "extra-300-electric"
const PARTS := ["wing_left", "wing_right", "horizontal_tail", "vertical_tail", "engine", "canopy", "propeller",
	"gear", "aileron_left", "aileron_right", "elevator", "rudder", "wheel"]

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, condition: bool, detail := "") -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	var skin := _install_skin()
	check("player paint package imports", skin.get("ok", false))
	var model: Dictionary = Builder.build(ID, NAN, {}, str(skin.get("id", ""))) if skin.get("ok", false) else {}
	var other: Dictionary = Builder.build(ID)
	check("two production models build", not model.is_empty() and not other.is_empty())
	if model.is_empty() or other.is_empty():
		if not model.is_empty(): model.root.free()
		if not other.is_empty(): other.root.free()
		quit(1)
		return
	var plane: Node3D = model.root
	root.add_child(plane)
	# Keep the test above the field so the wreck's ground-clearance correction
	# does not translate the whole airframe while comparing impact poses.
	plane.position.y = 5.0
	root.add_child(other.root)
	await process_frame
	check("premium mapping is present on both models", bool(plane.get_meta("premium_crash_parts", false))
		and bool(other.root.get_meta("premium_crash_parts", false)))
	check("binding is idempotent", Sections.bind(model))
	check("the normal model contract still accepts original glTF section tags",
		Registry.validate_derived(model.model_manifest, model).get("ok", false))
	_check_mapping(model, other)
	_check_atomic_failure()

	# A player skin is an instance-owned override; the prepared twin must retain
	# that exact material without changing the source or another airplane.
	var film := plane.find_child("Film_Ala_L", true, false) as MeshInstance3D
	var paint: Material = film.get_active_material(0) if film != null and film.mesh != null and film.mesh.get_surface_count() > 0 else null
	check("player paint installed on the real wing film", paint != null and model.get("custom_skin", {}).get("id", "") == skin.id)
	var before_prepare := _snapshot(plane)
	var wreck: Variant = Wreck.new()
	root.add_child(wreck)
	await process_frame
	wreck.set_process(false)
	check("prepare builds a real-parts twin", wreck.prepare(plane))
	check("preparation leaves the flying model and node owners unchanged", _snapshot(plane) == before_prepare)
	var counts := _mesh_counts(plane)
	check("prepared wreck retains every source mesh, surface and triangle", counts[0] > 0 and counts == _mesh_counts(wreck._twin), str(counts))
	var twin_film := wreck._twin.find_child("Film_Ala_L", true, false) as MeshInstance3D
	check("wreck retains the selected wing paint", twin_film != null and twin_film.get_active_material(0) == paint)
	var twin_before := _snapshot(wreck._twin)
	_check_grouping(wreck)
	var pose_pairs := _check_current_pose(model, wreck)
	var posed_snapshot := _snapshot(plane)
	_check_c2(wreck, plane)
	_check_c3(wreck, plane)
	_check_c4(wreck, plane, pose_pairs)
	wreck.reset()
	check("reset restores the complete prepared twin hierarchy and node owners", _snapshot(wreck._twin) == twin_before)
	check("breakup and reset never mutate the posed flying model or owners", _snapshot(plane) == posed_snapshot)
	check("reset retains the selected paint", twin_film != null and twin_film.get_active_material(0) == paint
		and film.get_active_material(0) == paint)
	check("the independent model's film material is untouched",
		(other.root.find_child("Film_Ala_L", true, false) as MeshInstance3D).get_active_material(0) != paint)
	wreck.free()
	plane.free()
	other.root.free()
	DirAccess.remove_absolute(Skins._path_for(ID, skin.id))
	DirAccess.remove_absolute(skin.package)
	DirAccess.remove_absolute(Skins._root + ID)
	DirAccess.remove_absolute(Skins._root)
	Skins._root = Skins.ROOT
	print("EXTRA_PREMIUM_SECTIONS %d checks %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _install_skin() -> Dictionary:
	Skins._root = "user://extra-premium-sections-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(Skins._root)
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.1, 0.8, 0.6, 1.0))
	var manifest := {format = "openrc-skin", version = 1, aircraft_id = ID,
		base_asset_sha256 = Sections.ASSET_SHA256, label = "Premium sections test",
		materials = [{name = "Film_Ala", base_color = [1, 1, 1, 1], texture = "paint.png"}]}
	var path := Skins._root + "fixture.orskin"
	var zip := ZIPPacker.new()
	if zip.open(path) != OK: return {ok = false}
	zip.start_file("manifest.json")
	zip.write_file(JSON.stringify(manifest).to_utf8_buffer())
	zip.close_file()
	zip.start_file("paint.png")
	zip.write_file(image.save_png_to_buffer())
	zip.close_file()
	zip.close()
	var imported := Skins.import_file(path, ID)
	imported.package = path
	return imported


func _check_mapping(model: Dictionary, other: Dictionary) -> void:
	var plane: Node3D = model.root
	for role: String in Sections.HINGES:
		var node: Node3D = model.hinges[role].node
		check(role + " is independently releasable", node.get_meta(Sections.SECTION_META, "") == role)
		check(role + " live hinge is sampled on impact", node.get_meta(Sections.POSE_META, false) == true)
		for name: String in Sections.TRACKS[role]:
			var part := plane.find_child(name, true, false) as Node3D
			check(role + " linkage sampled: " + name, part != null and part.get_meta(Sections.POSE_META, false) == true)
	for role: String in Sections.WHEELS:
		var wheel: Node3D = model.gear[role]
		check(role + " wheel/steering pose sampled", wheel.get_meta(Sections.POSE_META, false) == true)
	check("rotor pose sampled", model.propeller.get_meta(Sections.POSE_META, false) == true)
	for name: String in Sections.PARTS:
		var part := plane.find_child(name, true, false) as Node3D
		var reference: Array = Sections.PARTS[name]
		var extras: Dictionary = part.get_meta("extras", {}) if part != null else {}
		check(name + " keeps authored metadata and receives its wreck section", part != null
			and extras.get("openrc_section", "") == reference[0]
			and part.get_meta(Sections.SECTION_META, "") == reference[1])
	var a := plane.find_child("Horquilla_Aleron_L", true, false)
	var b: Node = (other.root as Node3D).find_child("Horquilla_Aleron_L", true, false)
	a.set_meta(Sections.SECTION_META, "test-instance")
	check("section metadata belongs to each model instance", b.get_meta(Sections.SECTION_META, "") == "aileron_left")
	a.set_meta(Sections.SECTION_META, "aileron_left")


func _check_atomic_failure() -> void:
	var described: Dictionary = Registry.describe(ID)
	check("manifest is available for negative binding test", described.get("ok", false))
	if not described.get("ok", false): return
	var unbound: Dictionary = Importer.build(described.manifest)
	check("unbound imported model builds", not unbound.is_empty())
	if unbound.is_empty(): return
	var node := unbound.root.find_child("Film_Aleron_L", true, false) as Node3D
	if node != null:
		var extras: Dictionary = node.get_meta("extras", {}).duplicate(true)
		extras.openrc_section = "core"
		node.set_meta("extras", extras)
	check("unexpected source section is rejected", node != null and not Sections.bind(unbound))
	var marked := 0
	for child: Node in unbound.root.find_children("*", "Node3D", true, false):
		if child.has_meta(Sections.POSE_META) or child.has_meta(Sections.SECTION_META): marked += 1
	check("failed binding is atomic", marked == 0 and not unbound.root.has_meta("premium_crash_parts"))
	unbound.root.free()


func _check_grouping(wreck: Variant) -> void:
	for kind: String in PARTS:
		check("real %s section prepared" % kind, not _groups(wreck, kind).is_empty(), str(wreck._group_names()))
	check("separate left and right main wheels", _groups(wreck, "wheel").size() == 2)
	check("all groups fit the fixed body pool", wreck._groups.size() <= Wreck.MAX_BODIES, str(wreck._group_names()))
	for example: Array in [
		["wing_left", "W4_L"], ["wing_left", "Film_Ala_L"], ["wing_left", "Servo_Aleron_L_brazo"],
		["wing_right", "W4_R"], ["wing_right", "Film_Ala_R"], ["wing_right", "Servo_Aleron_R_brazo"],
		["aileron_left", "Film_Aleron_L"], ["aileron_left", "Varilla_Aleron_L"],
		["aileron_right", "Film_Aleron_R"], ["aileron_right", "Varilla_Aleron_R"],
		["horizontal_tail", "Estabilizador_balsa4"], ["elevator", "Film_Elevador_L"],
		["vertical_tail", "Deriva_balsa4"], ["rudder", "Film_Timon"], ["rudder", "Rueda_Cola"],
		["engine", "Capota"], ["engine", "Capota_Toma_L"], ["engine", "Capota_Toma_R"],
		["propeller", "Helice_9x6E"], ["wheel", "Llanta_L"], ["wheel", "Llanta_R"],
	]:
		check("%s owns %s" % example, _contains(wreck, example[0], example[1]))
	# Nested copies of the same rigid part must not also be selected as roots.
	var selected: Array[Node] = []
	for group: Dictionary in wreck._groups.slice(1):
		for member: Node in group.members: selected.append(member)
	var nested := false
	for a: Node in selected:
		for b: Node in selected:
			if a != b and a.is_ancestor_of(b): nested = true
	check("prepared member roots do not overlap", not nested)


func _check_current_pose(model: Dictionary, wreck: Variant) -> Array:
	var plane: Node3D = model.root
	var pairs: Array[Dictionary] = []
	for source: Node in plane.find_children("*", "Node3D", true, false):
		if source.get_meta(Sections.POSE_META, false):
			var copy := wreck._twin.get_node_or_null(plane.get_path_to(source)) as Node3D
			check("prepared pose target exists: " + str(source.name), copy != null)
			if copy != null: pairs.append({source = source, copy = copy})
	check("all 20 moving sources are bound", pairs.size() == 20, str(pairs.size()))
	Builder.apply_surfaces(model, {"aileron_left": {"x": -0.3, "y": 0.0}, "aileron_right": {"x": 0.23, "y": 0.0},
		"elevator": {"x": -0.25, "y": 0.0}, "rudder": {"x": 0.0, "y": 0.2}})
	Builder.apply_gear(model, {"left": 0.4, "right": -0.6, "tail": 0.7}, 0.18)
	model.propeller.rotation.z = 0.82
	_start(wreck, plane, 2, "canopy")
	for pair: Dictionary in pairs:
		check("impact preserves current " + str(pair.source.name),
			(pair.copy as Node3D).global_transform.is_equal_approx((pair.source as Node3D).global_transform))
	wreck.reset()
	return pairs


func _check_c2(wreck: Variant, plane: Node3D) -> void:
	for kind: String in ["aileron_left", "aileron_right", "elevator", "rudder"]:
		_start(wreck, plane, 2, kind)
		check("C2 releases only " + kind, _released(wreck) == [kind], str(_released(wreck)))
	var left := _group_with(wreck, "wheel", "wheel_left_axle")
	if not left.is_empty():
		_start(wreck, plane, 2, "wheel", plane.global_transform * Vector3(left.center))
		check("C2 wheel strike releases only one wheel", _released(wreck) == ["wheel"], str(_released(wreck)))
		check("C2 releases the struck main wheel", bool(_group_with(wreck, "wheel", "wheel_left_axle").get("detached", false))
			and not bool(_group_with(wreck, "wheel", "wheel_right_axle").get("detached", false)))
	else:
		check("left wheel section exists for impact", false)


func _check_c3(wreck: Variant, plane: Node3D) -> void:
	for pair: Array in [["left_wing_tip", "wing_left", "aileron_left"], ["right_wing_tip", "wing_right", "aileron_right"]]:
		_start(wreck, plane, 3, pair[0])
		var parts := _groups(wreck, pair[2])
		var part: Dictionary = parts[0] if not parts.is_empty() else {}
		check("C3 " + pair[1] + " carries its control", bool(part.get("carried", false))
			and not bool(part.get("detached", false)) and _contains(wreck, pair[1], Sections.HINGES[pair[2]][0]))
	_start(wreck, plane, 3, "tail")
	for pair: Array in [["horizontal_tail", "elevator"], ["vertical_tail", "rudder"]]:
		var parts := _groups(wreck, pair[1])
		var part: Dictionary = parts[0] if not parts.is_empty() else {}
		check("C3 " + pair[0] + " carries its control", bool(part.get("carried", false))
			and _contains(wreck, pair[0], Sections.HINGES[pair[1]][0]))
	_start(wreck, plane, 3, "gear")
	for wheel: Dictionary in _groups(wreck, "wheel"):
		check("C3 gear carries a main wheel", bool(wheel.get("carried", false)))


func _check_c4(wreck: Variant, plane: Node3D, pose_pairs: Array) -> void:
	_start(wreck, plane, 4, "airframe")
	for group: Dictionary in wreck._groups.slice(1):
		check("C4 releases " + str(group.key), bool(group.get("detached", false)) and not bool(group.get("carried", false)))
	wreck._process(1.0)
	for i in range(1, wreck._groups.size()):
		var group: Dictionary = wreck._groups[i]
		check("C4 activates " + str(group.key), bool(group.get("activated", false)))
		for member: Node in group.members:
			check("C4 gives %s its own section body" % member.name, member.get_parent() == wreck._bodies[i])
	for pair: Dictionary in pose_pairs:
		check("C4 keeps the current pose of " + str(pair.source.name),
			(pair.copy as Node3D).global_transform.is_equal_approx((pair.source as Node3D).global_transform))


func _start(wreck: Variant, plane: Node3D, level: int, component: String, contact: Variant = null) -> void:
	wreck.reset()
	var severity := {"class": level, "component": component, "mass_kg": 1.5, "seed": 7}
	if contact is Vector3: severity.contact_point_world = contact
	wreck.start(plane.global_transform, Vector3(0, -10, -5), Vector3.ZERO, severity)


func _groups(wreck: Variant, kind: String) -> Array:
	return wreck._groups.filter(func(group: Dictionary) -> bool: return str(group.kind) == kind)


func _contains(wreck: Variant, kind: String, name: String) -> bool:
	return not _group_with(wreck, kind, name).is_empty()


func _group_with(wreck: Variant, kind: String, name: String) -> Dictionary:
	for group: Dictionary in _groups(wreck, kind):
		for node: Node in group.members:
			if str(node.name) == name or node.find_child(name, true, false) != null: return group
	return {}


func _released(wreck: Variant) -> Array:
	var result := []
	for group: Dictionary in wreck._groups.slice(1):
		if bool(group.get("detached", false)): result.append(str(group.kind))
	result.sort()
	return result


func _snapshot(plane: Node3D) -> Dictionary:
	var result := {}
	for node: Node in plane.find_children("*", "Node3D", true, false):
		result[str(plane.get_path_to(node))] = [(node as Node3D).transform, node.owner, (node as Node3D).visible]
	return result


func _mesh_counts(plane: Node3D) -> Array:
	var result := [0, 0, 0]
	for node: Node in plane.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null: continue
		result[0] += 1
		result[1] += mesh.get_surface_count()
		for surface in mesh.get_surface_count():
			var count: int = mesh.surface_get_array_index_len(surface)
			result[2] += (count if count > 0 else mesh.surface_get_array_len(surface)) / 3
	return result
