extends SceneTree

const Shadow := preload("res://render/shadow.gd")
const Cooked := preload("res://render/cooked_shadow_caster.gd")
const Airplane := preload("res://render/airplane.gd")
const Quad := preload("res://vehicles/multirotor/multirotor_visual.gd")
const QuadData := preload("res://physics/multirotor_data.gd")
const Catalog := preload("res://vehicles/multirotor/multirotor_catalog.gd")
const VehicleCue := preload("res://render/vehicle_shadow_cue.gd")

var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		printerr("FAIL ", label)
		failed += 1


func _run() -> void:
	Shadow.ShadowSettings.apply({shadow_technique = "projected", shadow_aircraft_cue = "sun"})
	var world := Node3D.new()
	root.add_child(world)
	OS.set_environment("OPENRC_AIRCRAFT_SHADOW_PROXY", "cooked")
	_test_aircraft(world)
	_test_quad(world)
	world.free()
	print("Cooked vehicle caster: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)


func _test_aircraft(world: Node3D) -> void:
	var plane := Airplane.build(Airplane.STIK_ID)
	_check(not plane.is_empty(), "stock aircraft builds")
	if plane.is_empty():
		return
	var model: Node3D = plane.root
	world.add_child(model)
	Shadow.Projected.tag_articulation(plane)
	var original := Shadow.Projected.collect(model)
	var candidate := Cooked.collect(model, Airplane.STIK_ID)
	_check(candidate.get("representation") == "cooked-caster" and candidate.mesh.surface_get_array_index_len(0) > 0
			and candidate.cooked_carriers == 1 + original.parts.size(), "stock asset matches every carrier")
	_check(candidate.triangles < original.triangles and candidate.bounds == original.bounds,
		"candidate reduces triangles and preserves framing")
	var parts_match: bool = candidate.parts.size() == original.parts.size()
	var counted: int = candidate.mesh.surface_get_array_index_len(0) / 3
	for i in mini(original.parts.size(), candidate.parts.size()):
		var part: Dictionary = original.parts[i]
		var replacement: Dictionary = candidate.parts[i]
		parts_match = parts_match and part.path == replacement.path and part.rest == replacement.rest and part.bounds == replacement.bounds
		counted += int(replacement.triangles)
	_check(parts_match, "all articulated paths, rest poses and local bounds survive")
	_check(counted == candidate.triangles, "receipt counts the indexed geometry bound to the projector")
	_check(not original.has("representation"), "original collection remains usable")
	var extra := MeshInstance3D.new()
	extra.mesh = BoxMesh.new()
	model.add_child(extra)
	var changed := Cooked.collect(model, Airplane.STIK_ID)
	var changed_full := Shadow.Projected.collect(model)
	_check(changed.mesh.get_faces() == changed_full.mesh.get_faces() and changed.get("cooked_carriers", 0) == original.parts.size(),
		"altered static geometry survives while the original moving parts still match")
	extra.free()
	_check(not Cooked.collect(model, "unknown").has("representation"), "unknown vehicle keeps full geometry")
	var carrier := Shadow.create(world)
	var stock := {stock_session = true, model_manifest_sha256 = plane.model_manifest_sha256}
	Shadow.bind_model(carrier, model, {}, stock)
	var receipt: Dictionary = carrier.get_meta("projected_shadow_geometry")
	_check(receipt.representation == "cooked-caster" and receipt.triangles == candidate.triangles
			and receipt.source_triangles == original.triangles, "stock flight bind exposes actual geometry")
	Shadow.bind_model(carrier, model)
	_check(carrier.get_meta("projected_shadow_geometry").representation == "full", "unspecified context uses full")
	model.set_meta("skin_base_sha256", "custom")
	_check(Cooked.stock_id(model, stock).is_empty(), "custom skin keeps full geometry")
	model.remove_meta("skin_base_sha256")
	OS.set_environment("OPENRC_AIRCRAFT_SHADOW_PROXY", "full")
	Shadow.bind_model(carrier, model, {}, stock)
	_check(carrier.get_meta("projected_shadow_geometry").triangles == original.triangles, "full comparison switch works")
	OS.unset_environment("OPENRC_AIRCRAFT_SHADOW_PROXY")
	Shadow.bind_model(carrier, model, {}, stock)
	var automatic: Dictionary = carrier.get_meta("projected_shadow_geometry")
	_check(automatic.requested == "auto" and automatic.representation == "cooked-caster"
			and automatic.triangles == candidate.triangles, "ordinary Stik flight selects its cooked caster")


func _test_quad(world: Node3D) -> void:
	var admitted := QuadData.load_file(Catalog.DATA_PATH)
	var data := QuadData.prepare(admitted.data, admitted.sha256)
	var quad := Quad.new()
	_check(data.ok and quad.build(data.prepared) and quad.complete_rotors, "production quad builds")
	if not quad.complete_rotors:
		return
	world.add_child(quad.root)
	var rotors := quad.rotors.map(func(rotor: Dictionary) -> Variant: return rotor.pivot)
	var cue := VehicleCue.attach(world, quad.root, {}, Callable(), rotors, Catalog.ID)
	cue._process(0.0)
	var receipt: Dictionary = cue.carrier.get_meta("projected_shadow_geometry")
	_check(receipt.requested == "auto" and receipt.representation == "cooked-caster" and receipt.cooked_carriers == 1 + rotors.size()
			and receipt.triangles < receipt.source_triangles,
		"stock activity selects reduced quad geometry")
	cue.set_vehicle(quad.root, rotors)
	cue._process(0.0)
	_check(cue.carrier.get_meta("projected_shadow_geometry").representation == "full",
		"unqualified replacement clears the previous stock identity")
