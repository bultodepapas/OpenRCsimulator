## CR-22b: fire, fuel stains and LiPo smoke follow the tagged energy source (docs/research/crash-damage-investigations/
## CR-22b/research.md). Pure outcome matrix, one real Effects instance, and the fleet's data tags.
extends SceneTree

const Effects = preload("res://render/crash/effects.gd")
const Catalog = preload("res://app_state/aircraft_catalog.gd")
const AircraftData = preload("res://physics/aircraft_data.gd")
const RotorcraftData = preload("res://physics/rotorcraft_data.gd")

const AIRCRAFT_DATA_DIR := "res://data/aircraft/"
const CATALOG_AIRPLANE_TAGS := {
	"jensen-das-ugly-stik-60": "glow_fuel",
	"stik-glow-61fx-2t": "glow_fuel",
	"stik-glow-55ax-2t": "glow_fuel",
	"stik-glow-fs64v-4t": "glow_fuel",
	"stik-electric-6s": "lipo",
	"gp-extra-300s-60": "glow_fuel",
	"extra-300-electric": "lipo",
	"impulso-xl": "lipo",
	"big-gasser-123": "gasoline",
	"mega-stick": "gasoline",
	"mega-stick-low-wing": "gasoline",
	"mega-stick-forward-sweep": "gasoline",
	"mega-stick-aft-sweep": "gasoline",
	"mega-stick-glider": "gasoline",
	"mega-stick-biplane": "gasoline",
	"guaro3d-twin-porter": "lipo",
	"p51d-mustang-120": "gasoline",
	"f4u-corsair-250": "gasoline",
	"sebart-avanti-s-a200-p100rx": "kerosene",
	"a10-thunderbolt": "kerosene",
	"turbo-lumber-evolution": "lipo",
	"moonrunner-x99": "lipo",
}
const DATA_ONLY_AIRPLANE_TAGS := {
	"stik_glow_55ax_2t_apc_13x6.json": {"id": "stik-glow-55ax-2t", "tag": "glow_fuel"},
	"stik_glow_fs64v_4t_apc_13x6.json": {"id": "stik-glow-fs64v-4t", "tag": "glow_fuel"},
	"synthetic_stik_electric_4s.json": {"id": "synthetic_stik_electric_4s", "tag": ""},
	"synthetic_stik_electric_4s_battery.json": {"id": "synthetic_stik_electric_4s_battery", "tag": ""},
	"synthetic_stik_electric_6s.json": {"id": "synthetic_stik_electric_6s", "tag": ""},
	"synthetic_stik_electric_6s_battery.json": {"id": "synthetic_stik_electric_6s_battery", "tag": ""},
}
const DATA_ONLY_ROTORCRAFT := {
	"hx700_electric_3d_experimental.json": "hx700-electric-3d-experimental",
}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_matrix()
	await _instance()
	_fleet_tags()
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print(("ok   " if ok else "FAIL ") + label + ("  " + detail if not detail.is_empty() else ""))


func _report(level: int, severity: float, group: String, ruptured: bool) -> Dictionary:
	return {"class": level, "severity": severity, "component_group": group, "tank_ruptured": ruptured}


