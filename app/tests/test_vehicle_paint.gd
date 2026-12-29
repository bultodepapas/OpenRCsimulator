## Stock paints of the HX-700 and the RC cars (render/vehicle_paint.gd, data/vehicle_paints.json): every binding
## resolves, paint never mutates the shared imported materials, repainting stays one copy deep, the HX-700 carbon fix
## is always on, and the Monster Car 2 neon follows a painted colour.
extends SceneTree

const VehiclePaint := preload("res://render/vehicle_paint.gd")
const HX700 := preload("res://aircraft/hx700_model.gd")
const Articulated := preload("res://aircraft/hx700_articulated_model.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const P51Finish := preload("res://aircraft/p51d_finish.gd")
const Mt8Model := preload("res://vehicles/ground/mt8_model.gd")
const SenderoModel := preload("res://vehicles/ground/sendero_318_model.gd")
const NeveModel := preload("res://vehicles/ground/neve_360_model.gd")
const MonsterCar2Model := preload("res://vehicles/ground/monster_car_2_model.gd")
const MonsterCar2Lights := preload("res://vehicles/ground/monster_car_2_lights.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const Shadow := preload("res://render/projected_shadow.gd")
const HELI := "xcell-60-research"
const SHARED_MAPS := "res://assets/vehicle-paints/shared/"
const NEVE_MAPS := {
	"Neve_Alloy": {"roughness": SHARED_MAPS + "brushed_metal_roughness.jpg"},
	"Neve_Rubber": {"normal": SHARED_MAPS + "rubber_normal.jpg"},
	"Neve_Composite": {"normal": SHARED_MAPS + "carbon_twill_normal.jpg",
		"roughness": SHARED_MAPS + "carbon_twill_roughness.jpg"},
}

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: %s %s" % [label, detail])


func _run() -> void:
	_check_data()
	_check_twin_porter_nuit_ivoire()
	_check_twin_porter_jump_run()
	_check_big_gasser_paint("silver_mustang", "markings.png")
	_check_big_gasser_paint("blackbird", "blackbird.png")
	_check_big_gasser_paint("fauxrari", "fauxrari.png")
	_check_big_gasser_paint("monza", "monza.png")
	_check_big_gasser_diamond("diamond")
	_check_big_gasser_diamond("diamond_gp123")
	_check_big_gasser_liveries()
	var incomplete := Node3D.new()
	check("Diamond needs a fixed propeller mount", not VehiclePaint.apply(incomplete, "big-gasser-123", "diamond_gp123").ok
		and incomplete.get_child_count() == 0)
	incomplete.free()
	_check_helicopter()
	_check_inspection_layer()
	_check_suspension()
	_check_cars()
	_check_stik_cyberpunk()
	_check_stik_gear()
	_check_extra_livery()
	_check_p51_liveries()
	_check_extra_ep_radiolink()
	_check_lumber_livery()
	_check_lumber_wood_livery()
	_check_lumber_glass_livery()
	_check_lumber_metal_livery()
	_check_jet_livery()
	_check_jeti_ruby()
	_check_elan_35()
	_check_classic_livery()
	_check_jet_glass()
	_check_sabre_livery()
	_check_steam_livery()
	_check_camo_livery()
	_check_marquetry_livery()
	_check_stik_metal()
	_check_stik_blackbird()
	_check_stik_honeybee()
	print("Vehicle paint: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check_data() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VehiclePaint.DATA_PATH))
	check("the paint registry parses", parsed is Dictionary and parsed.get("format") == VehiclePaint.FORMAT)
	for family: String in parsed.vehicles:
		var entry: Dictionary = parsed.vehicles[family]
		var ids := {}
		for skin: Dictionary in entry.skins:
			check("%s skin id is a valid livery key: %s" % [family, skin.id], preload("res://aircraft/model_manifest.gd").is_livery_id(skin.id))
			check("%s skin id is unique: %s" % [family, skin.id], not ids.has(skin.id))
			ids[skin.id] = true
		var groups: Array = [entry.base]
		for skin: Dictionary in entry.skins:
			groups.append(skin.materials)
		for group: Dictionary in groups:
			for material_name: String in group:
				for field: String in ["albedo_texture", "emission_texture", "normal_texture", "roughness_texture", "metallic_texture"]:
					if group[material_name].has(field) and group[material_name][field] != null:  # null removes the map
						check("texture exists: " + str(group[material_name][field]), ResourceLoader.exists(str(group[material_name][field])))
	check("unknown vehicles and skins fall back", VehiclePaint.choices("ugly-stik-60").is_empty()
		and VehiclePaint.resolve("mt8-bisonte", "nope") == "" and not VehiclePaint.contains("mt8-bisonte", "nope"))


func _check_twin_porter_nuit_ivoire() -> void:
	var family := "guaro3d-twin-porter"
	var skin := "nuit_ivoire"
	check("Twin Porter offers Noche de Marfil", AirplaneBuilder.resolve_livery(family, skin) == skin)
	var built := AirplaneBuilder.build(family, NAN, {}, skin)
	check("Twin Porter builds with Noche de Marfil", not built.is_empty())
	if built.is_empty():
		return
	var airframe: Node3D = built.root
	var body := airframe.find_child("part_body1", true, false) as MeshInstance3D
	var wing := airframe.find_child("part_body1_14", true, false) as MeshInstance3D
	var engine := airframe.find_child("part_body1_12", true, false) as MeshInstance3D
	var fin := airframe.find_child("part_body1_26", true, false) as MeshInstance3D
	var source := body.mesh.surface_get_material(0)
	var painted := body.get_active_material(0) as ShaderMaterial
	check("Twin Porter paints body, wing, nacelle and fin by their own shapes",
		painted != null and (wing.get_active_material(0) as ShaderMaterial).get_shader_parameter("part") == 1
		and (engine.get_active_material(0) as ShaderMaterial).get_shader_parameter("part") == 2
		and (fin.get_active_material(0) as ShaderMaterial).get_shader_parameter("part") == 3
		and body.mesh.surface_get_material(0) == source)
	check("Twin Porter shader keeps the original material", painted != null
		and painted.get_meta(VehiclePaint.ORIGIN_META, null) == source
		and painted.get_shader_parameter("paint_to_model") is Transform3D)
	for part: int in [5, 6, 7]:
		var node_names: Array[String] = []
		match part:
			5: node_names = ["part_body1_2", "part_body1_24"]
			6: node_names = ["part_body1_11", "part_body1_19", "part_body1_17", "part_body1_34"]
			7: node_names = ["part_body1_18", "part_body1_31", "part_body1_35", "part_body1_36"]
		for node_name: String in node_names:
			var node := airframe.find_child(node_name, true, false) as MeshInstance3D
			var material := node.get_active_material(0) as ShaderMaterial if node != null else null
			check("Twin Porter %s has finish %d" % [node_name, part], material != null
				and material.get_shader_parameter("part") == part)
	var prop_source_meshes := {}
	for node_name: String in ["part_body1_9", "part_body1_13"]:
		var propeller := airframe.find_child(node_name, true, false) as MeshInstance3D
		var material := propeller.get_active_material(0) as StandardMaterial3D if propeller != null else null
		var original_mesh := propeller.get_meta(VehiclePaint.ORIGIN_MESH_META, null) as ArrayMesh if propeller != null else null
		check("Twin Porter %s paints blades and spinner without changing the source mesh" % node_name,
			material != null and material.vertex_color_use_as_albedo and original_mesh != null
			and propeller.mesh != original_mesh and material.get_meta(VehiclePaint.ORIGIN_META, null)
				== original_mesh.surface_get_material(0)
			and propeller.mesh.get_aabb().position.is_equal_approx(original_mesh.get_aabb().position)
			and propeller.mesh.get_aabb().size.is_equal_approx(original_mesh.get_aabb().size)
			and (propeller.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				> (original_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		prop_source_meshes[node_name] = original_mesh
	VehiclePaint.apply(airframe, family)
	check("Twin Porter factory paint restores its original surface", body.get_active_material(0) == source
		and wing.get_surface_override_material(0) == null)
	for node_name: String in prop_source_meshes:
		var propeller := airframe.find_child(node_name, true, false) as MeshInstance3D
		check("Twin Porter %s restores its source mesh" % node_name,
			propeller.mesh == prop_source_meshes[node_name]
			and propeller.get_surface_override_material(0) == null)
	var previous := SceneDetail._preference
	SceneDetail.set_preference("low")
	VehiclePaint.apply(airframe, family, skin)
	SceneDetail.set_preference(previous)
	painted = body.get_active_material(0) as ShaderMaterial
	check("Twin Porter low detail keeps broad paint but omits fine marks", painted != null
		and not bool(painted.get_shader_parameter("fine_detail"))
		and painted.get_meta(VehiclePaint.ORIGIN_META, null) == source)
	airframe.free()


## The Jumper livery binds a ShaderMaterial template: each part gets its own copy carrying the decal atlas.
func _check_twin_porter_jump_run() -> void:
	var family := "guaro3d-twin-porter"
	var skin := "jump_run"
	var template_path := "res://assets/vehicle-paints/guaro3d-twin-porter/jump_run.tres"
	check("Twin Porter offers Jumper RC Jump Run", AirplaneBuilder.resolve_livery(family, skin) == skin)
	var built := AirplaneBuilder.build(family, NAN, {}, skin)
	check("Twin Porter builds with Jumper RC Jump Run", not built.is_empty())
	if built.is_empty():
		return
	var airframe: Node3D = built.root
	var template := load(template_path) as ShaderMaterial
	var decals := template.get_shader_parameter("decals") as Texture2D
	check("Jump Run template carries its decal atlas", decals != null and decals.get_width() == 2048
		and decals.get_height() == 1024)
	var expected := {"part_body1": 0, "part_body1_37": 0, "part_body1_14": 1, "part_body1_1": 1, "part_body1_25": 2,
		"part_body1_23": 3, "part_body1_29": 4, "part_body1_24": 5, "part_body1_19": 6, "part_body1_35": 7}
	var body := airframe.find_child("part_body1", true, false) as MeshInstance3D
	var source := body.mesh.surface_get_material(0)
	for node_name: String in expected:
		var node := airframe.find_child(node_name, true, false) as MeshInstance3D
		var material := node.get_active_material(0) as ShaderMaterial if node != null else null
		check("Jump Run paints %s as part %d with the logo atlas" % [node_name, expected[node_name]], material != null
			and material != template and material.shader == template.shader
			and material.get_shader_parameter("part") == expected[node_name]
			and material.get_shader_parameter("decals") == decals
			and material.get_shader_parameter("paint_to_model") is Transform3D)
	var propeller := airframe.find_child("part_body1_9", true, false) as MeshInstance3D
	var blades := propeller.get_active_material(0) as StandardMaterial3D
	check("Jump Run props are plain charcoal without the Noche de Marfil vertex paint", blades != null
		and not blades.vertex_color_use_as_albedo and not propeller.has_meta(VehiclePaint.ORIGIN_MESH_META))
	var previous := SceneDetail._preference
	SceneDetail.set_preference("low")
	VehiclePaint.apply(airframe, family, skin)
	SceneDetail.set_preference(previous)
	var low := body.get_active_material(0) as ShaderMaterial
	check("Jump Run at Low keeps the logos but omits fine marks", low != null
		and not bool(low.get_shader_parameter("fine_detail")) and low.get_shader_parameter("decals") == decals)
	VehiclePaint.apply(airframe, family)
	check("Jump Run factory paint restores the original surface", body.get_active_material(0) == source)
	airframe.free()


func _check_big_gasser_paint(skin: String, atlas: String) -> void:
	var family := "big-gasser-123"
	var decals := load("res://assets/vehicle-paints/big-gasser-123/" + atlas) as Texture2D
	check("Big Gasser offers " + skin, AirplaneBuilder.resolve_livery(family, skin) == skin)
	var built := AirplaneBuilder.build(family, NAN, {}, skin)
	check(skin + " builds from the default Big Gasser", not built.is_empty())
	if built.is_empty():
		return
	var plane: Node3D = built.root
	var expected := {"Extra300_root__nm_a_mesh": 0, "Film_Ala_L_mesh": 1, "Film_Aleron_R_mesh": 1,
		"Film_Elevador_L_mesh": 2, "Film_Timon_mesh": 3, "Capota_mesh": 4, "Extra300_root__espejo_R_mesh": 5}
	for node_name: String in expected:
		var mesh := plane.find_child(node_name, true, false) as MeshInstance3D
		var paint := mesh.get_active_material(0) as ShaderMaterial if mesh != null else null
		check(skin + " projects markings on " + node_name, paint != null
			and paint.get_shader_parameter("part") == expected[node_name]
			and paint.get_shader_parameter("paint_to_model") is Transform3D
			and decals != null and paint.get_shader_parameter("decals") == decals)
	var wing := plane.find_child("Film_Ala_L_mesh", true, false) as MeshInstance3D
	var previous := SceneDetail._preference
	SceneDetail.set_preference("low")
	VehiclePaint.apply(plane, family, skin)
	SceneDetail.set_preference(previous)
	var low := wing.get_active_material(0) as ShaderMaterial
	check(skin + " at Low retains the insignia without fine detail", low != null
		and low.get_shader_parameter("decals") == decals and not low.get_shader_parameter("fine_detail"))
	var horn := plane.find_child("Cuerno_Elevador_mesh", true, false) as MeshInstance3D
	check(skin + " moulds the control horns in dark nylon", _named_surface(horn, "Paleta_1cara").albedo_color.v < 0.2)
	VehiclePaint.apply(plane, family)
	check("Big Gasser default film returns after " + skin, _is_finish(wing, "sunburst.gdshader", 1))
	plane.free()


func _is_finish(node: MeshInstance3D, shader: String, part: int, slot := 0) -> bool:
	var paint := node.get_active_material(slot) as ShaderMaterial
	return paint != null and paint.shader.resource_path.get_file() == shader \
		and paint.get_shader_parameter("part") == part and paint.get_shader_parameter("paint_to_model") is Transform3D \
		and paint.get_meta(VehiclePaint.ORIGIN_META, null) == node.mesh.surface_get_material(slot)


func _named_surface(node: MeshInstance3D, material: String) -> Material:
	for slot in node.mesh.get_surface_count():
		if node.mesh.surface_get_material(slot).resource_name == material:
			return node.get_active_material(slot)
	return null


## The four delivered models get their film, glass and propeller from `liveries`; a player kit keeps the model's own.
func _check_big_gasser_liveries() -> void:
	var family := "big-gasser-123"
	var shaders := {"base": "sunburst.gdshader", "hot_rod": "hot_rod.gdshader", "delirio": "", "transparent": "sunburst_clear.gdshader"}
	var films := {"Film_Fuselaje": 0, "Film_Ala": 1, "Film_Estabilizador": 2, "Film_Deriva_Timon": 3}
	for livery: String in shaders:
		var plane: Node3D = AirplaneBuilder.build(family, NAN, {}, "" if livery == "base" else livery).root
		var seen := {}
		for node: MeshInstance3D in plane.find_children("*", "MeshInstance3D", true, false):
			for slot in node.mesh.get_surface_count() if node.mesh != null else 0:
				var film := node.mesh.surface_get_material(slot).resource_name
				if not film in films: continue
				seen[film] = true
				check("%s finishes %s of %s" % [livery, film, node.name], _is_finish(node, shaders[livery], films[film], slot)
					if shaders[livery] != "" else node.get_active_material(slot) == node.mesh.surface_get_material(slot))
		check(livery + " has all four kinds of film", seen.size() == films.size())
		var clear: Array = plane.find_children("*", "MeshInstance3D", true, false).filter(func(node: MeshInstance3D) -> bool:
			return node.mesh != null and _named_surface(node, "Canopy_PETG_Claro") != null)
		check(livery + " canopy draws one clean layer", clear.size() == 1
			and (_named_surface(clear[0], "Canopy_PETG_Claro") as StandardMaterial3D).cull_mode == BaseMaterial3D.CULL_BACK)
		var blades: Array = plane.find_children("*", "MeshInstance3D", true, false).filter(func(node: MeshInstance3D) -> bool:
			return node.mesh != null and _named_surface(node, "Helice_Nylon_Carbono") is ShaderMaterial)
		check(livery + " propeller has painted tips", blades.size() >= 1 and blades.all(func(node: MeshInstance3D) -> bool:
			return (_named_surface(node, "Helice_Nylon_Carbono") as ShaderMaterial).get_shader_parameter("paint_to_pivot") is Projection))
		plane.free()
	var paths := VehiclePaint.resource_paths(family, "transparent")
	check("a delivered livery preloads its own finish", paths.has("res://assets/vehicle-paints/big-gasser-123/transparent.tres")
		and not paths.has("res://assets/vehicle-paints/big-gasser-123/sunburst.tres"))
	# Player kits repaint the imported images, so nothing here may cover them.
	var kit: Node3D = AirplaneBuilder.build(family).root
	kit.remove_meta(VehiclePaint.LIVERY_META)
	VehiclePaint.apply(kit, family)
	var wing := kit.find_child("Film_Ala_L_mesh", true, false) as MeshInstance3D
	check("a player kit starts from the imported film", wing.get_active_material(0) == wing.mesh.surface_get_material(0))
	kit.free()


func _check_big_gasser_diamond(skin: String) -> void:
	var family := "big-gasser-123"
	var assets := "res://assets/vehicle-paints/big-gasser-123/"
	var metal := skin == "diamond_gp123"
	var paths := VehiclePaint.resource_paths(family, skin)
	check("only Diamond requests the GP123 insert", assets + "gp123.glb" in paths
		and assets + "diamond.tres" in paths and assets + "gp123.glb" not in VehiclePaint.resource_paths(family, "monza"))
	var built := AirplaneBuilder.build(family, NAN, {}, skin)
	check(skin + " builds", not built.is_empty() and built.root.get_meta("vehicle_paint") == skin)
	if built.is_empty(): return
	var plane: Node3D = built.root
	var engine := plane.get_node_or_null("DiamondGP123") as Node3D
	var mount := plane.find_child("propeller_mount", true, false) as Node3D
	var hub := Vector3.ZERO
	var ancestor := mount
	while ancestor != null and ancestor != plane:
		hub = ancestor.transform * hub
		ancestor = ancestor.get_parent_node_3d()
	check("GP123 follows the fixed hub, outside the spinning propeller", engine != null
		and engine.position.is_equal_approx(hub) and not built.propeller.is_ancestor_of(engine))
	check("Diamond needs a full rebuild for parked repaint", not VehiclePaint.can_repaint(plane, family, ""))
	var shader := load(assets + ("diamond.gdshader" if VehiclePaint.detail_enabled() else "diamond_low.gdshader")) as Shader
	var cast := load(assets + "gp123.gdshader") as Shader
	var special := {"Helice_Nylon_Carbono": 4, "Canopy_PETG_Claro": 2, "Film_Ala": 1}
	var finishes := {"GP123_Cast": true, "GP123_Machined": true, "GP123_Insulators": false}
	var wheels := 0
	for node: MeshInstance3D in plane.find_children("*", "MeshInstance3D", true, false):
		if node.name.begins_with("Giro_Rueda_"): wheels += 1
		for slot in node.mesh.get_surface_count():
			var source := node.mesh.surface_get_material(slot) as StandardMaterial3D
			var paint := node.get_active_material(slot) as ShaderMaterial
			if node.name == "GP123":
				check("GP123 has original vertex colours and opaque metal or insulation", source != null
					and source.vertex_color_use_as_albedo and source.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
					and finishes.get(source.resource_name) == (source.metallic > 0.4))
				finishes.erase(source.resource_name)
				if metal:
					check("GP123 keeps its colours under a brighter metal", paint != null and paint.shader == cast)
					continue
				check("experimental engine remains diamond", paint != null and paint.get_shader_parameter("part") == 3)
			if node.name == "Capota_mesh":
				check("each cowl has the intended cut", paint != null and paint.get_shader_parameter("part") == (5 if metal else 2))
			check("diamond on %s surface %d" % [node.name, slot], paint != null and paint.shader == shader
				and node.mesh.surface_get_material(slot) is StandardMaterial3D)
			if paint != null and paint.resource_name in special:
				check("diamond cut for " + paint.resource_name, paint.get_shader_parameter("part") == special[paint.resource_name])
				special.erase(paint.resource_name)
	check("all three wheels and special cuts present", wheels == 3 and special.is_empty() and finishes.is_empty())
	var previous := SceneDetail._preference
	var insert := plane.find_child("GP123", true, false) as MeshInstance3D
	VehiclePaint.apply(plane, family, "diamond" if metal else "diamond_gp123")
	check("switching Diamond variants changes only the finish on the same insert", is_instance_valid(insert)
		and (insert.get_active_material(0) as ShaderMaterial).shader == (shader if metal else cast))
	SceneDetail.set_preference("low")
	VehiclePaint.apply(plane, family, skin)
	SceneDetail.set_preference(previous)
	var wing := plane.find_child("Film_Ala_L_mesh", true, false) as MeshInstance3D
	var low := wing.get_active_material(0) as ShaderMaterial
	check("Low retains one GP123 and simplifies facets", plane.find_children("GP123", "MeshInstance3D", true, false).size() == 1
		and ((insert.get_active_material(0) as ShaderMaterial).shader == cast) == metal
		and low != null and low.shader == load(assets + "diamond_low.gdshader") and not low.get_shader_parameter("fine_detail"))
	VehiclePaint.apply(plane, family)
	check("leaving Diamond removes the insert and restores film", not plane.has_node("DiamondGP123")
		and _is_finish(wing, "sunburst.gdshader", 1))
	plane.free()


func _check_extra_livery() -> void:
	var family := "gp-extra-300s-60"
	var skin := "jumper_t15"
	check("Extra exposes Jumper T15 in the livery picker", AirplaneBuilder.resolve_livery(family, skin) == skin)
	var previous := SceneDetail._preference
	SceneDetail.set_preference("low")
	var built := AirplaneBuilder.build(family, NAN, {}, skin)
	SceneDetail.set_preference(previous)
	check("Extra builds with Jumper T15 at Low", not built.is_empty())
	if built.is_empty():
		return
	var airframe: Node3D = built.root
	var fuselage := airframe.get_node("fuselage") as MeshInstance3D
	var spinner := airframe.get_node("thrust_frame/spinner") as MeshInstance3D
	var canopy := airframe.get_node("canopy") as MeshInstance3D
	var original_mesh := fuselage.mesh
	var stock_fuselage := original_mesh.surface_get_material(0) as ShaderMaterial
	var painted := fuselage.get_active_material(0) as ShaderMaterial
	var atlas: Texture2D = painted.get_shader_parameter("decals") if painted != null else null
	check("Extra covering retains the model's cowl coordinates and Workshop paint input",
		painted != null and painted.shader != stock_fuselage.shader
		and painted.get_shader_parameter("part") == stock_fuselage.get_shader_parameter("part")
		and painted.get_shader_parameter("cowl_rear_z") == stock_fuselage.get_shader_parameter("cowl_rear_z")
		and painted.get_shader_parameter("red") is Color and atlas != null and atlas.get_size() == Vector2(1024, 512))
	check("Jumper T15 changes spinner paint and keeps the canopy finish",
		spinner.get_surface_override_material(0) != null and canopy.get_surface_override_material(0) == null)
	VehiclePaint.apply(airframe, family, skin)
	var repainted := fuselage.get_active_material(0)
	check("Jumper T15 reapplies from the stock material on the same mesh",
		repainted.get_meta(VehiclePaint.ORIGIN_META, null) == stock_fuselage and fuselage.mesh == original_mesh)
	VehiclePaint.apply(airframe, family)
	check("Extra restores the factory finish", fuselage.get_active_material(0) == stock_fuselage
		and spinner.get_surface_override_material(0) == null)
	airframe.free()


func _check_p51_liveries() -> void:
	var family := "p51d-mustang-120"
	var skins := ["yellow_nose", "red_tail", "iwo_jima", "sunburst_racer", "radiolink_red_arc"]
	var offered: Array = AirplaneBuilder.livery_choices(family).map(func(choice: Dictionary) -> String: return str(choice.id))
	check("P-51 lists its factory finish first, then five liveries", offered == [""] + skins, str(offered))
	var built := AirplaneBuilder.build(family)
	var airframe: Node3D = built.root
	# Every part whose stock finish comes from the shared skin shader has to follow the livery.
	var parts: Array[Array] = []
	for node: Node in airframe.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null: continue
		for surface in mesh.mesh.get_surface_count():
			var stock := mesh.mesh.surface_get_material(surface) as ShaderMaterial
			if stock != null and stock.shader == P51Finish.SHADER: parts.append([mesh, surface, stock])
	var numbers := {}
	for entry: Array in parts: numbers[entry[2].get_shader_parameter("part")] = true
	check("P-51 finish covers its ten kinds of part", numbers.size() == 10 and parts.size() >= 45, "%d %d" % [numbers.size(), parts.size()])
	var canopy := airframe.find_child("canopy", true, false) as MeshInstance3D
	var shaders := {}
	for skin: String in skins:
		VehiclePaint.apply(airframe, family, skin)
		VehiclePaint.apply(airframe, family, skin)
		var bare := []
		for entry: Array in parts:
			var painted := (entry[0] as MeshInstance3D).get_active_material(entry[1]) as ShaderMaterial
			var stock: ShaderMaterial = entry[2]
			var follows: bool = painted != null and painted.shader != stock.shader and painted.get_meta(VehiclePaint.ORIGIN_META, null) == stock
			for parameter: String in ["part", "paint_to_model", "half_span", "line_width", "markings"]:
				follows = follows and painted.get_shader_parameter(parameter) == stock.get_shader_parameter(parameter)
			if follows: shaders[painted.shader] = true
			else: bare.append((entry[0] as MeshInstance3D).name)
		check("P-51 " + skin + " paints every skin part in its own place", bare.is_empty(), str(bare))
		check("P-51 " + skin + " keeps the canopy glass", canopy.get_surface_override_material(0) == null)
	check("P-51 liveries each have their own scheme", shaders.size() == skins.size())
	var fuselage := airframe.get_node("fuselage") as MeshInstance3D
	var logo: Texture2D = (fuselage.get_active_material(0) as ShaderMaterial).get_shader_parameter("logo")
	check("Radiolink has its logo", logo != null and logo.get_size() == Vector2(1024, 192))
	VehiclePaint.apply(airframe, family)
	check("P-51 restores the natural-metal finish", parts.all(func(entry: Array) -> bool:
		return (entry[0] as MeshInstance3D).get_active_material(entry[1]) == entry[2]))
	airframe.free()


func _check_extra_ep_radiolink() -> void:
	var family := "extra-300-electric"
	var skin := "radiolink"
	var ids: Array = AirplaneBuilder.livery_choices(family).map(func(choice: Dictionary) -> String: return str(choice.id))
	check("Extra 300 EP lists its factory paint first, then Radiolink T16D", ids.size() >= 2 and ids[0] == ""
		and ids.has(skin), str(ids))
	var built := AirplaneBuilder.build(family, NAN, {}, skin)
	check("Extra 300 EP builds with Radiolink T16D", not built.is_empty())
	if built.is_empty():
		return
	var airframe: Node3D = built.root
	var atlases := {Film_Ala = ["wing", Vector2(4096, 2048)], Film_Fuselaje = ["fuselage", Vector2(4096, 2048)],
		Film_Estabilizador = ["stab", Vector2(2048, 2048)], Film_Deriva_Timon = ["fin", Vector2(2048, 1024)]}
	for material_name: String in atlases:
		var finish := _materials_named(airframe, material_name)
		var texture: Texture2D = finish[0].albedo_texture if finish.size() == 1 else null
		check("Radiolink binds the full-resolution %s covering" % material_name, texture != null
			and texture.resource_path.ends_with("radiolink_%s.png" % atlases[material_name][0])
			and texture.get_size() == atlases[material_name][1] and finish[0].has_meta(VehiclePaint.ORIGIN_META))
	var cowl := _node_material(airframe, "Capota", "Pintura_Roja")
	var spinner := _node_material(airframe, "Spinner", "Pintura_Roja")
	check("Radiolink paints the cowl red and the spinner charcoal", cowl != null and spinner != null
		and cowl.albedo_color.is_equal_approx(Color("#e62227")) and spinner.albedo_color.is_equal_approx(Color("#322d2d")))
	var shell := airframe.find_child("Film_Fuselaje", true, false) as MeshInstance3D
	check("Radiolink keeps finer fuselage LODs for its flank logos", shell != null and shell.lod_bias >= 32.0)
	VehiclePaint.apply(airframe, family)
	check("the factory paint restores the fuselage LOD bias", shell != null
		and not shell.has_meta(VehiclePaint.ORIGINAL_LOD_BIAS) and shell.lod_bias < 32.0)
	var factory := _materials_named(airframe, "Film_Fuselaje")
	check("the factory Extra 300 EP covering returns without the livery", factory.size() == 1
		and not factory[0].has_meta(VehiclePaint.ORIGIN_META) and factory[0].albedo_texture != null
		and not factory[0].albedo_texture.resource_path.contains("vehicle-paints"))
	airframe.free()


func _check_lumber_livery() -> void:
	var family := "turbo-lumber-evolution"
	var skin := "jr_servos"
	check("Lumber exposes the JR Servos tribute", AirplaneBuilder.resolve_livery(family, skin) == skin)
	var previous := SceneDetail._preference
	SceneDetail.set_preference("medium")
	var built := AirplaneBuilder.build(family, NAN, {}, skin)
	check("Lumber builds with the JR Servos tribute", not built.is_empty())
	if built.is_empty():
		SceneDetail.set_preference(previous)
		return
	var airframe: Node3D = built.root
	var wing := airframe.find_child("wing_left_fixed", true, false) as MeshInstance3D
	var moving_wing := airframe.find_child("aileron_left", true, false) as MeshInstance3D
	var canopy := airframe.find_child("canopy_glass", true, false) as MeshInstance3D
	var original_mesh := wing.mesh
	# The covering seam repair can emit corrected dark/black surfaces before white.
	var surface := -1
	for i in original_mesh.get_surface_count():
		if original_mesh.surface_get_material(i).resource_name == "white":
			surface = i
			break
	check("Lumber's fixed wing retains its main foam surface", surface >= 0)
	if surface < 0:
		SceneDetail.set_preference(previous)
		airframe.free()
		return
	var painted := wing.get_active_material(surface) as ShaderMaterial
	var moving := moving_wing.get_active_material(0) as ShaderMaterial
	var decal: Texture2D = painted.get_shader_parameter("decals") if painted != null else null
	check("Lumber paint covers wing and aileron and keeps the canopy's material type",
		painted != null and moving != null and canopy.get_active_material(0) is StandardMaterial3D
		and decal != null and decal.get_size() == Vector2(1024, 512))
	var stock: StandardMaterial3D = painted.get_meta("timber_stock_paint_original") if painted != null else null
	var detail := bool(painted.get_shader_parameter("detail_enabled")) if painted != null else false
	check("Lumber paint follows scene detail and reuses the original foam",
		stock != null and stock.normal_texture != null and detail == VehiclePaint.detail_enabled()
		and (not detail or painted.get_shader_parameter("foam_normal") == stock.normal_texture))
	var rest_basis: Variant = moving.get_shader_parameter("rest_basis") if moving != null else null
	moving_wing.rotate_x(0.2)
	SceneDetail.set_preference("low")
	VehiclePaint.apply(airframe, family, skin)
	var low := wing.get_active_material(surface) as ShaderMaterial
	var low_moving := moving_wing.get_active_material(0) as ShaderMaterial
	check("Lumber keeps the JR Servos decals at Low without replacing the mesh",
		low != null and low.get_shader_parameter("decals") == decal and wing.mesh == original_mesh
		and bool(low.get_shader_parameter("detail_enabled")) == VehiclePaint.detail_enabled())
	check("Lumber retains both overrides through the life of the render instance",
		wing.get_meta("_timber_override_materials", []).has(low)
		and wing.get_meta("_timber_override_materials", []).has(painted))
	check("Lumber keeps the neutral projection when repainted with a deflected control",
		rest_basis is Basis and low_moving != null and low_moving.get_shader_parameter("rest_basis") == rest_basis)
	if low != null and stock != null and not VehiclePaint.detail_enabled():
		check("Lumber Low preserves the mean roughness of the foam finish",
			is_equal_approx(float(low.get_shader_parameter("roughness_value")), stock.roughness * 0.481723))
	VehiclePaint.apply(airframe, family, skin)
	check("Lumber reuses an already prepared covering material", wing.get_active_material(surface) == low)
	VehiclePaint.apply(airframe, family)
	var plain := wing.get_active_material(surface) as StandardMaterial3D
	if not VehiclePaint.detail_enabled():
		check("Lumber factory Low retains mean sheen without foam maps", plain != null and stock != null
			and plain.roughness_texture == null and plain.normal_texture == null and not plain.uv1_triplanar
			and is_equal_approx(plain.roughness, stock.roughness * 0.481723))
	SceneDetail.set_preference("high")
	VehiclePaint.apply(airframe, family)
	check("Lumber restores the unmodified stock foam material",
		stock != null and wing.get_active_material(surface) == stock and wing.mesh == original_mesh)
	SceneDetail.set_preference(previous)
	airframe.free()


func _check_lumber_wood_livery() -> void:
	var family := "turbo-lumber-evolution"
	var skin := "aserradero"
	check("Lumber exposes Aserradero in the paint gallery", AirplaneBuilder.resolve_livery(family, skin) == skin)
	var built := AirplaneBuilder.build(family, NAN, {}, skin)
	check("Lumber builds Aserradero through the normal presentation route", not built.is_empty())
	if built.is_empty():
		return
	var airframe: Node3D = built.root
	var canopy := airframe.find_child("canopy_glass", true, false) as MeshInstance3D
	var wheel := airframe.find_child("wheel_left", true, false) as MeshInstance3D
	var prop := airframe.find_child("propeller_rotor", true, false) as MeshInstance3D
	var wooden_canopy := canopy.get_active_material(0) as ShaderMaterial
	var wooden_wheel := wheel.get_active_material(0) as ShaderMaterial
	var wooden_prop := prop.get_active_material(0) as StandardMaterial3D
	var wood_atlas: Texture2D = wooden_canopy.get_shader_parameter("wood_atlas") if wooden_canopy != null else null
	var stamp: Texture2D = wooden_canopy.get_shader_parameter("stamp") if wooden_canopy != null else null
	check("Aserradero adds wood to the canopy and main wheels with imported art",
		wood_atlas != null and wood_atlas.get_size() == Vector2(1024, 1024)
		and stamp != null and stamp.get_size() == Vector2(512, 192)
		and wooden_wheel != null and wooden_wheel.get_shader_parameter("part") == 6)
	check("Aserradero keeps the laminated rotor compatible with blade fading",
		wooden_prop != null and wooden_prop.albedo_texture != null and wooden_prop.uv1_triplanar
		and wooden_prop.metallic == 0.0)
	var previous := SceneDetail._preference
	SceneDetail.set_preference("low")
	VehiclePaint.apply(airframe, family, skin)
	var wood_low := canopy.get_active_material(0) as ShaderMaterial
	check("Aserradero retains wood grain at Low", wood_low != null
		and wood_low.get_shader_parameter("wood_atlas") == wood_atlas
		and bool(wood_low.get_shader_parameter("detail_enabled")) == VehiclePaint.detail_enabled())
	SceneDetail.set_preference(previous)
	VehiclePaint.apply(airframe, family, "jr_servos")
	var jr_prop := prop.get_active_material(0) as StandardMaterial3D
	check("Changing back to a non-wood livery restores the canopy, rotor and wheels",
		canopy.get_active_material(0) is StandardMaterial3D and wheel.get_active_material(0) is StandardMaterial3D
		and jr_prop != null and jr_prop != wooden_prop and jr_prop.albedo_texture == null)
	airframe.free()


func _check_lumber_glass_livery() -> void:
	var family := "turbo-lumber-evolution"
	var skin := "vitral"
	check("Lumber exposes Vitral in the paint gallery", AirplaneBuilder.resolve_livery(family, skin) == skin)
	var built := AirplaneBuilder.build(family, NAN, {}, "aserradero")
	check("Lumber builds for a wood-to-glass repaint", not built.is_empty())
	if built.is_empty():
		return
	var airframe: Node3D = built.root
	var wing := airframe.find_child("wing_left_fixed", true, false) as MeshInstance3D
	var canopy := airframe.find_child("canopy_glass", true, false) as MeshInstance3D
	var prop := airframe.find_child("propeller_rotor", true, false) as MeshInstance3D
	var previous := SceneDetail._preference
	SceneDetail.set_preference("low")
	var result := VehiclePaint.apply(airframe, family, skin)
	var glass := canopy.get_active_material(0) as StandardMaterial3D
	var wing_glass := wing.get_active_material(0) as ShaderMaterial
	check("Vitral projects glass panes over the airframe at Low", result.ok and wing_glass != null
		and wing_glass.shader.resource_path.ends_with("/vitral.gdshader")
		and bool(wing_glass.get_shader_parameter("detail_enabled")) == VehiclePaint.detail_enabled())
	check("Vitral shades the canopy with translucent tinted glass", glass != null
		and glass.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		and glass.albedo_color.a < 1.0)
	check("Vitral restores the stock rotor after the wooden finish",
		prop.get_active_material(0) is StandardMaterial3D and prop.get_active_material(0).albedo_texture == null)
	var prior_mode := SkinQuality.mode
	for tier in SkinQuality.TIERS:
		SkinQuality.mode = tier
		var installed := VehiclePaint.apply(airframe, family, skin)
		glass = canopy.get_active_material(0) as StandardMaterial3D
		check(tier + " Vitral keeps tinted glazing and the wing's solid projected shadow",
			installed.ok and glass != null and glass.albedo_color.is_equal_approx(Color(0.28, 0.81, 0.83, 0.72))
			and glass.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			and Shadow.surface_casts(canopy, 0) and Shadow.surface_casts(wing, 0))
	SkinQuality.mode = prior_mode
	SceneDetail.set_preference(previous)
	VehiclePaint.apply(airframe, family, "")
	var factory_canopy := canopy.get_active_material(0) as StandardMaterial3D
	check("Factory paint restores the airframe and canopy after Vitral", wing.get_active_material(0) is StandardMaterial3D
		and factory_canopy != null and factory_canopy.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
	airframe.free()


func _check_lumber_metal_livery() -> void:
	var family := "turbo-lumber-evolution"
	var skin := "chapa_noble"
	check("Lumber offers Chapa Noble", AirplaneBuilder.resolve_livery(family, skin) == skin)
	var built := AirplaneBuilder.build(family, NAN, {}, skin)
	check("Chapa Noble builds through the aircraft route", not built.is_empty())
	if built.is_empty():
		return
	var airframe: Node3D = built.root
	var wing := airframe.find_child("wing_left_fixed", true, false) as MeshInstance3D
	var flap := airframe.find_child("flap_left", true, false) as MeshInstance3D
	var aileron := airframe.find_child("aileron_left", true, false) as MeshInstance3D
	var cowl := airframe.find_child("cowl", true, false) as MeshInstance3D
	var leg := airframe.find_child("gear_left_leg", true, false) as MeshInstance3D
	var wheel := airframe.find_child("wheel_left", true, false) as MeshInstance3D
	var wing_paint := wing.get_active_material(0) as ShaderMaterial
	var flap_paint := flap.get_active_material(0) as ShaderMaterial
	var aileron_paint := aileron.get_active_material(0) as ShaderMaterial
	var cowl_paint := cowl.get_active_material(0) as ShaderMaterial
	check("Chapa Noble separates fixed skin, cowl, flaps and ailerons", wing_paint != null
		and wing_paint.get_shader_parameter("part") == 0
		and cowl_paint != null and cowl_paint.get_shader_parameter("part") == 8
		and flap_paint != null and flap_paint.get_shader_parameter("part") == 9
		and aileron_paint != null and aileron_paint.get_shader_parameter("part") == 10)
	var exhaust_surface := -1
	for surface in cowl.mesh.get_surface_count():
		if cowl.mesh.surface_get_material(surface).resource_name == "metal":
			exhaust_surface = surface
			break
	var exhaust := cowl.get_active_material(exhaust_surface) as ShaderMaterial if exhaust_surface >= 0 else null
	check("Chapa Noble gives the actual exhaust its own weathered surface",
		exhaust != null and exhaust.get_shader_parameter("part") == 15)
	var leg_paint := leg.get_active_material(0) as ShaderMaterial
	var axle_paint := leg.get_active_material(1) as ShaderMaterial
	var tire_paint := wheel.get_active_material(0) as ShaderMaterial
	var hub_paint := wheel.get_active_material(1) as ShaderMaterial
	check("Chapa Noble distinguishes surfaces on the same gear and wheel meshes", leg_paint != null
		and leg_paint.get_shader_parameter("part") == 5
		and axle_paint != null and axle_paint.get_shader_parameter("part") == 13
		and tire_paint != null and tire_paint.get_shader_parameter("part") == 14
		and hub_paint != null and hub_paint.get_shader_parameter("part") == 6)
	var previous := SceneDetail._preference
	SceneDetail.set_preference("low")
	VehiclePaint.apply(airframe, family, skin)
	var low := flap.get_active_material(0) as ShaderMaterial
	check("Chapa Noble retains movable panel assignments at Low", low != null
		and low.get_shader_parameter("part") == 9
		and bool(low.get_shader_parameter("detail_enabled")) == VehiclePaint.detail_enabled())
	SceneDetail.set_preference(previous)
	VehiclePaint.apply(airframe, family, "aserradero")
	check("Aserradero restores the stock exhaust after Chapa Noble",
		exhaust_surface >= 0 and cowl.get_active_material(exhaust_surface) is StandardMaterial3D)
	var wood := flap.get_active_material(0) as ShaderMaterial
	check("Repainting a flap with Aserradero restores its shared wing projection", wood != null
		and wood.shader.resource_path.ends_with("/aserradero.gdshader")
		and wood.get_shader_parameter("part") == 0)
	airframe.free()


func _materials_named(root: Node, material_name: String) -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface in mesh.mesh.get_surface_count():
			var active := mesh.get_active_material(surface) as StandardMaterial3D
			if active != null and active.resource_name == material_name and not out.has(active):
				out.append(active)
	return out


func _shared_material(root: Node, material_name: String) -> StandardMaterial3D:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface in mesh.mesh.get_surface_count():
			var shared := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if shared != null and shared.resource_name == material_name:
				return shared
	return null


func _check_stik_metal() -> void:
	var family := "jensen-das-ugly-stik-60"
	var ids := [family, "stik-glow-55ax-2t", "stik-glow-fs64v-4t", "stik-glow-61fx-2t", "stik-electric-6s"]
	var previous := SceneDetail._preference
	var forced := not OS.get_environment("OPENRC_SCENE_DETAIL").is_empty()
	for argument: String in OS.get_cmdline_user_args():
		forced = forced or argument.begins_with("--scene_detail=")
	if not forced: SceneDetail.set_preference("medium")
	for id: String in ids:
		var offered := false
		for choice: Dictionary in AirplaneBuilder.livery_choices(id):
			offered = offered or choice.id == "silver_ace"
		check(id + " offers SILVER ACE", offered)
		var built: Dictionary = AirplaneBuilder.build(id, NAN, {}, "silver_ace")
		check(id + " builds SILVER ACE", not built.is_empty())
		if built.is_empty(): continue
		var finishes := _materials_named(built.root, "classic-covering-v4")
		check(id + " has a single shared metal finish per instance", finishes.size() == 1)
		if finishes.size() == 1:
			var finish: StandardMaterial3D = finishes[0]
			check(id + " binds metal and paint boundaries at full multiplier", finish.metallic == 1.0
				and finish.metallic_texture != null and finish.metallic_texture.resource_path.ends_with("silver_ace_metallic.png")
				and finish.metallic_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE)
			check(id + " keeps the metal finish nonemissive and UV-mapped", not finish.emission_enabled
				and not finish.clearcoat_enabled and not finish.uv1_triplanar)
			if VehiclePaint.detail_enabled():
				check(id + " uses rivet normals and varying raw-metal finish", finish.normal_enabled
					and finish.normal_texture.resource_path.ends_with("silver_ace_normal.png") and is_equal_approx(finish.normal_scale, 0.85)
					and finish.roughness_texture.resource_path.ends_with("silver_ace_roughness.png"))
			else:
				check(id + " omits replacement detail at forced Low", not finish.normal_enabled
					and finish.normal_texture == null and finish.roughness_texture == null)
		var gaps := _materials_named(built.root, "classic-covering-gap-v1")
		check(id + " keeps hinge slots dark and nonreflective", not gaps.is_empty()
			and gaps[0].albedo_texture.resource_path.ends_with("silver_ace_albedo.png")
			and gaps[0].albedo_color.get_luminance() < 0.11 and gaps[0].roughness == 1.0
			and gaps[0].metallic == 0.0 and not gaps[0].normal_enabled)
		var ventral := _materials_named(built.root, "skin:b00e28ff")
		check(id + " finishes the solid ventral fin in aluminium", not ventral.is_empty() and ventral[0].metallic == 1.0)
		built.root.free()
	# Repainting must reset to the immutable stock resource, including emission and normals.
	var plain: Dictionary = AirplaneBuilder.build(family)
	var factory: StandardMaterial3D = _materials_named(plain.root, "classic-covering-v4")[0]
	var stock_image := factory.albedo_texture
	var stock_normal := factory.normal_texture
	var fuselage := plain.root.get_node("fuselage") as MeshInstance3D
	var stock_mesh := fuselage.mesh
	VehiclePaint.apply(plain.root, family, "neon_ronin")
	VehiclePaint.apply(plain.root, family, "silver_ace")
	var metal: StandardMaterial3D = _materials_named(plain.root, "classic-covering-v4")[0]
	check("changing neon to metal removes emission without editing geometry", not metal.emission_enabled and fuselage.mesh == stock_mesh)
	VehiclePaint.apply(plain.root, family)
	check("factory film and its normals survive repainting", _materials_named(plain.root, "classic-covering-v4")[0] == factory
		and factory.albedo_texture == stock_image and factory.normal_texture == stock_normal and factory.metallic_texture == null)
	if not forced or not VehiclePaint.detail_enabled():
		if not forced: SceneDetail.set_preference("low")
		VehiclePaint.apply(plain.root, family, "silver_ace")
		var low: StandardMaterial3D = _materials_named(plain.root, "classic-covering-v4")[0]
		check("Low retains the metal/paint mask and skips replacement detail", low.metallic_texture != null
			and low.roughness_texture == null and low.normal_texture == null and not low.normal_enabled
			and is_equal_approx(low.roughness, VehiclePaint._detail_means()["res://assets/vehicle-paints/ugly-stik/silver_ace_roughness.png"]))
		VehiclePaint.apply(plain.root, family, "neon_ronin")
		check("Low neon still retains the stock film normals", _materials_named(plain.root, "classic-covering-v4")[0].normal_texture == stock_normal)
	plain.root.free()
	SceneDetail.set_preference(previous)
	var mask := (load("res://assets/vehicle-paints/ugly-stik/silver_ace_metallic.png") as Texture2D).get_image()
	if mask.is_compressed(): mask.decompress()
	check("painted bands are dielectric while unpainted panels are metallic", mask.get_pixel(40, 40).r > 0.99
		and mask.get_pixel(250, 150).r < 0.01)


func _check_stik_blackbird() -> void:
	var ids := ["jensen-das-ugly-stik-60", "stik-glow-55ax-2t", "stik-glow-fs64v-4t", "stik-glow-61fx-2t", "stik-electric-6s"]
	for id: String in ids:
		check(id + " resolves BLACKBIRD", AirplaneBuilder.resolve_livery(id, "blackbird") == "blackbird")
		var built: Dictionary = AirplaneBuilder.build(id, NAN, {}, "blackbird")
		check(id + " builds BLACKBIRD", not built.is_empty())
		if built.is_empty(): continue
		var finishes := _materials_named(built.root, "classic-covering-v4")
		check(id + " has one thermal coating finish", finishes.size() == 1)
		if finishes.size() == 1:
			var finish: StandardMaterial3D = finishes[0]
			check(id + " uses its own charcoal coating and exposure mask", finish.albedo_texture.resource_path.ends_with("blackbird_albedo.png")
				and finish.metallic_texture != null and finish.metallic_texture.resource_path.ends_with("blackbird_metallic.png"))
			check(id + " has no glow or lacquer", not finish.emission_enabled and not finish.clearcoat_enabled)
			if VehiclePaint.detail_enabled():
				check(id + " uses thermal panel normals and coating roughness", finish.normal_enabled
					and finish.normal_texture.resource_path.ends_with("blackbird_normal.png")
					and finish.roughness_texture.resource_path.ends_with("blackbird_roughness.png"))
		var ventral := _materials_named(built.root, "skin:b00e28ff")
		check(id + " keeps the ventral fin charcoal and matte", not ventral.is_empty()
			and ventral[0].albedo_color.is_equal_approx(Color("202226")) and ventral[0].metallic == 0.0)
		# Repaint after neon to catch inherited glow or stale maps on an existing instance.
		VehiclePaint.apply(built.root, id, "neon_ronin")
		VehiclePaint.apply(built.root, id, "blackbird")
		check(id + " removes neon emission when repainted BLACKBIRD", not _materials_named(built.root, "classic-covering-v4")[0].emission_enabled)
		built.root.free()
	var mask := (load("res://assets/vehicle-paints/ugly-stik/blackbird_metallic.png") as Texture2D).get_image()
	if mask.is_compressed(): mask.decompress()
	check("BLACKBIRD coating is dielectric over the panels", mask.get_pixel(40, 40).r < 0.01
		and mask.get_pixel(600, 100).r < 0.01)
	var previous := SceneDetail._preference
	var forced := not OS.get_environment("OPENRC_SCENE_DETAIL").is_empty()
	for argument: String in OS.get_cmdline_user_args():
		forced = forced or argument.begins_with("--scene_detail=")
	if not forced: SceneDetail.set_preference("low")
	if not VehiclePaint.detail_enabled():
		var built: Dictionary = AirplaneBuilder.build(ids[0], NAN, {}, "blackbird")
		var sample: StandardMaterial3D = _materials_named(built.root, "classic-covering-v4")[0]
		check("Low BLACKBIRD omits panel detail and retains coating identity", sample.roughness_texture == null
			and sample.normal_texture == null and not sample.normal_enabled and sample.metallic_texture != null
			and is_equal_approx(sample.roughness, VehiclePaint._detail_means()["res://assets/vehicle-paints/ugly-stik/blackbird_roughness.png"]))
		built.root.free()
	SceneDetail.set_preference(previous)


func _check_stik_honeybee() -> void:
	for id: String in ["jensen-das-ugly-stik-60", "stik-glow-55ax-2t", "stik-glow-fs64v-4t", "stik-glow-61fx-2t", "stik-electric-6s"]:
		check(id + " resolves HONEYBEE", AirplaneBuilder.resolve_livery(id, "honeybee") == "honeybee")
		var plain: Dictionary = AirplaneBuilder.build(id)
		var built: Dictionary = AirplaneBuilder.build(id, NAN, {}, "honeybee")
		check(id + " builds HONEYBEE", not plain.is_empty() and not built.is_empty())
		if plain.is_empty() or built.is_empty():
			if not plain.is_empty(): plain.root.free()
			if not built.is_empty(): built.root.free()
			continue
		var factory: StandardMaterial3D = _materials_named(plain.root, "classic-covering-v4")[0]
		var finish: StandardMaterial3D = _materials_named(built.root, "classic-covering-v4")[0]
		check(id + " uses honey-yellow artwork and a coated dielectric finish", finish.albedo_texture.resource_path.ends_with("honeybee_albedo.png")
			and finish.metallic == 0.0 and finish.metallic_texture == null and finish.clearcoat_enabled and not finish.emission_enabled)
		check(id + " keeps the original film structure", finish.normal_enabled and finish.normal_texture == factory.normal_texture)
		if VehiclePaint.detail_enabled():
			check(id + " uses the satin-band roughness map", finish.roughness_texture != null
				and finish.roughness_texture.resource_path.ends_with("honeybee_roughness.png"))
		else:
			check(id + " Low uses the measured map mean", finish.roughness_texture == null
				and is_equal_approx(finish.roughness, VehiclePaint._detail_means()["res://assets/vehicle-paints/ugly-stik/honeybee_roughness.png"]))
		var gap := _materials_named(built.root, "classic-covering-gap-v1")
		var keel := _materials_named(built.root, "skin:b00e28ff")
		check(id + " matches the dark hinge slots and honey-yellow keel", not gap.is_empty() and not keel.is_empty()
			and gap[0].albedo_texture.resource_path.ends_with("honeybee_albedo.png") and gap[0].roughness == 1.0
			and keel[0].albedo_color.is_equal_approx(Color("ffc844")))
		VehiclePaint.apply(built.root, id, "blackbird")
		VehiclePaint.apply(built.root, id, "honeybee")
		var repainted: StandardMaterial3D = _materials_named(built.root, "classic-covering-v4")[0]
		check(id + " repaint restores film instead of inheriting blackbird panels", repainted.normal_texture == factory.normal_texture
			and repainted.metallic_texture == null and not repainted.emission_enabled)
		plain.root.free()
		built.root.free()


func _check_stik_cyberpunk() -> void:
	var ids := ["jensen-das-ugly-stik-60", "stik-glow-55ax-2t", "stik-glow-fs64v-4t", "stik-glow-61fx-2t", "stik-electric-6s"]
	for id: String in ids:
		var offered := false
		for choice: Dictionary in AirplaneBuilder.livery_choices(id):
			offered = offered or choice.id == "neon_ronin"
		check(id + " offers NEON RONIN", offered)
		var plain: Dictionary = AirplaneBuilder.build(id)
		var painted: Dictionary = AirplaneBuilder.build(id, NAN, {}, "neon_ronin")
		check(id + " builds both paints", not plain.is_empty() and not painted.is_empty())
		if plain.is_empty() or painted.is_empty():
			if not plain.is_empty(): plain.root.free()
			if not painted.is_empty(): painted.root.free()
			continue
		var original := _materials_named(plain.root, "classic-covering-v4")
		var finish := _materials_named(painted.root, "classic-covering-v4")
		check(id + " applies the actual atlas to instance-owned film", original.size() == 1 and finish.size() == 1
			and finish[0] != original[0] and finish[0].albedo_texture != original[0].albedo_texture
			and finish[0].albedo_texture.resource_path.ends_with("neon_ronin_albedo.png"))
		if original.size() == 1 and finish.size() == 1:
			check(id + " preserves film normals with selective luminous traces", finish[0].normal_texture == original[0].normal_texture
				and finish[0].normal_scale == original[0].normal_scale and finish[0].emission_enabled
				and finish[0].emission_operator == BaseMaterial3D.EMISSION_OP_ADD and finish[0].emission == Color.BLACK
				and finish[0].emission_texture.resource_path.ends_with("neon_ronin_emission.png"))
			check(id + " keeps factory paint unmodified", not original[0].emission_enabled
				and not original[0].has_meta(VehiclePaint.ORIGIN_META))
		for mesh: MeshInstance3D in plain.root.find_children("*", "MeshInstance3D", true, false):
			# Anonymous Godot node names contain a process-wide counter. Pair by
			# hierarchy position and check authored names separately.
			var route: Array[int] = []
			var ancestor: Node = mesh
			while ancestor != plain.root:
				route.push_front(ancestor.get_index())
				ancestor = ancestor.get_parent()
			var paired: Node = painted.root
			for child_index in route:
				paired = paired.get_child(child_index) if paired != null and child_index < paired.get_child_count() else null
			var other := paired as MeshInstance3D
			check(id + " retains mesh and hinge paths: " + str(mesh.name), other != null
				and (str(mesh.name).begins_with("@") or other.name == mesh.name)
				and other.transform == mesh.transform and other.mesh.get_surface_count() == mesh.mesh.get_surface_count())
			if other == null: continue
			for surface in mesh.mesh.get_surface_count():
				check(id + " retains paint geometry: " + str(mesh.name), other.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
					== mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
		var gaps := _materials_named(painted.root, "classic-covering-gap-v1")
		var ventral := _materials_named(painted.root, "skin:b00e28ff")
		check(id + " recolours the solid ventral fin", not ventral.is_empty()
			and ventral[0].albedo_color.is_equal_approx(Color("16e5f4")))
		check(id + " hinge slots use the matching dark atlas", not gaps.is_empty()
			and gaps[0].albedo_texture.resource_path.ends_with("neon_ronin_albedo.png")
			and gaps[0].albedo_color.get_luminance() < 0.11 and not gaps[0].emission_enabled)
		plain.root.free()
		painted.root.free()


func _check_prisma_glazing(airframe: Node3D) -> void:
	var shell := _node_material(airframe, "Carenado", "Pintura_Carenado")
	check("Prisma fits a clear shell to the stock helicopter", shell != null and shell.albedo_texture != null
		and shell.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS)
	if shell != null and shell.albedo_texture != null:
		var mask := shell.albedo_texture.get_image()
		if mask.is_compressed(): mask.decompress()
		var alpha := mask.get_pixel(mask.get_width() / 2, mask.get_height() / 2).a
		check("mechanics remain visible through the shell centre", alpha > 0.0 and alpha < 0.15)
	for blade_name in ["Pala_Principal_A", "Pala_Cola_A"]:
		var blade := _node_material(airframe, blade_name, "Pala_Carbono")
		check("smooth glazed blade with distinct tip: " + blade_name, blade != null and blade.albedo_texture != null
			and blade.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			and not blade.normal_enabled and not blade.uv1_triplanar and blade.has_meta("blur_tip_albedo"))
	for name in ["Plastico_Grafito", "Aluminio_Anodizado_Negro"]:
		var skid := _node_material(airframe, "Tren_de_Aterrizaje", name)
		check("carbon laminate on the skid assembly: " + name, skid != null and skid.albedo_texture != null
			and skid.uv1_triplanar and skid.albedo_texture.resource_path.ends_with("carbon_twill_albedo.jpg"))


func _check_helicopter() -> void:
	var plain: Dictionary = HX700.build()
	var carbon := _materials_named(plain.root, "Fibra_de_Carbono")
	var shared := _shared_material(plain.root, "Fibra_de_Carbono")
	check("the HX-700 carbon fibre is restored on every build", carbon.size() == 1 and carbon[0].albedo_texture != null
		and carbon[0].albedo_texture.resource_path.contains("carbon_twill") and carbon[0].uv1_triplanar)
	check("carbon detail maps are drawn above Low scene detail", carbon.size() == 1 and carbon[0].normal_enabled
		and carbon[0].normal_texture != null and carbon[0].roughness_texture != null
		and carbon[0].texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC)
	var blade := _materials_named(plain.root, "Pala_Carbono")
	check("main and tail blades have distinct mapped finishes", blade.size() == 2)
	for material: StandardMaterial3D in blade:
		check("mapped blades keep a dark analytic rotor disc",
			preload("res://render/rotor/heli_rotor_blur.gd")._color(material).get_luminance() < 0.3
			and material.albedo_texture != null and not material.uv1_triplanar and material.clearcoat_enabled)
	check("the shared imported carbon material is untouched", shared != null and shared.albedo_texture == null
		and shared.albedo_color.is_equal_approx(Color.WHITE))
	var factory_canopy := _materials_named(plain.root, "Pintura_Carenado")
	check("Original combines a glazed visor with the factory shell finish", factory_canopy.size() == 1
		and factory_canopy[0].roughness_texture != null and factory_canopy[0].albedo_texture != null
		and factory_canopy[0].albedo_texture.resource_path.ends_with("/original_canopy.png")
		and factory_canopy[0].transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS)
	VehiclePaint.apply(plain.root, HELI, "nacar_abisal")
	var pearl := _materials_named(plain.root, "Pintura_Carenado")
	check("Nácar Abisal repaints the shell on the existing helicopter", pearl.size() == 1
		and pearl[0].albedo_texture != null and pearl[0].albedo_texture.resource_path.ends_with("/nacar_abisal_canopy.png"))
	var prior_mode := SkinQuality.mode
	for tier in SkinQuality.TIERS:
		SkinQuality.mode = tier
		check(tier + " Prisma repaints the helicopter", VehiclePaint.apply(plain.root, HELI, "prisma_ionico").ok)
		_check_prisma_glazing(plain.root)
	SkinQuality.mode = prior_mode
	VehiclePaint.apply(plain.root, HELI, "negro_lima")
	var lime := _materials_named(plain.root, "Pintura_Carenado")
	check("returning to a legacy scheme restores an opaque shell", lime.size() == 1
		and lime[0].transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
	plain.root.free()
	# --scene_detail / OPENRC_SCENE_DETAIL outrank the saved preference; only force Low when neither is set.
	var forced: bool = OS.get_environment("OPENRC_SCENE_DETAIL") != ""
	for argument: String in OS.get_cmdline_user_args():
		forced = forced or argument.begins_with("--scene_detail=")
	if not forced:
		var previous: String = SceneDetail._preference
		SceneDetail.set_preference("low")
		var modest: Dictionary = HX700.build()
		var modest_carbon := _materials_named(modest.root, "Fibra_de_Carbono")
		var modest_blade := _materials_named(modest.root, "Pala_Carbono")
		check("Low scene detail skips the detail maps but keeps the carbon colour", modest_carbon.size() == 1
			and modest_carbon[0].normal_texture == null and modest_carbon[0].roughness_texture == null
			and modest_carbon[0].albedo_texture != null)
		check("Low keeps both blade patterns", modest_blade.size() == 2)
		for material: StandardMaterial3D in modest_blade:
			check("Low retains the mapped blade sheen without detail maps", material.albedo_texture != null
				and material.roughness > 0.32 and material.roughness < 0.34
				and material.roughness_texture == null and not material.uv1_triplanar)
		VehiclePaint.apply(modest.root, HELI, "prisma_ionico")
		_check_prisma_glazing(modest.root)
		modest.root.free()
		SceneDetail.set_preference(previous)
	var choices: Array = VehiclePaint.choices(HELI)
	var painted: Dictionary = AirplaneBuilder.build(HELI, NAN, {}, str(choices[1].id))
	check("a stock HX-700 paint builds through AirplaneBuilder", not painted.is_empty()
		and str(painted.root.get_meta("vehicle_paint", "")) == str(choices[1].id))
	if painted.is_empty():
		return
	var canopy := _materials_named(painted.root, "Pintura_Carenado")
	var blades := _materials_named(painted.root, "Pala_Carbono")
	check("the canopy carries the skin texture", canopy.size() == 1 and canopy[0].albedo_texture != null
		and canopy[0].albedo_texture.resource_path.contains("vehicle-paints"))
	check("repainting stays one copy deep", blades.size() == 1
		and not (blades[0].get_meta(VehiclePaint.ORIGIN_META) as Material).has_meta(VehiclePaint.ORIGIN_META))
	painted.root.free()
	check("a stale HX-700 paint resolves to the default", AirplaneBuilder.resolve_livery(HELI, "nope") == "")


func _node_material(root: Node, node_name: String, material_name: String) -> StandardMaterial3D:
	var node := root.find_child(node_name, true, false) as MeshInstance3D
	if node == null:
		return null
	for surface in node.mesh.get_surface_count():
		var active := node.get_active_material(surface) as StandardMaterial3D
		if active != null and active.resource_name == material_name:
			return active
	return null


func _check_inspection_layer() -> void:
	var preview: Dictionary = Articulated.load_preview()
	check("the articulated HX-700 loads with its paint", preview.ok)
	if not preview.ok:
		return
	var root_node: Node3D = preview.root
	var fixed_real := _node_material(root_node, "Plato_Exterior", "Aluminio_Anodizado_Azul")
	var link_real := _node_material(root_node, "Bieleta_Cabeza_A_Terminal_Plato", "Plastico_Negro")
	var servo_link_real := _node_material(root_node, "Varilla_Servo_Trasera_Terminal_Plato", "Plastico_Negro")
	check("real finish: every ball link shares one black nylon copy", link_real != null and link_real == servo_link_real)
	VehiclePaint.apply(root_node, "hx-700", "", ["inspection"])
	var fixed := _node_material(root_node, "Plato_Exterior", "Aluminio_Anodizado_Azul")
	var rotating := _node_material(root_node, "Plato_Interior", "Aluminio_Grafito")
	var pitch_link := _node_material(root_node, "Bieleta_Cabeza_A_Terminal_Plato", "Plastico_Negro")
	var servo_link := _node_material(root_node, "Varilla_Servo_Trasera_Terminal_Plato", "Plastico_Negro")
	var servo_arm := _node_material(root_node, "Brazo_Servo_Trasero", "Aluminio_Anodizado_Negro")
	var screws := _node_material(root_node, "Brazo_Servo_Trasero", "Acero_Hueco_Hexagonal")
	check("inspection code: fixed swashplate red, rotating swashplate blue", fixed != null and rotating != null
		and fixed.albedo_color.r > 0.6 and fixed.albedo_color.b < 0.3 and rotating.albedo_color.b > 0.8 and rotating.albedo_color.r < 0.3)
	check("inspection code: pitch links and servo links differ, servo arms orange", pitch_link != null and servo_link != null
		and servo_arm != null and pitch_link != servo_link and pitch_link.albedo_color.g > 0.6 and servo_arm.albedo_color.r > 0.9)
	check("inspection code keeps real hardware: screws stay black oxide", screws != null and screws.albedo_color.get_luminance() < 0.2)
	check("inspection code keeps the brushed-metal detail of the anodised parts", fixed != null
		and (fixed.roughness_texture != null or not VehiclePaint.detail_enabled()))
	VehiclePaint.apply(root_node, "hx-700")
	var fixed_off := _node_material(root_node, "Plato_Exterior", "Aluminio_Anodizado_Azul")
	var link_off := _node_material(root_node, "Bieleta_Cabeza_A_Terminal_Plato", "Plastico_Negro")
	check("switching the code off restores the real finish", fixed_off != null and link_off != null
		and fixed_off.albedo_color.is_equal_approx(fixed_real.albedo_color) and link_off.albedo_color.is_equal_approx(link_real.albedo_color))
	# A layer on a material the base leaves alone: switching it off must return the imported material itself.
	var layers: Dictionary = VehiclePaint._vehicles()["hx-700"]["layers"]
	layers["test_only"] = {"materials": {"Nylon_Tuerca": {"albedo": "#ff00ff"}}}
	var grip := root_node.find_child("Portapalas_A", true, false) as MeshInstance3D
	var nut_surface := -1
	for surface in grip.mesh.get_surface_count():
		if grip.mesh.surface_get_material(surface).resource_name == "Nylon_Tuerca":
			nut_surface = surface
	VehiclePaint.apply(root_node, "hx-700", "", ["test_only"])
	var painted_nut := grip.get_surface_override_material(nut_surface) if nut_surface >= 0 else null
	VehiclePaint.apply(root_node, "hx-700")
	check("a switched-off layer returns untouched surfaces to their imported material", nut_surface >= 0
		and painted_nut != null and grip.get_surface_override_material(nut_surface) == null)
	layers.erase("test_only")
	root_node.free()


func _check_suspension() -> void:
	var plain: Dictionary = Mt8Model.build()
	var shaft := _node_material(plain.root, "FL_ShockA_Shaft", "MT8_Chrome")
	var body := _node_material(plain.root, "FL_ShockA_Body", "MT8_Alu_Teal")
	var chassis := _node_material(plain.root, "Chassis", "MT8_Alu_Teal")
	var spring := _node_material(plain.root, "FL_ShockA_Spring", "MT8_Spring_Yellow")
	var arm := _node_material(plain.root, "FL_ArmLower", "MT8_Plastic_Black")
	check("MT8 shock shafts are TiN gold", shaft != null and shaft.albedo_color.r > 0.75 and shaft.albedo_color.b < 0.55 and shaft.metallic > 0.9)
	check("MT8 shock bodies are machined apart from the teal chassis", body != null and chassis != null and body != chassis
		and body.albedo_color.get_luminance() > chassis.albedo_color.get_luminance() + 0.2)
	check("MT8 springs are powder-coated and keep their colour", spring != null and spring.clearcoat_enabled
		and spring.albedo_color.r > 0.8 and spring.albedo_color.b < 0.3)
	check("MT8 arms are glass-filled nylon, not chassis black", arm != null and arm.roughness > 0.55
		and arm != _node_material(plain.root, "Chassis", "MT8_Plastic_Black"))
	plain.root.free()
	var glacier: Dictionary = Mt8Model.build("azul_glaciar")
	var caps := _node_material(glacier.root, "FL_ShockA_Body", "MT8_Alu_Raw")
	var glacier_spring := _node_material(glacier.root, "FL_ShockA_Spring", "MT8_Spring_Yellow")
	check("an MT8 skin brings its own shock caps and spring colour, keeping the coating", caps != null and glacier_spring != null
		and caps.albedo_color.b > 0.7 and glacier_spring.albedo_color.get_luminance() > 0.9 and glacier_spring.clearcoat_enabled)
	glacier.root.free()
	var monster: Dictionary = MonsterCar2Model.build()
	var rod := _node_material(monster.root, "Amort_Del_Izq_Vastago_Malla", "Cromo")
	var exhaust := _node_material(monster.root, "Escape_Sintonizado", "Cromo")
	var stop := _node_material(monster.root, "Amort_Del_Izq_Tope", "Uretano_Tope")
	check("Monster Car 2 shock rods are TiN gold while the exhaust stays chrome", rod != null and exhaust != null
		and rod.albedo_color.b < 0.55 and exhaust.albedo_color.b > 0.8)
	check("Monster Car 2 bump stops are red urethane", stop != null and stop.albedo_color.r > 0.5 and stop.albedo_color.g < 0.25)
	monster.root.free()


func _check_neve_finish(truck: Dictionary, skin: String, tier: String) -> void:
	var paths := VehiclePaint.resource_paths("neve-360", skin)
	var base: Dictionary = VehiclePaint._vehicles()["neve-360"].base
	var detail := tier != "low"
	for slot: String in NEVE_MAPS:
		var label := "%s %s %s" % [skin, tier, slot]
		var material := _node_material(truck.root, "Body", slot)
		check(label + " uses the shell UVs", material != null and not material.uv1_triplanar)
		if material == null:
			continue
		var maps: Dictionary = NEVE_MAPS[slot]
		for path: String in maps.values():
			check(label + " requests only active maps " + path.get_file(), (path in paths) == detail)
		var normal: String = maps.get("normal", "") if detail else ""
		var roughness: String = maps.get("roughness", "") if detail else ""
		var factor := float(base.get(slot, {}).get("roughness", -1.0))
		if not detail and maps.has("roughness"):
			factor *= float(VehiclePaint._detail_means().get(maps.roughness, -1.0))
		check(label + " relief", material.normal_enabled == (not normal.is_empty())
			and (material.normal_texture.resource_path if material.normal_texture != null else "") == normal)
		check(label + " roughness", is_equal_approx(material.roughness, factor)
			and (material.roughness_texture.resource_path if material.roughness_texture != null else "") == roughness)


func _check_body(id: String, skin: String, builder: Script) -> void:
	var stock: Dictionary = builder.call("build")
	var truck: Dictionary = builder.call("build", skin)
	check(skin + " builds alongside factory", truck.ok and stock.ok and truck.skin == skin)
	if not truck.ok or not stock.ok:
		if truck.ok: truck.root.free()
		if stock.ok: stock.root.free()
		return
	var body: MeshInstance3D = truck.nodes.Body
	var fitted := body.mesh
	var path := VehiclePaint.body_scene(id, skin)
	var factory_cab := id == "neve-360" and skin in ["", "glacier"]
	if factory_cab:
		check("Névé " + skin + " retains the repaintable factory cab", path.is_empty()
			and fitted == stock.nodes.Body.mesh and VehiclePaint.can_repaint(truck.root, id, ""))
	else:
		check(skin + " loads its own mesh only when selected", path.ends_with(".glb")
			and path in VehiclePaint.resource_paths(id, skin) and path not in VehiclePaint.resource_paths(id, "")
			and (not stock.nodes.has("Body") or fitted != stock.nodes.Body.mesh)
			and truck.nodes.FL_WheelMesh.mesh == stock.nodes.FL_WheelMesh.mesh)
		check(skin + " requires a rebuild both ways", not VehiclePaint.can_repaint(stock.root, id, skin)
			and not VehiclePaint.can_repaint(truck.root, id, "")
			and not VehiclePaint.apply(stock.root, id, skin).ok and not VehiclePaint.apply(truck.root, id, "").ok)
	var prior := SkinQuality.mode
	for tier: String in ["high", "medium", "low", "high"]:
		SkinQuality.mode = tier
		check(skin + " keeps its shell on " + tier, VehiclePaint.apply(truck.root, id, skin).ok
			and body.mesh == fitted and not truck.root.has_meta("vehicle_paint_fallbacks"))
		if id == "neve-360":
			_check_neve_finish(truck, skin, tier)
	SkinQuality.mode = prior
	root.add_child(truck.root)
	var damage := preload("res://vehicles/ground/ground_damage_view.gd").new()
	check(skin + " dents the installed shell", damage.prepare(truck)
		and damage.update({"body_front_damage": 0.65}) and body.mesh != fitted)
	if id == "neve-360":
		var pane := "Neve_Solar_Glass" if skin == "selene" else "Neve_Glass"
		var panel := "Neve_Vermilion" if factory_cab else "Neve_Coach"
		var rigid := false
		var dented := false
		var lens := false
		for i in fitted.get_surface_count():
			var slot: String = fitted.surface_get_material(i).resource_name
			var arrays := fitted.surface_get_arrays(i)
			var before: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if NEVE_MAPS.has(slot):
				var uv: Variant = arrays[Mesh.ARRAY_TEX_UV]
				check(skin + " UVs on " + slot, uv is PackedVector2Array and uv.size() == before.size()
					and not uv.is_empty() and uv.count(uv[0]) < uv.size())
				continue
			var after: PackedVector3Array = body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			if slot == pane:
				rigid = before == after
			elif slot == panel:
				dented = before != after
				var paint := body.get_active_material(i) as StandardMaterial3D
				check(skin + " retains its panel finish", paint != null and paint.resource_name == panel
					and (factory_cab or paint.clearcoat_enabled))
			elif slot == "Neve_Light_Head":
				lens = before == after and body.get_active_material(i) == truck.bumper_lamps.head
		check(skin + " protects glazing while denting the coachwork", rigid and dented)
		check(skin + " preserves the working headlight lenses under damage", lens)
	damage.reset()
	check(skin + " repairs to the same mesh", body.mesh == fitted)
	var effects := preload("res://vehicles/ground/ground_effects.gd").new()
	check(skin + " prepares grime and lights", effects.prepare(truck, root))
	var shell: Array = truck.get("body_nodes", [body])
	var report := effects.diagnostic_snapshot()
	check(skin + " covers all fitted pieces", body in shell and report.grime_shell_mesh_count == shell.size()
		and report.headlights_enabled)
	if id == "sendero-318":
		var pods: Dictionary = truck.bumper_lamps
		var lenses := {"Cumbre_Light_Head": pods.head, "Cumbre_Light_Tail": pods.tail, "Cumbre_Light_Backup": pods.backup}
		for i in fitted.get_surface_count():
			var slot: String = fitted.surface_get_material(i).resource_name
			if lenses.has(slot) and body.get_active_material(i) == lenses[slot]:
				lenses.erase(slot)
		effects.headlights_enabled = false
		effects.refresh_lights({"reverse": true, "brake": 1.0})
		check("Cumbre follows the bumper circuit without lighting the other chassis", lenses.is_empty()
			and pods.head.emission_energy_multiplier == 0.0 and pods.tail.emission_energy_multiplier > 0.0
			and pods.backup.emission_energy_multiplier > 0.0 and stock.bumper_lamps.backup.emission_energy_multiplier == 0.0)
	elif id == "neve-360":
		var pods: Dictionary = truck.bumper_lamps
		var beam: SpotLight3D = effects._headlight_lights[0]
		check(skin + " keeps the chassis and rear lights",
			truck.root.get_node("Body") == body and truck.nodes.Frame.mesh == stock.nodes.Frame.mesh
			and truck.nodes.Bumper_R.mesh == stock.nodes.Bumper_R.mesh)
		if skin == "paramo":
			var roof_spots := false
			for i in fitted.get_surface_count():
				if body.get_active_material(i) == pods.head:
					var points: PackedVector3Array = fitted.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
					for point in points:
						if point.y > 0.23:
							roof_spots = true
							break
			check("Páramo roof spots share the front lamps without raising the beam",
				roof_spots and absf(pods.front.y - 0.134) < 0.001)
		body.hide()
		effects.refresh_lights({"reverse": true, "brake": 1.0})
		check(skin + " takes the beam with the cab and keeps the bumper lit", not beam.is_visible_in_tree()
			and pods.tail.emission_energy_multiplier > 0.0 and pods.backup.emission_energy_multiplier > 0.0
			and stock.bumper_lamps.backup.emission_energy_multiplier == 0.0)
		body.show()
		check(skin + " restores the fitted headlights", beam.is_visible_in_tree()
			and pods.head.emission_energy_multiplier > 0.0)
	elif id == "monster-car-2":
		var strip := _node_material(truck.root, "Neon_Lateral", "MantaStrip")
		var lacquer := _node_material(truck.root, "Carroceria_Casco", "MantaLacquer")
		var glass := _node_material(truck.root, "Carroceria_Casco", "Vidrio_Polarizado")
		check("Manta neon lights the strip without lighting ordinary pigment or glass",
			strip != null and strip.emission_enabled and strip.emission_energy_multiplier > 0.0
			and lacquer != null and not lacquer.emission_enabled and glass != null and not glass.emission_enabled)
		check("Manta discards the old blower and trim", not truck._mesh_nodes.has("Soplador")
			and truck.root.find_child("NitroTrim", true, false) == null)
		for group: Array in MonsterCar2Lights.GROUPS.values():
			for lens: String in group:
				check("Manta switches " + lens + " with the body", truck._mesh_nodes[lens] in shell)
	else:
		effects.headlights_enabled = false
		effects.refresh_lights({"reverse": true})
		var rear_only := false
		for i in fitted.get_surface_count():
			var lamp := body.get_active_material(i) as StandardMaterial3D
			if lamp.resource_name == "MT8_Light_Reverse":
				rear_only = lamp.emission_energy_multiplier > 0.0
				for point: Vector3 in fitted.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					rear_only = rear_only and point.z > 0.0
		check("Sierra reversing lamps illuminate only the tail", rear_only)
		effects.refresh_lights({})
		check("Sierra reverse clears", not effects.diagnostic_snapshot().reverse_lights)
	effects.free()
	truck.root.free()
	stock.root.free()


func _check_neve_paint() -> void:
	var built: Dictionary = NeveModel.build("glacier")
	check("Névé builds with Glacier", built.ok)
	if not built.ok:
		return
	var imported := _shared_material(built.root, "Neve_Vermilion")
	var painted := _materials_named(built.root, "Neve_Vermilion")
	check("Glacier repaints the panels without mutating the factory material",
		imported != null and imported.albedo_color.r > imported.albedo_color.b and not painted.is_empty()
		and painted.all(func(panel: StandardMaterial3D) -> bool: return panel.albedo_color.is_equal_approx(Color("#1778b8"))))
	var restored := VehiclePaint.repaint_parked(built.root, "neve-360", "")
	var factory := _materials_named(built.root, "Neve_Vermilion")
	check("Home restores the imported Névé finish in place", restored and factory.size() == 1 and factory[0] == imported)
	built.root.free()


func _check_cars() -> void:
	_check_neve_paint()
	for skin: String in ["", "glacier", "apex_86", "paramo", "selene", "titan_900", "veloce_gt", "khepri"]:
		_check_body("neve-360", skin, NeveModel)
	_check_body("mt8-bisonte", "sierra_74", Mt8Model)
	_check_body("monster-car-2", "manta_09", MonsterCar2Model)
	_check_body("sendero-318", "cumbre_318", SenderoModel)
	var prior_mode := SkinQuality.mode
	for skin: Dictionary in VehiclePaint.choices("mt8-bisonte"):
		var built: Dictionary = Mt8Model.build(str(skin.id))
		check("MT8 builds with paint %s" % skin.id, built.ok and built.skin == str(skin.id))
		if built.ok:
			var shell := _materials_named(built.root, "MT8_Paint_Orange")
			var board := _node_material(built.root, "Body", "MT8_Decal_Black")
			var number := _node_material(built.root, "Body", "MT8_Decal_White")
			var trim := _node_material(built.root, "Body", "MT8_Plastic_Black")
			check("MT8 %s trim artwork follows the grille UVs" % skin.id,
				trim != null and trim.albedo_texture != null and not trim.uv1_triplanar)
			check("MT8 %s numbers contrast with a clean board without a projected grille" % skin.id,
				board != null and number != null and board.albedo_texture == null
				and absf(board.albedo_color.get_luminance() - number.albedo_color.get_luminance()) > 0.45)
			if skin.id == "amarillo_rayo":
				for bumper in ["Bumper_F", "Bumper_R"]:
					var accent := _node_material(built.root, bumper, "MT8_Decal_White")
					check("Amarillo Rayo keeps the %s accent" % bumper, accent != null
						and accent.albedo_color.is_equal_approx(Color("#ffc400")))
			if skin.id == "azul_glaciar":
				for tier in SkinQuality.TIERS:
					SkinQuality.mode = tier
					var applied := VehiclePaint.apply(built.root, "mt8-bisonte", skin.id)
					var windows := _materials_named(built.root, "MT8_Glass_Dark")
					var bodies := _materials_named(built.root, "MT8_Paint_Orange")
					var composite := _node_material(built.root, "Body", "MT8_Carbon")
					check(tier + " MT8 keeps the carbon weave and scales its relief", composite != null
						and composite.albedo_texture.resource_path.ends_with("/carbon_twill_albedo.jpg")
						and composite.uv1_triplanar and composite.clearcoat_enabled
						and composite.normal_enabled == (tier != "low")
						and (composite.roughness_texture != null) == (tier != "low"))
					check(tier + " MT8 keeps printed smoke and lacquer without opening the shell", applied.ok
						and windows.size() == 1 and windows[0].transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
						and windows[0].albedo_texture.resource_path.ends_with("/smoke.png") and Shadow.material_casts(windows[0])
						and bodies.size() == 1 and bodies[0].clearcoat_enabled and not bodies[0].emission_enabled
						and is_equal_approx(bodies[0].clearcoat, 0.72) and is_equal_approx(bodies[0].roughness, 0.22))
				SkinQuality.mode = prior_mode
			check("MT8 %s body paint receives light without self emission" % skin.id,
				shell.size() == 1 and shell[0].shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL
				and not shell[0].emission_enabled and shell[0].roughness < 1.0)
			if skin.id in ["azul_glaciar", "verde_militar", "amarillo_rayo"]:
				check("MT8 %s artwork stays attached to the UV-less shell" % skin.id,
					shell.size() == 1 and shell[0].albedo_texture != null
					and shell[0].uv1_triplanar and not shell[0].uv1_world_triplanar)
			built.root.free()
	var green: Dictionary = MonsterCar2Model.build()
	var blue_id := str(VehiclePaint.choices("monster-car-2")[1].id)
	var blue: Dictionary = MonsterCar2Model.build(blue_id)
	check("Monster Car 2 builds with its default and a stock paint", green.ok and blue.ok and blue.skin == blue_id)
	if not green.ok or not blue.ok:
		return
	var livery := _materials_named(blue.root, "Pintura_Livery")
	check("the painted livery swaps the colour and emission maps", livery.size() == 1
		and livery[0].albedo_texture.resource_path.contains("vehicle-paints")
		and livery[0].emission_texture.resource_path.contains("vehicle-paints"))
	root.add_child(green.root) # the lights place their spots from global transforms
	root.add_child(blue.root)
	for skin: String in ["azul_electrico", "naranja_lava"]:
		VehiclePaint.apply(green.root, "monster-car-2", skin)
		var ring := _node_material(green.root, "Rin_Beadlock_Del_Izq", "Aluminio_Anodizado")
		check(skin + " outside ring follows livery", ring != null and ring.metallic > 0.4
			and (ring.albedo_color.b > ring.albedo_color.r) == (skin == "azul_electrico"))
		var side := _node_material(green.root, "Neon_Lateral", "Neon_Rosa")
		var end := _node_material(green.root, "Neon_Frente_Cola", "Neon_Verde")
		var banner := _node_material(green.root, "Banda_Parabrisas", "Banda_Parabrisas")
		check(skin + " matches the side tubes to the ends and replaces the green banner",
			side != null and end != null and side.emission == end.emission and side.albedo_color == end.albedo_color
			and banner != null and banner.albedo_texture.resource_path.contains(skin))
	VehiclePaint.apply(green.root, "monster-car-2", "")
	var lights_green := MonsterCar2Lights.new()
	var lights_blue := MonsterCar2Lights.new()
	check("both cars prepare their lights", lights_green.prepare(green) and lights_blue.prepare(blue))
	var wash_green: SpotLight3D = lights_green.get("_underglow")
	var wash_blue: SpotLight3D = lights_blue.get("_underglow")
	check("the default neon keeps its authored green", wash_green.light_color.is_equal_approx(MonsterCar2Lights.NEON))
	check("a painted neon recolours the ground wash", not wash_blue.light_color.is_equal_approx(MonsterCar2Lights.NEON)
		and wash_blue.light_color.b > wash_blue.light_color.g)
	green.root.free()
	blue.root.free()
	var field := MonsterCar2Model.build("field_service_27")
	check("Monster Car 2 offers Field Service 27", field.ok and field.skin == "field_service_27")
	if field.ok:
		root.add_child(field.root)
		var lights := MonsterCar2Lights.new()
		check("Field Service 27 keeps the stock lamp rig", lights.prepare(field))
		lights.observe({}, 1.0, true, true, true)
		var paint := _node_material(field.root, "Carroceria_Casco", "Pintura_Livery")
		var spring := _node_material(field.root, "Amort_Del_Izq_Resorte", "Resorte_Azul")
		var collar := _node_material(field.root, "Preload", "NitroMachined")
		check("field damper fittings retain their machined detail under the muted finish",
			collar != null and collar.vertex_color_use_as_albedo and collar.albedo_color.b < 0.5
			and collar.roughness > 0.5)
		check("field springs override the gloss of the stock suspension",
			spring != null and not spring.clearcoat_enabled and spring.roughness > 0.5)
		check("camouflage stays matte and dark under the active accent circuit",
			paint != null and paint.albedo_texture != null and not paint.clearcoat_enabled
			and paint.metallic == 0.0 and paint.roughness > 0.6 and paint.emission_energy_multiplier > 0.0
			and paint.emission == Color.BLACK and paint.emission_texture == null)
		field.root.free()
	var baja := MonsterCar2Model.build("baja_46")
	check("Monster Car 2 offers Baja 46", baja.ok and baja.skin == "baja_46")
	if baja.ok:
		root.add_child(baja.root)
		var lights := MonsterCar2Lights.new()
		check("Baja 46 keeps the stock lamp rig", lights.prepare(baja))
		lights.observe({}, 1.0, true, true, true)
		var paint := _node_material(baja.root, "Carroceria_Casco", "Pintura_Livery")
		var trim := _node_material(baja.root, "NitroTrim", "Aluminio_Rojo")
		var plate := _node_material(baja.root, "Placa_Matricula", "Placa")
		var banner := _node_material(baja.root, "Banda_Parabrisas", "Banda_Parabrisas")
		var barrel := _node_material(baja.root, "Amort_Tras_Der_Cuerpo_Malla", "Aluminio_Amarillo")
		var coil := _node_material(baja.root, "Amort_Tras_Der_Resorte", "Resorte_Azul")
		check("Baja 46 contrasts orange wire against the blue-grey damper barrel",
			barrel != null and barrel.albedo_color.b > barrel.albedo_color.r
			and coil != null and coil.albedo_color.r > coil.albedo_color.b)
		check("Baja 46 replaces both the registration and the windscreen graphic",
			plate != null and plate.albedo_texture != null
			and plate.albedo_texture.resource_path.ends_with("/baja_46_plate.png")
			and banner != null and banner.albedo_texture != null
			and banner.albedo_texture.resource_path.ends_with("/baja_46_banner.png"))
		check("Baja 46 clears factory flame and camouflage masks under the lacquer",
			paint != null and paint.albedo_texture != null and paint.albedo_texture.resource_path.ends_with("/baja_46.jpg")
			and paint.emission_texture == null and paint.emission == Color.BLACK
			and paint.metallic_texture == null and paint.roughness_texture == null and paint.clearcoat_enabled)
		check("the cooler picks up the copper finish without becoming a lamp",
			trim != null and trim.albedo_color.r > trim.albedo_color.g and not trim.emission_enabled)
		baja.root.free()


func _check_stik_gear() -> void:
	for stik_id: String in ["jensen-das-ugly-stik-60", "stik-electric-6s"]:
		var stik: Dictionary = AirplaneBuilder.build(stik_id)
		if stik.is_empty():
			check("%s builds" % stik_id, false)
			continue
		var tyre := _node_material(stik.root, "gear_left", "rubber:202124ff")
		var hub := _node_material(stik.root, "gear_left", "aluminum:858d91ff")
		var strap := _node_material(stik.root, "main_gear_structure", "aluminum:a3aaadff")
		var wire := _node_material(stik.root, "nose_gear_strut", "steel:c0c3c3ff")
		check("%s tyres are anthracite rubber, not pure black" % stik_id, tyre != null
			and tyre.albedo_color.get_luminance() > 0.1 and tyre.roughness > 0.8)
		check("%s hubs are brushed aluminium apart from the engine case" % stik_id, hub != null
			and hub.albedo_color.get_luminance() > 0.6 and hub.has_meta(VehiclePaint.ORIGIN_META))
		check("%s gear strap and piano-wire nose leg have their own finishes" % stik_id, strap != null and wire != null
			and strap.metallic > 0.85 and wire.albedo_color.get_luminance() < 0.7)
		stik.root.free()


func _check_jet_livery() -> void:
	var jet_id := "sebart-avanti-s-a200-p100rx"
	var choices: Array = AirplaneBuilder.livery_choices(jet_id)
	var ids: Array = choices.map(func(choice: Dictionary) -> String: return str(choice.id))
	check("the jet lists its delivered paint first and offers Verde Neón Carbono", ids.size() >= 2 and ids[0] == ""
		and ids.has("verde_neon_carbono"), str(ids))
	check("the jet livery resolves; a stale id is the default", AirplaneBuilder.resolve_livery(jet_id, "verde_neon_carbono") == "verde_neon_carbono"
		and AirplaneBuilder.resolve_livery(jet_id, "retired") == "")
	var jet: Dictionary = AirplaneBuilder.build(jet_id, NAN, {}, "verde_neon_carbono")
	check("the jet builds with Verde Neón Carbono", not jet.is_empty())
	if jet.is_empty():
		return
	var fuselage := _materials_named(jet.root, "paint_fuselage")
	var doors := _materials_named(jet.root, "paint_doors_ala")
	var canopy := _materials_named(jet.root, "canopy_glass")
	check("the livery replaces the paint and its glow maps", fuselage.size() == 1
		and fuselage[0].albedo_texture.resource_path.contains("verde_neon_carbono_fuselage")
		and fuselage[0].emission_texture.resource_path.contains("verde_neon_carbono_fuselage_emission") and fuselage[0].clearcoat_enabled)
	check("the wing doors get their own texture (the stock doors overlap the wing's leading edge)", doors.size() == 1
		and doors[0].albedo_texture.resource_path.contains("verde_neon_carbono_doors"))
	check("the canopy is smoked glass with a green cast that shows the cockpit", canopy.size() == 1
		and canopy[0].albedo_color.g > canopy[0].albedo_color.b and canopy[0].metallic < 0.1
		and canopy[0].albedo_color.a < 0.5 and canopy[0].transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
	var tub := _materials_named(jet.root, "cockpit_tub_grey")
	check("the cockpit behind the smoked canopy is dark and neutral", tub.size() >= 1 and tub[0].albedo_color.get_luminance() < 0.2)
	check("the jet offers REVOC Custom", ids.has("revoc_custom"))
	var shell := jet.root.find_child("fuselage_core", true, false) as MeshInstance3D
	VehiclePaint.apply(jet.root, jet_id)
	shell.lod_bias = 1.25
	VehiclePaint.apply(jet.root, jet_id, "revoc_custom")
	check("REVOC preserves the narrow fuselage stripe at close range", shell.lod_bias > 1.25)
	for part in ["fuselage", "wing", "stab"]:
		var finish := _materials_named(jet.root, "paint_" + str(part))
		check("REVOC replaces the neon %s paint and glow" % part, finish.size() == 1
			and finish[0].albedo_texture != null and finish[0].albedo_texture.resource_path.ends_with("revoc_custom_%s.png" % part)
			and not finish[0].emission_enabled)
	var fin := _node_material(jet.root, "vertical_tail_fixed", "paint_fin")
	var rudder := _node_material(jet.root, "rudder", "paint_fin")
	check("REVOC confines the fin artwork to the fixed fin", fin != null and fin.albedo_texture != null
		and fin.albedo_texture.resource_path.ends_with("revoc_custom_fin.png") and not fin.emission_enabled)
	check("REVOC paints the rudder red without inheriting the fixed fin atlas", rudder != null
		and rudder.albedo_color.is_equal_approx(Color("#e30613")) and rudder.albedo_texture == null
		and not rudder.emission_enabled)
	doors = _materials_named(jet.root, "paint_doors_ala")
	check("REVOC wing doors match the plain graphite underside", doors.size() == 1
		and doors[0].albedo_color.is_equal_approx(Color("#26282c")) and doors[0].albedo_texture == null and not doors[0].emission_enabled)
	VehiclePaint.apply(jet.root, jet_id, "revoc_custom")
	VehiclePaint.apply(jet.root, jet_id)
	check("the delivered paint restores the original fuselage LOD bias", is_equal_approx(shell.lod_bias, 1.25))
	VehiclePaint.apply(jet.root, jet_id, "verde_neon_carbono")
	rudder = _node_material(jet.root, "rudder", "paint_fin")
	check("repainting restores the selected livery's rudder atlas", rudder != null and rudder.albedo_texture != null
		and rudder.albedo_texture.resource_path.ends_with("verde_neon_carbono_fin.jpg"))
	VehiclePaint.apply(jet.root, jet_id)
	shell.lod_bias = 32.0
	VehiclePaint.apply(jet.root, jet_id, "revoc_custom")
	check("REVOC keeps higher instance detail", is_equal_approx(shell.lod_bias, 32.0))
	VehiclePaint.apply(jet.root, jet_id, "retired")
	check("the fallback paint restores the instance detail", is_equal_approx(shell.lod_bias, 32.0))
	jet.root.free()
	var plain: Dictionary = AirplaneBuilder.build(jet_id)
	var stock := _materials_named(plain.root, "paint_fuselage")
	check("the delivered jet paint is untouched without the livery", stock.size() == 1
		and not stock[0].albedo_texture.resource_path.contains("vehicle-paints"))
	plain.root.free()


func _check_jeti_ruby() -> void:
	var jet_id := "sebart-avanti-s-a200-p100rx"
	var livery := "jeti_ruby"
	check("the jet exposes JETI Ruby", AirplaneBuilder.resolve_livery(jet_id, livery) == livery)
	var jet: Dictionary = AirplaneBuilder.build(jet_id, NAN, {}, livery)
	check("JETI Ruby builds through the aircraft catalog", not jet.is_empty())
	if jet.is_empty():
		return
	for part: String in ["fuselage", "wing", "stab"]:
		var finish := _materials_named(jet.root, "paint_" + part)
		var side := 2048 if part == "stab" else 4096
		check("JETI Ruby binds the full-resolution %s atlas and clears stock glow" % part, finish.size() == 1
			and finish[0].albedo_texture != null and finish[0].albedo_texture.get_size() == Vector2(side, side)
			and finish[0].albedo_texture.resource_path.ends_with("jeti_ruby_%s.png" % part) and not finish[0].emission_enabled)
	var fin := _node_material(jet.root, "vertical_tail_fixed", "paint_fin")
	var rudder := _node_material(jet.root, "rudder", "paint_fin")
	check("JETI Ruby signal bars stay on the fixed fin", fin != null and fin.albedo_texture != null
		and fin.albedo_texture.resource_path.ends_with("jeti_ruby_fin.png") and not fin.emission_enabled)
	check("JETI Ruby rudder has its own ruby finish", rudder != null and rudder.albedo_texture == null
		and rudder.albedo_color.is_equal_approx(Color("#ae122e")) and not rudder.emission_enabled)
	var doors := _materials_named(jet.root, "paint_doors_ala")
	check("JETI Ruby gear doors match the silver belly", doors.size() == 1 and doors[0].albedo_texture == null
		and doors[0].albedo_color.is_equal_approx(Color("#b7c1c9")) and not doors[0].emission_enabled)
	var frame := _node_material(jet.root, "canopy_frame", "paint_trim_carbono")
	var cockpit_trim := _node_material(jet.root, "cockpit", "paint_trim_carbono")
	var glass := _node_material(jet.root, "canopy_glass", "canopy_glass")
	check("JETI Ruby satin trim is confined to the canopy frame", frame != null and cockpit_trim != null
		and frame.albedo_color.is_equal_approx(Color("#a0aab5"))
		and cockpit_trim.albedo_color.is_equal_approx(Color("#353b44")))
	check("JETI Ruby canopy keeps the transparent glass material", glass != null
		and glass.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		and glass.albedo_color.is_equal_approx(Color("#26323f66")))
	var body := _node_material(jet.root, "fuselage_core", "paint_fuselage")
	var roughness_path := "res://assets/vehicle-paints/avanti-s-a200/jeti_ruby_fuselage_roughness.png"
	if VehiclePaint.detail_enabled():
		check("JETI Ruby uses the UV-aligned fuselage roughness map", body != null
			and body.roughness_texture != null and body.roughness_texture.resource_path == roughness_path
			and not body.uv1_triplanar)
	var previous: String = SceneDetail._preference
	SceneDetail.set_preference("low")
	if not VehiclePaint.detail_enabled():
		VehiclePaint.apply(jet.root, jet_id, livery)
		body = _node_material(jet.root, "fuselage_core", "paint_fuselage")
		check("Low keeps the JETI Ruby design and average sheen", body != null
			and body.albedo_texture != null and body.roughness_texture == null
			and is_equal_approx(body.roughness, VehiclePaint._detail_means()[roughness_path]))
	SceneDetail.set_preference(previous)
	VehiclePaint.apply(jet.root, jet_id, "verde_neon_carbono")
	rudder = _node_material(jet.root, "rudder", "paint_fin")
	check("leaving JETI Ruby restores the next livery's rudder texture and glow", rudder != null
		and rudder.albedo_texture != null and rudder.albedo_texture.resource_path.ends_with("verde_neon_carbono_fin.jpg")
		and rudder.emission_enabled)
	frame = _node_material(jet.root, "canopy_frame", "paint_trim_carbono")
	check("leaving JETI Ruby restores the carbon frame, which does not light itself", frame != null and frame.has_meta(VehiclePaint.ORIGIN_META)
		and frame.albedo_texture != null and frame.albedo_texture == frame.get_meta(VehiclePaint.ORIGIN_META).albedo_texture
		and not frame.emission_enabled)
	jet.root.free()


func _check_elan_35() -> void:
	var id := "sebart-avanti-s-a200-p100rx"
	var livery := "elan_35"
	var choices: Array = AirplaneBuilder.livery_choices(id)
	check("the jet offers Élan 35 in the stock selector", choices.any(
		func(choice: Dictionary) -> bool: return choice.id == livery and choice.label == "Élan 35"))
	var jet: Dictionary = AirplaneBuilder.build(id, NAN, {}, livery)
	check("Élan 35 builds through the aircraft catalog", not jet.is_empty())
	if jet.is_empty():
		return
	var atlas_sizes := {"fuselage": Vector2(8192, 8192), "wing": Vector2(8192, 4096), "stab": Vector2(4096, 2048)}
	for part: String in atlas_sizes:
		var skin := _materials_named(jet.root, "paint_" + part)
		var compact := part != "stab" and SceneDetail.level() in ["medium", "low"]
		var atlas_size: Vector2 = atlas_sizes[part] * (0.5 if compact else 1.0)
		var atlas_suffix := "_low" if compact else ""
		check("Élan 35 binds the %s atlas and drops stock glow" % part, skin.size() == 1
			and skin[0].albedo_texture != null and skin[0].albedo_texture.get_size() == atlas_size
			and skin[0].albedo_texture.resource_path.ends_with("elan_35_%s%s.png" % [part, atlas_suffix])
			and not skin[0].emission_enabled)
	var fin := _node_material(jet.root, "vertical_tail_fixed", "paint_fin")
	var rudder := _node_material(jet.root, "rudder", "paint_fin")
	check("Élan 35 keeps the number on the fixed fin", fin != null and fin.albedo_texture != null
		and fin.albedo_texture.resource_path.ends_with("elan_35_fin.png") and fin.albedo_texture.get_size() == Vector2(4096, 4096)
		and rudder != null
		and rudder.albedo_texture == null and rudder.albedo_color.is_equal_approx(Color("#192330")))
	var doors := _materials_named(jet.root, "paint_doors_ala")
	check("Élan 35 fixed gear panels use solid carbon", doors.size() == 1 and doors[0].albedo_texture == null
		and doors[0].albedo_color.is_equal_approx(Color("#243140")))
	var liner_surfaces: Array[Dictionary] = []
	var axes := {"mesh_MainGear_L_Pivot": Vector3.LEFT, "mesh_MainGear_R_Pivot": Vector3.RIGHT,
		"mesh_NoseGear_Door_Pivot": Vector3.UP}
	for node_name: String in axes:
		var door := jet.root.find_child(node_name, true, false) as MeshInstance3D
		var found := false
		if door != null:
			for index in door.mesh.get_surface_count():
				var liner := door.get_active_material(index) as ShaderMaterial
				if liner == null or liner.shader == null or liner.shader.resource_path != "res://render/vehicle_door_liner.gdshader":
					continue
				var exterior := Color("#e8f1f5") if node_name == "mesh_NoseGear_Door_Pivot" else Color("#243140")
				check(node_name + " lines the inside face in local space",
					liner.get_shader_parameter("inside_axis") == axes[node_name]
					and (liner.get_shader_parameter("exterior_color") as Color).is_equal_approx(exterior)
					and bool(liner.get_shader_parameter("brushed")) == VehiclePaint.detail_enabled())
				liner_surfaces.append({node = door, surface = index, mesh = door.mesh,
					source = liner.get_meta(VehiclePaint.ORIGIN_META)})
				found = true
		check(node_name + " has a distinct inner finish", found)
	var hub := _node_material(jet.root, "mesh_gear_spin_nose", "metal")
	var piston := _node_material(jet.root, "mesh_MainGear_L_Act_Piston", "metal")
	check("Élan 35 separates anodized wheels from bright pistons", hub != null and piston != null
		and hub.albedo_color.is_equal_approx(Color("#375d88"))
		and piston.albedo_color.is_equal_approx(Color("#c3d0d7")))
	for node_name: String in ["fuselage_core", "wing_left_fixed", "wing_right_fixed"]:
		var well := _node_material(jet.root, node_name, "mk_ply")
		check(node_name + " carries the satin gear well finish",
			well != null and well.albedo_color.is_equal_approx(Color("#3b4b5e")))
	var glass := _node_material(jet.root, "canopy_glass", "canopy_glass")
	check("Élan 35 retains a transparent cockpit", glass != null
		and glass.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		and glass.albedo_color.is_equal_approx(Color("#39536e59")))
	var instruments := _node_material(jet.root, "cockpit", "instrument_panel")
	var console := _node_material(jet.root, "cockpit", "side_console")
	check("Élan 35 uses the square instrument atlas and a separate status-light mask", instruments != null
		and instruments.albedo_texture != null and instruments.albedo_texture.get_size() == Vector2(2048, 2048)
		and instruments.emission_enabled and instruments.emission_texture != null
		and instruments.emission_texture.resource_path.ends_with("elan_35_instruments_emission.png"))
	check("Élan 35 uses an independent console atlas", console != null
		and console.albedo_texture != null and console.albedo_texture.get_size() == Vector2(512, 2048))
	var roughness_path := "res://assets/vehicle-paints/avanti-s-a200/elan_35_fuselage_roughness.png"
	var wing_roughness_path := "res://assets/vehicle-paints/avanti-s-a200/elan_35_wing_roughness.png"
	var body := _node_material(jet.root, "fuselage_core", "paint_fuselage")
	var wing := _node_material(jet.root, "wing_left_fixed", "paint_wing")
	check("Élan 35 keeps channel separation for the machined fuselage trim", body != null
		and body.metallic == 1.0 and body.metallic_texture != null
		and body.metallic_texture.resource_path.ends_with("elan_35_fuselage_metallic.png"))
	if VehiclePaint.detail_enabled():
		check("Élan 35 binds the fuselage roughness and relief", body != null and body.roughness_texture != null
			and body.roughness_texture.resource_path == roughness_path and body.normal_enabled
			and body.normal_texture != null and body.normal_texture.resource_path.ends_with("elan_35_fuselage_normal.png"))
		check("Élan 35 uses distinct wing finishes", wing != null and wing.roughness_texture != null
			and wing.roughness_texture.resource_path == wing_roughness_path)
	var previous: String = SceneDetail._preference
	SceneDetail.set_preference("low")
	if not VehiclePaint.detail_enabled():
		VehiclePaint.apply(jet.root, id, livery)
		body = _node_material(jet.root, "fuselage_core", "paint_fuselage")
		check("Low uses the average Élan 35 finish", body != null and body.roughness_texture == null
			and not body.normal_enabled and body.normal_texture == null and body.metallic_texture != null
			and body.albedo_texture != null and body.albedo_texture.get_size() == Vector2(4096, 4096)
			and is_equal_approx(body.roughness, VehiclePaint._detail_means()[roughness_path]))
		wing = _node_material(jet.root, "wing_left_fixed", "paint_wing")
		check("Low uses the average wing finish", wing != null and wing.roughness_texture == null
			and wing.albedo_texture != null and wing.albedo_texture.get_size() == Vector2(4096, 2048)
			and is_equal_approx(wing.roughness, VehiclePaint._detail_means()[wing_roughness_path]))
		for entry: Dictionary in liner_surfaces:
			var liner := entry.node.get_active_material(entry.surface) as ShaderMaterial
			check("Low keeps the door liner and drops its brushing", liner != null
				and liner.get_meta(VehiclePaint.ORIGIN_META) == entry.source
				and not bool(liner.get_shader_parameter("brushed")))
	SceneDetail.set_preference(previous)
	_check_elan_tiers(jet.root, id)
	VehiclePaint.apply(jet.root, id, "jeti_ruby")
	glass = _node_material(jet.root, "canopy_glass", "canopy_glass")
	check("switching liveries restores JETI Ruby's tint", glass != null
		and glass.albedo_color.is_equal_approx(Color("#26323f66")))
	for entry: Dictionary in liner_surfaces:
		check("switching liveries drops the Élan 35 door liner", entry.node.get_active_material(entry.surface) is StandardMaterial3D)
	VehiclePaint.apply(jet.root, id, livery)
	VehiclePaint.apply(jet.root, id)
	for entry: Dictionary in liner_surfaces:
		var door := entry.node.get_active_material(entry.surface) as StandardMaterial3D
		check("factory gear door restores the imported paint, lacquer and geometry", door != null and entry.node.mesh == entry.mesh
			and door.get_meta(VehiclePaint.ORIGIN_META, null) == entry.source and door.clearcoat_enabled
			and door.albedo_color == entry.source.albedo_color and door.albedo_texture == entry.source.albedo_texture)
	jet.root.free()


func _check_elan_tiers(plane: Node3D, id: String) -> void:
	var previous := SkinQuality.mode
	var scene: String = SceneDetail._preference
	var base := "res://assets/vehicle-paints/avanti-s-a200/elan_35_fuselage"
	for tier: String in ["high", "low", "medium"]:
		SceneDetail.set_preference("high" if tier == "low" else "low")
		SkinQuality.mode = tier
		var atlas := base + (".png" if tier == "high" else "_low.png")
		var unused := base + ("_low.png" if tier == "high" else ".png")
		var fine := tier != "low"
		var paths := VehiclePaint.resource_paths(id, "elan_35")
		check(tier + " requests only its Élan 35 atlas and maps", atlas in paths and unused not in paths
			and (base + "_normal.png" in paths) == fine and (base + "_roughness.png" in paths) == fine
			and base + "_metallic.png" in paths)
		var painted := VehiclePaint.apply(plane, id, "elan_35")
		var body := _node_material(plane, "fuselage_core", "paint_fuselage")
		var glass := _node_material(plane, "canopy_glass", "canopy_glass")
		var frame := _node_material(plane, "canopy_frame", "paint_trim_carbono")
		check(tier + " Élan keeps its glass apart from the opaque frame", glass != null and frame != null
			and glass.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			and glass.albedo_color.is_equal_approx(Color("39536e59")) and glass.albedo_texture == null
			and glass.clearcoat_enabled and is_equal_approx(glass.roughness, 0.028)
			and frame.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
			and Shadow.material_casts(glass) and Shadow.material_casts(frame))
		check(tier + " binds those maps independently of scene detail", painted.ok and painted.quality == tier
			and body != null and body.albedo_texture != null and body.albedo_texture.resource_path == atlas
			and body.normal_enabled == fine and (body.normal_texture != null) == fine
			and (body.roughness_texture != null) == fine and body.metallic_texture != null)
	SkinQuality.mode = previous
	SceneDetail.set_preference(scene)


func _check_classic_livery() -> void:
	var jet_id := "sebart-avanti-s-a200-p100rx"
	var livery := "avanti_clasico"
	var choices: Array = AirplaneBuilder.livery_choices(jet_id)
	check("the jet offers Avanti Clásico", choices.any(
		func(choice: Dictionary) -> bool: return choice.id == livery and choice.label == "Avanti Clásico"))
	var jet: Dictionary = AirplaneBuilder.build(jet_id, NAN, {}, livery)
	check("the jet builds with Avanti Clásico", not jet.is_empty())
	if jet.is_empty():
		return
	var detail := VehiclePaint.detail_enabled()
	for part: String in ["fuselage", "wing", "doors", "stab", "fin"]:
		var finish := _materials_named(jet.root, "paint_doors_ala" if part == "doors" else "paint_" + part)
		check("Avanti Clásico %s: lacquered artwork, gold-only metal mask and no stock glow" % part, finish.size() == 1
			and finish[0].albedo_texture.resource_path.ends_with("avanti_clasico_%s.jpg" % part)
			and finish[0].metallic_texture != null and finish[0].metallic_texture.resource_path.ends_with("avanti_clasico_%s_metallic.png" % part)
			and finish[0].clearcoat_enabled and not finish[0].emission_enabled and finish[0].emission_texture == null
			and (finish[0].normal_texture != null) == detail and (finish[0].roughness_texture != null) == detail)
	var trim := _materials_named(jet.root, "paint_trim_carbono")
	check("Avanti Clásico paints the carbon trim white", trim.size() >= 1 and trim[0].albedo_texture == null
		and trim[0].albedo_color.get_luminance() > 0.8 and not trim[0].emission_enabled)
	jet.root.free()


## The canopy shell is closed: with both faces drawn, its far wall shows through the near one as dark shards.
func _check_jet_glass() -> void:
	var jet_id := "sebart-avanti-s-a200-p100rx"
	var jet: Dictionary = AirplaneBuilder.build(jet_id)
	for choice: Dictionary in AirplaneBuilder.livery_choices(jet_id):
		VehiclePaint.apply(jet.root, jet_id, str(choice.id))
		var glass := _node_material(jet.root, "canopy_glass", "canopy_glass")
		check("%s draws only the outer face of its canopy glass" % (choice.id if choice.id else "the delivered paint"),
			glass != null and glass.cull_mode == BaseMaterial3D.CULL_BACK
			and glass.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
			and (glass.albedo_color.a < 0.5 or choice.id == ""))
	jet.root.free()


func _check_sabre_livery() -> void:
	var jet_id := "sebart-avanti-s-a200-p100rx"
	var ids: Array = AirplaneBuilder.livery_choices(jet_id).map(func(choice: Dictionary) -> String: return str(choice.id))
	check("the jet lists Sabre Plata", ids.has("sabre_plata") and ids[0] == "", str(ids))
	var jet: Dictionary = AirplaneBuilder.build(jet_id, NAN, {}, "sabre_plata")
	check("the jet builds with Sabre Plata", not jet.is_empty())
	if jet.is_empty():
		return
	var detail := VehiclePaint.detail_enabled()
	for part: String in ["fuselage", "wing", "doors", "stab", "fin"]:
		var material_name := "paint_doors_ala" if part == "doors" else "paint_" + part
		var finish := _materials_named(jet.root, material_name)
		check("Sabre Plata %s: natural-metal maps, metal/paint mask and no stock glow" % part, finish.size() == 1
			and finish[0].albedo_texture.resource_path.ends_with("sabre_plata_%s.jpg" % part)
			and finish[0].metallic_texture != null and finish[0].metallic_texture.resource_path.ends_with("sabre_plata_%s_metallic.png" % part)
			and finish[0].metallic_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
			and not finish[0].emission_enabled and finish[0].emission_texture == null
			and (finish[0].normal_texture != null) == detail and (finish[0].roughness_texture != null) == detail)
	var trim := _materials_named(jet.root, "paint_trim_carbono")
	check("a null albedo texture drops the stock carbon pattern for plain metal", trim.size() >= 1
		and trim[0].albedo_texture == null and trim[0].metallic > 0.4 and not trim[0].emission_enabled)
	var canopy := _materials_named(jet.root, "canopy_glass")
	check("the Sabre canopy is clear glass", canopy.size() == 1 and canopy[0].metallic < 0.1
		and canopy[0].albedo_color.a < 0.5)
	jet.root.free()
	var plain: Dictionary = AirplaneBuilder.build(jet_id)
	var stock_trim := _materials_named(plain.root, "paint_trim_carbono")
	check("the delivered carbon trim keeps its texture without the livery", stock_trim.size() >= 1
		and stock_trim[0].albedo_texture != null and not stock_trim[0].emission_enabled)
	plain.root.free()


func _check_steam_livery() -> void:
	var jet_id := "sebart-avanti-s-a200-p100rx"
	var ids: Array = AirplaneBuilder.livery_choices(jet_id).map(func(choice: Dictionary) -> String: return str(choice.id))
	check("the jet lists Steampunk Cobre", ids.has("steampunk_cobre"), str(ids))
	var jet: Dictionary = AirplaneBuilder.build(jet_id, NAN, {}, "steampunk_cobre")
	check("the jet builds with Steampunk Cobre", not jet.is_empty())
	if jet.is_empty():
		return
	for part: String in ["fuselage", "wing", "doors", "stab", "fin"]:
		var material_name := "paint_doors_ala" if part == "doors" else "paint_" + part
		var finish := _materials_named(jet.root, material_name)
		check("Steampunk Cobre %s: copper/brass maps, metal mask and its own ember glow" % part, finish.size() == 1
			and finish[0].albedo_texture.resource_path.ends_with("steampunk_cobre_%s.jpg" % part)
			and finish[0].metallic_texture != null and finish[0].metallic_texture.resource_path.ends_with("steampunk_cobre_%s_metallic.png" % part)
			and finish[0].emission_enabled and finish[0].emission_texture.resource_path.ends_with("steampunk_cobre_%s_emission.png" % part))
	var trim := _materials_named(jet.root, "paint_trim_carbono")
	check("the carbon trim becomes plain brass", trim.size() >= 1 and trim[0].albedo_texture == null
		and trim[0].albedo_color.r > trim[0].albedo_color.b + 0.3)
	jet.root.free()


func _check_camo_livery() -> void:
	var jet_id := "sebart-avanti-s-a200-p100rx"
	var ids: Array = AirplaneBuilder.livery_choices(jet_id).map(func(choice: Dictionary) -> String: return str(choice.id))
	check("the jet lists Camuflaje Selva", ids.has("camuflaje_selva"), str(ids))
	var jet: Dictionary = AirplaneBuilder.build(jet_id, NAN, {}, "camuflaje_selva")
	check("the jet builds with Camuflaje Selva", not jet.is_empty())
	if jet.is_empty():
		return
	var detail := VehiclePaint.detail_enabled()
	for part: String in ["fuselage", "wing", "doors", "stab", "fin"]:
		var material_name := "paint_doors_ala" if part == "doors" else "paint_" + part
		var finish := _materials_named(jet.root, material_name)
		check("Camuflaje Selva %s: matte camouflage maps, chip metal mask and no stock glow" % part, finish.size() == 1
			and finish[0].albedo_texture.resource_path.ends_with("camuflaje_selva_%s.jpg" % part)
			and finish[0].metallic_texture != null and finish[0].metallic_texture.resource_path.ends_with("camuflaje_selva_%s_metallic.png" % part)
			and not finish[0].emission_enabled and finish[0].emission_texture == null
			and (finish[0].normal_texture != null) == detail and (finish[0].roughness_texture != null) == detail
			and (detail or finish[0].roughness > 0.5))
	var trim := _materials_named(jet.root, "paint_trim_carbono")
	check("the carbon trim becomes matte dark green", trim.size() >= 1 and trim[0].albedo_texture == null
		and trim[0].metallic < 0.1 and trim[0].albedo_color.g > trim[0].albedo_color.b)
	jet.root.free()


func _check_marquetry_livery() -> void:
	var jet_id := "sebart-avanti-s-a200-p100rx"
	var ids: Array = AirplaneBuilder.livery_choices(jet_id).map(func(choice: Dictionary) -> String: return str(choice.id))
	check("the jet lists Marquetería Real", ids.has("marqueteria_real"), str(ids))
	var jet: Dictionary = AirplaneBuilder.build(jet_id, NAN, {}, "marqueteria_real")
	check("the jet builds with Marquetería Real", not jet.is_empty())
	if jet.is_empty():
		return
	var detail := VehiclePaint.detail_enabled()
	for part: String in ["fuselage", "wing", "doors", "stab", "fin"]:
		var material_name := "paint_doors_ala" if part == "doors" else "paint_" + part
		var finish := _materials_named(jet.root, material_name)
		check("Marquetería Real %s: veneer maps under a gloss lacquer clear coat, brass-only metal mask" % part, finish.size() == 1
			and finish[0].albedo_texture.resource_path.ends_with("marqueteria_real_%s.jpg" % part)
			and finish[0].metallic_texture != null and finish[0].metallic_texture.resource_path.ends_with("marqueteria_real_%s_metallic.png" % part)
			and finish[0].clearcoat_enabled and not finish[0].emission_enabled
			and (finish[0].normal_texture != null) == detail and (finish[0].roughness_texture != null) == detail)
	var trim := _materials_named(jet.root, "paint_trim_carbono")
	check("the carbon trim becomes lacquered ebony", trim.size() >= 1 and trim[0].albedo_texture == null
		and trim[0].clearcoat_enabled and trim[0].albedo_color.get_luminance() < 0.2)
	jet.root.free()
