## FW-78/82: the actual Home and paused-flight routes commit one detached sky selection.
extends SceneTree
const UiDriver := preload("res://tests/ui_driver.gd")
const Preferences := preload("res://app_state/preferences.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const World := preload("res://render/world/world.gd")
const PREFS := "user://test_sky_routes.cfg"
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL " + label)

func _run() -> void:
	var ui: RefCounted = UiDriver.new(self)
	var settings: Dictionary = Preferences.DEFAULTS.duplicate(true)
	settings.time_of_day = "day"
	settings.language = "en"
	settings.check_updates = false
	settings.random_sky_on_start = false
	settings.sky_config = SkyConfig.for_preset("fair_cumulus")
	check("fixture preferences save", Preferences.save_to(PREFS, settings) == OK)
	var app: Node = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await _settle()
	check("Home restores selected sky", app.home.sky_config == settings.sky_config and Atmosphere.appearance_config() == settings.sky_config)
	var before_file: String = FileAccess.get_file_as_string(PREFS)
	app.open_weather()
	app.weather_dialog.sky_controls.select_preset("electrical_storm")
	app.weather_dialog._on_cancel()
	check("Home cancel leaves preferences and presentation untouched", FileAccess.get_file_as_string(PREFS) == before_file \
		and app.home.sky_config == settings.sky_config and Atmosphere.appearance_config() == settings.sky_config)
	app.open_weather()
	app.weather_dialog.sky_controls.random_on_start.button_pressed = true
	app.weather_dialog._on_apply()
	check("Home can restore random skies for the next startup", Preferences.load_from(PREFS).random_sky_on_start)
	await ui.close_app(app)
	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await _settle()
	check("Home presents the startup draw", app.home.sky_config == app.preferences.sky_config
		and app.home.sky_config.preset != settings.sky_config.preset
		and Atmosphere.appearance_config() == app.home.sky_config)
	app.open_weather()
	var controls: VBoxContainer = app.weather_dialog.sky_controls
	check("the startup choice is accessible in the sky editor", controls.random_on_start.button_pressed
		and controls.focus_controls().has(controls.random_on_start))
	controls.select_preset("clear")
	app.weather_dialog._on_apply()
	await _settle()
	check("Home apply persists and renders clear", Preferences.load_from(PREFS).sky_config.preset == "clear" \
		and not Preferences.load_from(PREFS).random_sky_on_start
		and app.home.sky_config.preset == "clear" and Atmosphere.appearance_config().preset == "clear")
	check("Home sky apply preserves time and weather", app.preferences.lighting_config == settings.lighting_config \
		and app.preferences.weather_config == settings.weather_config and app.preferences.time_of_day == "day")
	app.start_flight()
	app.open_pause()
	var flight: Node = app.flight
	check("flight starts with selected clear sky", flight.sky_config.preset == "clear" and flight.startup_error.is_empty())
	var physical: PackedByteArray = var_to_bytes(flight.session.checkpoint())
	var lighting: Dictionary = flight.lighting_config.duplicate(true)
	app.open_time_of_day()
	app.time_of_day_dialog.sky_controls.select_preset("electrical_storm")
	app.time_of_day_dialog.sky_controls.random_on_start.button_pressed = true
	if not await _apply_paused_sky(ui, app, "electrical_storm"):
		await _finish(ui, app, flight)
		return
	var thunder: Node = flight._storm_fx.get_node_or_null("StormAudio")
	if thunder == null:
		check("electrical storm creates its thunder player", false)
		await _finish(ui, app, flight)
		return
	var soundscape: Node = flight._soundscape_audio.soundscape
	var thunder_routed: bool = thunder._players.size() == thunder.MAX_VOICES
	for player: AudioStreamPlayer3D in thunder._players:
		thunder_routed = thunder_routed and player.bus == soundscape.environment_bus()
	check("production storm routes every thunder voice through its flight mix", thunder_routed
		and AudioServer.get_bus_send(AudioServer.get_bus_index(soundscape.environment_bus())) == soundscape.output_bus())
	check("paused sky preserves full physics and lighting", var_to_bytes(flight.session.checkpoint()) == physical and flight.lighting_config == lighting)
	check("paused sky selection and startup choice persist", Preferences.load_from(PREFS).sky_config == flight.sky_config
		and Preferences.load_from(PREFS).random_sky_on_start)
	app.open_time_of_day()
	app.time_of_day_dialog.sky_controls.select_preset("classic")
	app.time_of_day_dialog._on_cancel()
	check("paused cancel keeps accepted sky", flight.sky_config.preset == "electrical_storm" \
		and Atmosphere.appearance_config().preset == "electrical_storm" and var_to_bytes(flight.session.checkpoint()) == physical)
	app.open_time_of_day()
	app.time_of_day_dialog.sky_controls.select_preset("distant_storm")
	if not await _apply_paused_sky(ui, app, "distant_storm"):
		await _finish(ui, app, flight)
		return
	var bank := World.weather_snapshot(flight._env)
	check("paused distant storm builds its scene-owned bank", bank.enabled and bank.puff_count == 30 and bank.rain_count == 3)
	var saved_bank: Dictionary = flight.checkpoint()
	check("bank appearance is part of the checkpoint identity", saved_bank.profile.renderer.storm_bank.layout_version == 1)
	app.open_time_of_day()
	app.time_of_day_dialog.sky_controls.select_preset("clear")
	if not await _apply_paused_sky(ui, app, "clear"):
		await _finish(ui, app, flight)
		return
	check("clear removes formation and rain", not World.weather_snapshot(flight._env).enabled and World.weather_snapshot(flight._env).puff_count == 0)
	check("checkpoint reconstructs formation", flight.restore_checkpoint(saved_bank).ok and World.weather_snapshot(flight._env).enabled)
	check("formation edits and restore preserve physics", var_to_bytes(flight.session.checkpoint()) == physical)
	await _finish(ui, app, flight)

func _apply_paused_sky(ui: RefCounted, app: Node, preset: String) -> bool:
	# Apply emits a signal. The flight can still be preparing lights on the worker.
	var flight: Node = app.flight
	app.time_of_day_dialog._on_apply()
	var closed: bool = await ui.wait_until(func() -> bool: return app.time_of_day_dialog == null)
	var committed: bool = closed and app.pause_menu != null and app.flight == flight \
		and flight.session.sim.paused and flight.sky_config.preset == preset
	check("paused sky apply commits %s and stays paused" % preset, committed)
	return committed

func _finish(ui: RefCounted, app: Node, flight: Node) -> void:
	# Avoid writing an unrelated flight recording on fixture teardown.
	flight.recorder.detach()
	flight.recorder.recording = false
	await ui.close_app(app)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS + ".last-sky"))
	print("sky route checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func _settle() -> void:
	for frame: int in 4:
		await process_frame