func _matrix() -> void:
	var jet := Effects.energy_outcome({kerosene = 1.28}, _report(3, 0.6, "fuselage", true), true, true)
	_check("a hot turbine with a ruptured kerosene tank burns", jet.fire_kind == "kerosene" and is_equal_approx(jet.fire_s, 1.28 / Effects.KEROSENE_BURN_KG_S))
	var cold := Effects.energy_outcome({kerosene = 1.28}, _report(4, 1.0, "fuselage", true), false, false)
	_check("cold kerosene only stains", cold.fire_kind.is_empty() and cold.stain)
	var glow := Effects.energy_outcome({glow_fuel = 0.12}, _report(4, 1.0, "fuselage", true), true, false)
	_check("glow fuel never shows a fire, only a wet stain", glow.fire_kind.is_empty() and glow.stain)
	_check("an intact glow tank leaves nothing", not Effects.energy_outcome({glow_fuel = 0.12}, _report(2, 0.1, "wingtip", false), true, false).stain)
	var gas := Effects.energy_outcome({gasoline = 0.37}, _report(4, 0.9, "engine", true), true, false)
	_check("a destroyed gasoline airplane with the engine running burns briefly", gas.fire_kind == "gasoline" and is_equal_approx(gas.fire_s, 0.37 / Effects.GASOLINE_BURN_KG_S), str(gas.fire_s))
	var gas_c3 := Effects.energy_outcome({gasoline = 0.37}, _report(3, 0.6, "engine", true), true, false)
	_check("a structural (not destroyed) gasoline crash only stains", gas_c3.fire_kind.is_empty() and gas_c3.stain)
	_check("a stopped gasoline engine does not ignite", Effects.energy_outcome({gasoline = 0.37}, _report(4, 1.0, "engine", true), false, false).fire_kind.is_empty())
	_check("a wing-tip gasoline crash does not ignite", Effects.energy_outcome({gasoline = 0.37}, _report(4, 1.0, "wingtip", true), true, false).fire_kind.is_empty())
	var light := Effects.energy_outcome({lipo = 0.33}, _report(3, 0.3, "fuselage", false), true, false)
	var hard := Effects.energy_outcome({lipo = 0.33}, _report(3, 0.9, "fuselage", false), true, false)
	_check("a central C3 hit makes a damaged pack vent later", light.vent_delay_s > 0.0 and light.vent_s > 0.0 and not light.flare)
	_check("a harder hit vents sooner", hard.vent_delay_s < light.vent_delay_s, "%.1f < %.1f s" % [hard.vent_delay_s, light.vent_delay_s])
	_check("venting delay stays inside its bounds", hard.vent_delay_s >= Effects.VENT_DELAY_MIN_S and light.vent_delay_s <= Effects.VENT_DELAY_MAX_S)
	_check("only the worst destroyed band flares", Effects.energy_outcome({lipo = 0.33}, _report(4, 0.9, "engine", false), true, false).flare
		and not Effects.energy_outcome({lipo = 0.33}, _report(4, 0.5, "engine", false), true, false).flare)
	_check("a wing-tip hit leaves the pack alone", Effects.energy_outcome({lipo = 0.33}, _report(4, 1.0, "wingtip", false), true, false).vent_delay_s < 0.0)
	_check("a damage-class hit leaves the pack alone", Effects.energy_outcome({lipo = 0.33}, _report(2, 0.2, "fuselage", false), true, false).vent_delay_s < 0.0)
	# CR-22d: a fuel fire starts with a flash sized by Roberts (1981) on the atomised share; glow and LiPo never flash.
	var roberts := func(kg: float) -> float: return minf(0.5 * 5.8 * pow(Effects.FLASH_ATOMISED_FRACTION * kg, 1.0 / 3.0), Effects.FLASH_MAX_RADIUS_M)
	_check("a kerosene fire starts with a flash of the Roberts size", jet.flash and is_equal_approx(jet.flash_radius_m, roberts.call(1.28)), "%.2f m" % jet.flash_radius_m)
	_check("a gasoline fire flashes smaller than the jet's", gas.flash and gas.flash_radius_m < jet.flash_radius_m)
	_check("a flash lasts at least the perceptible minimum", jet.flash_s >= Effects.FLASH_MIN_S)
	_check("glow fuel never flashes", not glow.flash)
	_check("a LiPo flare is not a fuel flash", not Effects.energy_outcome({lipo = 0.33}, _report(4, 0.9, "engine", false), true, false).flash)
	_check("cold kerosene never flashes", not cold.flash)
	var none := Effects.energy_outcome({}, _report(4, 1.0, "fuselage", true), true, true)
	_check("no tagged energy, no fire, stain or smoke", none.fire_kind.is_empty() and not none.stain and none.vent_delay_s < 0.0)


