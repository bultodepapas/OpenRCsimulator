## VQ-02-SK0. Walk the actual Home providers without reading player archives,
## instantiating the fleet or decoding any of the textures.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const Paints := preload("res://app_state/home_paints.gd")
const Preview := preload("res://ui/home_preview_resources.gd")
const CustomSkin := preload("res://aircraft/custom_skin.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const Airship := preload("res://vehicles/airship/airship_catalog.gd")

var failures := 0
var appearances := 0
var kits := {}
var dependencies := {}


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	var vehicles := Roster.ids()
	for base: String in Catalog.player_ids():
		for variant: String in Catalog.variants(base):
			if variant != base and Catalog.is_player_selectable(variant):
				vehicles.append(variant)
	for tier: String in SkinQuality.TIERS:
		dependencies[tier] = {}
	for vehicle: String in vehicles:
		_inventory(vehicle)
	SkinQuality.mode = SkinQuality.FOLLOW
	print("skin inventory: %d vehicles including variants, %d appearances, %d kits, %d/%d/%d unique Low/Medium/High paint dependencies, %d failed" % [
		vehicles.size(), appearances, kits.size(), dependencies.low.size(), dependencies.medium.size(), dependencies.high.size(), failures])
	quit(1 if failures else 0)


func _inventory(vehicle: String) -> void:
	var cards := Paints.choices_for(vehicle, true)
	var ids := Paints.build_ids(vehicle, cards)
	var family := Preview._paint_family(vehicle)
	var kit := CustomSkin.kit_path(vehicle)
	if not kit.is_empty():
		_check(FileAccess.file_exists(kit), vehicle + " missing kit " + kit)
		kits[kit] = true
	if vehicle == Airship.STOCK_ID:
		_check(ids == PackedStringArray(Airship.SKIN_IDS), "airship order and named default")
	elif not ids.is_empty():
		_check(ids[0].is_empty(), vehicle + " factory choice")
	for card: Dictionary in cards:
		_check(not str(card.label).is_empty() and not CustomSkin.is_custom_id(card.id), vehicle + " invalid stock card")
	if ids.is_empty():
		ids.append("") # Factory-only vehicles can be built without a picker.
	var seen := {}
	for paint: String in ids:
		var name := vehicle + "/" + paint
		_check(not seen.has(paint), name + " duplicate build ID")
		seen[paint] = true
		appearances += 1
		var scene := Preview.path_for(vehicle, paint)
		if not scene.is_empty():
			_check(ResourceLoader.exists(scene), name + " missing scene " + scene)
		if not paint.is_empty() and not VehiclePaint.contains(family, paint):
			_check(not scene.is_empty(), name + " missing delivered livery")
	for tier: String in SkinQuality.TIERS:
		SkinQuality.mode = tier
		_check(Paints.choices_for(vehicle, true) == cards, vehicle + " changed cards at " + tier)
		var common := VehiclePaint.common_resource_paths(family)
		for paint: String in ids:
			var paths := VehiclePaint.resource_paths(family, paint)
			for path: String in common:
				_check(paths.has(path), vehicle + "/" + paint + " speculative path " + path)
			for path: String in paths:
				_check(ResourceLoader.exists(path) or FileAccess.file_exists(path), vehicle + "/" + paint + " missing " + path)
				dependencies[tier][path] = true
