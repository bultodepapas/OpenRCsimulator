## UI-39: the Home vehicle roster (aircraft, then RC vehicles), the render-only backdrop models of the RC vehicles and
## the additive preferences that remember Home's RC vehicle selection.
extends SceneTree

const Roster := preload("res://app_state/vehicle_roster.gd")
const Home := preload("res://ui/home.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Preferences := preload("res://app_state/preferences.gd")
const VehiclePreview := preload("res://ui/home_vehicle_preview.gd")
const PreviewResources := preload("res://ui/home_preview_resources.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const AirshipCatalog := preload("res://vehicles/airship/airship_catalog.gd")
const GroundCatalog := preload("res://vehicles/ground/vehicle_catalog.gd")
const PREFS := "user://test_home_vehicle_roster.cfg"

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
	var errors := Roster.validation_errors()
	check("every RC vehicle id is installed and distinct from every aircraft id", errors.is_empty(), str(errors))
	var ids := Roster.ids()
	var aircraft := Catalog.player_ids()
	check("the roster lists the stock aircraft first, in catalog order", ids.slice(0, aircraft.size()) == aircraft)
	var boats := ["openrc-speedboat-460", "openrc-manta-720-electric", "openrc-manta-720-nitro"]
	var herons := ["heron-110-g30", "heron-110-n120", "heron-110-e6s"]
	check("then the glider, quad, blimp, cars, boats and floatplanes", ids.slice(aircraft.size()) \
		== PackedStringArray(["glider_trainer", "openrc-fpv5-x1", "rc-blimp-5m"] + GroundCatalog.IDS + boats + herons), str(ids))
	check("all launchable boats belong to the lake family", Roster.BOAT_IDS == boats
		and boats.all(func(id: String) -> bool: return Roster.family(id) == Roster.BOAT))
	_check_boat_setup()
	_check_manta_paints()
	var launch := Array(Roster.launch_ids())
	check("an unknown --vehicle names every id that route accepts", Roster.GroundCatalog.IDS.all(launch.has)
		and Roster.BOAT_IDS.all(launch.has) and launch.has("heron-110-g30") and not launch.has("rc-blimp-5m"), str(launch))
	check("technical aircraft stay out of the roster", not ids.has("stik-glow-61fx-2t") and not Roster.has("stik-glow-61fx-2t"))
	for id: String in ids:
		var entry := Roster.entry(id)
		check("%s has a name, summary, note and status" % id, not str(entry.get("name", "")).is_empty()
			and not str(entry.get("summary", "")).is_empty() and not str(entry.get("status_note", "")).is_empty()
			and entry.get("status") in [Catalog.FLYABLE, Catalog.EXPERIMENTAL, Catalog.PREVIEW])
	check("RC vehicles are experimental activities, never aircraft", Roster.ACTIVITIES.all(func(entry: Dictionary) -> bool:
		return Roster.entry(entry.id).status == Catalog.EXPERIMENTAL and Roster.is_activity(entry.id) and not Catalog.has(entry.id)))
	check("step wraps through the whole roster", Roster.step(ids[ids.size() - 1], 1) == ids[0] and Roster.step(ids[0], -1) == ids[ids.size() - 1]
		and Roster.step("unknown", 1).is_empty())
	check("the blimp has one paint per skin; aircraft use their own liveries", Roster.skin_choices("rc-blimp-5m").size() == AirshipCatalog.SKIN_IDS.size()
		and Roster.skin_choices(Catalog.DEFAULT_ID).is_empty())
	for car_id: String in GroundCatalog.IDS + ["openrc-fpv5-x1", Roster.Glider.ID] + herons:
		var paints: Array = Roster.skin_choices(car_id)
		check("%s offers its delivered paint first, then stock paints" % car_id, paints.size() >= 2 and paints[0].id == ""
			and Roster.resolve_skin(car_id, str(paints[1].id)) == str(paints[1].id) and Roster.resolve_skin(car_id, "nope") == "")
	check("an unknown blimp skin flies the default skin", Roster.resolve_skin("rc-blimp-5m", "nope") == AirshipCatalog.DEFAULT_SKIN
		and Roster.resolve_skin("rc-blimp-5m", "historico") == "historico")

	_check_glider_paints()
	for id: String in herons:
		for skin: String in ["kingfisher_27", "scarlet_skipper", "silver_wake_51"]:
			_check_heron_paint(id, skin)
	# Render-only backdrop models: each delivered model builds, stands on the ground and is preloadable.
	for entry: Dictionary in Roster.ACTIVITIES:
		var id: String = entry.id
		var path := PreviewResources.path_for(id, "historico")
		check("%s preview model is a packaged resource (%s)" % [id, path], not path.is_empty() and ResourceLoader.exists(path))
		var model := VehiclePreview.build(id, "historico")
		check("%s preview builds" % id, not model.is_empty() and model.root is Node3D and model.aircraft_id == id)
		if model.is_empty():
			continue
		if id == "openrc-fpv5-x1":
			check("parked ION preview keeps four rotors without blur observers", model.visual.rotors.size() == 4
				and model.visual.rotors.all(func(rotor: Dictionary) -> bool: return rotor.blur == null)
				and model.root.find_children("PropellerBlur*", "", true, false).is_empty())
		var bounds := HomeBounds.of(model.root)
		if id == Roster.BOAT_ID:
			check("parked boat preloads its cradle below the rudder",
				model.root.find_child("saddles", true, false) != null and bounds.position.y < -0.098
				and VehiclePreview.BOAT_CRADLE in VehiclePreview.extra_scene_paths(id))
		elif Roster.Manta.is_manta(id):
			check(id + " uses its own tunnel hull and stand", model.root.vehicle_id == id
				and path == VehiclePreview.BoatVisual.MANTA_PATH and bounds.size.z > 0.8
				and model.root.find_child("saddles", true, false) != null
				and VehiclePreview.BoatVisual.MANTA_STAND_PATH in VehiclePreview.extra_scene_paths(id))
			check(id + " displays the selected outboard", (model.root._nitro != null) == (id == Roster.Manta.NITRO))
		var presentation := VehiclePreview.prepare(model, bounds)
		if id in Roster.BOAT_IDS:
			var corners := {}
			for point: Vector3 in presentation.contacts:
				corners[Vector2(signf(point.x), signf(point.z))] = true
				check("sole meets the lowest plane", absf(point.y - bounds.position.y) < 0.0001)
			check("four distinct foot contacts", corners.size() == 4 and presentation.contacts.size() == 4)
		if id in herons:
			check(id + " exhaust matches power source", model.root.has_node("exhaust") == (id != "heron-110-e6s"))
			var blade := model.root.get_node("propeller") as MeshInstance3D
			var diameter := (blade.transform * blade.get_aabb()).size.y
			var inches: int = [18, 16, 19][herons.find(id)]
			check(id + " parked prop span", absf(diameter - inches * 0.0254) < 0.0005, str(diameter))
			for side: String in ["left", "right"]:
				var hull := model.root.get_node("float_" + side) as MeshInstance3D
				var lowest := INF
				for vertex: Vector3 in hull.mesh.get_faces():
					lowest = minf(lowest, (presentation.alignment * (hull.transform * vertex)).y + presentation.lift)
				check(id + " " + side + " keel rests on the bench", absf(lowest - 0.005) < 0.002, str(lowest))
			check(id + " has stable bench contacts", presentation.grounded and presentation.contacts.size() >= 3)
		else:
			check("%s preview rests on its lowest point" % id, bounds.size.length() > 0.1
				and is_equal_approx(float(presentation.lift), -bounds.position.y + 0.005) and presentation.alignment == Basis.IDENTITY,
				str(bounds))
		model.root.free()
	check("an aircraft preview path is unchanged", PreviewResources.path_for(Catalog.DEFAULT_ID) == PreviewResources.path_for(Catalog.DEFAULT_ID, ""))

	# Additive preferences: the RC vehicle and blimp skin survive a save/load; invalid values fall back safely.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	var prefs := Preferences.load_from(PREFS)
	check("defaults select the aircraft", str(prefs.home_vehicle).is_empty() and prefs.airship_skin == AirshipCatalog.DEFAULT_SKIN)
	prefs.home_vehicle = "monster-car-2"
	prefs.vehicle_skins[Roster.Manta.ELECTRIC] = "caoba_nautica"
	prefs.vehicle_skins[Roster.Manta.NITRO] = "caoba_nautica"
	prefs.airship_skin = "cromo-carbono-azul"
	check("new profiles start the blimp on its wheels", prefs.airship_start_choice == "runway")
	prefs.airship_start_choice = "airborne"
	check("an RC vehicle selection saves", Preferences.save_to(PREFS, prefs) == OK)
	var loaded := Preferences.load_from(PREFS)
	check("only electric Manta accepts the saved wood finish",
		loaded.vehicle_skins.get(Roster.Manta.ELECTRIC) == "caoba_nautica" and not loaded.vehicle_skins.has(Roster.Manta.NITRO))
	check("an RC vehicle selection and blimp skin load back", loaded.home_vehicle == "monster-car-2"
		and loaded.airship_skin == "cromo-carbono-azul" and loaded.aircraft == prefs.aircraft)
	check("the saved blimp start is independent of the aircraft start", loaded.airship_start_choice == "airborne"
		and loaded.start_choice == prefs.start_choice and loaded.rotorcraft_start_choice == prefs.rotorcraft_start_choice)
	for boat: String in boats:
		loaded.home_vehicle = boat
		check(boat + " selection survives reload", Preferences.save_to(PREFS, loaded) == OK
			and Preferences.load_from(PREFS).home_vehicle == boat)
	loaded.home_vehicle = "neve-360"
	loaded.vehicle_skins["neve-360"] = "glacier"
	check("the tracked vehicle and finish save", Preferences.save_to(PREFS, loaded) == OK)
	var tracked := Preferences.load_from(PREFS)
	check("Névé reloads with Glacier", tracked.home_vehicle == "neve-360" and tracked.vehicle_skins.get("neve-360") == "glacier")
	loaded.home_vehicle = Catalog.DEFAULT_ID # an aircraft id is never an RC vehicle selection
	loaded.airship_skin = "missing"
	check("invalid values still save", Preferences.save_to(PREFS, loaded) == OK)
	var sanitized := Preferences.load_from(PREFS)
	check("invalid values fall back to the aircraft and the default skin", str(sanitized.home_vehicle).is_empty()
		and sanitized.airship_skin == AirshipCatalog.DEFAULT_SKIN)
	# RC car stock paints: one per car in [vehicle_skins]; stale or foreign entries are dropped, never fatal.
	var car_paint := str(Roster.skin_choices("monster-car-2")[1].id)
	sanitized.paint_favorites = {"openrc-fpv5-x1": "apex_solar", Roster.Glider.ID: "classic_red"}
	sanitized.vehicle_skins = {"monster-car-2": car_paint, "mt8-bisonte": "retired", "rc-blimp-5m": "historico"}
	check("RC car paints save", Preferences.save_to(PREFS, sanitized) == OK)
	var painted := Preferences.load_from(PREFS)
	check("the quad and glider favorites survive reload", painted.paint_favorites == sanitized.paint_favorites)
	check("only the valid RC car paint loads back", painted.vehicle_skins == {"monster-car-2": car_paint}, str(painted.vehicle_skins))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	print("Home vehicle roster: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check_boat_setup() -> void:
	var menu := Home.new()
	menu.set_activity(Roster.Manta.ELECTRIC)
	check("Manta defaults to a 5 Ah pack", menu.boat_energy_button.visible and menu.boat_energy_button.text.ends_with("5000 mAh"))
	menu.boat_energy_button.pressed.emit()
	check("Manta offers the light pack", menu.boat_energy_option() == 1 and menu.boat_energy_button.text.ends_with("3500 mAh"))
	menu.set_activity(Roster.Manta.NITRO)
	check("the nitro tank starts full", menu.boat_energy_option() == 0 and menu.boat_energy_button.text.ends_with("300 mL"))
	menu.start_button.pressed.emit()
	for ml in [150, 75, 300, 150]:
		menu.boat_energy_button.pressed.emit()
		check("tank choice %d mL" % ml, menu.boat_energy_button.text.ends_with("%d mL" % ml) and menu.boat_waves)
	menu.set_activity(Roster.BOAT_ID)
	check("Sprint has a fixed pack", not menu.boat_energy_button.visible and menu.boat_energy_option() == 0)
	menu.set_activity(Roster.Manta.ELECTRIC)
	check("pack and lake survive model changes", menu.boat_energy_option() == 1 and menu.boat_waves)
	menu.boat_energy_button.pressed.emit()
	check("pack wraps independently of fuel", menu.boat_energy_option() == 0 and menu.boat_energy[Roster.Manta.NITRO] == 1)
	menu.set_activity("heron-110-g30")
	check("floatplane has its own calm launch without erasing the boat setting", menu.boat_waves
		and menu.start_button.disabled and menu.start_button.text.ends_with("Calm")
		and not menu.boat_energy_button.visible and Home.hangar_family(menu.activity_id) == "airplane")
	menu.set_aircraft(Catalog.DEFAULT_ID)
	check("airplane has no boat controls", not menu.boat_energy_button.visible)
	menu.free()


func _check_manta_paints() -> void:
	var id := Roster.Manta.ELECTRIC
	var previous := SkinQuality.mode
	var factory := VehiclePreview.build(id)
	var painted := VehiclePreview.build(id, "caoba_nautica")
	check("both electric Mantas build", not painted.is_empty() and not factory.is_empty())
	if painted.is_empty() or factory.is_empty():
		if not painted.is_empty(): painted.root.free()
		if not factory.is_empty(): factory.root.free()
		return
	var hull := painted.root.find_child("hull", true, false) as MeshInstance3D
	var plain := factory.root.find_child("hull", true, false) as MeshInstance3D
	check("Manta finishes share geometry", hull.mesh == plain.mesh and Roster.skin_choices(id).size() == 4)
	for skin: String in ["caoba_nautica", "arrecife", "pulso_boreal"]:
		for tier: String in ["high", "low", "medium", "high"]:
			SkinQuality.mode = tier
			var result := VehiclePaint.apply(painted.root, id, skin)
			var paths := VehiclePaint.resource_paths(id, skin)
			var ok: bool = result.ok and result.fallbacks.is_empty() and paths.size() == 1
			var template := load(paths[0]) if ok else null
			var lacquer := 0
			for part: MeshInstance3D in painted.root.find_children("*", "MeshInstance3D", true, false):
				for slot in part.mesh.get_surface_count():
					var source := part.mesh.surface_get_material(slot)
					var active := part.get_active_material(slot)
					var enamel := str(part.name) in ["hull", "lower_unit"] and source.resource_name.left(2) in ["01", "02", "03", "04", "05"]
					ok = ok and (active != source) == enamel
					if part == hull:
						ok = ok and plain.get_active_material(slot) == source
						if enamel:
							var coat := active as ShaderMaterial
							lacquer += 1
							ok = ok and coat != null and coat.get_shader_parameter("part") == int(source.resource_name.left(2))
							ok = ok and coat.get_shader_parameter("fine_detail") == (tier != "low")
							if skin == "arrecife":
								ok = ok and template is ShaderMaterial and coat.shader == template.shader
								ok = ok and coat.get_shader_parameter("illustration") is Texture2D
							else:
								ok = ok and coat.shader == template
			check("isolated Manta paint and untouched hardware " + skin + " " + tier, ok and lacquer == 5)
		var restored := VehiclePaint.apply(painted.root, id)
		check("restore factory after " + skin, restored.ok and painted.root.get_meta("vehicle_paint") == ""
			and range(hull.mesh.get_surface_count()).all(func(i: int) -> bool:
				return hull.get_active_material(i) == plain.get_active_material(i)))
	SkinQuality.mode = previous
	painted.root.free()
	factory.root.free()


func _check_heron_paint(id: String, skin: String) -> void:
	var saved := SkinQuality.mode
	var factory := VehiclePreview.build(id)
	var painted := VehiclePreview.build(id, skin)
	check(id + " builds Factory and " + skin, not factory.is_empty() and not painted.is_empty())
	if not factory.is_empty() and not painted.is_empty():
		var wing := painted.root.get_node("wing_right") as MeshInstance3D
		var other := factory.root.get_node("wing_right") as MeshInstance3D
		check(id + " Home installs " + skin, painted.root.get_meta("vehicle_paint") == skin
				and wing.mesh == other.mesh and wing.get_active_material(0) != other.get_active_material(0))
		var base := "res://assets/vehicle-paints/heron-110/" + skin
		var film := load(base + ".png") as Texture2D
		var metal: Texture2D = load(base + "_metallic.png") if skin == "silver_wake_51" else null
		for tier in ["high", "low", "medium", "high"]:
			SkinQuality.mode = tier
			var paths := VehiclePaint.resource_paths(id, skin)
			var result := VehiclePaint.apply(painted.root, id, skin)
			var valid: bool = result.ok and result.quality == tier and film != null and film.resource_path in paths
			if skin == "silver_wake_51":
				valid = valid and metal != null and metal.has_mipmaps() and metal.resource_path in paths and paths.size() == 2
			else:
				valid = valid and paths.size() == 1
			for part: MeshInstance3D in painted.root.find_children("*", "MeshInstance3D", true, false):
				for slot in part.mesh.get_surface_count():
					var original := part.mesh.surface_get_material(slot)
					var active := part.get_active_material(slot) as StandardMaterial3D
					if original.resource_name in ["Ivory", "DeepTeal", "RescueOrange"]:
						valid = valid and active != original and active.albedo_texture == film and active.metallic_texture == metal \
								and active.albedo_texture.has_mipmaps() and active.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
					elif original.resource_name in ["SmokeBlue", "Aluminium"]:
						valid = valid and active == original
			check(id + " " + skin + " " + tier + " film preserves glass and fittings", valid)
		check(id + " factory restores original materials", VehiclePaint.apply(painted.root, id).ok
				and wing.get_active_material(0) == other.get_active_material(0)
				and VehiclePaint.resource_paths(id, "").is_empty())
	if not painted.is_empty(): painted.root.free()
	if not factory.is_empty(): factory.root.free()
	SkinQuality.mode = saved


func _check_glider_paints() -> void:
	var id := Roster.Glider.ID
	var saved := SkinQuality.mode
	for tier: String in ["high", "low", "medium", "high"]:
		SkinQuality.mode = tier
		var solar := VehiclePreview.build(id, "")
		var red := VehiclePreview.build(id, "classic_red")
		check("both trainer skins build on " + tier, not solar.is_empty() and not red.is_empty())
		if not solar.is_empty() and not red.is_empty():
			var wing := red.root.find_child("Outer_left", true, false) as MeshInstance3D
			var other := solar.root.find_child("Outer_left", true, false) as MeshInstance3D
			var film := wing.get_active_material(0) as StandardMaterial3D
			var original := other.get_active_material(0) as StandardMaterial3D
			check("red replaces Solar without tinting another instance", not film.vertex_color_use_as_albedo
				and original.vertex_color_use_as_albedo and original.albedo_texture == null
				and wing.mesh.surface_get_material(0).vertex_color_use_as_albedo)
			check("correct red atlas on " + tier, film.albedo_texture != null
				and film.albedo_texture.get_width() == (2048 if tier == "high" else 1024))
			check("film relief follows " + tier, film.normal_enabled == (tier != "low")
				and (film.roughness_texture != null) == (tier != "low")
				and film.normal_texture == original.normal_texture and film.clearcoat_enabled)
			var bounds := HomeBounds.of(red.root)
			check("light halos don't change the trainer's framing or ground contact",
				absf(bounds.size.x - 1.8) < 0.01 and absf(bounds.position.y + 0.085) < 0.001, str(bounds))
			_check_trainer_repaints(red.root, wing, tier)
			check("the second trainer stays on the factory finish",
				other.get_active_material(0) == original and original.albedo_texture == null)
		if not solar.is_empty(): solar.root.free()
		if not red.is_empty(): red.root.free()
	SkinQuality.mode = saved


func _check_trainer_repaints(root_node: Node3D, wing: MeshInstance3D, tier: String) -> void:
	var id := Roster.Glider.ID
	var blade := root_node.find_child("aileron_left", true, false) as MeshInstance3D
	var glass := root_node.find_child("Cockpit", true, false) as MeshInstance3D
	for paint: String in ["red_squadron", "violet_fracture", "golden_tide", "monarch", "alpenglow", ""]:
		var context := paint + "/" + tier
		check("Home repaints " + context, VehiclePaint.repaint_parked(root_node, id, paint)
			and root_node.get_meta("vehicle_paint") == paint and not root_node.has_meta("vehicle_paint_fallbacks"))
		var material := wing.get_active_material(0) as StandardMaterial3D
		var aileron := blade.get_active_material(0) as StandardMaterial3D
		var canopy := glass.get_active_material(0) as StandardMaterial3D
		check("moving blade matches wing and canopy stays smoked " + context,
			aileron.albedo_texture == material.albedo_texture and canopy.albedo_texture == null
			and canopy.vertex_color_use_as_albedo and canopy.clearcoat_enabled)
		check("only bare alloy keeps a metal mask " + context,
			(material.metallic_texture != null) == (paint == "red_squadron"))
		check("surface maps follow quality " + context, material.normal_enabled == (tier != "low")
			and (material.roughness_texture != null) == (tier != "low"))
		var predicted := VehiclePaint.resource_paths(id, paint)
		for texture: Texture2D in [material.albedo_texture, material.normal_texture,
				material.roughness_texture, material.metallic_texture]:
			if texture != null:
				check("Home predicts installed map " + context, texture.resource_path in predicted)
				predicted.erase(texture.resource_path)
		check("no stale maps " + context, predicted.is_empty())
		if paint.is_empty():
			check("restore Solar 18", material.vertex_color_use_as_albedo and material.albedo_texture == null)
		else:
			check("atlas resolution " + context, not material.vertex_color_use_as_albedo
				and material.albedo_texture != null and material.albedo_texture.get_width() == (4096 if tier == "high" else 2048))


class HomeBounds:
	static func of(root: Node3D) -> AABB:
		return preload("res://ui/home_presentation.gd").mesh_bounds(root, root)
