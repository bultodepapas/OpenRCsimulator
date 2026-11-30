## Aircraft detail is an independent, reversible graphics preference.
extends SceneTree

const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const SettingsScreen := preload("res://ui/settings_screen.gd")
const Languages := preload("res://i18n/languages.gd")
const PREFS := "user://test_aircraft_detail_settings.cfg"
const TOOLTIP := "Controls visual detail for supported aircraft and crash effects. Low uses fewer resources; Full keeps finer detail."

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var previous_locale := TranslationServer.get_locale()
	var previous_defaults := DisplayPreferences.first_run_defaults.duplicate(true)
	var previous_first_run := DisplayPreferences.first_run_applies
	DisplayPreferences.first_run_defaults = {}
	DisplayPreferences.first_run_applies = false
	TranslationServer.set_locale("en")
	_clean()
	_test_preferences()
	_clean()
	await _test_settings()
	_clean()
	DisplayPreferences.first_run_defaults = previous_defaults
	DisplayPreferences.first_run_applies = previous_first_run
	TranslationServer.set_locale(previous_locale)
	print("Aircraft detail settings: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_preferences() -> void:
	_check("the three detail choices and default are explicit",
		DisplayPreferences.AIRCRAFT_DETAILS == ["low", "balanced", "full"]
		and DisplayPreferences.DEFAULTS.aircraft_detail == "balanced")
	var legacy := DisplayPreferences.DEFAULTS.duplicate(true)
	legacy.erase("aircraft_detail")
	var migrated := DisplayPreferences.validate(legacy)
	_check("an older caller keeps balanced detail", migrated.ok and migrated.config.aircraft_detail == "balanced")
	var old_file := ConfigFile.new()
	old_file.set_value("meta", "schema", DisplayPreferences.SCHEMA)
	old_file.set_value("graphics", "scene_detail", "high")
	_check("an older display file retains scene detail and receives the new default", old_file.save(PREFS) == OK
		and DisplayPreferences.load_from(PREFS).aircraft_detail == "balanced"
		and DisplayPreferences.load_from(PREFS).scene_detail == "high")
	for level: String in DisplayPreferences.AIRCRAFT_DETAILS:
		var candidate := DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.aircraft_detail = level
		candidate.scene_detail = "high"
		_check("%s round trips independently of scene detail" % level,
			DisplayPreferences.save_to(PREFS, candidate) == OK
			and DisplayPreferences.load_from(PREFS).aircraft_detail == level
			and DisplayPreferences.load_from(PREFS).scene_detail == "high")
	for invalid: Variant in ["high", "auto", "", null, true, 2]:
		var candidate := DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.aircraft_detail = invalid
		_check("invalid detail is rejected: %s" % str(invalid), not DisplayPreferences.validate(candidate).ok)
	var bad := ConfigFile.new()
	bad.set_value("meta", "schema", DisplayPreferences.SCHEMA)
	bad.set_value("graphics", "aircraft_detail", "future")
	bad.set_value("graphics", "scene_detail", "low")
	_check("invalid saved-value fixture writes", bad.save(PREFS) == OK)
	var recovered := DisplayPreferences.load_from(PREFS)
	_check("an invalid saved detail falls back without resetting scene detail",
		recovered.aircraft_detail == "balanced" and recovered.scene_detail == "low" and not recovered.note.is_empty())
	_clean()
	DisplayPreferences.first_run_defaults = {"aircraft_detail": "low"}
	var store := DisplayPreferences.new(PREFS)
	_check("a valid recommendation applies to a fresh profile", store.apply_gpu_defaults(true) == OK and store.config.aircraft_detail == "low")
	var manual: Dictionary = store.config.duplicate(true)
	manual.aircraft_detail = "full"
	_check("a manual preference saves", store.save(manual) == OK)
	DisplayPreferences.first_run_defaults = {"aircraft_detail": "balanced"}
	_check("later GPU recommendations preserve the manual choice", store.apply_gpu_defaults(false) == OK
		and DisplayPreferences.new(PREFS).config.aircraft_detail == "full")
	DisplayPreferences.first_run_defaults = {"aircraft_detail": "future"}
	_check("an unsupported recommendation is ignored", DisplayPreferences.recommended_defaults().aircraft_detail == "balanced")
	DisplayPreferences.first_run_defaults = {}
	var defaults := DisplayPreferences.recommended_defaults()
	var custom := defaults.duplicate(true)
	custom.aircraft_detail = "full"
	_check("the graphics profile recognizes an independent manual choice",
		DisplayPreferences.graphics_profile(defaults) == "current_default"
		and DisplayPreferences.graphics_profile(custom) == "custom")


func _test_settings() -> void:
	var store := DisplayPreferences.new(PREFS)
	var settings := SettingsScreen.new(store, "en")
	root.add_child(settings)
	await process_frame
	var picker := settings.find_child("AircraftDetail", true, false) as OptionButton
	var scene := settings.find_child("SceneDetail", true, false) as OptionButton
	_check("Graphics exposes the independent aircraft choice", picker != null and scene != null
		and settings._pages[3].is_ancestor_of(picker)
		and picker.get_parent().get_index() == scene.get_parent().get_index() + 1)
	if picker == null or scene == null:
		settings.queue_free()
		return
	var labels: Array[String] = []
	for index: int in picker.item_count:
		labels.append(picker.get_item_text(index))
	_check("Low, Balanced and Full are shown with Balanced selected", labels == ["Low", "Balanced", "Full"]
		and picker.get_item_metadata(picker.selected) == "balanced", str(labels))
	var previews: Array = []
	settings.presentation_changed.connect(func(config: Dictionary) -> void: previews.append(config))
	picker.select(0)
	picker.item_selected.emit(0)
	_check("Low previews without a display trial or a save", not previews.is_empty()
		and previews.back().aircraft_detail == "low" and settings._trial_deadline_msec == 0
		and DisplayPreferences.load_from(PREFS).aircraft_detail == "balanced")
	_check("changing aircraft detail leaves scene detail alone", settings._draft.scene_detail == store.config.scene_detail
		and not previews.is_empty() and previews.back().scene_detail == store.config.scene_detail)
	settings.keep_changes()
	_check("Keep persists the previewed selection", DisplayPreferences.load_from(PREFS).aircraft_detail == "low")
	picker.select(2)
	picker.item_selected.emit(2)
	settings._revert()
	_check("Revert restores the saved choice and preview", settings._draft.aircraft_detail == "low"
		and picker.get_item_metadata(picker.selected) == "low" and previews.back().aircraft_detail == "low")
	picker.select(2)
	picker.item_selected.emit(2)
	settings.keep_changes()
	_check("Full survives a reload", DisplayPreferences.new(PREFS).config.aircraft_detail == "full")
	settings._restore_graphics_defaults()
	_check("Restore graphics defaults resets aircraft detail", settings._draft.aircraft_detail == "balanced"
		and picker.get_item_metadata(picker.selected) == "balanced" and previews.back().aircraft_detail == "balanced")
	settings._revert()
	for locale: String in Languages.NAMES:
		TranslationServer.set_locale(locale)
		await process_frame
		var label := picker.get_parent().get_child(0) as Label
		_check("%s label and tooltip follow the selected language" % locale,
			label != null and label.text == tr("Aircraft detail") and picker.tooltip_text == tr(TOOLTIP)
			and (locale == "en" or tr("Aircraft detail") != "Aircraft detail"))
		_check("%s options retranslate without losing the saved selection" % locale,
			picker.get_item_text(0) == tr("Low") and picker.get_item_text(1) == tr("Balanced")
			and picker.get_item_text(2) == tr("Full") and picker.get_item_metadata(picker.selected) == "full")
	settings.queue_free()
	await process_frame


func _clean() -> void:
	for path: String in [PREFS, PREFS + ".bad"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
