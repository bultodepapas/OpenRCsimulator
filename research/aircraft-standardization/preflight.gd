extends SceneTree
## AS-09/14: catalog-discovered physical/model/package conformance. No golden files are written.
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const AircraftData := preload("res://physics/aircraft_data.gd")
const Modules := preload("res://physics/aircraft_modules.gd")
const Contacts := preload("res://physics/aircraft_contact_contract.gd")
const Builder := preload("res://render/airplane.gd")
const ImportedModel := preload("res://aircraft/imported_model.gd")
const Commands := preload("res://input/commands.gd")
const Descriptor := preload("res://workshop/descriptor.gd")


func inspect(entry: Dictionary) -> Dictionary:
	var errors := PackedStringArray()
	var report: Dictionary = {id = entry.id, visual_family = Catalog.visual_family(entry.id),
		catalog_status = entry.status, status_note = entry.get("status_note", ""),
		physical_validation = "not established by software conformance"}
	var bytes := FileAccess.get_file_as_bytes(entry.data)
	var raw: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not raw is Dictionary:
		return {id = entry.id, ok = false, errors = ["Aircraft JSON is unavailable."]}
	var classification := Modules.classify(raw)
	if not classification.ok:
		errors.append_array(classification.errors)
	var loaded := AircraftData.load_file(entry.data)
	if not loaded.ok:
		errors.append_array(loaded.errors)
	var descriptor := Descriptor.load_for(entry.id, bytes)
	if not descriptor.ok:
		errors.append_array(descriptor.errors)
	else:
		var presentation := Descriptor.verify_presentation(descriptor.descriptor)
		if not presentation.ok:
			errors.append_array(presentation.errors)
	if not errors.is_empty():
		report.ok = false
		report.errors = errors
		return report
	report.modules = classification.modules
	report.laws = classification.laws
	report.compiler_transforms = classification.compiler_transforms
	var model: Dictionary = loaded.model
	var contact := Contacts.describe(model, true)
	if not contact.ok:
		errors.append_array(contact.errors)
	else:
		report.contacts = {supports = contact.support_points.size(), hull_probes = contact.hull_probes.size(),
			wheel_profile = contact.wheel_profile.status, policy = contact.policy,
			visual_sections = "unbound physical hull labels; visual section provider declared separately"}
	var airplane := Builder.build(entry.id)
	if airplane.is_empty():
		errors.append("Model failed shared builder conformance.")
	else:
		var manifest: Dictionary = airplane.model_manifest
		report.model_adapter = manifest.builder.adapter
		report.asset = manifest.asset
		report.dependency_count = manifest.dependencies.size()
		_pose_checks(airplane, model.controls.throw_deg, errors)
		var independent := Builder.build(entry.id)
		if independent.is_empty():
			errors.append("Independent model instance failed to build.")
		else:
			if independent.root == airplane.root or independent.propeller == airplane.propeller:
				errors.append("Builder reused nodes across model instances.")
			for role: String in manifest.bindings.controls:
				for hinge: Dictionary in manifest.bindings.controls[role].hinges:
					if _node(independent.hinges[hinge.key]) == _node(airplane.hinges[hinge.key]):
						errors.append("Builder reused hinge " + role)
			_free_model(independent)
		report.render_geometry = _mesh_counts(airplane.root)
		_free_model(airplane)
	report.ok = errors.is_empty()
	report.errors = errors
	return report


func _node(value: Variant) -> Node3D:
	return value.node if value is Dictionary else value


func _free_model(airplane: Dictionary) -> void:
	# Retain active materials until all mesh instances are destroyed. The dummy
	# renderer may still inspect their shader parameters while a node is freed.
	var materials: Array[Material] = []
	for node: Node in airplane.root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.material_override != null:
			materials.append(mesh.material_override)
		if mesh.mesh != null:
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(surface)
				if material != null:
					materials.append(material)
	airplane.root.free()


