## LGT-58: when lamps come on. Every sky card and every sun height, with the new and the old natural light.
extends SceneTree

const Dusk := preload("res://render/lighting/dusk.gd")
const World := preload("res://render/world/world.gd")
const AirfieldLighting := preload("res://render/landscape_upgrade/airfield_lighting.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const FieldLights := preload("res://render/world/field_lights.gd")
const SceneryLoader := preload("res://scenery/scenery_loader.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")
const Atmosphere := Dusk.Atmosphere
const GROUPS: Array[String] = ["vehicle", "building", "field"]

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL  %s%s" % [label, "" if detail.is_empty() else " — " + detail])


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_data()
	var natural := Dusk.SkyLight.enabled
	var timetable := _evenings()
	Dusk.SkyLight.enabled = not natural
	Dusk._light = {}
	_check("old and new natural light switch the lamps at the same hours", _evenings() == timetable)
	Dusk.SkyLight.enabled = natural
	_storm_by_day()
	_other_card()
	await _field()
	Atmosphere.configure_appearance(SkyConfig.for_preset("classic"))
	print("dusk: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _data() -> void:
	var loaded := Dusk.parse(FileAccess.get_file_as_string(LampTable.PATH))
	_check("the lamp groups load", loaded.errors.is_empty() and loaded.groups.keys() == GROUPS, str(loaded.errors))
	var bad := '{"format": "%s", "groups": {"a": {"starts_below": {"value": 10, "unit": "lx", "kind": "estimated", "source": "x"}, "full_below": {"value": %s, "unit": "%s", "kind": "estimated", "source": "x"}}}}'
	_check("a valid group", Dusk.parse(bad % [LampTable.FORMAT, "5.0", "lx"]).groups.a == Vector2(10, 5))
	_check("fully on before it starts is refused", Dusk.parse(bad % [LampTable.FORMAT, "20.0", "lx"]).groups.is_empty())
	_check("another unit is refused", Dusk.parse(bad % [LampTable.FORMAT, "5.0", "cd"]).groups.is_empty())


## Each group comes on once as the sun goes down, and never flickers. Returns when, by card.
func _evenings() -> Dictionary:
	var out := {}
	for id: String in SkyConfig.EXPECTED_PRESET_IDS:
		_check(id + " applies", Atmosphere.configure_appearance(SkyConfig.for_preset(id)))
		var times := []
		for group: String in GROUPS:
			var before := Dusk.share(group, 60.0)
			var start := 60.0
			var falls := 0
			for i in range(1, 7801):
				var sun := 60.0 - 0.01 * i
				var now := Dusk.share(group, sun)
				falls += int(now < before)
				if now > 0.0 and before == 0.0:
					start = sun
				before = now
			_check("%s: the %s lamps never go down again before morning" % [id, group], falls == 0, "%d times" % falls)
			_check("%s: the %s lamps are on at night" % [id, group], before == 1.0)
			times.append(snappedf(start, 0.01))
		_check(id + ": buildings, then vehicles, then the runway", times[1] >= times[0] and times[0] > times[2], str(times))
		out[id] = times
	_check("a clear evening lights an aircraft with the sun at 6 degrees", absf(out.classic[0] - 6.0) < 0.1, str(out.classic))
	_check("no light, no answer", Dusk.share("vehicle", NAN) == 0.0)
	return out


func _storm_by_day() -> void:
	for id: String in SkyConfig.EXPECTED_PRESET_IDS:
		Atmosphere.configure_appearance(SkyConfig.for_preset(id))
		var storm := id == "electrical_storm"
		for sun: float in [30.0, 45.0, 70.0]:
			_check("%s at %d degrees" % [id, sun], Dusk.share("vehicle", sun) == float(storm)
				and Dusk.share("building", sun) == float(storm) and Dusk.share("field", sun) == 0.0)
		_check(id + " on the fixed Day", World.aircraft_lights_on({}) == float(storm))


## A menu asks about a sky that is not in use.
func _other_card() -> void:
	Atmosphere.configure_appearance(SkyConfig.for_preset("fair_cumulus"))
	var used := [Atmosphere._appearance, Atmosphere._deck_arrays, Atmosphere._deck_through, Atmosphere._appearance_enabled]
	_check("a draft storm would light the aircraft", Atmosphere.under_card(SkyConfig.for_preset("electrical_storm"), World.aircraft_lights_on) == 1.0)
	_check("the sky in use stays", is_same(used[0], Atmosphere._appearance) and is_same(used[1], Atmosphere._deck_arrays)
		and used[2] == Atmosphere._deck_through and used[3] == Atmosphere._appearance_enabled and World.aircraft_lights_on() == 0.0)


## The clubhouse is lit in a storm by day while the runway stays dark, and the club's switch always wins.
func _field() -> void:
	ShaderClock.register()
	var field: Dictionary = FieldLoader.load_from().field
	var helper: AirfieldLighting = AirfieldLighting.build(field, FieldLights.load_from().lights,
		SceneryLoader.load_from(SceneryLoader.DEFAULT_PATH, field).scenery)
	root.add_child(helper)
	var environment := Atmosphere.environment()
	helper.bind_environment(environment)
	_check("day: everything dark", not helper._omnis[0].visible and float(helper.get_meta("night_factor")) == 0.0)
	Atmosphere.configure_appearance(SkyConfig.for_preset("electrical_storm"))
	helper._update_from_environment()
	var veranda := helper._omnis[0]
	_check("a storm arrives: the clubhouse lights up at once", veranda.visible and veranda.light_energy > 0.0)
	_check("a storm by day leaves the runway dark", float(helper.get_meta("night_factor")) == 0.0)
	helper.set_activation("off")
	_check("the switch turns the clubhouse off in a storm", not veranda.visible)
	helper.set_activation("on")
	_check("the switch turns the runway on by day", float(helper.get_meta("night_factor")) == 1.0 and veranda.visible)
	helper.set_activation("auto")
	Atmosphere.configure_appearance(SkyConfig.for_preset("classic"))
	helper._update_from_environment()
	_check("the storm passes: dark again", not veranda.visible)
	helper.free()
	_check("a sky without a sun counts as asked", Dusk.sun_elevation_in(null, 45.0) == 45.0)
	_check("the fixed Day's sun is read from its sky", absf(Dusk.sun_elevation_in(environment, 0.0) - 45.0) < 1.0,
		str(Dusk.sun_elevation_in(environment, 0.0)))
	await process_frame