func _instance() -> void:
	var fx := Effects.new()
	root.add_child(fx)
	fx.prepare()
	await process_frame
	_check("particle budget holds with the venting emitter", int(fx.stats().particles) <= 700, str(fx.stats().particles))
	var report := _report(4, 0.9, "fuselage", false)
	fx.start(Vector3.ZERO, Vector3(10, -5, 0), report, 0.0, false, Vector3.ZERO)
	var outcome := Effects.energy_outcome({lipo = 0.33}, report, true, false)
	fx.apply_energy(outcome)
	var delay: float = outcome.vent_delay_s
	_check("no smoke and no flame right after the impact", not fx.vent.emitting and fx.fire_strength() == 0.0)
	_step(fx, delay - 0.5)
	_check("still quiet just before the venting delay", not fx.vent.emitting)
	_step(fx, 1.0)
	_check("the pack vents after the delay", fx.vent.emitting)
	_check("the worst band flares as venting starts", fx.fire_strength() > 0.0 and fx.flame.emitting)
	_step(fx, Effects.FLARE_S + 0.5)
	_check("the flare is short", fx.fire_strength() == 0.0)
	_step(fx, Effects.VENT_DURATION_S)
	_check("venting ends", not fx.vent.emitting)
	fx.start(Vector3.ZERO, Vector3(10, -5, 0), _report(4, 1.0, "fuselage", true), 0.0, false, Vector3.ZERO)
	var marks_before := int(fx.stats().marks)
	fx.apply_energy(Effects.energy_outcome({glow_fuel = 0.12}, _report(4, 1.0, "fuselage", true), true, false))
	var stain: MeshInstance3D = fx.marks[(int(fx.stats().marks) - 1)] if int(fx.stats().marks) > 0 else null
	_check("a glow spill leaves one dark wet stain", int(fx.stats().marks) == marks_before + 1 and stain != null
		and (stain.material_override as StandardMaterial3D).albedo_color.a < 0.6)
	fx.reset()
	var jet_report := _report(4, 1.0, "fuselage", true)
	fx.start(Vector3.ZERO, Vector3(20, -10, 0), jet_report, 1.28, true, Vector3.ZERO)
	var jet_outcome := Effects.energy_outcome({kerosene = 1.28}, jet_report, true, true)
	fx.apply_energy(jet_outcome)
	_check("ignition throws a fireball", fx.fireball.emitting)
	_step(fx, 0.05)
	_check("the flash lights the scene far brighter than the fire", fx.light.light_energy >= 5.0 * Effects.fire_lamp.base, "%.4f" % fx.light.light_energy)
	_step(fx, float(jet_outcome.flash_s) + 0.1)
	_check("the flash is over, the fire burns on", fx.flash_strength() == 0.0 and fx.fire_strength() > 0.0 and fx.light.light_energy > 0.0 and fx.light.light_energy <= 1.36 * Effects.fire_lamp.base, "%.4f" % fx.light.light_energy)
	_night_light(fx, jet_report, jet_outcome)
	_lamp_only_when_seen(fx, jet_report, jet_outcome)
	fx.reset()
	_check("reset clears pending venting", not fx.vent.emitting and fx._vent_start_s == INF and fx.flash_strength() == 0.0)
	fx.free()


## The first lamp on a material compiles a shader, so a fire that nobody can see lighting the ground lights nothing.
func _lamp_only_when_seen(fx: Variant, report: Dictionary, outcome: Dictionary) -> void:
	var previous: float = Effects.Exposure.last
	for row: Array in [[Effects.Exposure.DAY, false, false], [3.0, true, false], [37.0, true, true], [90000.0, true, true]]:
		Effects.Exposure.last = row[0]
		fx.start(Vector3.ZERO, Vector3(20, -10, 0), report, 1.28, true, Vector3.ZERO)
		fx.apply_energy(outcome)
		_step(fx, 0.05)
		_check("the flash lights the field only when it shows, exposure %.1f" % row[0], fx.fireball.emitting and fx.light.visible == row[1])
		_step(fx, 1.0)
		_check("the fire burns and lights the field only when it shows, exposure %.1f" % row[0], fx.flame.emitting and fx.light.visible == row[2])
	Effects.Exposure.last = previous
	fx.reset()