func _pose_checks(airplane: Dictionary, throws: Dictionary, errors: PackedStringArray) -> void:
	var bindings: Dictionary = airplane.model_manifest.bindings.controls
	var rests: Dictionary = {}
	for role: String in bindings:
		for binding: Dictionary in bindings[role].hinges:
			rests[binding.key] = _node(airplane.hinges[binding.key]).basis
	var commands: Array[Dictionary] = []
	for command_sign: float in [-1.0, 1.0, 0.0]:
		commands.append({roll = command_sign, pitch = command_sign, yaw = command_sign, throttle = 0.0})
		# Opposite roll and pitch add on the left elevon and cancel on the right.
		if bindings.has("elevon_left") and command_sign != 0.0:
			commands.append({roll = -command_sign, pitch = command_sign, yaw = 0.0, throttle = 0.0})
	for command: Dictionary in commands:
		var surfaces := Commands.surface_deflections_deg(command, throws)
		# Elevons are the accepted symmetric/antisymmetric surface mix, including saturation.
		for side: String in ["left", "right"]:
			if bindings.has("elevon_" + side):
				surfaces["elevon_" + side] = surfaces.elevator + surfaces["aileron_" + side]
		Builder.apply_surfaces(airplane, Commands.hinge_rotations(command, throws))
		for role: String in bindings:
			var binding: Dictionary = bindings[role]
			for declared: Dictionary in binding.hinges:
				var value: Variant = airplane.hinges[declared.key]
				var node := _node(value)
				# Flight flaps follow their own actuator, not roll/pitch/yaw: like visual-only roles they hold rest here.
				if binding.visual_only or not surfaces.has(role):
					if node.basis != rests[declared.key]:
						errors.append(("Visual-only" if binding.visual_only else "Flap") + " surface moved under conventional flight commands: " + role)
					continue
				var expected: float = deg_to_rad(surfaces[role]) * (1.0 if role == "rudder" else -1.0)
				var actual: float
				if value is Dictionary:
					var relative: Basis = node.basis * value.rest.inverse()
					var witness: Vector3 = Vector3.FORWARD.cross(value.axis).normalized()
					actual = witness.signed_angle_to(relative * witness, value.axis)
					# Local +X can point either way. Express the measured turn
					# about model +X (+Y for yaw) without trusting app_sign.
					var parent := ImportedModel.relative(airplane.root, node.get_parent_node_3d())
					var axis: Vector3 = parent.basis * value.axis
					actual *= signf(axis.dot(Vector3.UP if role == "rudder" else Vector3.RIGHT))
				else:
					actual = node.rotation.y if role == "rudder" else node.rotation.x
				if not is_finite(actual) or absf(actual - expected) > 1.0e-6:
					errors.append("Surface sign/travel differs from physics: " + role + "/" + declared.key)
				if command.roll == 0.0 and command.pitch == 0.0 and not node.basis.is_equal_approx(rests[declared.key]):
					errors.append("Surface did not return to authored rest: " + declared.key)


func _mesh_counts(node: Node) -> Dictionary:
	var result := {meshes = 0, surfaces = 0, vertices = 0, triangles = 0}
	if node is MeshInstance3D and node.mesh != null:
		result.meshes += 1
		for surface in node.mesh.get_surface_count():
			result.surfaces += 1
			var arrays: Array = node.mesh.surface_get_arrays(surface)
			result.vertices += arrays[Mesh.ARRAY_VERTEX].size()
		result.triangles += node.mesh.get_faces().size() / 3
	for child: Node in node.get_children():
		var nested := _mesh_counts(child)
		for key: String in result:
			result[key] += nested[key]
	return result


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("usage: preflight.gd -- <report.json>")
		quit(2)
		return
	var rows: Array = []
	var ok := true
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		var result := inspect(entry)
		rows.append(result)
		ok = ok and result.ok
		print("AS preflight ", entry.id, " ", "PASS" if result.ok else "FAIL", " ", result.errors)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		printerr("Cannot write preflight report: ", FileAccess.get_open_error())
		quit(2)
		return
	file.store_string(JSON.stringify({format = "openrc-aircraft-preflight v1", ok = ok,
		godot = Engine.get_version_info().string, aircraft = rows}, "\t") + "\n")
	file.close()
	quit(0 if ok else 1)
