extends SceneTree

const Pits := preload("res://scenery/club_pits.gd")
const Setup := preload("res://scenery/collision_setup.gd")
const Fields := preload("res://data/field_loader.gd")
const Loader := preload("res://scenery/scenery_loader.gd")
const Population := preload("res://scenery/population.gd")
const Scenery := preload("res://scenery/scenery.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const SourceBudget := preload("res://tests/scene_source_budget.gd")
const Collision := preload("res://sim/scenery_collision.gd")
const RigidBody := preload("res://physics/rigid_body.gd")
const LIMITS := {"lightweight": 40000, "standard": 220000, "detailed": 500000}

var failures := 0
var triangle_counts := {}


func check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		print("FAIL ", label)


func _initialize() -> void:
	var field: Dictionary = Fields.load_from().field
	var source: Dictionary = Loader.load_from(Loader.DEFAULT_PATH, field).scenery
	var catalog := _check_roster()
	if catalog.is_empty():
		quit(1)
		return
	var layout := Pits.selection(true, "clearance")
	_check_shelter_tiers(field, Pits.apply(source, layout))
	var identities := {}
	for cargo: String in ["blimp", "fuselage"]:
		layout.cargo = cargo
		var physical := Setup.build(field, {}, layout)
		check(physical.ok and physical.world.get("club_pits") == layout, "recorded installation")
		if not physical.ok: continue
		identities[cargo] = physical.world.identity
		_check_contacts(physical.world, cargo)
		_check_geometry(Pits.apply(source, layout), catalog, cargo)

	var disabled := Pits.selection(false)
	var off := Setup.build(field, {}, disabled)
	check(off.ok and off.world.proxies.all(func(p: Dictionary) -> bool:
		return p.kind not in ["pit_equipment", "parked_aircraft"]), "Off clears matching contacts")
	check(Pits.apply(source, disabled).groups.all(func(g: Dictionary) -> bool:
		return g.type not in ["fleet", "pit_equipment"]), "Off skips both mesh owners")
	if off.ok and identities.size() == 2:
		var legacy: Dictionary = Setup.build(field, {}, {}).world
		check(not legacy.has("club_pits") and legacy.identity != off.world.identity, "legacy fleet still reconstructs")
		check(off.world.identity not in identities.values() and identities.blimp != identities.fuselage,
			"Off and both cart loads have distinct physical inventories")
		# Replay an installed layout after a different field was selected. Round-trip the same wire types as the log.
		var recorded: Dictionary = JSON.parse_string(JSON.stringify(layout))
		var restored := Setup.build(field, {}, recorded)
		check(restored.ok and restored.world.identity == identities[layout.cargo], "rebuild from recorded selection")
		var restored_off := Setup.build(field, {}, disabled)
		check(restored_off.ok and restored_off.world.identity == off.world.identity, "rebuild from recorded Off")
	for invalid: Variant in [[], {"version": 99}, {"version": 1, "enabled": "yes"},
			{"version": 1, "enabled": false, "cargo": "blimp"}, layout.merged({"paint": "bogus"}, true),
			layout.merged({"cargo": "bogus"}, true), layout.merged({"aircraft": "bogus"}, true),
			layout.merged({"extra": true})]:
		check(not Setup.build(field, {}, invalid).ok, "reject malformed layout " + str(invalid))
	print("Club pits: %d failures" % failures)
	quit(int(failures > 0))


func _check_shelter_tiers(field: Dictionary, scenery: Dictionary) -> void:
	ShaderClock.register()
	var previous := 0
	var medium_bias := 0.0
	for tier: String in LIMITS:
		var root := Scenery.build(field, scenery, {quality = "balanced", theme = "", parked_detail = tier})
		var counts := SourceBudget.counts(root)
		var triangles: int = counts.pit_shelters
		check(triangles > previous and triangles <= SourceBudget.ALLOWANCES.pit_shelters,
			"both furnished shelters grow within budget in " + tier)
		print("Both furnished shelters ", tier, " ", triangles, " triangles")
		previous = triangles
		var crew := root.get_node("Population")
		var keys := {}
		var workers := 0
		var bias := 0.0
		for batch: MultiMeshInstance3D in crew.get_children():
			var placements: Array = batch.get_meta("placements")
			if batch.get_meta("source_asset") == "working" and placements[0].zone == "pits":
				var key: String = batch.get_meta("asset_key")
				check(not keys.has(key), "unique working crew shadow key " + key)
				keys[key] = true
				workers += placements.size()
				bias = batch.lod_bias
		check(workers == (0 if tier == "lightweight" else 3), "tier selects shelter crew rendering " + tier)
		if tier == "standard": medium_bias = bias
		if tier == "detailed": check(bias > medium_bias and medium_bias > 0, "High retains finer crew LOD")
		root.free()


func _check_roster() -> Array[String]:
	var seen := {}
	var cargoes := {}
	for seed_number in 256:
		var chosen := Pits.selection(true, str(seed_number))
		if not Pits.valid(chosen) or not chosen.get("enabled", false):
			check(false, "catalog and complete parked installation required")
			return []
		check(chosen == Pits.selection(true, str(seed_number)), "stable resolved draw")
		seen[chosen.aircraft] = true
		cargoes[chosen.cargo] = true
	var catalog: Array[String] = []
	for item: Dictionary in Pits.Catalog.player_entries():
		if Pits.Catalog.is_rotorcraft(item.id): continue
		catalog.append(item.id)
		check(seen.has(item.id), "waiting bay includes " + str(item.id))
		var info := Pits.Models.info(item.id)
		check(info.has("size") and not info.get("collision_parts", []).is_empty(), "contact metadata " + str(item.id))
		if not info.has("size"): continue
		var dimensions: Array = info.size
		# A circle of this radius clears both neighboring pilot stations, the barrier opening
		# and the occupied 6 x 6 m helicopter pad at every parked heading.
		check(0.5 * sqrt(float(dimensions[0]) ** 2 + float(dimensions[2]) ** 2) < 2.5,
			"admitted ready footprint " + str(item.id))
	check(cargoes.size() == 2, "both cargoes selected")
	return catalog


func _check_contacts(world: Dictionary, cargo: String) -> void:
	var ids := {}
	for proxy: Dictionary in world.proxies: ids[proxy.id] = true
	for item: Dictionary in Pits.Equipment.placements(cargo):
		for part: Dictionary in Pits.Equipment.parts(item.kind):
			check(ids.has("pit:%s:%s" % [item.id, part.part]), "installed " + str(part.part))
	# Cross the load at its midpoint, then pass between the casters below the tray.
	var cart_hit := _sweep(world, -17.42, 42.8, 0.65)
	var part := "envelope_2" if cargo == "blimp" else "fuselage_2"
	check(cart_hit != null and cart_hit.obstacle_id == "pit:transport_cart:" + part
		and cart_hit.response_class == "light_airframe_impulse", "strike " + cargo)
	check(_sweep(world, -17.42, 42.8, 0.20) == null, "clear air below " + cargo + " trolley")
	# Cross a blade 62 cm from the rotor mast and then pass below it outside the canopy.
	var blade := _sweep(world, -19.90, 42.88, 1.333)
	check(blade != null and blade.obstacle_id == "pit:helicopter_bench:main_blades", "strike stopped rotor")
	check(_sweep(world, -19.90, 42.88, 1.25) == null, "clear air below exposed rotor")


func _sweep(world: Dictionary, north: float, east: float, height: float) -> Collision.Event:
	var previous := RigidBody.make_state(PackedFloat64Array([north + 0.35, east, -height]),
		PackedFloat64Array([-4.0, 0.0, 0.0]), PackedFloat64Array([1.0, 0.0, 0.0, 0.0]),
		PackedFloat64Array([0.0, 0.0, 0.0]))
	var current := previous.duplicate()
	current[RigidBody.POS] -= 0.70
	return Collision.first_hit(previous, current, PackedFloat64Array([0.0, 0.0, 0.0]), world,
		1, 2.0, PackedFloat64Array([1.0, 1.2, 1.4, 0.0, 0.0, 0.0]))


func _check_geometry(scenario: Dictionary, catalog: Array[String], cargo: String) -> void:
	var previous_worst := 0
	for tier: String in LIMITS:
		var fixed := 0
		var bays := 0
		for group: Dictionary in scenario.groups:
			if group.id == "pilot-wait":
				bays += group.placements.size()
			elif group.type == "fleet":
				for pl: Dictionary in group.placements:
					fixed += _aircraft_triangles(pl.aircraft, pl.configuration, tier, pl.get("paint", ""))
			elif group.type == "pit_equipment":
				for item: Dictionary in group.placements:
					var mesh := Pits.Equipment.mesh(item.kind, tier)
					check(mesh != null, "equipment mesh " + str(item.kind))
					if mesh != null: fixed += Population.triangles(mesh)
		check(bays == 1, "one waiting bay")
		var worst := 0
		var most_expensive := ""
		for id in catalog:
			for paint: String in Pits.Models.paints(id):
				var total := fixed + _aircraft_triangles(id, "assembled", tier, paint)
				check(total <= int(LIMITS[tier]), "%s %s / %s / %s exceeds near budget" % [cargo, id, paint, tier])
				if total > worst:
					worst = total
					most_expensive = id + " " + paint
		check(worst > previous_worst, "richer exterior inventory " + tier)
		previous_worst = worst
		print("Fleet ", cargo, " ", tier, " max near triangles ", worst, " (", most_expensive.strip_edges(), ")")


func _aircraft_triangles(id: String, configuration: String, tier: String, paint: String) -> int:
	var key := "%s/%s/%s/%s" % [id, configuration, tier, paint]
	if not triangle_counts.has(key):
		var mesh := Pits.Models.mesh(id, configuration, tier, paint)
		check(mesh != null and mesh.get_surface_count() >= 1, "loaded exterior " + key)
		if tier != "detailed" and mesh != null:
			check(mesh.get_surface_count() == 1, "single-surface exterior " + key)
		triangle_counts[key] = Population.triangles(mesh) if mesh != null else 0
		if id == Pits.Catalog.DEFAULT_ID and configuration == "assembled" and paint == "" and tier == "standard" and mesh != null:
			var material := mesh.surface_get_material(0) as ShaderMaterial
			var print_texture := material.get_shader_parameter("wing_print") as Texture2D if material != null else null
			check(print_texture != null and print_texture.get_width() == 512 and print_texture.get_height() == 112,
				"Medium carries the printed factory wing inside its single surface")
		if id == "gp-extra-300s-60" and paint.is_empty() and mesh != null:
			# The source skin is a procedural shader. A failed bake previously made its
			# wings white while the conventional wheel and cockpit materials survived.
			var red := 0
			var blue := 0
			for color: Color in mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
				if color.r > 0.7 and color.b < 0.3 and color.g < 0.3: red += 1
				if color.b > 0.5 and color.r < 0.25 and color.g < 0.4: blue += 1
			check(red > 100 and blue > 5, "source paint on both faces of the Extra wing " + tier)
		if id == "sebart-avanti-s-a200-p100rx" and mesh != null:
			check(absf(mesh.get_aabb().position.y) <= 0.01, "Avanti wheel contact " + tier)
	return triangle_counts[key]
