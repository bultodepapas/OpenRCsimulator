extends SceneTree

const Pits := preload("res://scenery/club_pits.gd")
const Setup := preload("res://scenery/collision_setup.gd")
const Fields := preload("res://data/field_loader.gd")
const Loader := preload("res://scenery/scenery_loader.gd")
const Population := preload("res://scenery/population.gd")
var failures := 0

func check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		print("FAIL ", label)

func _initialize() -> void:
	var field: Dictionary = Fields.load_from().field
	var source: Dictionary = Loader.load_from(Loader.DEFAULT_PATH, field).scenery
	var seen := {}
	var cargoes := {}
	for seed_number in 256:
		var chosen := Pits.selection(true, str(seed_number))
		check(Pits.valid(chosen) and chosen == Pits.selection(true, str(seed_number)), "stable resolved draw")
		seen[chosen.aircraft] = true
		cargoes[chosen.cargo] = true
	for item: Dictionary in Pits.Catalog.player_entries():
		if Pits.Catalog.is_rotorcraft(item.id): continue
		check(seen.has(item.id), "waiting bay includes " + str(item.id))
		var info := Pits.Models.info(item.id)
		check(info.has("size"), "contact metadata " + str(item.id))
		if not info.has("size"): continue
		var dimensions: Array = info.size
		# A circle of this radius clears both neighboring pilot stations, the barrier opening
		# and the occupied 6 x 6 m helicopter pad at every parked heading.
		check(0.5 * sqrt(float(dimensions[0]) ** 2 + float(dimensions[2]) ** 2) < 2.5,
			"admitted ready footprint " + str(item.id))
	check(cargoes.size() == 2, "both cargoes selected")
	var layout := Pits.selection(true, "clearance")
	for cargo: String in ["blimp", "fuselage"]:
		layout.cargo = cargo
		var scenario := Pits.apply(source, layout)
		var physical := Setup.build(field, {}, layout)
		check(physical.ok and physical.world.club_pits == layout, "recorded installation")
		var ids := {}
		for proxy: Dictionary in physical.world.proxies: ids[proxy.id] = true
		for item: Dictionary in Pits.Equipment.placements(cargo):
			for part: Dictionary in Pits.Equipment.parts(item.kind):
				check(ids.has("pit:%s:%s" % [item.id, part.part]), "installed part " + str(part.part))
			for tier: String in ["lightweight", "detailed"]:
				check(Pits.Equipment.mesh(item.kind, tier) != null, "equipment mesh " + str(item.kind))
		for tier: String in ["lightweight", "standard", "detailed"]:
			var triangles := 0
			for item: Dictionary in Pits.Equipment.placements(cargo):
				triangles += Population.triangles(Pits.Equipment.mesh(item.kind, tier))
			for group: Dictionary in scenario.groups:
				if group.type != "fleet": continue
				for pl: Dictionary in group.placements:
					var mesh := Pits.Models.mesh(pl.aircraft, pl.configuration, tier, pl.get("paint", ""))
					check(mesh != null, "parked mesh " + str(pl.aircraft))
					if mesh != null:
						triangles += Population.triangles(mesh)
						if pl.aircraft == "sebart-avanti-s-a200-p100rx":
							check(absf(mesh.get_aabb().position.y) <= 0.01, "Avanti wheel contact " + tier)
			check(triangles <= int({"lightweight": 40000, "standard": 100000, "detailed": 180000}[tier]), "combined near budget " + tier)
			print("Fleet ", cargo, " ", tier, " near triangles ", triangles)
	var disabled := Pits.selection(false)
	var off := Setup.build(field, {}, disabled)
	check(off.ok and off.world.proxies.all(func(p: Dictionary) -> bool:
		return p.kind not in ["pit_equipment", "parked_aircraft"]), "Off clears matching contacts")
	check(Pits.apply(source, disabled).groups.all(func(g: Dictionary) -> bool:
		return g.type not in ["fleet", "pit_equipment"]), "Off skips both mesh owners")
	check(not Setup.build(field, {}, {"version": 99}).ok, "reject corrupt layout")
	check(Setup.build(field, {}, {}).world.identity != off.world.identity, "legacy fleet still reconstructs")
	print("Club pits: %d failures" % failures)
	quit(int(failures > 0))
