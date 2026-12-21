## VQ-02-SK1. Corrupt a private copy of the registry, never installed assets.
extends SceneTree

const Paint := preload("res://render/vehicle_paint.gd")
const Quality := preload("res://render/skin_quality.gd")
const Shadow := preload("res://render/projected_shadow.gd")
const Truck := preload("res://vehicles/ground/mt8_model.gd")
const FAMILY := "extra-300-electric"
const SKIN := "radiolink"
const MISSING := "res://assets/vehicle-paints/nonexistent-test-texture.png"

var checks := 0
var failures := 0


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func _part(model: Node3D, part: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = part
	node.mesh = QuadMesh.new()
	var material := StandardMaterial3D.new()
	material.resource_name = part
	node.mesh.material = material
	model.add_child(node)
	return node


func _initialize() -> void:
	Paint._vehicles()
	var original := Paint._data
	Paint._data = original.duplicate(true)
	var previous := Quality.mode
	Quality.mode = "high"
	var model := Node3D.new()
	var body := _part(model, "Film_Fuselaje")
	var untouched := _part(model, "Unpainted")
	var source := untouched.get_active_material(0)
	_part(model, "Film_Ala")
	_part(model, "Film_Estabilizador")
	var refused := Paint.apply(model, FAMILY, SKIN)
	_check("a missing target identifies the vehicle, skin, tier and part", not refused.ok
		and FAMILY in refused.error and SKIN in refused.error and "high" in refused.error and "Film_Deriva_Timon" in refused.error)
	_check("a failed first coat leaves no partial paint or bias", not model.has_meta("vehicle_paint")
		and body.get_surface_override_material(0) == null and body.lod_bias == 1.0 and not body.has_meta(Paint.ORIGINAL_LOD_BIAS))
	var fin := _part(model, "Film_Deriva_Timon")
	var recipe := Paint._skin(FAMILY, SKIN)
	var binding: Dictionary = recipe.materials.Film_Deriva_Timon
	var normal_path: String = binding.albedo_texture
	binding.high_albedo_texture = MISSING
	var paths := Paint.resource_paths(FAMILY, SKIN)
	var painted := Paint.apply(model, FAMILY, SKIN)
	_check("missing optional High artwork uses and reports the same compact file as the loader", painted.ok
		and paths.has(normal_path) and not paths.has(MISSING) and painted.fallbacks.get(MISSING) == normal_path
		and fin.get_active_material(0).albedo_texture.resource_path == normal_path)
	_check("unpainted geometry retains its exact material", untouched.get_active_material(0) == source
		and untouched.get_surface_override_material(0) == null)
	var wrong_type := StandardMaterial3D.new()
	wrong_type.take_over_path(MISSING)
	painted = Paint.apply(model, FAMILY, SKIN)
	_check("an existing optional resource that cannot supply a texture also falls back",
		ResourceLoader.exists(MISSING) and painted.ok and painted.fallbacks.get(MISSING) == normal_path
		and fin.get_active_material(0).albedo_texture.resource_path == normal_path)
	wrong_type.resource_path = ""
	var installed := body.get_active_material(0)
	var old_bias := body.lod_bias
	recipe.nodes = {"AbsentBody": {"*": {"albedo_texture": normal_path}}}
	refused = Paint.apply(model, FAMILY, SKIN)
	_check("node artwork requires a matching part even if other surfaces matched",
		not refused.ok and "AbsentBody" in refused.error and body.get_active_material(0) == installed)
	recipe.erase("nodes")
	recipe.materials.AbsentWindow = {"opacity": 0.55}
	refused = Paint.apply(model, FAMILY, SKIN)
	_check("an opacity override requires its target", not refused.ok and "AbsentWindow" in refused.error
		and body.get_active_material(0) == installed)
	recipe.materials.erase("AbsentWindow")
	refused = Paint.apply(model, "gp-extra-300s-60", "jumper_t15")
	_check("a procedural covering needs its stock shader", not refused.ok and "covering target" in refused.error)
	var engine := _part(model, "DiamondGP123")
	refused = Paint.apply(model, "big-gasser-123", "monza")
	_check("a refused finish keeps its display engine", not refused.ok and is_instance_valid(engine)
		and engine.get_parent() == model and body.get_active_material(0) == installed)
	model.set_meta("film_library", MeshLibrary.new())
	model.set_meta("covering_family", "mega-stick")
	refused = Paint.apply(model, "mega-stick", "")
	_check("an incomplete frame retains the current paint and trim", not refused.ok and "frame" in refused.error
		and model.get_meta("vehicle_paint") == SKIN and body.get_active_material(0) == installed
		and not model.has_meta("film_trim_override") and not model.has_meta("frame_library"))
	binding.erase("high_albedo_texture")
	binding.albedo_texture = MISSING
	recipe.node_lod_bias.Film_Fuselaje = 64.0
	refused = Paint.apply(model, FAMILY, SKIN)
	_check("missing required texture refuses the full build", not refused.ok and MISSING in refused.error)
	_check("parked and direct failures preserve the installed materials and bias",
		not Paint.repaint_parked(model, FAMILY, SKIN) and body.get_active_material(0) == installed
		and body.lod_bias == old_bias and model.get_meta("vehicle_paint") == SKIN)
	binding.albedo_texture = normal_path
	_check_glazing(model, fin, binding)
	binding.normal_texture = MISSING
	Quality.mode = "medium"
	_check("Medium refuses absent relief", not Paint.apply(model, FAMILY, SKIN).ok)
	Quality.mode = "low"
	_check("Low never requests omitted relief", not Paint.resource_paths(FAMILY, SKIN).has(MISSING)
		and Paint.apply(model, FAMILY, SKIN).ok and fin.get_active_material(0).normal_texture == null
		and not model.has_meta("vehicle_paint_fallbacks"))
	_check("a stale ID restores factory paint", Paint.apply(model, FAMILY, "retired").ok
		and body.get_surface_override_material(0) == null and body.lod_bias == 1.0)
	model.free()
	var truck_recipe := Paint._skin("mt8-bisonte", "azul_glaciar")
	truck_recipe.materials.MT8_Paint_Orange.albedo_texture = MISSING
	var truck := Truck.build("azul_glaciar")
	_check("the truck builder rejects the candidate and forwards the cause", not truck.ok
		and MISSING in truck.error and not truck.has("root"))
	if truck.has("root"): truck.root.free()
	Paint._data = original
	Quality.mode = previous
	print("skin binding failures: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _check_glazing(model: Node3D, fin: MeshInstance3D, binding: Dictionary) -> void:
	var original := binding.duplicate()
	binding.albedo = "#39536e59"
	binding.transparency = "blend"
	binding.opacity = 0.42
	var installed := fin.get_active_material(0)
	_check("parked change to a different caster requires a rebuild", not Paint.repaint_parked(model, FAMILY, SKIN)
		and fin.get_active_material(0) == installed)
	for tier in Quality.TIERS:
		Quality.mode = tier
		var applied := Paint.apply(model, FAMILY, SKIN)
		var glass := fin.get_active_material(0) as StandardMaterial3D
		_check(tier + " preserves tint, independent opacity and albedo map", applied.ok and glass != null
			and glass.albedo_color.is_equal_approx(Color(Color("39536e"), 0.42))
			and glass.albedo_texture.resource_path == binding.albedo_texture
			and glass.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and not Shadow.material_casts(glass))
	Quality.mode = "high"
	installed = fin.get_active_material(0)
	for invalid in [{"transparency": "unknown"}, {"transparency": "opaque"}, {"glazed_albedo": true},
			{"opacity": -0.1}, {"opacity": 1.01}, {"opacity": NAN}, {"opacity": "0.42"}]:
		var before := binding.duplicate()
		binding.merge(invalid, true)
		var refused := Paint.apply(model, FAMILY, SKIN)
		_check("reject invalid glazing " + str(invalid), not refused.ok and "Film_Deriva_Timon" in refused.error
			and fin.get_active_material(0) == installed)
		binding.clear()
		binding.merge(before)
	binding.erase("opacity")
	binding.erase("transparency")
	binding.glazed_albedo = true
	_check("legacy glazed albedo keeps its authored alpha and depth prepass", Paint.apply(model, FAMILY, SKIN).ok
		and fin.get_active_material(0).albedo_color.is_equal_approx(Color("#39536e59"))
		and fin.get_active_material(0).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		and Shadow.surface_casts(fin, 0))
	binding.clear()
	binding.merge(original)