## LGT-03: flame keeps its colour, light stays below its display limit and only matter reflects at a night exposure.
func _night_light(fx: Variant, report: Dictionary, outcome: Dictionary) -> void:
	var previous: float = Effects.Exposure.last
	var shared: Dictionary = {}
	for exposure: float in [0.6, 37.0, 6800.0, 90000.0]:
		Effects.Exposure.last = exposure
		fx.start(Vector3.ZERO, Vector3(20, -10, 0), report, 1.28, true, Vector3.ZERO)
		_check("a new fire starts dark at exposure %.1f" % exposure, fx.light.light_energy == 0.0)
		fx.apply_energy(outcome)
		_step(fx, 0.05)
		var flash: float = fx.light.light_energy * exposure
		_step(fx, 1.0)
		var fire: float = fx.light.light_energy * exposure
		_check("the flash outshines the fire and both stay below their limit at exposure %.1f" % exposure,
			fire > 0.0 and flash > 1.3 * fire and flash <= Effects.flash_lamp.energy(exposure) * exposure * 1.0001 and fire <= 1.36 * Effects.fire_lamp.energy(exposure) * exposure, "%.3f %.3f" % [flash, fire])
	for emitter: CPUParticles3D in [fx.dust, fx.smoke, fx.vent, fx.touch_dust]:
		shared[emitter] = ((emitter.mesh as QuadMesh).material as StandardMaterial3D).shading_mode
	_check("flame, sparks and fireball glow by themselves", [fx.flame, fx.sparks, fx.fireball].all(func(emitter: CPUParticles3D) -> bool:
		return ((emitter.mesh as QuadMesh).material as ShaderMaterial).shader == Effects.FLAME_SHADER))
	_check("dust and smoke reflect the scene light", shared.values().all(func(mode: int) -> bool: return mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL))
	_check("a scorch reflects the scene light", (fx.marks[0].material_override as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL)
	Effects.LightingPolicy.reduced_flashes = true
	fx.start(Vector3.ZERO, Vector3(20, -10, 0), report, 1.28, true, Vector3.ZERO)
	fx.apply_energy(outcome)
	_step(fx, 0.05)
	var first: float = fx.light.light_energy
	_step(fx, 0.5)
	_check("reduced flashes: the ignition does not flash and the fire does not flicker", first > 0.0 and is_equal_approx(first / fx.light.light_energy, 1.0), "%f %f" % [first, fx.light.light_energy])
	Effects.LightingPolicy.reduced_flashes = false
	Effects.Exposure.last = previous
	fx.reset()


func _step(fx: Variant, seconds: float) -> void:
	var steps := int(ceil(seconds / 0.05))
	for i in steps:
		fx.update(0.05, false)


func _fleet_tags() -> void:
	var classified: Dictionary = {}
	var catalog_airplane_ids: Dictionary = {}
	for entry: Dictionary in Catalog.flyable_entries():
		var id := str(entry.get("id", ""))
		var path := str(entry.get("data", ""))
		var vehicle := str(entry.get("vehicle", "airplane"))
		_check("catalog vehicle type is supported: " + id, vehicle in ["airplane", "rotorcraft"])
		_check("catalog vehicle flag agrees with its data class: " + id,
			Catalog.is_rotorcraft(id) == (vehicle == "rotorcraft"))
		_check("catalog data path is unique: " + id, not path.is_empty() and not classified.has(path), path)
		if not path.is_empty() and not classified.has(path):
			classified[path] = {id = id, vehicle = vehicle, source = "catalog"}
		if vehicle == "airplane":
			catalog_airplane_ids[id] = true
	for file: String in DATA_ONLY_AIRPLANE_TAGS:
		var path := AIRCRAFT_DATA_DIR + file
		_check("data-only airplane configuration stays outside the catalog: " + file, not classified.has(path))
		if not classified.has(path):
			var expected: Dictionary = DATA_ONLY_AIRPLANE_TAGS[file]
			classified[path] = {id = str(expected.id), vehicle = "airplane", source = "data-only"}
	for file: String in DATA_ONLY_ROTORCRAFT:
		var path := AIRCRAFT_DATA_DIR + file
		_check("laboratory rotorcraft remains outside the playable catalog: " + file, not classified.has(path))
		if not classified.has(path):
			classified[path] = {id = DATA_ONLY_ROTORCRAFT[file], vehicle = "rotorcraft", source = "data-only"}

	var discovered: Dictionary = {}
	for file: String in DirAccess.get_files_at(AIRCRAFT_DATA_DIR):
		if not file.ends_with(".json"):
			continue
		var path := AIRCRAFT_DATA_DIR + file
		var kind: Dictionary = classified.get(path, {})
		_check("aircraft data file has an explicit energy-test classification: " + file, not kind.is_empty())
		if kind.is_empty():
			continue
		discovered[path] = true
		var id := str(kind.id)
		if kind.vehicle == "rotorcraft":
			_check("rotorcraft remains outside airplane inventory energy tags: " + id,
				not CATALOG_AIRPLANE_TAGS.has(id))
			var rotor_loaded: Dictionary = RotorcraftData.load_file(path)
			_check("%s loads through the rotorcraft schema" % id, rotor_loaded.get("ok", false), str(rotor_loaded.get("errors", [])))
			if rotor_loaded.get("ok", false):
				_check("%s retains its rotorcraft identity without airplane inventory" % id,
					rotor_loaded.get("id", "") == id and rotor_loaded.get("raw", {}).get("vehicle", "") == "rotorcraft"
					and not rotor_loaded.get("raw", {}).has("inventory"))
				if kind.source == "data-only":
					_check("%s retains laboratory-only qualification" % id,
						rotor_loaded.raw.get("release_state", "") == "laboratory_only")
			continue

		var expected_tags := PackedStringArray()
		if kind.source == "catalog":
			var catalog_has_expected := CATALOG_AIRPLANE_TAGS.has(id)
			_check("catalog airplane has an explicit expected energy classification: " + id, catalog_has_expected)
			if catalog_has_expected and not str(CATALOG_AIRPLANE_TAGS[id]).is_empty():
				expected_tags.append(str(CATALOG_AIRPLANE_TAGS[id]))
		else:
			var data_only_has_expected := DATA_ONLY_AIRPLANE_TAGS.has(file)
			_check("data-only airplane has an explicit expected energy classification: " + file, data_only_has_expected)
			if data_only_has_expected and not str(DATA_ONLY_AIRPLANE_TAGS[file].tag).is_empty():
				expected_tags.append(str(DATA_ONLY_AIRPLANE_TAGS[file].tag))
		var airplane_loaded: Dictionary = AircraftData.load_file(path)
		_check("%s loads through the airplane schema" % id, airplane_loaded.get("ok", false), str(airplane_loaded.get("errors", [])))
		if airplane_loaded.get("ok", false):
			_check("%s has the expected airplane data identity" % id, airplane_loaded.model.get("id", "") == id)
		var tags := _inventory_energy_tags(path)
		_check("%s inventory energy tags match its classification" % id,
			tags == expected_tags, "expected %s, found %s" % [str(expected_tags), str(tags)])

	for path: String in classified:
		_check("classified aircraft data path exists: " + path, discovered.has(path))
	for id: String in CATALOG_AIRPLANE_TAGS:
		_check("energy expectations still identify a catalog airplane: " + id, catalog_airplane_ids.has(id))


func _inventory_energy_tags(path: String) -> PackedStringArray:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check("airplane inventory JSON parses: " + path.get_file(), parsed is Dictionary)
	if not parsed is Dictionary:
		return PackedStringArray()
	var inventory: Variant = parsed.get("inventory", null)
	_check("airplane inventory is an array: " + path.get_file(), inventory is Array)
	if not inventory is Array:
		return PackedStringArray()
	var tags := PackedStringArray()
	var valid := true
	var issue := ""
	for item: Variant in inventory:
		if not item is Dictionary:
			valid = false
			issue = "inventory item is not an object"
			continue
		if not item.has("energy_source"):
			continue
		var tag: Variant = item.get("energy_source")
		if not tag is String or not tag in ["glow_fuel", "gasoline", "kerosene", "lipo"]:
			valid = false
			issue = "unrecognized energy tag %s" % str(tag)
		elif tag is String:
			tags.append(tag)
	_check("airplane inventory entries and energy tags are valid: " + path.get_file(), valid, issue)
	return tags
