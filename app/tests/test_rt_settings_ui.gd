# VQ-RT-F4: saved ray-tracing preferences and their Settings rows (docs/plans/optional-ray-tracing.md §4.6).
# The keys load, validate, save and reset whether or not the build delivers a mode; the rows are offered only while
# one is delivered (never an option that does nothing). Automatic graphics never sets them. Headless: ray tracing is
# unavailable here, so a shown row must say why.
extends SceneTree

const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const Preferences := preload("res://app_state/preferences.gd")
const SettingsScreen := preload("res://ui/settings_screen.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const AutoGraphicsPolicy := preload("res://render/auto_graphics_policy.gd")
const RayTracingSettings := preload("res://render/ray_tracing/settings.gd")
const Session := preload("res://render/ray_tracing/flight_session.gd")
const Admission := preload("res://render/ray_tracing/admission.gd")
const Languages := preload("res://i18n/languages.gd")
const PREFS := "user://test_rt_settings_ui.cfg"


## Claims the production profile (which owns the crash latch) while writing only this test's private file.
class OwnedDisplayPreferences extends DisplayPreferences:
	func _init() -> void:
		super(PREFS)
		path = Preferences.DEFAULT_PATH + ".display"

	func save(candidate: Dictionary) -> Error:
		var owner_path := path
		path = PREFS
		var err := super.save(candidate)
		path = owner_path
		return err


var _checks := 0
var _failures := 0
var _state_dir := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	TranslationServer.set_locale("en")
	_state_dir = "user://test_rt_settings_ui_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	Admission.state_dir_override = _state_dir
	_remove_fixture()
	_preference_cases()
	_automatic_cases()
	_wording_cases()
	_remove_fixture()
	await _hidden_cases()
	_remove_fixture()
	await _delivered_cases()
	_remove_fixture()
	await _latch_cases()
	_remove_fixture()
	await _full_cases()
	_remove_fixture()
	await _workbench_feedback()
	_remove_fixture()
	await _flight_feedback()
	_remove_fixture()
	RayTracingSettings.test_delivered_modes = null
	RayTracingSettings.test_scene_queries = null
	Admission.state_dir_override = ""
	for name: String in DirAccess.get_files_at(_state_dir):
		DirAccess.remove_absolute(_state_dir.path_join(name))
	DirAccess.remove_absolute(_state_dir)
	TranslationServer.set_locale("en")
	print("RT settings UI: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)


func _preference_cases() -> void:
	var missing := DisplayPreferences.load_from(PREFS)
	_check("a missing file loads ray tracing Off at High quality", missing.ray_tracing == "off"
		and missing.ray_tracing_quality == "high")
	var old_caller: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	old_caller.erase("ray_tracing")
	old_caller.erase("ray_tracing_quality")
	var normalized := DisplayPreferences.validate(old_caller)
	_check("old callers receive the additive defaults", normalized.ok and normalized.config.ray_tracing == "off"
		and normalized.config.ray_tracing_quality == "high")
	var old_file := ConfigFile.new()
	old_file.set_value("meta", "schema", 1)
	old_file.set_value("graphics", "scene_detail", "high")
	old_file.set_value("shadows", "technique", "native")
	_check("schema-1 fixture without the keys saves", old_file.save(PREFS) == OK)
	var migrated := DisplayPreferences.load_from(PREFS)
	_check("an older file keeps its choices and receives Off", migrated.scene_detail == "high"
		and migrated.shadow_technique == "native" and migrated.ray_tracing == "off"
		and migrated.ray_tracing_quality == "high" and migrated.writable and migrated.note.is_empty())

	var selected: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	selected.merge({"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "low", "scene_detail": "low"}, true)
	_check("a ray-tracing request saves", DisplayPreferences.save_to(PREFS, selected) == OK)
	var saved := ConfigFile.new()
	_check("both keys live in the graphics section", saved.load(PREFS) == OK
		and saved.get_value("graphics", "ray_tracing") == "aircraft_shadows"
		and saved.get_value("graphics", "ray_tracing_quality") == "low")
	_check("the request round-trips with the other graphics choices", DisplayPreferences.new(PREFS).config == selected)
	for mode: String in RayTracingSettings.MODES:
		for quality: String in RayTracingSettings.CHOICES.ray_tracing_quality:
			var candidate: Dictionary = selected.duplicate(true)
			candidate.merge({"ray_tracing": mode, "ray_tracing_quality": quality}, true)
			_check("%s/%s round-trips" % [mode, quality], DisplayPreferences.save_to(PREFS, candidate) == OK
				and DisplayPreferences.new(PREFS).config == candidate)
	for key: String in RayTracingSettings.DEFAULTS:
		for invalid: Variant in ["unknown", "", &"aircraft_shadows", &"low", 1, true, null, NAN]:
			var bad: Dictionary = selected.duplicate(true)
			bad[key] = invalid
			_check("invalid %s is rejected: %s" % [key, str(invalid)], not DisplayPreferences.validate(bad).ok)
		_check("write baseline before recovering " + key, DisplayPreferences.save_to(PREFS, selected) == OK)
		var malformed := ConfigFile.new()
		malformed.load(PREFS)
		malformed.set_value("graphics", key, "path_tracing")
		_check("write malformed " + key, malformed.save(PREFS) == OK)
		var recovered := DisplayPreferences.new(PREFS)
		var expected: Dictionary = selected.duplicate(true)
		expected[key] = DisplayPreferences.DEFAULTS[key]
		_check("only the malformed %s falls back, like its neighbours" % key, recovered.config == expected
			and recovered.note.contains("invalid display values") and recovered.writable)
		_check("the recovered file saves again", recovered.save(recovered.config) == OK
			and DisplayPreferences.new(PREFS).config == expected)


func _automatic_cases() -> void:
	var keys := DisplayPreferences.graphics_default_keys()
	_check("Restore graphics defaults covers both keys", "ray_tracing" in keys and "ray_tracing_quality" in keys)
	_check("Automatic does not manage them", not "ray_tracing" in DisplayPreferences.GPU_MANAGED_KEYS
		and not "ray_tracing_quality" in DisplayPreferences.GPU_MANAGED_KEYS)
	var saved_first_run: Dictionary = DisplayPreferences.first_run_defaults.duplicate(true)
	DisplayPreferences.first_run_defaults = {"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "low"}
	var recommended := DisplayPreferences.recommended_defaults()
	DisplayPreferences.first_run_defaults = saved_first_run
	_check("a recommendation can never enable ray tracing", recommended.ray_tracing == "off"
		and recommended.ray_tracing_quality == "high")
	for adapter: String in ["NVIDIA GeForce RTX 3090", "NVIDIA GeForce RTX 3060 Ti", "AMD Radeon RX 7900 XTX",
			"Intel(R) UHD Graphics 630", "llvmpipe (LLVM 17.0.6, 256 bits)", "Apple M1", "Unknown GPU"]:
		var first: Dictionary = AutoGraphicsPolicy.first_run(adapter, "Linux", 1.0, 60.0,
			{"screen": Vector2i(2560, 1440), "forward_plus": true, "cpu_threads": 16})
		_check("Automatic picks nothing for ray tracing on " + adapter, not first.has("ray_tracing")
			and not first.has("ray_tracing_quality"))
	for bundle: Dictionary in [AutoGraphicsPolicy.BASIC_SETTINGS, AutoGraphicsPolicy.LIGHTWEIGHT_SETTINGS,
			AutoGraphicsPolicy.ENHANCED_SETTINGS, AutoGraphicsPolicy.EXTREME_EXTRAS]:
		_check("no Automatic bundle names ray tracing", not bundle.has("ray_tracing") and not bundle.has("ray_tracing_quality"))
	var defaults := DisplayPreferences.recommended_defaults()
	var custom := defaults.duplicate(true)
	custom.ray_tracing = "aircraft_shadows"
	_check("a ray-tracing request reports custom graphics", DisplayPreferences.graphics_profile(defaults) == "current_default"
		and DisplayPreferences.graphics_profile(custom) == "custom")
	_check("a saved request fixture writes", DisplayPreferences.save_to(PREFS, custom) == OK)
	var store := DisplayPreferences.new(PREFS)
	_check("a recommendation refresh keeps the player's request", store.apply_gpu_defaults(false) == OK
		and store.config.ray_tracing == "aircraft_shadows" and DisplayPreferences.load_from(PREFS).ray_tracing == "aircraft_shadows")


## VQ-RT-S3: the row tells the player the option is experimental, needs a ray-tracing graphics card and changes only
## the aircraft's shadow, and every row and reason sentence has a translation in each interface language.
func _wording_cases() -> void:
	var tooltip: String = SettingsScreen.RAY_TRACING_TOOLTIP
	_check("the row says experimental, a ray-tracing graphics card and the aircraft's sun shadow",
		tooltip.begins_with("Experimental.") and tooltip.contains("graphics cards that support ray tracing")
		and tooltip.contains("the aircraft's sun shadow") and tooltip.contains("Changes apply at the next flight."))
	_check("the row says what Full adds and that it needs the ray-tracing build", tooltip.contains("Full also traces")
		and tooltip.contains("it needs the ray-tracing build") and tooltip.contains("otherwise traces only the aircraft shadow"))
	var sentences: Array[String] = ["Ray tracing (experimental)", "Aircraft shadows", "Full", "Ray-tracing quality", tooltip,
		SettingsScreen.RAY_TRACING_QUALITY_TOOLTIP, SettingsScreen.RAY_TRACING_UNTESTED, "Maximum (experimental)",
		"Ray tracing: Requested %s → Expected %s", "Changes apply at the next flight.",
		"Full can also take effect on supported workbenches when you return to the main menu.",
		"Ray tracing this flight: %s", "Ray tracing last flight: %s", "Unconfirmed"]
	for code: String in RayTracingSettings.SETTINGS_REASONS + RayTracingSettings.CAPABILITY_REASONS + RayTracingSettings.FLIGHT_REASONS:
		sentences.append(RayTracingSettings.reason_text(code))
	for code: String in RayTracingSettings.NOTES:
		sentences.append(RayTracingSettings.note_text(code))
	for locale: String in Languages.NAMES:
		if locale == "en":
			continue
		var catalog := TranslationServer.get_translation_object(locale)
		var missing: Array[String] = []
		for sentence: String in sentences:
			if catalog == null or str(catalog.get_message(sentence)).is_empty():
				missing.append(sentence)
		_check("%s translates every ray-tracing row and reason sentence %s" % [locale, str(missing)], missing.is_empty())


func _hidden_cases() -> void:
	# VQ-RT-S3: the only assertion here about this build's list. Delivering a mode changes DELIVERED_MODES and this line;
	# the cases below stand in for the list through the test seam either way.
	_check("this build delivers exactly these modes", RayTracingSettings.DELIVERED_MODES == ["aircraft_shadows", "full"])
	RayTracingSettings.test_delivered_modes = []
	var selected: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	selected.merge({"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "medium"}, true)
	_check("hidden-row fixture saves", DisplayPreferences.save_to(PREFS, selected) == OK)
	var store := DisplayPreferences.new(PREFS)
	var settings := SettingsScreen.new(store, "en")
	root.add_child(settings)
	await process_frame
	settings._show_category(3)
	(settings.find_child("ShadowGroupToggle", true, false) as Button).button_pressed = true
	await process_frame
	var mode: OptionButton = settings.find_child("RayTracing", true, false)
	var quality: OptionButton = settings.find_child("RayTracingQuality", true, false)
	var info: Label = settings.find_child("RayTracingInfo", true, false)
	_check("the rows exist", mode != null and quality != null and info != null)
	if mode == null or quality == null or info == null:
		settings.queue_free()
		return
	_check("nothing delivered: both rows and the info are hidden in the open Details group",
		(settings.find_child("ShadowGroup", true, false) as Control).is_visible_in_tree()
		and not mode.is_visible_in_tree() and not quality.is_visible_in_tree() and not info.is_visible_in_tree()
		and not (mode.get_parent() as Control).visible and not (quality.get_parent() as Control).visible)
	_check("nothing delivered: neither picker takes focus", mode.focus_mode == Control.FOCUS_NONE
		and quality.focus_mode == Control.FOCUS_NONE and info.text.is_empty())
	_check("the hidden pickers still hold the saved request", mode.get_item_metadata(mode.selected) == "aircraft_shadows"
		and quality.get_item_metadata(quality.selected) == "medium")
	_select(settings, "ShadowCloud", "off")
	settings.keep_changes()
	var kept := DisplayPreferences.load_from(PREFS)
	_check("keeping another change preserves the hidden request", kept.shadow_cloud == "off"
		and kept.ray_tracing == "aircraft_shadows" and kept.ray_tracing_quality == "medium")
	settings._restore_graphics_defaults()
	_check("Restore graphics defaults returns the hidden keys to Off and High", settings._draft.ray_tracing == "off"
		and settings._draft.ray_tracing_quality == "high" and mode.get_item_metadata(mode.selected) == "off")
	_check("the rows stay hidden after Restore", not mode.is_visible_in_tree() and not info.is_visible_in_tree())
	settings.keep_changes()
	_check("the kept Restore saves Off", DisplayPreferences.load_from(PREFS).ray_tracing == "off")
	settings.queue_free()
	await process_frame


func _delivered_cases() -> void:
	RayTracingSettings.test_delivered_modes = ["aircraft_shadows"]
	_check("delivered fixture saves", DisplayPreferences.save_to(PREFS, DisplayPreferences.DEFAULTS) == OK)
	var store := DisplayPreferences.new(PREFS)
	var settings := SettingsScreen.new(store, "en")
	root.add_child(settings)
	await process_frame
	var previews: Array = []
	settings.presentation_changed.connect(func(config: Dictionary) -> void: previews.append(config.duplicate(true)))
	settings._show_category(3)
	(settings.find_child("ShadowGroupToggle", true, false) as Button).button_pressed = true
	await process_frame
	var mode: OptionButton = settings.find_child("RayTracing", true, false)
	var quality: OptionButton = settings.find_child("RayTracingQuality", true, false)
	var info: Label = settings.find_child("RayTracingInfo", true, false)
	_check("a delivered mode shows both rows and the info", mode.is_visible_in_tree() and quality.is_visible_in_tree()
		and info.is_visible_in_tree())
	_check("the rows are focusable and named for screen readers", mode.focus_mode == Control.FOCUS_ALL
		and quality.focus_mode == Control.FOCUS_ALL and str(mode.get("accessibility_name")) == "Ray tracing (experimental)")
	mode.grab_focus()
	await process_frame
	_check("the request picker takes focus", mode.has_focus())
	_check("the choices are Off, Aircraft shadows and Full", mode.item_count == 3 and mode.get_item_text(0) == "Off"
		and mode.get_item_text(1) == "Aircraft shadows" and mode.get_item_text(2) == "Full" and quality.item_count == 3)
	_check("Off: quality is disabled and the info states the request", quality.disabled
		and info.text == "Ray tracing: Requested Off → Expected Off")
	_select(settings, "RayTracing", "aircraft_shadows")
	_check("choosing Aircraft shadows previews without the display safety timer", settings._draft.ray_tracing
		== "aircraft_shadows" and settings._trial_deadline_msec == 0 and not previews.is_empty()
		and previews.back().ray_tracing == "aircraft_shadows")
	_check("quality becomes available", not quality.disabled)
	var native := bool(ShadowSettings.resolve(settings._draft, RenderingServer.get_current_rendering_method(), false).effective.native)
	var resolved := Admission.resolve(settings._draft, "fixed_wing", native)
	var reason := str(RayTracingSettings.describe(resolved).reason)
	_check("ray tracing cannot run in this headless session, for a stated reason",
		not reason.is_empty() and reason != "effect_unavailable" and resolved.effective.mode == "off")
	_check("the info shows requested versus expected and the reason", info.text.begins_with(
		"Ray tracing: Requested Aircraft shadows → Expected Off") and info.text.contains(RayTracingSettings.reason_text(reason))
		and info.text.contains("Changes apply at the next flight."))
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		_check("a Compatibility or headless session names the renderer", reason == "renderer_unsupported"
			and info.text.contains("Ray tracing needs the Forward+ renderer."))
	_check("a refused device is not labelled untested as well", not info.text.contains(settings.RAY_TRACING_UNTESTED))
	_select(settings, "RayTracingQuality", "low")
	settings.keep_changes()
	var kept := DisplayPreferences.load_from(PREFS)
	_check("Keep saves the unavailable request (requested versus effective)", kept.ray_tracing == "aircraft_shadows"
		and kept.ray_tracing_quality == "low")
	_select(settings, "RayTracing", "off")
	settings._revert_button.pressed.emit()
	_check("Revert recovers the kept mode and quality", mode.get_item_metadata(mode.selected) == "aircraft_shadows"
		and quality.get_item_metadata(quality.selected) == "low" and DisplayPreferences.load_from(PREFS) == kept)
	TranslationServer.set_locale("es")
	await process_frame
	_check("the row and its reason follow the language", mode.get_item_text(1) == "Sombras del avión"
		and info.text.begins_with("Trazado de rayos: solicitado Sombras del avión") and info.text.contains(
		str(TranslationServer.translate(RayTracingSettings.reason_text(reason)))) and info.text.contains("próximo vuelo"))
	TranslationServer.set_locale("en")
	await process_frame
	settings._restore_graphics_defaults()
	_check("Restore graphics defaults shows Off again", mode.get_item_metadata(mode.selected) == "off"
		and quality.get_item_metadata(quality.selected) == "high" and quality.disabled
		and info.text == "Ray tracing: Requested Off → Expected Off")
	settings.close()
	_check("closing discards the unkept Restore", DisplayPreferences.load_from(PREFS).ray_tracing == "aircraft_shadows")
	settings.queue_free()
	await process_frame
	var reopened := SettingsScreen.new(DisplayPreferences.new(PREFS), "en")
	root.add_child(reopened)
	await process_frame
	var again: OptionButton = reopened.find_child("RayTracing", true, false)
	_check("a reopened screen shows the saved request", again.get_item_metadata(again.selected) == "aircraft_shadows")
	reopened.queue_free()
	await process_frame


func _latch_cases() -> void:
	RayTracingSettings.test_delivered_modes = ["aircraft_shadows"]
	var selected: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	selected.ray_tracing = "aircraft_shadows"
	_check("latch fixture saves", DisplayPreferences.save_to(PREFS, selected) == OK)
	var store := OwnedDisplayPreferences.new()
	var settings := SettingsScreen.new(store, "en")
	root.add_child(settings)
	await process_frame
	Admission.open_latch({"aircraft": "test"})
	_select(settings, "RayTracingQuality", "medium")
	settings.keep_changes()
	_check("keeping another ray-tracing change leaves the latch", Admission.latch_open())
	_select(settings, "RayTracing", "off")
	settings.keep_changes()
	_check("keeping Off clears the crash latch, so the player can try again", not Admission.latch_open()
		and DisplayPreferences.load_from(PREFS).ray_tracing == "off")
	# A running flight still needs its marker even if the next flight will use raster shadows.
	var live := preload("res://render/ray_tracing/flight_session.gd").new()
	_check("active marker published", live._claim_latch("test", 4) == OK)
	_select(settings, "RayTracing", "aircraft_shadows")
	settings.keep_changes()
	_select(settings, "RayTracing", "off")
	settings.keep_changes()
	_check("keeping Off leaves a running flight's marker in place", Admission.latch_open()
		and DisplayPreferences.load_from(PREFS).ray_tracing == "off")
	_select(settings, "RayTracing", "aircraft_shadows")
	settings.keep_changes()
	_check("re-enabling the next flight preserves live ownership", Admission.latch_open())
	var guard := Admission.Capabilities.latch_path(_state_dir) + ".lock"
	_check("simulate a busy retirement transaction", DirAccess.make_dir_absolute(guard) == OK)
	live.retire()
	_check("busy retirement retains ownership for a retry", live.latched and Admission.latch_open())
	DirAccess.remove_absolute(guard)
	live.retire()
	_check("only the live session retires its own marker", not Admission.latch_open())
	var interrupted := preload("res://render/ray_tracing/flight_session.gd").new()
	_check("a later flight can acquire the marker", interrupted._claim_latch("test", 4) == OK)
	interrupted = null # process lease disappears before a clean retirement
	Admission.device_override = {"renderer": "forward_plus", "supports_ray_query": true,
		"supports_raytracing_pipeline": true, "adapter_type": "discrete", "adapter_name": "Test GPU"}
	Admission.set_preference(selected)
	var refused := Session.new()
	refused.start({"interactive": true, "activity": "helicopter", "host": settings})
	refused.retire()
	Admission.device_override = {}
	var info: Label = settings.find_child("RayTracingInfo", true, false)
	var instruction := RayTracingSettings.reason_text("crash_latch_open")
	_check("simulate a busy recovery transaction", DirAccess.make_dir_absolute(guard) == OK)
	_select(settings, "RayTracing", "off")
	settings.keep_changes()
	_check("the last flight explains how to recover while the marker remains", info.text.contains(instruction))
	_check("a recovery failure is visible and does not undo saved Off", Admission.latch_open()
		and settings._status.text.contains("Ray tracing is unavailable.")
		and DisplayPreferences.load_from(PREFS).ray_tracing == "off")
	DirAccess.remove_absolute(guard)
	_check("Keep can retry without changing the saved mode", not settings._keep_button.disabled)
	settings.keep_changes()
	_check("explicit recovery works once the owner has gone", not Admission.latch_open()
		and settings._keep_button.disabled and settings._status.text == "Settings saved.")
	_check("Keep Off retires the instruction but preserves the last flight",
		info.text.contains("Ray tracing last flight: Off") and not info.text.contains(instruction))
	settings.queue_free()
	await process_frame
	_check("latch fixture saves again", DisplayPreferences.save_to(PREFS, selected) == OK)
	var private := SettingsScreen.new(DisplayPreferences.new(PREFS), "en")
	root.add_child(private)
	await process_frame
	Admission.open_latch({"aircraft": "test"})
	_select(private, "RayTracing", "off")
	private.keep_changes()
	_check("a private profile does not own the latch", Admission.latch_open()
		and DisplayPreferences.load_from(PREFS).ray_tracing == "off")
	Admission.close_latch()
	private.queue_free()
	await process_frame


## "Full": on a build without the ray-tracing engine the info says that only the aircraft shadow is traced; on the
## lane engine a fresh profile and Restore graphics defaults both show Full.
func _full_cases() -> void:
	RayTracingSettings.test_delivered_modes = ["aircraft_shadows", "full"]
	RayTracingSettings.test_scene_queries = false
	Admission.device_override = {"supports_ray_query": true, "supports_raytracing_pipeline": true,
		"needs_pipeline_workaround": true, "adapter_name": "NVIDIA GeForce RTX 3060 Ti", "adapter_vendor": "NVIDIA",
		"adapter_type": "discrete", "driver_name": "NVIDIA", "driver_version": "620.70.10", "vram_mib": 8192,
		"required_mib": 32}
	_check("full fixture saves", DisplayPreferences.save_to(PREFS, DisplayPreferences.DEFAULTS) == OK)
	var settings := SettingsScreen.new(DisplayPreferences.new(PREFS), "en")
	root.add_child(settings)
	await process_frame
	settings._show_category(3)
	(settings.find_child("ShadowGroupToggle", true, false) as Button).button_pressed = true
	await process_frame
	var mode: OptionButton = settings.find_child("RayTracing", true, false)
	var info: Label = settings.find_child("RayTracingInfo", true, false)
	_check("official engine: the saved default shows Off", mode.get_item_metadata(mode.selected) == "off")
	_select(settings, "RayTracing", "full")
	_check("choosing Full drafts it", settings._draft.ray_tracing == "full")
	settings.ray_tracing_flight_shell = true
	settings._refresh_ray_tracing_info()
	_check("a shell cannot use the fallback shown for ordinary aircraft", info.text.contains("Expected Off")
		and not info.text.contains("only the aircraft shadow is ray traced.")
		and (RenderingServer.get_current_rendering_method() != "forward_plus"
			or info.text.contains(RayTracingSettings.reason_text("flight_shell"))))
	settings.ray_tracing_flight_shell = false
	Admission.device_override.renderer = "gl_compatibility"
	settings._refresh_ray_tracing_info()
	_check("blocked Full cannot promise aircraft shadows", info.text.contains("Expected Off")
		and not info.text.contains(RayTracingSettings.note_text("scene_queries_unavailable")))
	Admission.device_override.renderer = "forward_plus"
	settings._refresh_ray_tracing_info()
	_check("official engine: the info names Full as the request, never as active, and shows the note",
		info.text.begins_with("Ray tracing: Requested Full → Expected ") and not info.text.contains("Expected Full")
		and not info.text.contains("workbench")
		and info.text.contains("This build has no ray-tracing engine; only the aircraft shadow is ray traced."))
	TranslationServer.set_locale("es")
	await process_frame
	_check("the Full caption and the note follow the language", mode.get_item_text(2) == "Completo"
		and info.text.contains("Esta compilación no incluye el motor de trazado de rayos"))
	TranslationServer.set_locale("en")
	await process_frame
	settings.keep_changes()
	_check("Keep saves the Full request", DisplayPreferences.load_from(PREFS).ray_tracing == "full")
	settings._restore_graphics_defaults()
	_check("official engine: Restore graphics defaults returns to Off", settings._draft.ray_tracing == "off"
		and mode.get_item_metadata(mode.selected) == "off")
	RayTracingSettings.test_scene_queries = true
	settings._restore_graphics_defaults()
	_check("lane engine: Restore graphics defaults returns to Full", settings._draft.ray_tracing == "full"
		and settings._draft.ray_tracing_quality == "high" and mode.get_item_metadata(mode.selected) == "full")
	_check("lane engine: the info carries no build note", not info.text.contains("This build has no ray-tracing engine"))
	var quality: OptionButton = settings.find_child("RayTracingQuality", true, false)
	RayTracingSettings.test_maximum = true
	settings._refresh_ray_tracing_info()
	_check("research lane offers Maximum only by choice", quality.item_count == 4 and not quality.is_item_disabled(3)
		and quality.get_item_metadata(quality.selected) == "high")
	_select(settings, "RayTracingQuality", "maximum")
	settings.keep_changes()
	_check("Maximum survives save and load", DisplayPreferences.load_from(PREFS).ray_tracing_quality == "maximum")
	_select(settings, "RayTracing", "aircraft_shadows")
	_check("aircraft shadows preserves Maximum at High", quality.get_item_metadata(quality.selected) == "maximum"
		and quality.is_item_disabled(3) and quality.get_item_text(3).ends_with("→ High"))
	_select(settings, "RayTracing", "full")
	_check("Full re-enables the requested trial", not quality.is_item_disabled(3)
		and quality.get_item_text(3) == "Maximum (experimental)")
	TranslationServer.set_locale("es")
	await process_frame
	_check("Spanish trial label follows locale", quality.get_item_text(3) == "Máxima (experimental)")
	TranslationServer.set_locale("en")
	await process_frame
	RayTracingSettings.test_maximum = false
	settings._refresh_ray_tracing_info()
	_check("the base lane keeps the request with a visible fallback", quality.is_item_disabled(3)
		and quality.get_item_text(3).ends_with("→ High") and settings._draft.ray_tracing_quality == "maximum")
	settings._restore_graphics_defaults()
	_check("Restore removes unavailable Maximum", quality.item_count == 3 and settings._draft.ray_tracing_quality == "high")
	RayTracingSettings.test_maximum = null
	settings.queue_free()
	await process_frame
	_remove_fixture()
	var fresh := SettingsScreen.new(DisplayPreferences.new(PREFS), "en")
	root.add_child(fresh)
	await process_frame
	var fresh_mode: OptionButton = fresh.find_child("RayTracing", true, false)
	_check("lane engine: a fresh profile shows Full", fresh_mode.get_item_metadata(fresh_mode.selected) == "full"
		and DisplayPreferences.graphics_profile(DisplayPreferences.load_from(PREFS)) == "current_default")
	fresh.queue_free()
	await process_frame
	RayTracingSettings.test_scene_queries = null
	Admission.device_override = {}


## Settings opens before Home releases the workbench. The history is still the last flight's.
func _workbench_feedback() -> void:
	RayTracingSettings.test_scene_queries = true
	Admission.device_override = {"renderer": "forward_plus", "supports_ray_query": true,
		"supports_raytracing_pipeline": true, "adapter_type": "discrete", "adapter_name": "Test GPU"}
	var config := DisplayPreferences.DEFAULTS.duplicate(true)
	config.ray_tracing = "full"
	_check("workbench fixture saves", DisplayPreferences.save_to(PREFS, config) == OK)
	var live := Session.new()
	_check("Home owns the marker", live._claim_latch("home", 16) == OK)
	Session._workbench_session = weakref(live)
	Session._last_flight = {"mode": "off", "quality": "", "reason": "crash_latch_open"}
	var settings := SettingsScreen.new(DisplayPreferences.new(PREFS), "en")
	root.add_child(settings)
	var info: Label = settings.find_child("RayTracingInfo", true, false)
	var instruction := RayTracingSettings.reason_text("crash_latch_open")
	_check("a live workbench needs no recovery on entry", info.text.contains("Expected Full")
		and info.text.contains("Ray tracing last flight: Off") and not info.text.contains(instruction))
	_check("Full explains when the workbench changes", info.text.contains("next flight")
		and info.text.contains("supported workbenches") and info.text.contains("return to the main menu"))
	live.retire()
	await process_frame
	settings._show_category(3)
	(settings.find_child("ShadowGroupToggle", true, false) as Button).button_pressed = true
	await process_frame
	settings._process(0.51)
	_check("opening Graphics after release retains the result without recovery", info.is_visible_in_tree()
		and info.text.contains("Expected Full") and not info.text.contains(instruction))
	TranslationServer.set_locale("es")
	await process_frame
	_check("workbench timing follows the locale", info.text.contains("bancos de trabajo") and info.text.contains("menú principal"))
	TranslationServer.set_locale("en")
	await process_frame
	_check("a foreign session can acquire the marker", live._claim_latch("other", 16) == OK)
	settings._process(0.51)
	_check("a foreign marker blocks Full and explains recovery once", info.text.contains("Expected Off")
		and info.text.count(instruction) == 1 and not info.text.contains("workbench"))
	_select(settings, "RayTracing", "off")
	_check("Off still explains pending recovery", info.text.count(instruction) == 1)
	Session._workbench_session = weakref(live)
	settings._process(0.51)
	_check("Off also recognizes the workbench owner", Admission.latch_open() and not info.text.contains(instruction))
	live.retire()
	Session._last_flight = {}
	_select(settings, "RayTracing", "full")
	settings._process(0.51)
	_check("there is no prior flight to report", info.text.contains("Expected Full")
		and not info.text.contains("last flight"))
	_check("a different session claims the marker without prior flight history", live._claim_latch("other", 16) == OK)
	settings._process(0.51)
	_check("visible admission reacts to a foreign claim without history", info.text.contains("Expected Off")
		and info.text.count(instruction) == 1)
	live.retire()
	settings._process(0.51)
	_check("visible admission recovers after release without history", info.text.contains("Expected Full")
		and not info.text.contains(instruction))
	settings.queue_free()
	await process_frame
	Admission.device_override = {}


## The in-flight preview must not report its own live marker as a crash.
func _flight_feedback() -> void:
	RayTracingSettings.test_scene_queries = false
	Admission.device_override = {"renderer": "forward_plus", "supports_ray_query": true,
		"supports_raytracing_pipeline": true, "adapter_type": "discrete", "adapter_name": "Test GPU"}
	var settings := SettingsScreen.new(DisplayPreferences.new(PREFS), "en")
	root.add_child(settings)
	await process_frame
	_select(settings, "RayTracing", "aircraft_shadows")
	var info: Label = settings.find_child("RayTracingInfo", true, false)
	settings._show_category(3)
	(settings.find_child("ShadowGroupToggle", true, false) as Button).button_pressed = true
	await process_frame
	_check("pending self-test previews the intended attempt", info.text.contains("Expected Aircraft shadows")
		and info.text.contains(RayTracingSettings.reason_text("self_test_pending")))
	Admission.record_self_test(false)
	settings._refresh_ray_tracing_info()
	_check("failed self-test blocks the preview without changing the draft", info.text.contains("Expected Off")
		and info.text.contains(RayTracingSettings.reason_text("self_test_failed"))
		and settings._draft.ray_tracing == "aircraft_shadows")
	Admission.record_self_test(true)
	settings._refresh_ray_tracing_info()
	_check("untested memory is visible", info.text.contains(RayTracingSettings.reason_text("memory_unknown")))
	var session := Session.new()
	Admission.set_preference({"ray_tracing": "aircraft_shadows"})
	var temporary := Admission.Capabilities.latch_path(_state_dir) + ".tmp"
	DirAccess.make_dir_absolute(temporary)
	session.start({"interactive": true, "activity": "helicopter", "host": settings})
	DirAccess.remove_absolute(temporary)
	settings._process(0.51)
	_check("marker failure is visible independently of next-flight eligibility", info.text.contains("Ray tracing this flight: Off")
		and info.text.contains(RayTracingSettings.reason_text("latch_write_failed")))
	session.retire()
	settings._process(0.51)
	_check("the flight result survives Home", info.text.contains("Ray tracing last flight: Off"))
	session.start({"interactive": true, "activity": "helicopter", "host": settings})
	settings._refresh_ray_tracing_info()
	_check("configuration failure has actionable text", info.text.contains("Ray tracing this flight: Off")
		and info.text.contains(RayTracingSettings.reason_text("bind_failed")))
	_check("a fresh marker is available", session._claim_latch("test", 16) == OK)
	var config := Admission.preference()
	_check("only the owning preview ignores a live marker",
		not Session.preview(config, "helicopter", true, false).reasons.has("crash_latch_open")
		and Admission.resolve(config, "helicopter", true).reasons.has("crash_latch_open")
		and Admission.resolve(config, "helicopter", true, false, "different").reasons.has("crash_latch_open"))
	# Simulate the interval after publication and before the first confirmed draw.
	session.note_admission(config, [], true, 16, false, "aircraft_shadows")
	var tracer := Session.Controller.new()
	session.controller = tracer
	tracer.state = Session.Controller.State.BINDING
	settings._process(0.51)
	_check("binding is visible without editing the draft", info.text.contains(RayTracingSettings.reason_text("starting")))
	session.retire()
	settings._process(0.51)
	_check("a retired start no longer claims to be starting", info.text.contains("Ray tracing last flight: Unconfirmed")
		and not info.text.contains(RayTracingSettings.reason_text("starting")))
	tracer.free()
	Admission.set_preference({"ray_tracing": "off"})
	session.start({"interactive": true, "host": settings})
	settings.queue_free()
	await process_frame
	Admission.device_override = {}


func _select(settings: CanvasLayer, node_name: String, value: String) -> void:
	var picker: OptionButton = settings.find_child(node_name, true, false)
	for index: int in picker.item_count:
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			picker.item_selected.emit(index)
			return
	_check("choice exists for " + node_name + ": " + value, false)


func _remove_fixture() -> void:
	for path: String in [PREFS, PREFS + ".bad"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL ", label)
