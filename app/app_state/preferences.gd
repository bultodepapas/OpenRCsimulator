# Player preferences (MENU-PLAN §8, UI-01d): a small versioned user://settings.cfg, read and written only by the
# interactive route. Automation (any `--` argument) never reads or writes it. Calibration stays in its own file.
# Every value is validated by type and range: ConfigFile returns whatever type the file holds, not the default's.
extends RefCounted

const PreferencesFile := preload("res://app_state/preferences_file.gd")

const BadSettingsBackup := preload("res://app_state/bad_settings_backup.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const VehicleRoster := preload("res://app_state/vehicle_roster.gd")
const AirshipCatalog := preload("res://vehicles/airship/airship_catalog.gd")
const Landscapes := preload("res://landscapes/catalog.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const Conditions := preload("res://render/world/conditions.gd")
const WeatherPresets := preload("res://environment/weather_presets.gd")
const WeatherSettings := preload("res://physics/wind_config.gd")
const TimeOfDay := preload("res://environment/time_of_day_config.gd")
const OverlaySettings := preload("res://render/overlays/overlay_settings.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const FailureConfig := preload("res://failures/config.gd")
const OutOfTrim := preload("res://sim/out_of_trim.gd")
const MoonConfig := preload("res://environment/moon_config.gd")
const CompanionConfig := preload("res://ai/companions/config.gd")
const ModelManifest := preload("res://aircraft/model_manifest.gd")
const FireworkChoice := preload("res://app_state/firework_choice.gd")
const SmokeChoice := preload("res://app_state/smoke_choice.gd")

const NIGHT_FIELD_LIGHTING_CHOICES: Array[String] = ["club", "airfield", "off"]
const NIGHT_FIELD_ACTIVATION_CHOICES: Array[String] = ["auto", "on", "off"]
const NIGHT_DEFAULTS := {"field_lighting": "club", "campfire": false, "field_activation": "auto"}
## FUEL-07: the start fills Home offers for finite-fuel aircraft (fractions of the tank).
const FUEL_FILLS := [1.0, 0.75, 0.5, 0.25]

const DEFAULT_PATH := "user://settings.cfg"
const SCHEMA := PreferencesFile.CURRENT_SCHEMA
const LIGHTING_SCHEMA := 4
const LEGACY_SCHEMA := 1
## Interface languages: code -> name in that language (never translated). English is the default and the source
## language of every text; others come from res://i18n/<code>.po. The order is the order the Home button cycles.
const Languages := preload("res://i18n/languages.gd")
const LANGUAGES := Languages.NAMES
## aircraft: the catalog ID Home offers to fly (UI-05); an ID that is no longer in the catalog falls back to the default.
const DEFAULTS := {
	language = "en",
	first_flight_hint_seen = false,
	first_flight_hints = {},
	# UI-16: Home may ask GitHub once a day whether a newer release is published ([updates] check in the file).
	check_updates = true,
	# DT-UPD-04a: additive [updates] channel: "stable", "preview" or "" (follow the running build). An older build
	# rewrites the file without it, which only returns the choice to "".
	update_channel = "",
	aircraft = Catalog.DEFAULT_ID,
	# UI-39: additive [flight] keys. Home's selected RC vehicle (a VehicleRoster activity id; "" = the aircraft above)
	# and the RC blimp's skin. Older builds ignore them; `aircraft` always stays an aircraft.
	home_vehicle = "",
	airship_skin = AirshipCatalog.DEFAULT_SKIN,
	airship_start_choice = "runway",
	landscape = Landscapes.DEFAULT_ID,
	start_choice = "runway",
	# UI-32: additive [flight] keys, no schema change. Rotorcraft keep their own start ("runway" is the pad), so
	# browsing between classes never rewrites the airplane start; Home's battery/fuel choices persist after Fly.
	rotorcraft_start_choice = "runway",
	battery_mode = "pack",
	fuel_fill = 1.0,
	# The FW Home preset remains an additive schema-1 field; selecting astronomical lighting clears it to "day".
	time_of_day = "evening",
	weather_config = WeatherPresets.NORMAL,
	latency_marker = false,
	# A separate, visual-only selection. Its default preserves the original fixed daylight image.
	lighting_config = TimeOfDay.DEFAULTS,
	lighting_invalid = false,
	# HUD-06: flight overlays ([hud] in the file). An additive section: older builds ignore it, no schema change.
	hud = OverlaySettings.DEFAULTS,
	# FW-71: compact presentation choices, kept outside flight physics and the existing weather schema.
	night_field_lighting = "club",
	night_campfire = false,
	night_field_activation = "auto",
	# FW-78: the concrete appearance is independent of the Home startup choice.
	sky_config = SkyConfig.DEFAULTS,
	random_sky_on_start = true,
	# EM-09: optional injected failures are off until the player opts in.
	failure_config = {"probability_percent": 0, "include_catastrophic": false, "notify": true},
	# D6-TRIM-01: natural out-of-trim airframes are off until the player opts in ([trim_practice] section, additive).
	out_of_trim_config = {"enabled": false, "intensity_percent": 50, "mode": "first_flight"},
	# FW-MOON-12: visual-only moon choices ([moon] config). An additive section like [hud]: no schema change.
	moon_config = MoonConfig.DEFAULTS,
	# AI companions are an additive section. Keep the existing schema so newer files remain protected by `writable`.
	companion_config = CompanionConfig.DEFAULTS,
	# F4U-16: the paint scheme chosen per catalog aircraft ([liveries] section). Additive: no schema change. Home
	# resolves an ID the aircraft no longer offers to its default paint.
	liveries = {},
	# Stock paint per car or quad ([vehicle_skins] section, render/vehicle_paint.gd). Additive: no schema change. The
	# delivered paint keeps no entry; an ID the vehicle no longer offers is dropped on load.
	vehicle_skins = {},
	# SM-27: the show smoke added per airplane on Home ([smoke] section, smoke_choice.gd). Additive: no schema change.
	smoke = {},
	glider_tow = "",
	fireworks = {},
	firework_skins = {},
	# An absent key allows a random paint. An empty value pins factory paint.
	paint_favorites = {},
}


## Returns the preferences: the DEFAULTS keys plus `writable` (false for a newer file or an unreadable file that
## could not be preserved) and `note` (what happened to an unusable file, "" when all is well).
static func load_from(path: String, starting_home := false) -> Dictionary:
	var lock_error := PreferencesFile._acquire(path)
	# Only at startup, allow a short concurrent publication to finish. Never reclaim a lock.
	if starting_home and lock_error == ERR_BUSY:
		for delay: int in [2, 4, 8]:
			OS.delay_msec(delay)
			lock_error = PreferencesFile._acquire(path)
			if lock_error != ERR_BUSY:
				break
	if lock_error != OK:
		var unavailable := DEFAULTS.duplicate(true)
		unavailable.writable = false
		unavailable.check_updates = false
		unavailable.note = "Settings are unavailable. Saved settings were kept."
		if lock_error == ERR_BUSY:
			unavailable.note = "Settings are locked. Close all OpenRC instances and restart to reload your profile."
			if starting_home:
				unavailable.note += " If the lock persists after a crash, close all instances again. " \
					+ "Keep the settings and backup. Remove only the abandoned pid file and its empty lock directory at " \
					+ ProjectSettings.globalize_path(path + PreferencesFile.LOCK_SUFFIX)
		return unavailable
	var loaded := _load_locked(path)
	loaded._revision = PreferencesFile.revision_locked(path)
	# A protected or unreadable profile is not a first launch. Manual checks remain available.
	if not loaded.writable:
		loaded.check_updates = false
	if starting_home:
		_resolve_home_sky(path, loaded)
	PreferencesFile._release(path)
	return loaded


## Remember the opening sky separately so starting Home never commits unrelated preferences.
static func _resolve_home_sky(path: String, prefs: Dictionary) -> void:
	var history_path := path + ".last-sky"
	var previous := FileAccess.get_file_as_string(history_path) if FileAccess.file_exists(history_path) else ""
	if prefs.random_sky_on_start:
		var choices := SkyConfig.EXPECTED_PRESET_IDS.duplicate()
		choices.erase(previous)
		var rng := RandomNumberGenerator.new()
		var selected := SkyConfig.for_preset(choices[rng.randi_range(0, choices.size() - 1)], prefs.sky_config)
		if not selected.is_empty():
			prefs.sky_config = selected
	if prefs.writable and previous != prefs.sky_config.preset:
		var history := FileAccess.open(history_path, FileAccess.WRITE)
		if history != null:
			history.store_string(prefs.sky_config.preset)


static func _load_locked(path: String) -> Dictionary:
	var prefs := DEFAULTS.duplicate(true)
	prefs.failure_config = FailureConfig.defaults()
	prefs.out_of_trim_config = OutOfTrim.defaults()
	prefs.writable = true
	prefs.note = ""
	if PreferencesFile._recover_locked(path) != OK:
		prefs.writable = false
		prefs.note = "incomplete settings transaction could not be recovered; previous settings were retained"
	if not FileAccess.file_exists(path):
		return prefs
	var cfg := ConfigFile.new()
	var schema: Variant = cfg.get_value("meta", "schema", -1) if cfg.load(path) == OK else -1
	if typeof(schema) != TYPE_INT or schema < 1:
		prefs.check_updates = false
		if not prefs.writable:
			return prefs
		var preserved := BadSettingsBackup.preserve(path)
		var backup: String = preserved.backup
		var err: int = preserved.error
		if err != OK:
			prefs.writable = false
		prefs.note = "settings file unreadable: %s" % ("kept as " + backup.get_file() if err == OK else "could not keep a copy (error %d); original will not be overwritten" % err)
		return prefs
	if schema > SCHEMA:
		prefs.writable = false
		prefs.note = "settings from a newer version (schema %d): read where valid, never overwritten" % schema
	var language: Variant = cfg.get_value("ui", "language", DEFAULTS.language)
	if typeof(language) == TYPE_STRING and LANGUAGES.has(language):
		prefs.language = language
	var hint_seen: Variant = cfg.get_value("ui", "first_flight_hint_seen", DEFAULTS.first_flight_hint_seen)
	if typeof(hint_seen) == TYPE_BOOL:
		prefs.first_flight_hint_seen = hint_seen
	var seen: Variant = cfg.get_value("ui", "first_flight_hints", {})
	if seen is Dictionary:
		for family: String in ["airplane", "rotorcraft"]:
			for source: String in ["keyboard", "gamepad", "radio"]:
				var key := family + "/" + source
				if typeof(seen.get(key)) == TYPE_BOOL:
					prefs.first_flight_hints[key] = seen[key]
	# The old card only appeared for keyboard flight. Preserve its dismissal for both families.
	if prefs.first_flight_hint_seen and prefs.first_flight_hints.is_empty():
		prefs.first_flight_hints = {"airplane/keyboard": true, "rotorcraft/keyboard": true}
	# Touch controls are independent of the on-screen radio widget's display mode.
	var touch_mode: Variant = cfg.get_value("input", "touch_stick_mode", 0)
	if touch_mode is int and touch_mode in [1, 2]:
		prefs.touch_stick_mode = touch_mode
	var check_updates: Variant = cfg.get_value("updates", "check", DEFAULTS.check_updates)
	prefs.check_updates = typeof(check_updates) == TYPE_BOOL and check_updates
	var update_channel: Variant = cfg.get_value("updates", "channel", DEFAULTS.update_channel)
	if typeof(update_channel) == TYPE_STRING and update_channel in ["", "stable", "preview"]:
		prefs.update_channel = update_channel
	var aircraft: Variant = cfg.get_value("flight", "aircraft", DEFAULTS.aircraft)
	if typeof(aircraft) == TYPE_STRING and Catalog.has(aircraft):
		prefs.aircraft = Catalog.canonical_id(aircraft)
	var home_vehicle: Variant = cfg.get_value("flight", "home_vehicle", DEFAULTS.home_vehicle)
	if typeof(home_vehicle) == TYPE_STRING and VehicleRoster.is_activity(home_vehicle):
		prefs.home_vehicle = home_vehicle
	var airship_skin: Variant = cfg.get_value("flight", "airship_skin", DEFAULTS.airship_skin)
	if typeof(airship_skin) == TYPE_STRING and AirshipCatalog.contains(airship_skin):
		prefs.airship_skin = airship_skin
	var airship_start: Variant = cfg.get_value("flight", "airship_start_choice", DEFAULTS.airship_start_choice)
	if typeof(airship_start) == TYPE_STRING and airship_start in ["runway", "airborne"]:
		prefs.airship_start_choice = airship_start
	var landscape: Variant = cfg.get_value("flight", "landscape", DEFAULTS.landscape)
	if typeof(landscape) == TYPE_STRING and landscape in Landscapes.ids():
		prefs.landscape = landscape
	var start_choice: Variant = cfg.get_value("flight", "start_choice", DEFAULTS.start_choice)
	# Missing or invalid choices use the product default; explicit airborne choices remain valid.
	# X8-07: an airplane without landing gear starts by hand where others start on the runway.
	# The catalog caches both ground-start answers from one load of the stock data.
	var runway: bool = Catalog.runway_supported(prefs.aircraft) or Catalog.is_rotorcraft(prefs.aircraft)
	var hand_launch: bool = Catalog.hand_launch_supported(prefs.aircraft)
	prefs.start_choice = "runway" if runway else FlightSession.START_HAND_LAUNCH if hand_launch else "airborne"
	if typeof(start_choice) == TYPE_STRING:
		if start_choice == "airborne" or (start_choice == "runway" and runway) \
				or (start_choice == FlightSession.START_HAND_LAUNCH and hand_launch) \
				or (start_choice == FlightSession.START_HALF_POWER and FlightSession.half_power_start_supported(prefs.aircraft)):
			prefs.start_choice = start_choice
	var rotorcraft_start: Variant = cfg.get_value("flight", "rotorcraft_start_choice", DEFAULTS.rotorcraft_start_choice)
	if typeof(rotorcraft_start) == TYPE_STRING and rotorcraft_start in ["runway", "airborne"]:
		prefs.rotorcraft_start_choice = rotorcraft_start
	var battery_mode: Variant = cfg.get_value("flight", "battery_mode", DEFAULTS.battery_mode)
	if typeof(battery_mode) == TYPE_STRING and battery_mode in Catalog.BATTERY_MODES:
		prefs.battery_mode = battery_mode
	var fuel_fill: Variant = cfg.get_value("flight", "fuel_fill", DEFAULTS.fuel_fill)
	if typeof(fuel_fill) == TYPE_FLOAT and fuel_fill in FUEL_FILLS:
		prefs.fuel_fill = fuel_fill
	var latency_marker: Variant = cfg.get_value("flight", "latency_marker", DEFAULTS.latency_marker)
	if typeof(latency_marker) == TYPE_BOOL:
		prefs.latency_marker = latency_marker
	var time_of_day: Variant = cfg.get_value("flight", "time_of_day", DEFAULTS.time_of_day)
	if typeof(time_of_day) == TYPE_STRING and Conditions.HOME_CHOICES.has(time_of_day):
		prefs.time_of_day = time_of_day
	if schema == PreferencesFile.WEATHER_EXACT_SCHEMA:
		var exact := PreferencesFile.read_weather_witness(cfg)
		if exact.ok:
			prefs.weather_config = exact.config.duplicate(true)
		else:
			prefs.writable = false
			prefs.note = _append_note(prefs.note, "invalid exact weather; saved settings were retained")
	else:
		var weather: Variant = cfg.get_value("flight", "weather_config", DEFAULTS.weather_config)
		var checked_weather := WeatherSettings.validate(weather)
		if checked_weather.ok:
			prefs.weather_config = checked_weather.config.duplicate(true)
	if cfg.has_section("hud"):
		var hud := {}
		for key: String in ["preset", "visible", "units", "stick_mode", "radio_model", "radio_page", "positions", "layout_locked", "widget_size", "widget_opacity", "widget_compact", "session_stats_scope"] + OverlaySettings.WARNING_DEFAULTS.keys():
			if cfg.has_section_key("hud", key):
				hud[key] = cfg.get_value("hud", key)
		prefs.hud = OverlaySettings.validate(hud)
	if cfg.has_section_key("flight", "lighting_config"):
		var lighting: Variant = cfg.get_value("flight", "lighting_config", null)
		var checked_lighting: Dictionary = TimeOfDay.validate(lighting)
		if checked_lighting.get("ok", false):
			prefs.lighting_config = checked_lighting.config.duplicate(true)
		else:
			prefs.lighting_invalid = true
			prefs.time_of_day = "day" # invalid explicit lighting always recovers to the documented legacy daylight
			prefs.note = _append_note(prefs.note, "invalid time-of-day settings; using legacy daylight")
	var raw_failure_config: Variant = cfg.get_value("failures", "config", FailureConfig.defaults())
	var checked_failure_config: Dictionary = FailureConfig.validate(raw_failure_config)
	if checked_failure_config.get("ok", false):
		prefs.failure_config = checked_failure_config.config.duplicate(true)
	else:
		prefs.note = _append_note(prefs.note, "invalid failure settings; using defaults")
	if cfg.has_section_key("trim_practice", "config"):
		var checked_trim: Dictionary = OutOfTrim.validate(cfg.get_value("trim_practice", "config"))
		if checked_trim.ok:
			prefs.out_of_trim_config = checked_trim.config.duplicate(true)
		else:
			prefs.note = _append_note(prefs.note, "invalid trim practice settings; using defaults")
	var night_field_lighting: Variant = cfg.get_value("night", "field_lighting", DEFAULTS.night_field_lighting)
	if cfg.has_section_key("sky", "config"):
		var checked_sky: Dictionary = SkyConfig.validate(cfg.get_value("sky", "config"))
		# Older versions also wrote the stock classic config on unrelated saves.
		prefs.random_sky_on_start = false
		if checked_sky.ok:
			prefs.sky_config = checked_sky.config
			var random_start: Variant = cfg.get_value("sky", "random_on_start", checked_sky.config == SkyConfig.DEFAULTS)
			prefs.random_sky_on_start = typeof(random_start) == TYPE_BOOL and random_start
		else:
			prefs.note = _append_note(prefs.note, "invalid sky settings; using classic clouds")
	if typeof(night_field_lighting) == TYPE_STRING and NIGHT_FIELD_LIGHTING_CHOICES.has(night_field_lighting):
		prefs.night_field_lighting = night_field_lighting
	var night_campfire: Variant = cfg.get_value("night", "campfire", DEFAULTS.night_campfire)
	if typeof(night_campfire) == TYPE_BOOL:
		prefs.night_campfire = night_campfire
	var night_field_activation: Variant = cfg.get_value("night", "field_activation", DEFAULTS.night_field_activation)
	if typeof(night_field_activation) == TYPE_STRING and NIGHT_FIELD_ACTIVATION_CHOICES.has(night_field_activation):
		prefs.night_field_activation = night_field_activation
	if cfg.has_section_key("moon", "config"):
		var checked_moon: Dictionary = MoonConfig.validate(cfg.get_value("moon", "config"))
		if checked_moon.ok:
			prefs.moon_config = checked_moon.config
		else:
			prefs.note = _append_note(prefs.note, "invalid moon settings; using the real moon")
	var checked_companions: Dictionary = CompanionConfig.validate(
		cfg.get_value("companions", "config", DEFAULTS.companion_config)
	)
	if checked_companions.get("ok", false):
		prefs.companion_config = checked_companions.config.duplicate(true)
	else:
		prefs.note = _append_note(prefs.note, "invalid companion settings; using defaults")
	if cfg.has_section("liveries"):
		for aircraft_id: String in cfg.get_section_keys("liveries"):
			var livery: Variant = cfg.get_value("liveries", aircraft_id)
			if Catalog.has(aircraft_id) and ModelManifest.is_livery_id(livery):
				var canonical: String = Catalog.canonical_id(aircraft_id)
				# An explicit valid current-key preference takes precedence over an old alias.
				if aircraft_id != canonical and cfg.has_section_key("liveries", canonical) \
						and ModelManifest.is_livery_id(cfg.get_value("liveries", canonical)):
					# Keep a conflicting old value as compatibility data for later saves.
					if cfg.get_value("liveries", canonical) != livery:
						prefs.liveries[aircraft_id] = livery
					continue
				prefs.liveries[canonical] = livery
	if cfg.has_section("vehicle_skins"):
		for vehicle_id: String in cfg.get_section_keys("vehicle_skins"):
			var skin: Variant = cfg.get_value("vehicle_skins", vehicle_id)
			if _valid_vehicle_skin(vehicle_id, skin):
				prefs.vehicle_skins[vehicle_id] = skin
	if cfg.has_section("fireworks"):
		for aircraft_id: String in cfg.get_section_keys("fireworks"):
			var choice: Variant = cfg.get_value("fireworks", aircraft_id)
			if FireworkChoice.valid(aircraft_id, choice):
				prefs.fireworks[aircraft_id] = choice
	if cfg.has_section("firework_skins"):
		for aircraft_id: String in cfg.get_section_keys("firework_skins"):
			var skin: Variant = cfg.get_value("firework_skins", aircraft_id)
			if FireworkChoice.valid_skin(aircraft_id, skin):
				prefs.firework_skins[aircraft_id] = skin
	var tow: Variant = cfg.get_value("glider", "aerotow", "")
	if tow is String and tow in ["calm", "breeze"]:
		prefs.glider_tow = tow
	if cfg.has_section("smoke"):
		for aircraft_id: String in cfg.get_section_keys("smoke"):
			var smoke: Variant = cfg.get_value("smoke", aircraft_id)
			if Catalog.has(aircraft_id) and SmokeChoice.valid(smoke):
				prefs.smoke[Catalog.canonical_id(aircraft_id)] = smoke
	if cfg.has_section("paint_favorites"):
		for vehicle: String in cfg.get_section_keys("paint_favorites"):
			var paint: Variant = cfg.get_value("paint_favorites", vehicle)
			if _valid_paint_favorite(vehicle, paint):
				prefs.paint_favorites[vehicle] = paint
	return prefs


static func _valid_paint_favorite(vehicle: Variant, paint: Variant) -> bool:
	if not vehicle is String or not paint is String:
		return false
	if VehicleRoster.is_activity(vehicle):
		return (VehicleRoster.uses_stock_paints(vehicle) and VehicleRoster.resolve_skin(vehicle, paint) == paint) \
			or (VehicleRoster.family(vehicle) == VehicleRoster.AIRSHIP and AirshipCatalog.contains(paint))
	return Catalog.is_player_selectable(vehicle) and (paint.is_empty() or ModelManifest.is_livery_id(paint))


## A non-default stock paint that the vehicle still offers.
static func _valid_vehicle_skin(vehicle_id: Variant, skin: Variant) -> bool:
	return typeof(vehicle_id) == TYPE_STRING and typeof(skin) == TYPE_STRING and not str(skin).is_empty() \
		and VehicleRoster.uses_stock_paints(vehicle_id) and VehicleRoster.resolve_skin(vehicle_id, skin) == skin


## Resolve only the stock Home selection. Keep the technical ID until explicit selection/Fly persists.
static func resolve_player_selection(prefs: Dictionary) -> String:
	var id := str(prefs.get("aircraft", DEFAULTS.aircraft))
	if not Catalog.is_player_selectable(id):
		if Catalog.has(id) and not prefs.has("_retained_aircraft"):
			prefs._retained_aircraft = id
		id = Catalog.DEFAULT_ID
		prefs.aircraft = id
	return Catalog.canonical_id(id)


static func retained_aircraft(prefs: Dictionary) -> String:
	return str(prefs.get("_retained_aircraft", ""))


static func save_to(path: String, prefs: Dictionary, commit_aircraft := false) -> Error:
	if not prefs.get("writable", true):
		return ERR_FILE_NO_PERMISSION
	if typeof(prefs.get("latency_marker", DEFAULTS.latency_marker)) != TYPE_BOOL:
		return ERR_INVALID_DATA
	if prefs.has("touch_stick_mode") and (typeof(prefs.touch_stick_mode) != TYPE_INT or prefs.touch_stick_mode not in [1, 2]):
		return ERR_INVALID_DATA
	if not prefs.get("rotorcraft_start_choice", DEFAULTS.rotorcraft_start_choice) in ["runway", "airborne"] \
			or not prefs.get("airship_start_choice", DEFAULTS.airship_start_choice) in ["runway", "airborne"] \
			or not prefs.get("battery_mode", DEFAULTS.battery_mode) in Catalog.BATTERY_MODES \
			or not float(prefs.get("fuel_fill", DEFAULTS.fuel_fill)) in FUEL_FILLS:
		return ERR_INVALID_DATA
	var checked_weather := WeatherSettings.validate(prefs.get("weather_config", DEFAULTS.weather_config))
	if not checked_weather.ok:
		return ERR_INVALID_DATA
	var checked_lighting: Dictionary = TimeOfDay.validate(prefs.get("lighting_config", DEFAULTS.lighting_config))
	if not checked_lighting.get("ok", false):
		return ERR_INVALID_DATA
	var checked_night: Dictionary = validate_night_options({
		"field_lighting": prefs.get("night_field_lighting", DEFAULTS.night_field_lighting),
		"campfire": prefs.get("night_campfire", DEFAULTS.night_campfire),
		"field_activation": prefs.get("night_field_activation", DEFAULTS.night_field_activation),
	})
	if not checked_night.ok:
		return ERR_INVALID_DATA
	var time_of_day: Variant = prefs.get("time_of_day", DEFAULTS.time_of_day)
	var checked_sky: Dictionary = SkyConfig.validate(prefs.get("sky_config", SkyConfig.DEFAULTS))
	if not checked_sky.ok or typeof(prefs.get("random_sky_on_start", DEFAULTS.random_sky_on_start)) != TYPE_BOOL:
		return ERR_INVALID_DATA
	var checked_failures: Dictionary = FailureConfig.validate(
		prefs.get("failure_config", FailureConfig.defaults())
	)
	if not checked_failures.get("ok", false):
		return ERR_INVALID_DATA
	var checked_trim: Dictionary = OutOfTrim.validate(prefs.get("out_of_trim_config", OutOfTrim.defaults()))
	if not checked_trim.ok:
		return ERR_INVALID_DATA
	if typeof(time_of_day) != TYPE_STRING or not Conditions.HOME_CHOICES.has(time_of_day):
		return ERR_INVALID_DATA
	var checked_moon: Dictionary = MoonConfig.validate(prefs.get("moon_config", MoonConfig.DEFAULTS))
	if not checked_moon.ok:
		return ERR_INVALID_DATA
	var checked_companions: Dictionary = CompanionConfig.validate(
		prefs.get("companion_config", DEFAULTS.companion_config)
	)
	if not checked_companions.get("ok", false):
		return ERR_INVALID_DATA
	var liveries: Variant = prefs.get("liveries", DEFAULTS.liveries)
	if not liveries is Dictionary:
		return ERR_INVALID_DATA
	for aircraft_id: Variant in liveries:
		if typeof(aircraft_id) != TYPE_STRING or not Catalog.has(aircraft_id) or not ModelManifest.is_livery_id(liveries[aircraft_id]):
			return ERR_INVALID_DATA
	var cfg := ConfigFile.new()
	var weather_schema: int = 5 if checked_weather.config.format == WeatherSettings.COLUMN_FORMAT else (3 if checked_weather.config.format == WeatherSettings.ATMOSPHERE_FORMAT \
		else (2 if checked_weather.config.format == WeatherSettings.TURBULENCE_FORMAT else LEGACY_SCHEMA))
	if checked_weather.config.format == WeatherSettings.SPATIAL_FORMAT:
		weather_schema = 6
	var exact_weather := PreferencesFile.weather_requires_witness(checked_weather.config)
	if exact_weather:
		weather_schema = PreferencesFile.WEATHER_EXACT_SCHEMA
	var schema: int = maxi(LIGHTING_SCHEMA, weather_schema) if checked_lighting.config != TimeOfDay.defaults() else weather_schema
	cfg.set_value("meta", "schema", schema)
	cfg.set_value("ui", "language", prefs.language)
	cfg.set_value("ui", "first_flight_hint_seen", prefs.get("first_flight_hint_seen", false))
	cfg.set_value("ui", "first_flight_hints", prefs.get("first_flight_hints", {}))
	if prefs.has("touch_stick_mode"):
		cfg.set_value("input", "touch_stick_mode", prefs.touch_stick_mode)
	cfg.set_value("updates", "check", prefs.get("check_updates", DEFAULTS.check_updates))
	var update_channel := str(prefs.get("update_channel", DEFAULTS.update_channel))
	cfg.set_value("updates", "channel", update_channel if update_channel in ["stable", "preview"] else "")
	cfg.set_value("flight", "aircraft", prefs.get("aircraft", DEFAULTS.aircraft) if commit_aircraft \
		else prefs.get("_retained_aircraft", prefs.get("aircraft", DEFAULTS.aircraft)))
	var home_vehicle := str(prefs.get("home_vehicle", DEFAULTS.home_vehicle))
	cfg.set_value("flight", "home_vehicle", home_vehicle if VehicleRoster.is_activity(home_vehicle) else "")
	var airship_skin := str(prefs.get("airship_skin", DEFAULTS.airship_skin))
	cfg.set_value("flight", "airship_skin", airship_skin if AirshipCatalog.contains(airship_skin) else DEFAULTS.airship_skin)
	cfg.set_value("flight", "landscape", prefs.get("landscape", DEFAULTS.landscape))
	cfg.set_value("flight", "start_choice", prefs.get("start_choice", DEFAULTS.start_choice))
	cfg.set_value("flight", "rotorcraft_start_choice", prefs.get("rotorcraft_start_choice", DEFAULTS.rotorcraft_start_choice))
	cfg.set_value("flight", "airship_start_choice", prefs.get("airship_start_choice", DEFAULTS.airship_start_choice))
	cfg.set_value("flight", "battery_mode", prefs.get("battery_mode", DEFAULTS.battery_mode))
	cfg.set_value("flight", "fuel_fill", float(prefs.get("fuel_fill", DEFAULTS.fuel_fill)))
	cfg.set_value("flight", "time_of_day", time_of_day)
	cfg.set_value("flight", "latency_marker", prefs.get("latency_marker", DEFAULTS.latency_marker))
	if exact_weather:
		var witness_error := PreferencesFile.set_weather_witness(cfg, checked_weather.config)
		if witness_error != OK:
			return witness_error
	else:
		cfg.set_value("flight", "weather_config", checked_weather.config.duplicate(true))
	if checked_lighting.config != TimeOfDay.defaults():
		cfg.set_value("flight", "lighting_config", checked_lighting.config.duplicate(true))
	cfg.set_value("night", "field_lighting", checked_night.options.field_lighting)
	cfg.set_value("night", "campfire", checked_night.options.campfire)
	cfg.set_value("night", "field_activation", checked_night.options.field_activation)
	cfg.set_value("sky", "config", checked_sky.config)
	cfg.set_value("sky", "random_on_start", prefs.get("random_sky_on_start", DEFAULTS.random_sky_on_start))
	cfg.set_value("failures", "config", checked_failures.config.duplicate(true))
	cfg.set_value("trim_practice", "config", checked_trim.config.duplicate(true))
	cfg.set_value("moon", "config", checked_moon.config)
	cfg.set_value("companions", "config", checked_companions.config.duplicate(true))
	var hud: Dictionary = OverlaySettings.validate(prefs.get("hud", DEFAULTS.hud))
	cfg.set_value("hud", "preset", hud.preset)
	cfg.set_value("hud", "visible", hud.visible)
	cfg.set_value("hud", "units", hud.units)
	cfg.set_value("hud", "stick_mode", hud.stick_mode)
	cfg.set_value("hud", "radio_model", hud.radio_model)
	if hud.has("radio_page"):
		cfg.set_value("hud", "radio_page", hud.radio_page)
	if hud.has("positions"):
		cfg.set_value("hud", "positions", hud.positions)
	if hud.has("layout_locked"):
		cfg.set_value("hud", "layout_locked", hud.layout_locked)
	if hud.has("widget_size"):
		cfg.set_value("hud", "widget_size", hud.widget_size)
	if hud.has("widget_opacity"):
		cfg.set_value("hud", "widget_opacity", hud.widget_opacity)
	if hud.has("widget_compact"):
		cfg.set_value("hud", "widget_compact", hud.widget_compact)
	if hud.has("session_stats_scope"):
		cfg.set_value("hud", "session_stats_scope", hud.session_stats_scope)
	for key: String in OverlaySettings.WARNING_DEFAULTS:
		if hud.has(key):
			cfg.set_value("hud", key, hud[key])
	var aircraft_ids: Array = liveries.keys()
	aircraft_ids.sort()
	for aircraft_id: String in aircraft_ids:
		cfg.set_value("liveries", aircraft_id, liveries[aircraft_id])
	var vehicle_skins: Variant = prefs.get("vehicle_skins", {})
	if vehicle_skins is Dictionary:
		var vehicle_ids: Array = vehicle_skins.keys()
		vehicle_ids.sort()
		for vehicle_id: Variant in vehicle_ids:
			if _valid_vehicle_skin(vehicle_id, vehicle_skins[vehicle_id]):
				cfg.set_value("vehicle_skins", vehicle_id, vehicle_skins[vehicle_id])
	var fireworks: Variant = prefs.get("fireworks", {})
	if fireworks is Dictionary:
		for aircraft_id: Variant in fireworks:
			if FireworkChoice.valid(aircraft_id, fireworks[aircraft_id]):
				cfg.set_value("fireworks", aircraft_id, fireworks[aircraft_id])
	var firework_skins: Variant = prefs.get("firework_skins", {})
	if firework_skins is Dictionary:
		for aircraft_id: Variant in firework_skins:
			if FireworkChoice.valid_skin(aircraft_id, firework_skins[aircraft_id]):
				cfg.set_value("firework_skins", aircraft_id, firework_skins[aircraft_id])
	var tow: Variant = prefs.get("glider_tow", "")
	if tow is String and tow in ["calm", "breeze"]:
		cfg.set_value("glider", "aerotow", tow)
	var smokes: Variant = prefs.get("smoke", {})
	if smokes is Dictionary:
		var smoke_ids: Array = smokes.keys()
		smoke_ids.sort()
		for aircraft_id: Variant in smoke_ids:
			if aircraft_id is String and Catalog.has(aircraft_id) and SmokeChoice.valid(smokes[aircraft_id]):
				cfg.set_value("smoke", aircraft_id, smokes[aircraft_id])
	var favorites: Variant = prefs.get("paint_favorites", {})
	if not favorites is Dictionary:
		return ERR_INVALID_DATA
	for vehicle: Variant in favorites:
		if not _valid_paint_favorite(vehicle, favorites[vehicle]):
			return ERR_INVALID_DATA
		cfg.set_value("paint_favorites", vehicle, favorites[vehicle])
	var error := PreferencesFile.save(path, cfg, Callable(), prefs)
	if error == OK and commit_aircraft:
		prefs.erase("_retained_aircraft")
	return error


## Night options are visual-only. Two-key values are accepted for older callers and migrate to automatic activation.
static func validate_night_options(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not raw.has_all(["field_lighting", "campfire"]) \
			or raw.size() != 2 and raw.size() != 3 \
			or raw.size() == 3 and not raw.has("field_activation"):
		return {ok = false, options = {}, errors = PackedStringArray(["night options must contain field_lighting, campfire and optional field_activation"])}
	if typeof(raw.field_lighting) != TYPE_STRING or not NIGHT_FIELD_LIGHTING_CHOICES.has(raw.field_lighting):
		return {ok = false, options = {}, errors = PackedStringArray(["field_lighting must be club, airfield or off"])}
	if typeof(raw.campfire) != TYPE_BOOL:
		return {ok = false, options = {}, errors = PackedStringArray(["campfire must be a boolean"])}
	var field_activation: Variant = raw.get("field_activation", "auto")
	if typeof(field_activation) != TYPE_STRING or not NIGHT_FIELD_ACTIVATION_CHOICES.has(field_activation):
		return {ok = false, options = {}, errors = PackedStringArray(["field_activation must be auto, on or off"])}
	return {ok = true, options = {"field_lighting": raw.field_lighting, "campfire": raw.campfire,
		"field_activation": field_activation}, errors = PackedStringArray()}


## The direct route always starts from product defaults and never consults saved preferences.
static func night_options_from_args(args: Dictionary) -> Dictionary:
	var options: Dictionary = NIGHT_DEFAULTS.duplicate(true)
	if args.has("field-lighting"):
		var field_lighting: Variant = args.get("field-lighting")
		if typeof(field_lighting) != TYPE_STRING or not NIGHT_FIELD_LIGHTING_CHOICES.has(field_lighting):
			return {ok = false, options = {}, errors = PackedStringArray(["--field-lighting must be club, airfield or off"])}
		options.field_lighting = field_lighting
	if args.has("campfire"):
		var campfire: Variant = args.get("campfire")
		if typeof(campfire) != TYPE_STRING or campfire not in ["on", "off"]:
			return {ok = false, options = {}, errors = PackedStringArray(["--campfire must be on or off"])}
		options.campfire = campfire == "on"
	if args.has("field-activation"):
		var field_activation: Variant = args.get("field-activation")
		if typeof(field_activation) != TYPE_STRING or not NIGHT_FIELD_ACTIVATION_CHOICES.has(field_activation):
			return {ok = false, options = {}, errors = PackedStringArray(["--field-activation must be auto, on or off"])}
		options.field_activation = field_activation
	return validate_night_options(options)


static func _append_note(existing: String, addition: String) -> String:
	return addition if existing.is_empty() else existing + "; " + addition
