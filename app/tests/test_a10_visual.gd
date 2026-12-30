## Use the shipped scene and presentation paths at each Ghost quality level.
extends SceneTree

const Airplane := preload("res://render/airplane.gd")
const HomeResources := preload("res://ui/home_preview_resources.gd")
const Imported := preload("res://aircraft/imported_model.gd")
const Retracts := preload("res://aircraft/retractable_model.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const Lights := preload("res://render/world/aircraft_lights.gd")
const Wreck := preload("res://render/crash/wreck.gd")
const ID := "a10-thunderbolt"
var checks := 0
var failures := 0


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var saved := SkinQuality.mode
	SkinQuality.mode = "high"
	var model := Airplane.build(ID)
	_check(not model.is_empty(), "production A-10 builds")
	if not model.is_empty():
		root.add_child(model.root)
		_materials(model, 4096, 4096)
		for tier: String in ["low", "medium", "high"]:
			SkinQuality.mode = tier
			var second := Airplane.build(ID)
			_check(not second.is_empty(), "build " + tier)
			if second.is_empty(): continue
			_materials(second, 1024 if tier == "low" else (2048 if tier == "medium" else 4096),
				0 if tier == "low" else (1024 if tier == "medium" else 4096))
			_check(_paint(model) != _paint(second), "independent paint " + tier)
			second.root.free()
		_check(_paint(model).normal_texture.get_width() == 4096, "first instance keeps High")
		await process_frame
		_mechanisms(model)
		_fans(model)
		_impact(model)
		model.root.free()
	SkinQuality.mode = saved
	print("A-10 visual %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _paint(model: Dictionary) -> StandardMaterial3D:
	var body := model.root.get_node("A10_RC/Fuselage") as MeshInstance3D
	return body.get_active_material(0) as StandardMaterial3D


func _materials(model: Dictionary, albedo_width: int, normal_width: int) -> void:
	var skin := _paint(model)
	var paths := HomeResources._paint_resources(ID, "", true)
	_check(skin.albedo_texture.get_width() == albedo_width and skin.albedo_texture.resource_path in paths,
		"Home predicts the installed Ghost atlas")
	_check((skin.normal_enabled and skin.normal_texture != null
		and skin.normal_texture.get_width() == normal_width and skin.normal_texture.resource_path in paths)
		if normal_width > 0 else (not skin.normal_enabled and skin.normal_texture == null), "normal map tier")
	var hood := model.root.get_node("A10_RC/Canopy_Plexiglass") as MeshInstance3D
	var glass := hood.get_active_material(0) as StandardMaterial3D
	_check(glass != hood.mesh.surface_get_material(0) and glass.blend_mode == BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
		and glass.albedo_color.a < 0.3, "clear canopy with separate reflections")
	var surfaces := 0
	var hardware: StandardMaterial3D
	var lods := 0
	for mesh: MeshInstance3D in model.root.find_children("*", "MeshInstance3D", true, false):
		surfaces += mesh.mesh.get_surface_count()
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i) as StandardMaterial3D
			if material.resource_name == "hardware": hardware = material
		for record: Dictionary in mesh.mesh.get("_surfaces"):
			if not record.get("lods", []).is_empty(): lods += 1
	_check(surfaces <= 70 and lods > 0, "batched surfaces and screen-space LODs")
	_check(hardware != null and hardware.albedo_texture != null and hardware.metallic_texture != null
		and hardware.roughness_texture != null, "hardware palette retains metal and roughness")
	var lights := Lights.prepare_emission(model.root)
	Lights.set_emission_mode(lights, "nav")
	_check(lights.materials.size() == 5, "five switchable lens materials")
	for light: Dictionary in lights.materials:
		_check(light.material.emission_enabled == (light.group != "landing"), "navigation light mode")
	Lights.set_emission_mode(lights, "off")
	for light: Dictionary in lights.materials:
		_check(not light.material.emission_enabled, "daytime lens unlit")


func _mechanisms(model: Dictionary) -> void:
	var rig: Dictionary = model.gear_retraction
	for index in rig.data.retraction.samples.size():
		var row: Dictionary = rig.data.retraction.samples[index]
		Retracts.apply(rig, row.extension)
		for key: String in ["left", "right", "nose"]:
			var wheel: Dictionary = rig.data.wheels[key]
			var point: Array = wheel.contact_model[index]
			var hub := Imported.relative(model.root, model.gear[key])
			var contact := hub.origin + Vector3.DOWN * float(wheel.radius_m)
			_check(contact.distance_to(Vector3(point[0], point[1], point[2])) < 0.00002,
				"visible hub matches " + key + " contact at sample " + str(index))
	var lamp := model.root.get_node("A10_RC/retract_nose") as Node3D
	var bulb := lamp.transform * Vector3(0, -0.06865306, -0.02035918)
	_check(bulb.distance_to(Vector3(0.05208163, -0.10653061, -0.61456327)) < 0.00002,
		"nose strut lamp in deployed pose")
	Airplane.apply_gear(model, {left = 0.3, right = -0.2, nose = 0.9}, -0.1)
	_check(is_equal_approx(model.gear.steering.rotation.y, -0.1)
		and is_equal_approx(model.gear.nose.rotation.x, 0.9), "steering and wheel spin compose")
	var input := {aileron_left = -13.2, aileron_right = 13.2, elevator = 25.3, rudder = 20.5}
	Airplane.apply_surfaces(model, Surfaces.hinge_rotations_from_surfaces(input))
	Airplane.apply_flaps(model, 40.0)
	_check(model.hinges.size() == 10, "both flaps, elevators and rudders have independent axes")
	for role: String in model.model_manifest.bindings.controls:
		var degrees := 40.0 if role.begins_with("flap") else float(input[role])
		if role in ["aileron_left", "aileron_right", "elevator"]: degrees = -degrees
		for binding: Dictionary in model.model_manifest.bindings.controls[role].hinges:
			var hinge: Dictionary = model.hinges[binding.key]
			var local: Basis = hinge.rest.inverse() * hinge.node.basis
			_check(local.is_equal_approx(Basis(Vector3.RIGHT, deg_to_rad(degrees))),
				"signed deflection at " + binding.key)


func _fans(model: Dictionary) -> void:
	_check(not model.has_propeller and model.a10_fans.size() == 2 and model.exhausts.size() == 2,
		"twin display fans and exhausts, no propeller")
	Airplane.apply_turbine_fans(model, 0.1, 80000.0)
	for rotor: Node3D in model.a10_fans:
		_check(not rotor.basis.is_equal_approx(Basis.IDENTITY), "fan follows running engine")
	var pose: Basis = model.a10_fans[0].basis
	Airplane.apply_turbine_fans(model, 0.1, 80000.0)
	_check(model.a10_fans[0].basis == pose, "pause holds the display fan")
	Airplane.apply_turbine_fans(model, 0.0, 0.0)
	_check(model.a10_fans[0].basis.is_equal_approx(Basis.IDENTITY), "restart restores display fan")


func _impact(model: Dictionary) -> void:
	var wreck := Wreck.new()
	root.add_child(wreck)
	_check(wreck.prepare(model.root), "prepare disposable wreck")
	var counts := {}
	for group: Dictionary in wreck._groups:
		counts[group.kind] = counts.get(group.kind, 0) + 1
	_check(counts.get("engine", 0) == 2 and counts.get("wheel", 0) == 3, "separate nacelles and wheels")
	for section: String in ["wing_left", "wing_right", "elevator", "rudder", "aileron_left", "aileron_right"]:
		_check(counts.has(section), "detachable " + section)
	wreck.free()
