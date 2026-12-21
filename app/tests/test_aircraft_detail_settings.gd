## Aircraft detail and skin quality are independent, reversible graphics preferences.
extends SceneTree

const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const SettingsScreen := preload("res://ui/settings_screen.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const Languages := preload("res://i18n/languages.gd")
const PREFS := "user://test_aircraft_detail_settings.cfg"
const TOOLTIP := "Controls visual detail for supported aircraft and crash effects. Low uses fewer resources; Full keeps finer detail."
const SKIN_TOOLTIP := "Controls vehicle paint textures and surface detail. Changes apply to previews and your next session."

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
	manual.skin_quality = "high"
	_check("a manual preference saves", store.save(manual) == OK)
	DisplayPreferences.first_run_defaults = {"aircraft_detail": "balanced"}
	_check("later GPU recommendations preserve the manual choice", store.apply_gpu_defaults(false) == OK
		and DisplayPreferences.new(PREFS).config.aircraft_detail == "full"
		and DisplayPreferences.new(PREFS).config.skin_quality == "high")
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
	var skin := settings.find_child("SkinQuality", true, false) as OptionButton
	_check("Graphics exposes the independent aircraft choice", picker != null and scene != null
		and settings._pages[3].is_ancestor_of(picker)
		and picker.get_parent().get_index() == scene.get_parent().get_index() + 1)
	_check("Graphics Details offers four skin choices and follows the scene by default",
		skin != null and settings._shadow_group.is_ancestor_of(skin) and skin.item_count == 4
		and skin.get_item_metadata(skin.selected) == "scene")
	if picker == null or scene == null or skin == null:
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
	var tier := ""
	SceneDetail.adapter_override = PackedStringArray(["NVIDIA GeForce RTX 3090", "NVIDIA"])
	SceneDetail.calibration = {adapter = SceneDetail.AutoCalibration.adapter_key("NVIDIA GeForce RTX 3090"),
		method = RenderingServer.get_current_rendering_method(), pixels = root.size.x * root.size.y,
		scene_offset = -1, level = "high", complete = true, skin_quality = "high", skin_tier = "high"}
	SkinQuality.mode = "high"
	scene.select(0)
	scene.item_selected.emit(0)
	skin.select(3)
	skin.item_selected.emit(3)
	_check("the Follow caption uses the prospective mode under Automatic",
		SceneDetail.level(SceneDetail.AUTO) == "medium" and skin.get_item_text(0) == "Follow scene (High)")
	SkinQuality.mode = SkinQuality.FOLLOW
	SceneDetail.adapter_override.clear()
	SceneDetail.calibration = {}
	settings._revert()
	for detail: String in ["low", "extreme"]:
		var index := DisplayPreferences.SCENE_DETAILS.find(detail)
		scene.select(index)
		scene.item_selected.emit(index)
		var effective := SceneDetail.level(detail)
		tier = "High" if effective == "extreme" else effective.capitalize()
		_check("Follow scene shows the effective skin tier for %s" % detail,
			skin.get_item_text(0) == "Follow scene (%s)" % tier and previews.back().skin_quality == "scene")
	skin.select(2)
	skin.item_selected.emit(2)
	_check("skin quality previews independently without a display trial or save", previews.back().skin_quality == "medium"
		and previews.back().scene_detail == "extreme" and previews.back().aircraft_detail == "full"
		and settings._trial_deadline_msec == 0 and DisplayPreferences.load_from(PREFS).skin_quality == "scene")
	settings._window_picker.select(1)
	settings._window_picker.item_selected.emit(1)
	settings._expire_display_trial()
	_check("display timeout leaves skin edits intact", settings._draft.window_mode == "windowed"
		and settings._draft.skin_quality == "medium" and previews.back().skin_quality == "medium")
	store.writable = false
	settings.keep_changes()
	_check("a failed save keeps the skin draft for retry", settings._draft.skin_quality == "medium"
		and DisplayPreferences.load_from(PREFS).skin_quality == "scene")
	store.writable = true
	settings.keep_changes()
	_check("Keep saves skin quality", DisplayPreferences.load_from(PREFS).skin_quality == "medium")
	settings._restore_graphics_defaults()
	_check("graphics defaults restore Follow scene", skin.selected == 0 and previews.back().skin_quality == "scene")
	settings._revert()
	_check("Revert restores the saved skin choice", skin.selected == 2 and previews.back().skin_quality == "medium")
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
		var skin_label := skin.get_parent().get_child(0) as Label
		_check("%s skin labels retain the effective tier and saved choice" % locale,
			skin_label != null and skin_label.text == tr("Skin quality") and skin.tooltip_text == tr(SKIN_TOOLTIP)
			and skin.get_item_text(0) == tr("Follow scene (%s)") % tr(tier)
			and skin.get_item_text(1) == tr("Low") and skin.get_item_text(2) == tr("Medium")
			and skin.get_item_text(3) == tr("High") and skin.get_item_metadata(skin.selected) == "medium")
	skin.select(1)
	skin.item_selected.emit(1)
	settings.close()
	_check("Close drops unsaved skin edits", previews.back().skin_quality == "medium")
	settings.queue_free()
	await process_frame


func _clean() -> void:
	for path: String in [PREFS, PREFS + ".bad"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
