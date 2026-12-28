## UI-39: the Home vehicle roster (aircraft, then RC vehicles), the render-only backdrop models of the RC vehicles and
## the additive preferences that remember Home's RC vehicle selection.
extends SceneTree

const Roster := preload("res://app_state/vehicle_roster.gd")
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
	check("then the glider, quad, blimp, cars and speedboat", ids.slice(aircraft.size()) \
		== PackedStringArray(["glider_trainer", "openrc-fpv5-x1", "rc-blimp-5m"] + GroundCatalog.IDS + ["openrc-speedboat-460"]), str(ids))
	check("the boat belongs to a dedicated family", Roster.family(Roster.BOAT_ID) == Roster.BOAT)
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
	for car_id: String in GroundCatalog.IDS + ["openrc-fpv5-x1", Roster.Glider.ID]:
		var paints: Array = Roster.skin_choices(car_id)
		check("%s offers its delivered paint first, then stock paints" % car_id, paints.size() >= 2 and paints[0].id == ""
			and Roster.resolve_skin(car_id, str(paints[1].id)) == str(paints[1].id) and Roster.resolve_skin(car_id, "nope") == "")
	check("an unknown blimp skin flies the default skin", Roster.resolve_skin("rc-blimp-5m", "nope") == AirshipCatalog.DEFAULT_SKIN
		and Roster.resolve_skin("rc-blimp-5m", "historico") == "historico")

	_check_glider_paints()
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
		var presentation := VehiclePreview.prepare(model, bounds)
		if id == Roster.BOAT_ID:
			var corners := {}
			for point: Vector3 in presentation.contacts:
				corners[Vector2(signf(point.x), signf(point.z))] = true
				check("sole meets the lowest plane", absf(point.y - bounds.position.y) < 0.0001)
			check("four distinct foot contacts", corners.size() == 4 and presentation.contacts.size() == 4)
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
	prefs.airship_skin = "cromo-carbono-azul"
	check("new profiles start the blimp on its wheels", prefs.airship_start_choice == "runway")
	prefs.airship_start_choice = "airborne"
	check("an RC vehicle selection saves", Preferences.save_to(PREFS, prefs) == OK)
	var loaded := Preferences.load_from(PREFS)
	check("an RC vehicle selection and blimp skin load back", loaded.home_vehicle == "monster-car-2"
		and loaded.airship_skin == "cromo-carbono-azul" and loaded.aircraft == prefs.aircraft)
	check("the saved blimp start is independent of the aircraft start", loaded.airship_start_choice == "airborne"
		and loaded.start_choice == prefs.start_choice and loaded.rotorcraft_start_choice == prefs.rotorcraft_start_choice)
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
