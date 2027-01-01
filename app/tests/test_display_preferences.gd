extends SceneTree

const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const AutoGraphicsPolicy := preload("res://render/auto_graphics_policy.gd")
const Preferences := preload("res://app_state/preferences.gd")
const PREFS := "user://test_display_preferences.cfg"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run()
	_test_transaction()
	_test_stale_readers()
	_test_gpu_defaults()
	_test_independent_field_details()
	_test_dynamic_resolution_gpu_defaults()
	_test_adapter_review()
	_reset()
	print("display preferences checks=%d failures=%d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _run() -> void:
	_reset()
	var initial := DisplayPreferences.load_from(PREFS)
	_check("missing file loads display defaults", initial.window_mode == "windowed"
		and initial.window_resolution == "auto" and initial.max_fps == 0
		and initial.vsync_mode == "enabled" and initial.msaa_3d == 2)
	_check("missing file is writable without a warning", initial.writable and initial.note.is_empty())

	var old_candidate := {
		"window_mode": "borderless",
		"ui_scale": 1.25,
		"opaque_panels": true,
		"reduced_motion": false,
	}
	var old_candidate_result: Dictionary = DisplayPreferences.validate(old_candidate)
	_check("old caller shape remains valid and fills optional display defaults", old_candidate_result.ok
		and old_candidate_result.config.home_camera_motion
		and old_candidate_result.config.skin_quality == "scene"
		and old_candidate_result.config.daylight == "off" and old_candidate_result.config.vehicle_dirt == "off"
		and old_candidate_result.config.window_resolution == "auto"
		and old_candidate_result.config.max_fps == 0
		and old_candidate_result.config.vsync_mode == "enabled"
		and old_candidate_result.config.msaa_3d == 2)

	var legacy := ConfigFile.new()
	legacy.set_value("meta", "schema", 1)
	legacy.set_value("display", "window_mode", "borderless")
	legacy.set_value("display", "ui_scale", 1.25)
	legacy.set_value("accessibility", "opaque_panels", true)
	legacy.set_value("accessibility", "reduced_motion", false)
	legacy.set_value("audio", "menu_volume", 0.2)
	legacy.set_value("audio", "master_volume", 0.8)
	_check("schema-1 legacy fixture saves", legacy.save(PREFS) == OK)
	var migrated := DisplayPreferences.load_from(PREFS)
	_check("legacy file preserves existing display and accessibility choices", migrated.window_mode == "borderless"
		and migrated.ui_scale == 1.25 and migrated.opaque_panels and not migrated.reduced_motion)
	_check("legacy file receives defaults for every new optional control", migrated.window_resolution == "auto"
		and migrated.home_camera_motion
		and migrated.skin_quality == "scene" and migrated.vehicle_dirt == "off"
		and migrated.scene_lights == "auto" and migrated.balloon_model == "auto" and migrated.mountain_rainbow
		and migrated.parked_enabled and migrated.parked_detail == "auto"
		and migrated.max_fps == 0 and migrated.vsync_mode == "enabled" and migrated.msaa_3d == 2)
	_check("legacy schema stays writable without a warning", migrated.writable and migrated.note.is_empty())
	_check("legacy settings rewrite succeeds with additive defaults", DisplayPreferences.save_to(PREFS, migrated) == OK)
	var rewritten := ConfigFile.new()
	_check("rewritten schema-1 file is readable", rewritten.load(PREFS) == OK)
	_check("additive defaults are persisted without a schema bump", rewritten.get_value("meta", "schema", -1) == 1
		and rewritten.get_value("accessibility", "home_camera_motion", false)
		and rewritten.get_value("display", "window_resolution", "") == "auto"
		and rewritten.get_value("graphics", "max_fps", -1) == 0
		and rewritten.get_value("graphics", "skin_quality", "") == "scene"
		and rewritten.get_value("graphics", "vehicle_dirt", "") == "off"
		and rewritten.get_value("graphics", "vsync_mode", "") == "enabled"
		and rewritten.get_value("graphics", "msaa_3d", -1) == 2)
	var rewritten_load := DisplayPreferences.load_from(PREFS)
	_check("legacy file migration round-trips existing and new values", rewritten_load.window_mode == "borderless"
		and rewritten_load.menu_volume == 0.2 and rewritten_load.master_volume == 0.8
		and rewritten_load.window_resolution == "auto" and rewritten_load.max_fps == 0
		and rewritten_load.vsync_mode == "enabled" and rewritten_load.msaa_3d == 2)

	for mode: String in DisplayPreferences.DAYLIGHT_MODES:
		var candidate := DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.daylight = mode
		_check("daylight choice survives restart: " + mode, DisplayPreferences.save_to(PREFS, candidate) == OK
			and DisplayPreferences.load_from(PREFS).daylight == mode)
	for quality: String in DisplayPreferences.SKIN_QUALITIES:
		var candidate := DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.scene_detail = "low"
		candidate.skin_quality = quality
		_check("skin quality %s persists independently of scene detail" % quality,
			DisplayPreferences.save_to(PREFS, candidate) == OK and DisplayPreferences.new(PREFS).config == candidate)
	for quality: String in DisplayPreferences.VEHICLE_DIRT_LEVELS:
		var candidate := DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.ground_detail = "simple"
		candidate.vehicle_dirt = quality
		_check("vehicle dirt %s persists independently of ground detail" % quality,
			DisplayPreferences.save_to(PREFS, candidate) == OK and DisplayPreferences.new(PREFS).config == candidate)
	for invalid: Variant in ["auto", "extreme", "", null, true, 1]:
		var candidate := DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.vehicle_dirt = invalid
		_check("invalid vehicle dirt level is rejected", not DisplayPreferences.validate(candidate).ok)
		candidate.vehicle_dirt = "off"
		candidate.daylight = invalid
		_check("invalid daylight is rejected", not DisplayPreferences.validate(candidate).ok)
		candidate.daylight = "off"
		candidate.skin_quality = invalid
		_check("invalid skin quality is rejected: %s" % str(invalid), not DisplayPreferences.validate(candidate).ok)
	for level: String in DisplayPreferences.SCENE_LIGHT_LEVELS:
		var candidate := DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.scene_lights = level
		_check("scene lighting request %s persists" % level, DisplayPreferences.save_to(PREFS, candidate) == OK
			and DisplayPreferences.load_from(PREFS).scene_lights == level)
	for window_mode: String in DisplayPreferences.WINDOW_MODES:
		var candidate: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.window_mode = window_mode
		_check("window mode %s remains accepted" % window_mode, DisplayPreferences.validate(candidate).ok)
	for resolution: String in DisplayPreferences.WINDOW_RESOLUTIONS:
		var candidate: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.window_resolution = resolution
		_check("resolution %s is accepted" % resolution, DisplayPreferences.validate(candidate).ok)
	for max_fps: int in DisplayPreferences.MAX_FPS_VALUES:
		var candidate: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.max_fps = max_fps
		_check("frame limit %d is accepted" % max_fps, DisplayPreferences.validate(candidate).ok)
	for vsync_mode: String in DisplayPreferences.VSYNC_MODES:
		var candidate: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.vsync_mode = vsync_mode
		_check("vsync mode %s is accepted" % vsync_mode, DisplayPreferences.validate(candidate).ok)
	for msaa_3d: int in DisplayPreferences.MSAA_3D_VALUES:
		var candidate: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.msaa_3d = msaa_3d
		_check("MSAA mode %d is accepted" % msaa_3d, DisplayPreferences.validate(candidate).ok)
	# GFX-IGPU-01: render scale defaults to full resolution, round-trips, and rejects other values.
	_check("render scale defaults to full resolution", DisplayPreferences.DEFAULTS.render_scale == 100
		and migrated.render_scale == 100)
	_check("a legacy profile keeps dynamic resolution off", migrated.dynamic_resolution_fps == 0)
	var adaptive := DisplayPreferences.DEFAULTS.duplicate()
	adaptive.dynamic_resolution_fps = 60
	_check("an explicit dynamic resolution target survives a reload",
		DisplayPreferences.save_to(PREFS, adaptive) == OK and DisplayPreferences.load_from(PREFS).dynamic_resolution_fps == 60)
	adaptive.dynamic_resolution_fps = 47
	_check("an unsupported dynamic resolution target is refused", not DisplayPreferences.validate(adaptive).ok)
	for percent: int in DisplayPreferences.RENDER_SCALES:
		var candidate: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.render_scale = percent
		_check("render scale %d round trips" % percent, DisplayPreferences.save_to(PREFS, candidate) == OK
			and DisplayPreferences.load_from(PREFS).render_scale == percent)
	for invalid_scale: Variant in [60, 0, 120, 0.75, "75", null]:
		var candidate: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.render_scale = invalid_scale
		_check("render scale %s is rejected" % str(invalid_scale), not DisplayPreferences.validate(candidate).ok)
	var bad_scale_file := ConfigFile.new()
	bad_scale_file.set_value("meta", "schema", 1)
	bad_scale_file.set_value("graphics", "render_scale", 33)
	bad_scale_file.set_value("graphics", "msaa_3d", 0)
	_check("bad render scale fixture saves", bad_scale_file.save(PREFS) == OK)
	var bad_scale_load := DisplayPreferences.load_from(PREFS)
	_check("an invalid saved render scale falls back alone", bad_scale_load.render_scale == 100 and bad_scale_load.msaa_3d == 0)
	_check("render scale belongs to the graphics defaults", "render_scale" in DisplayPreferences.graphics_default_keys()
		and "render_scale" in DisplayPreferences.GPU_MANAGED_KEYS)
	var saved_first_run: Dictionary = DisplayPreferences.first_run_defaults.duplicate(true)
	DisplayPreferences.first_run_defaults = {"render_scale": 75, "msaa_3d": 0}
	var recommended_scale := DisplayPreferences.recommended_defaults()
	DisplayPreferences.first_run_defaults = {"render_scale": 60}
	var rejected_recommendation := DisplayPreferences.recommended_defaults()
	DisplayPreferences.first_run_defaults = saved_first_run
	_check("a first-run render scale becomes the recommended default", recommended_scale.render_scale == 75
		and recommended_scale.msaa_3d == 0)
	_check("an unsupported first-run render scale is ignored", rejected_recommendation.render_scale == 100)

	var invalid_window_mode: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	_check("legacy reconstruction defaults to auto", migrated.reconstruction == "auto")
	# DT-MAC-07b: an unflagged old "native" was the only possible value and reads as auto; a flagged one is kept.
	var old_native := ConfigFile.new()
	old_native.set_value("meta", "schema", 1)
	old_native.set_value("graphics", "reconstruction", "native")
	_check("old native fixture saves", old_native.save(PREFS) == OK)
	_check("unflagged native reads as auto", DisplayPreferences.load_from(PREFS).reconstruction == "auto")
	var chosen := DisplayPreferences.DEFAULTS.duplicate(true)
	chosen.reconstruction = "native"
	_check("an explicit Native save is kept", DisplayPreferences.save_to(PREFS, chosen) == OK
		and DisplayPreferences.load_from(PREFS).reconstruction == "native")
	_check("legacy sharpening preserves engine default", migrated.fsr2_sharpness == 0.9)
	for strength: float in [0.0, 0.35, 0.9, 1.0]:
		var candidate := DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.fsr2_sharpness = strength
		_check("sharpness round trip: %s" % strength, DisplayPreferences.save_to(PREFS, candidate) == OK
			and is_equal_approx(DisplayPreferences.load_from(PREFS).fsr2_sharpness, strength))
	for invalid: Variant in [-0.1, 1.1, NAN, INF, "0.5", true, null]:
		var candidate := DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.fsr2_sharpness = invalid
		_check("malformed sharpness rejected", not DisplayPreferences.validate(candidate).ok)
	for mode: String in DisplayPreferences.RECONSTRUCTION_MODES:
		var candidate: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.reconstruction = mode
		_check("reconstruction round trip: " + mode, DisplayPreferences.save_to(PREFS, candidate) == OK
			and DisplayPreferences.load_from(PREFS).reconstruction == mode)
	for bad_mode: Variant in ["fsr3", "", 2, null]:
		var candidate: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.reconstruction = bad_mode
		_check("invalid reconstruction rejected: " + str(bad_mode), not DisplayPreferences.validate(candidate).ok)
	invalid_window_mode.window_mode = "fullscreen"
	_check("unsupported window mode remains rejected", not DisplayPreferences.validate(invalid_window_mode).ok)
	var advanced: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	advanced.window_mode = "borderless"
	advanced.window_resolution = "3440x1440"
	advanced.max_fps = 165
	advanced.vsync_mode = "disabled"
	advanced.msaa_3d = 3
	_check("selected advanced preferences validate", DisplayPreferences.validate(advanced).ok)
	_check("selected advanced preferences save", DisplayPreferences.save_to(PREFS, advanced) == OK)
	var stored := ConfigFile.new()
	_check("saved advanced preferences are readable", stored.load(PREFS) == OK)
	_check("advanced controls are stored under display and graphics", stored.get_value("display", "window_resolution", "") == "3440x1440"
		and stored.get_value("graphics", "max_fps", -1) == 165
		and stored.get_value("graphics", "vsync_mode", "") == "disabled"
		and stored.get_value("graphics", "msaa_3d", -1) == 3)
	var advanced_load := DisplayPreferences.load_from(PREFS)
	_check("advanced display settings round-trip", advanced_load.window_mode == "borderless"
		and advanced_load.window_resolution == "3440x1440" and advanced_load.max_fps == 165
		and advanced_load.vsync_mode == "disabled" and advanced_load.msaa_3d == 3)

	var invalid_resolution: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	invalid_resolution.window_resolution = "1024x768"
	_check("unsupported resolution is rejected", not DisplayPreferences.validate(invalid_resolution).ok)
	var invalid_max_fps: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	invalid_max_fps.max_fps = 75
	_check("unsupported frame limit is rejected", not DisplayPreferences.validate(invalid_max_fps).ok)
	invalid_max_fps.max_fps = 60.0
	_check("non-integer frame limit is rejected", not DisplayPreferences.validate(invalid_max_fps).ok)
	var invalid_vsync: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	invalid_vsync.vsync_mode = "adaptive"
	_check("unsupported vsync mode is rejected", not DisplayPreferences.validate(invalid_vsync).ok)
	var invalid_msaa: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	invalid_msaa.msaa_3d = 4
	_check("unsupported MSAA mode is rejected", not DisplayPreferences.validate(invalid_msaa).ok)
	invalid_msaa.msaa_3d = 2.0
	_check("non-integer MSAA mode is rejected", not DisplayPreferences.validate(invalid_msaa).ok)
	_check("invalid values cannot overwrite a valid file", DisplayPreferences.save_to(PREFS, invalid_resolution) == ERR_INVALID_DATA
		and DisplayPreferences.load_from(PREFS).window_resolution == "3440x1440")

	var malformed := ConfigFile.new()
	malformed.set_value("meta", "schema", 1)
	malformed.set_value("display", "window_resolution", "1024x768")
	malformed.set_value("display", "window_mode", "borderless")
	malformed.set_value("display", "ui_scale", 1.5)
	malformed.set_value("accessibility", "opaque_panels", true)
	malformed.set_value("audio", "master_volume", 0.3)
	_check("invalid preference fixture saves", malformed.save(PREFS) == OK)
	var recovered := DisplayPreferences.load_from(PREFS)
	_check("invalid persisted values use defaults and report recovery", recovered.window_resolution == "auto"
		and recovered.note.contains("invalid display values were replaced with defaults") and recovered.writable)
	_check("invalid value does not reset valid display, accessibility or audio choices",
		recovered.window_mode == "borderless" and recovered.ui_scale == 1.5
		and recovered.opaque_panels and recovered.master_volume == 0.3)
	var recovered_store := DisplayPreferences.new(PREFS)
	var changed: Dictionary = recovered_store.config.duplicate(true)
	changed.menu_volume = 0.6
	_check("saving an unrelated choice after recovery succeeds", recovered_store.save(changed) == OK)
	var recovered_again := DisplayPreferences.load_from(PREFS)
	_check("valid choices survive recovery and a later save", recovered_again.window_mode == "borderless"
		and recovered_again.ui_scale == 1.5 and recovered_again.opaque_panels
		and recovered_again.master_volume == 0.3 and recovered_again.menu_volume == 0.6)
	_independent_recovery()

	var future := ConfigFile.new()
	future.set_value("meta", "schema", DisplayPreferences.SCHEMA + 1)
	future.set_value("display", "window_resolution", "1920x1080")
	future.set_value("graphics", "max_fps", 120)
	future.set_value("graphics", "reconstruction", "future-renderer")
	_check("future-schema fixture saves", future.save(PREFS) == OK)
	var future_load := DisplayPreferences.load_from(PREFS)
	_check("future-schema settings remain readable but protected", not future_load.writable
		and future_load.note.contains("newer version") and future_load.window_resolution == "1920x1080"
		and future_load.max_fps == 120 and future_load.reconstruction == DisplayPreferences.DEFAULTS.reconstruction
		and future_load.note.contains("invalid display values were replaced with defaults"))
	_check("future-schema file cannot be overwritten", DisplayPreferences.save_to(PREFS, DisplayPreferences.DEFAULTS) == ERR_FILE_NO_PERMISSION)
	var preserved := ConfigFile.new()
	_check("future-schema file remains readable after rejected save", preserved.load(PREFS) == OK
		and preserved.get_value("meta", "schema", -1) == DisplayPreferences.SCHEMA + 1)
	_bad_file_preservation()
	_exhausted_backup_slots()
	_relative_backup_symlink()
	_directory_backup_symlinks()


func _test_stale_readers() -> void:
	for scale_first: bool in [true, false]:
		_reset()
		var a := DisplayPreferences.new(PREFS)
		var b := DisplayPreferences.new(PREFS)
		var initial := a.config.duplicate()
		initial.ui_scale = 1.75
		_check("two stores cannot both create the file", a.save(initial) == OK and b.save(b.config) != OK)
		b.reload()
		var snapshot := DisplayPreferences.load_from(PREFS)
		var changed := initial.duplicate()
		var pending := initial.duplicate()
		changed.ui_scale = 1.25
		pending.master_volume = 0.35
		_check("first display edit succeeds", a.save(changed if scale_first else pending) == OK)
		var accepted := FileAccess.get_file_as_bytes(PREFS)
		snapshot.ui_scale = 1.5
		snapshot.master_volume = 0.25
		_check("stale display edits and static snapshots preserve the newer file",
			b.save(pending if scale_first else changed) != OK and b.config == initial
			and DisplayPreferences.save_to(PREFS, snapshot) != OK and FileAccess.get_file_as_bytes(PREFS) == accepted)
		b.reload()
		var reapplied := b.config.duplicate()
		reapplied.master_volume = 0.35
		reapplied.ui_scale = 1.25
		_check("reload then save preserves both edits", b.save(reapplied) == OK
			and DisplayPreferences.new(PREFS).config == reapplied)
	_reset()


func _test_transaction() -> void:
	_reset()
	var previous := PREFS + DisplayPreferences.PreferencesFile.PREVIOUS_SUFFIX
	var lock := PREFS + DisplayPreferences.PreferencesFile.LOCK_SUFFIX
	var store := DisplayPreferences.new(PREFS)
	var saved := store.config.duplicate(true)
	saved.master_volume = 0.35
	saved.ui_scale = 1.75
	saved.reduced_motion = true
	_check("save transaction baseline", store.save(saved) == OK)
	var baseline := FileAccess.get_file_as_bytes(PREFS)
	var changed := saved.duplicate(true)
	changed.master_volume = 0.25
	_check("hold display lock", DirAccess.make_dir_absolute(lock) == OK)
	_check("busy read and write preserve accepted bytes", not DisplayPreferences.load_from(PREFS).writable
		and store.save(changed) == ERR_BUSY and store.config.master_volume == 0.35
		and FileAccess.get_file_as_bytes(PREFS) == baseline)
	DirAccess.remove_absolute(lock)
	_check("simulate interrupted publication", DirAccess.rename_absolute(PREFS, previous) == OK)
	var partial := ConfigFile.new()
	partial.set_value("meta", "schema", DisplayPreferences.SCHEMA)
	_check("a partial file can still parse", partial.save(PREFS) == OK)
	var recovered := DisplayPreferences.load_from(PREFS)
	_check("load restores the full accepted file before reading", recovered.master_volume == 0.35
		and recovered.ui_scale == 1.75 and recovered.reduced_motion and not FileAccess.file_exists(previous)
		and FileAccess.get_file_as_bytes(PREFS) == baseline)
	_check("save can retry after recovery", store.save(changed) == OK and DisplayPreferences.load_from(PREFS).master_volume == 0.25)
	_check("retain previous bytes beside a future schema", DirAccess.rename_absolute(PREFS, previous) == OK)
	partial.set_value("meta", "schema", DisplayPreferences.SCHEMA + 1)
	_check("publish future fixture", partial.save(PREFS) == OK)
	var future := FileAccess.get_file_as_bytes(PREFS)
	_check("recovery respects display schema independently of flight schema", not DisplayPreferences.load_from(PREFS).writable
		and store.save(saved) == ERR_FILE_NO_PERMISSION and FileAccess.file_exists(previous)
		and FileAccess.get_file_as_bytes(PREFS) == future)
	DirAccess.remove_absolute(previous)
	_reset()


func _bad_file_preservation() -> void:
	_reset()
	var broken := "this is not [a config file\n"
	var file := FileAccess.open(PREFS, FileAccess.WRITE)
	file.store_string(broken)
	file.close()
	var store := DisplayPreferences.new(PREFS)
	_check("preserved unreadable display settings remain writable", store.writable and FileAccess.get_file_as_string(PREFS + ".bad") == broken
		and store.save(store.config) == OK)
	var second_bad := "[display]\nwindow_mode=\"borderless\"\n"
	file = FileAccess.open(PREFS, FileAccess.WRITE)
	file.store_string(second_bad)
	file.close()
	store = DisplayPreferences.new(PREFS)
	_check("second unreadable display settings preserve the first backup and receive a distinct backup",
		store.writable and FileAccess.file_exists(PREFS + ".bad") and FileAccess.file_exists(PREFS + ".bad.1")
		and FileAccess.get_file_as_string(PREFS + ".bad") == broken
		and FileAccess.get_file_as_string(PREFS + ".bad.1") == second_bad and not FileAccess.file_exists(PREFS))
	_check("second display recovery allows a new file", store.save(store.config) == OK)
	var third_bad := "[display]\nwindow_mode=\"windowed\"\n"
	file = FileAccess.open(PREFS, FileAccess.WRITE)
	file.store_string(third_bad)
	file.close()
	store = DisplayPreferences.new(PREFS)
	_check("third unreadable display settings preserve both earlier backups",
		store.writable and FileAccess.file_exists(PREFS + ".bad") and FileAccess.file_exists(PREFS + ".bad.1")
		and FileAccess.file_exists(PREFS + ".bad.2")
		and FileAccess.get_file_as_string(PREFS + ".bad") == broken
		and FileAccess.get_file_as_string(PREFS + ".bad.1") == second_bad
		and FileAccess.get_file_as_string(PREFS + ".bad.2") == third_bad and not FileAccess.file_exists(PREFS))
	_reset()
	var backup := ProjectSettings.globalize_path(PREFS + ".bad")
	_check("create blocked display backup directory", DirAccess.make_dir_absolute(backup) == OK)
	file = FileAccess.open(backup.path_join("marker"), FileAccess.WRITE)
	file.store_string("occupied")
	file.close()
	file = FileAccess.open(PREFS, FileAccess.WRITE)
	file.store_string(broken)
	file.close()
	store = DisplayPreferences.new(PREFS)
	_check("failed display backup protects the original", not store.writable and "will not be overwritten" in store.note
		and FileAccess.get_file_as_string(PREFS) == broken)
	var candidate: Dictionary = store.config.duplicate(true)
	candidate.opaque_panels = true
	_check("failed display backup refuses later saves", store.save(candidate) == ERR_FILE_NO_PERMISSION
		and candidate.opaque_panels and FileAccess.get_file_as_string(PREFS) == broken)
	DirAccess.remove_absolute(backup.path_join("marker"))
	DirAccess.remove_absolute(backup)


func _exhausted_backup_slots() -> void:
	# A separate directory contains all 1000 slots, without touching player settings.
	var root := "user://test_display_preferences_exhausted"
	var path := root.path_join("settings.cfg")
	_check("create exhausted-backup fixture directory", DirAccess.make_dir_recursive_absolute(root) == OK)
	for index in range(1000):
		var backup := path + ".bad" + ("" if index == 0 else ".%d" % index)
		var f := FileAccess.open(backup, FileAccess.WRITE)
		f.store_string("retained-%d" % index)
		f.close()
	var broken := "[display]\nwindow_mode=\"windowed\"\n"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(broken)
	f.close()
	var store := DisplayPreferences.new(path)
	_check("exhausted backup slots protect both original and retained files",
		not store.writable and FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) == broken
		and FileAccess.get_file_as_string(path + ".bad") == "retained-0"
		and FileAccess.get_file_as_string(path + ".bad.999") == "retained-999")
	_check("exhausted backup slots refuse later saves", store.save(store.config) == ERR_FILE_NO_PERMISSION)
	for index in range(1000):
		DirAccess.remove_absolute(path + ".bad" + ("" if index == 0 else ".%d" % index))
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(root)


func _relative_backup_symlink() -> void:
	var relative_root := "../tmp/test_display_preferences_relative_%d" % OS.get_process_id()
	var root := DirAccess.open(".").get_current_dir().path_join(relative_root).simplify_path()
	_check("create relative-path fixture directory", DirAccess.make_dir_recursive_absolute(root) == OK)
	var absolute := root.path_join("settings.cfg")
	var relative := relative_root.path_join("settings.cfg")
	var backup := absolute + ".bad"
	var parent := DirAccess.open(root)
	DirAccess.remove_absolute(backup)
	DirAccess.remove_absolute(absolute + ".bad.1")
	var broken := "[display]\nwindow_mode=\"windowed\"\n"
	var f := FileAccess.open(relative, FileAccess.WRITE)
	if f == null:
		_check("relative-path fixture can be written", false)
	else:
		f.store_string(broken)
		f.close()
		if parent.create_link(root.path_join("missing-target"), backup) == OK:
			var store := DisplayPreferences.new(relative)
			_check("relative backup skips a dangling symlink", store.writable and parent.is_link("settings.cfg.bad")
				and FileAccess.file_exists(absolute + ".bad.1")
				and FileAccess.get_file_as_string(absolute + ".bad.1") == broken)
		else:
			print("skip relative backup symlink: this host cannot create symbolic links")
	DirAccess.remove_absolute(backup)
	DirAccess.remove_absolute(absolute + ".bad.1")
	DirAccess.remove_absolute(absolute)
	DirAccess.remove_absolute(root)


func _directory_backup_symlinks() -> void:
	# Both stores share the backup policy; the link's target must remain untouched.
	var relative_root := "../tmp/test_settings_directory_link_%d" % OS.get_process_id()
	var root := DirAccess.open(".").get_current_dir().path_join(relative_root).simplify_path()
	var target := root.path_join("target")
	_check("create directory symlink fixture", DirAccess.make_dir_recursive_absolute(target) == OK)
	var marker_path := target.path_join("marker")
	var marker := FileAccess.open(marker_path, FileAccess.WRITE)
	if marker == null:
		_check("directory symlink marker can be written", false)
		return
	marker.store_string("target remains intact")
	marker.close()
	var parent := DirAccess.open(root)
	var broken := "this is not [a config file\n"
	for kind: String in ["display", "preferences"]:
		var relative := relative_root.path_join(kind + ".cfg")
		var absolute := root.path_join(kind + ".cfg")
		var backup := absolute + ".bad"
		var f := FileAccess.open(relative, FileAccess.WRITE)
		if f == null:
			_check(kind + " directory symlink fixture can be written", false)
			continue
		f.store_string(broken)
		f.close()
		if parent.create_link(target, backup) == OK:
			var loaded: Dictionary = DisplayPreferences.load_from(relative) if kind == "display" else Preferences.load_from(relative)
			_check(kind + " skips a directory symlink and preserves the original bytes",
				loaded.writable and parent.is_link(backup.get_file())
				and FileAccess.file_exists(absolute + ".bad.1")
				and FileAccess.get_file_as_bytes(absolute + ".bad.1") == broken.to_utf8_buffer()
				and not FileAccess.file_exists(absolute)
				and FileAccess.get_file_as_string(marker_path) == "target remains intact")
		else:
			print("skip %s directory backup symlink: this host cannot create symbolic links" % kind)
		DirAccess.remove_absolute(backup)
		DirAccess.remove_absolute(absolute + ".bad.1")
		DirAccess.remove_absolute(absolute)
	DirAccess.remove_absolute(marker_path)
	DirAccess.remove_absolute(target)
	DirAccess.remove_absolute(root)


func _independent_recovery() -> void:
	var chosen: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	chosen.merge({"window_mode": "borderless", "window_resolution": "1920x1080", "ui_scale": 1.5,
		"max_fps": 120, "vsync_mode": "disabled", "msaa_3d": 1, "reconstruction": "fsr2_quality",
		"fsr2_sharpness": 0.4, "scene_detail": "high", "birds": "few", "balloon_model": "detailed", "mountain_rainbow": false, "morning_mist": "light", "night_vision": "off", "parked_enabled": false, "parked_detail": "lightweight", "opaque_panels": true,
		"reduced_motion": true, "home_camera_motion": false, "menu_volume": 0.2, "master_volume": 0.3,
		"aircraft_lighting_quality": "high", "skin_quality": "medium", "camera_fov": 60}, true)
	var cases := [
		["display", "window_mode", "fullscreen"], ["display", "window_resolution", "1024x768"],
		["display", "ui_scale", 1.13], ["graphics", "max_fps", 75],
		["graphics", "vsync_mode", "adaptive"], ["graphics", "msaa_3d", 4],
		["graphics", "reconstruction", "unknown"], ["graphics", "fsr2_sharpness", 2.0],
		["graphics", "parked_detail", "invalid"], ["field", "parked_enabled", 0],
		["graphics", "skin_quality", "extreme"],
		["graphics", "mountain_rainbow", "invalid"], ["graphics", "advanced_glass", "invalid"], ["graphics", "balloon_model", "invalid"], ["graphics", "scene_detail", "unknown"], ["graphics", "scene_lights", 1], ["graphics", "birds", "unknown"], ["graphics", "morning_mist", "unknown"], ["graphics", "night_vision", "unknown"],
		["accessibility", "opaque_panels", "yes"], ["accessibility", "reduced_motion", "yes"],
		["accessibility", "home_camera_motion", "false"],
		["audio", "menu_volume", -0.1], ["audio", "master_volume", 1.1],
	]
	for item: Array in cases:
		var section: String = item[0]
		var key: String = item[1]
		_check("write baseline for invalid " + key, DisplayPreferences.save_to(PREFS, chosen) == OK)
		var cfg := ConfigFile.new()
		var loaded_ok: bool = cfg.load(PREFS) == OK
		cfg.set_value(section, key, item[2])
		_check("write invalid " + key, loaded_ok and cfg.save(PREFS) == OK)
		var expected: Dictionary = chosen.duplicate(true)
		expected[key] = DisplayPreferences.DEFAULTS[key]
		var store := DisplayPreferences.new(PREFS)
		_check("only invalid " + key + " falls back", store.config == expected and store.writable
			and store.note.contains("invalid display values were replaced with defaults"))
		_check("recovered " + key + " persists with other choices", store.save(store.config) == OK
			and DisplayPreferences.new(PREFS).config == expected)
	_check("write baseline for multiple invalid values", DisplayPreferences.save_to(PREFS, chosen) == OK)
	var multiple := ConfigFile.new()
	var multiple_loaded: bool = multiple.load(PREFS) == OK
	multiple.set_value("display", "window_resolution", "1024x768")
	multiple.set_value("audio", "master_volume", 1.1)
	_check("write multiple invalid values", multiple_loaded and multiple.save(PREFS) == OK)
	var multiple_expected: Dictionary = chosen.duplicate(true)
	multiple_expected.window_resolution = DisplayPreferences.DEFAULTS.window_resolution
	multiple_expected.master_volume = DisplayPreferences.DEFAULTS.master_volume
	var multiple_store := DisplayPreferences.new(PREFS)
	_check("multiple invalid values recover without resetting other choices", multiple_store.config == multiple_expected)
	_check("multiple recovered values persist with other choices", multiple_store.save(multiple_store.config) == OK
		and DisplayPreferences.new(PREFS).config == multiple_expected)


func _test_gpu_defaults() -> void:
	_reset()
	var previous := DisplayPreferences.first_run_defaults
	var flagship := AutoGraphicsPolicy.first_run("NVIDIA GeForce RTX 5090", "Windows", 1.0, 60.0,
		{screen = Vector2i(2560, 1440), cpu_threads = 16, forward_plus = true})
	var integrated := AutoGraphicsPolicy.first_run("Intel(R) UHD Graphics 630", "Windows", 1.0, 60.0,
		{screen = Vector2i(1366, 768), cpu_threads = 8, forward_plus = false})
	DisplayPreferences.first_run_defaults = flagship
	var store := DisplayPreferences.new(PREFS)
	_check("fresh renderer uses and stores GPU defaults", store.apply_gpu_defaults(true) == OK
		and store.config.msaa_3d == Viewport.MSAA_8X and store.config.shadow_quality == "ultra")
	store = DisplayPreferences.new(PREFS)
	_check("flagship grass and Ultra ground survive restart", store.config.interactive_grass == "high" and store.config.ground_detail == "ultra")
	var manual := store.config.duplicate()
	manual.interactive_grass = "off"
	manual.msaa_3d = Viewport.MSAA_2X
	manual.window_mode = "windowed"
	manual.window_resolution = "1600x900"
	_check("manual antialiasing and window choice are saved", store.save(manual) == OK)
	store = DisplayPreferences.new(PREFS)
	_check("a saved opt-out survives automatic refresh on a flagship",
		store.apply_gpu_defaults(false) == OK and store.config.interactive_grass == "off" and store.config.ground_detail == "ultra")
	DisplayPreferences.first_run_defaults = integrated
	_check("a new GPU updates automatic shadows but preserves manual MSAA and window dimensions",
		store.apply_gpu_defaults(false) == OK and store.config.msaa_3d == Viewport.MSAA_2X
		and store.config.shadow_quality == "low" and store.config.shadow_technique == "projected"
		and store.config.window_mode == "windowed" and store.config.window_resolution == "1600x900")
	_check("the new settings survive a relaunch", DisplayPreferences.new(PREFS).config == store.config)
	# The user had released MSAA. A failed Keep must leave it manual on disk and in this session.
	store.writable = false
	_check("a failed Restore keeps the current choices",
		store.save_gpu_defaults(DisplayPreferences.recommended_defaults()) == ERR_FILE_NO_PERMISSION
		and store.config.msaa_3d == Viewport.MSAA_2X)
	store.writable = true
	DisplayPreferences.first_run_defaults = flagship
	_check("a later successful auto update leaves the failed Restore's manual choice intact",
		store.apply_gpu_defaults(false) == OK and store.config.msaa_3d == Viewport.MSAA_2X
		and store.config.shadow_quality == "ultra")
	_check("a kept Restore opts the manual field back in", store.save_gpu_defaults(DisplayPreferences.recommended_defaults()) == OK)
	store = DisplayPreferences.new(PREFS)
	DisplayPreferences.first_run_defaults = integrated
	store.writable = false
	_check("unwritable storage still uses the new GPU's settings for this session",
		store.apply_gpu_defaults(false) == ERR_FILE_NO_PERMISSION and store.config.msaa_3d == Viewport.MSAA_DISABLED
		and DisplayPreferences.new(PREFS).config.msaa_3d == Viewport.MSAA_8X)
	store = DisplayPreferences.new(PREFS)
	_check("the next writable launch persists the recovered recommendation",
		store.apply_gpu_defaults(false) == OK and DisplayPreferences.new(PREFS).config.msaa_3d == Viewport.MSAA_DISABLED)

	_reset()
	_check("a legacy profile with coincidentally matching values is saved", DisplayPreferences.save_to(PREFS, store.config) == OK)
	var legacy := DisplayPreferences.new(PREFS)
	var original := FileAccess.get_file_as_string(PREFS)
	DisplayPreferences.first_run_defaults = flagship
	_check("a legacy profile keeps all saved fields and bytes until it opts in",
		legacy.apply_gpu_defaults(false) == OK and legacy.config == store.config and FileAccess.get_file_as_string(PREFS) == original)

	# GFX-IGPU-01: a recommendation-following file from before render_scale adopts the new recommendation;
	# a saved render scale and files without ownership metadata stay as they are.
	DisplayPreferences.first_run_defaults = integrated
	for case: Array in [["predates", false, 75], ["manual", true, 100]]:
		_reset()
		var older := ConfigFile.new()
		older.set_value("meta", "schema", 1)
		older.set_value("meta", DisplayPreferences.GPU_DEFAULTS_KEY, {"msaa_3d": Viewport.MSAA_DISABLED})
		older.set_value("graphics", "msaa_3d", Viewport.MSAA_DISABLED)
		if case[1]:
			older.set_value("graphics", "render_scale", 100)
		older.save(PREFS)
		var upgraded := DisplayPreferences.new(PREFS)
		_check("an owned profile that %s render scale ends at %d %%" % [case[0], case[2]],
			upgraded.apply_gpu_defaults(false) == OK and upgraded.config.render_scale == case[2]
			and DisplayPreferences.new(PREFS).config.render_scale == case[2])
	_reset()
	var unowned := ConfigFile.new()
	unowned.set_value("meta", "schema", 1)
	unowned.set_value("graphics", "msaa_3d", Viewport.MSAA_DISABLED)
	unowned.save(PREFS)
	var kept := DisplayPreferences.new(PREFS)
	_check("a profile without ownership metadata keeps full render scale",
		kept.apply_gpu_defaults(false) == OK and kept.config.render_scale == 100)
	DisplayPreferences.first_run_defaults = previous


func _test_dynamic_resolution_gpu_defaults() -> void:
	_reset()
	var previous := DisplayPreferences.first_run_defaults
	var supported := {dynamic_resolution_supported = true}
	var uhd := "Intel(R) UHD Graphics 630"
	for adapter: String in [uhd, "NVIDIA GeForce GT 1030", "Apple M1"]:
		var settings := AutoGraphicsPolicy.first_run(adapter, "", 1.0, 60.0, supported)
		_check("%s gets the adaptive target and a usable ceiling" % adapter,
			settings.get("dynamic_resolution_fps") == 30 and settings.get("render_scale") == 85)
	for adapter: String in ["NVIDIA GeForce RTX 3090", "llvmpipe", "Unknown adapter"]:
		var settings := AutoGraphicsPolicy.first_run(adapter, "", 1.0, 60.0, supported)
		_check("%s keeps a fixed scale by default" % adapter, not settings.has("dynamic_resolution_fps"))
	var fixed := AutoGraphicsPolicy.first_run(uhd, "Linux")
	_check("UHD 630 with unavailable GPU timing keeps the fixed 75% recommendation",
		fixed.get("render_scale") == 75 and not fixed.has("dynamic_resolution_fps"))
	var metalfx := {dynamic_resolution_supported = true, metalfx_spatial_available = true}
	_check("Retina with MetalFX available keeps the automatic upscaler",
		not AutoGraphicsPolicy.first_run("Apple M1", "macOS", 2.0, 60.0, metalfx).has("dynamic_resolution_fps"))
	_check("Apple M1 on a standard screen remains eligible for the adaptive default",
		AutoGraphicsPolicy.first_run("Apple M1", "macOS", 1.0, 60.0, metalfx).get("dynamic_resolution_fps") == 30)
	DisplayPreferences.first_run_defaults = fixed
	var store := DisplayPreferences.new(PREFS)
	_check("a first run without native timing persists the fixed profile",
		store.apply_gpu_defaults(true) == OK and store.config.dynamic_resolution_fps == 0)
	var adaptive := AutoGraphicsPolicy.first_run(uhd, "Linux", 1.0, 60.0, supported)
	DisplayPreferences.first_run_defaults = adaptive
	_check("gaining native timing leaves the existing Off and 75% ceiling intact",
		store.apply_gpu_defaults(false) == OK and store.config.dynamic_resolution_fps == 0
		and store.config.render_scale == 75)
	_check("Restore opts the existing profile into the new adaptive recommendation",
		store.save_gpu_defaults(DisplayPreferences.recommended_defaults()) == OK
		and store.config.dynamic_resolution_fps == 30 and store.config.render_scale == 85)
	_reset()
	store = DisplayPreferences.new(PREFS)
	_check("fresh supported profiles persist the full adaptive bundle",
		store.apply_gpu_defaults(true) == OK and DisplayPreferences.new(PREFS).config == store.config
		and store.config.dynamic_resolution_fps == 30 and store.config.render_scale == 85
		and store.config.reconstruction == "auto")
	DisplayPreferences.first_run_defaults = fixed
	_check("loss of native timing preserves the saved target and its ceiling",
		store.apply_gpu_defaults(false) == OK and store.config.dynamic_resolution_fps == 30
		and store.config.render_scale == 85)
	DisplayPreferences.first_run_defaults = adaptive
	store = DisplayPreferences.new(PREFS)
	_check("restored timing retains a working range after reload",
		store.apply_gpu_defaults(false) == OK and store.config.dynamic_resolution_fps == 30
		and store.config.render_scale == 85)
	var manual := store.config.duplicate()
	manual.dynamic_resolution_fps = 0
	manual.render_scale = 100
	manual.reconstruction = "native"
	_check("saved Off, ceiling and upscaler survive supported launch and reload",
		store.save(manual) == OK and store.apply_gpu_defaults(false) == OK
		and DisplayPreferences.new(PREFS).config == manual)
	DisplayPreferences.first_run_defaults = previous


func _test_independent_field_details() -> void:
	_reset()
	var previous := DisplayPreferences.first_run_defaults
	DisplayPreferences.first_run_defaults = AutoGraphicsPolicy.first_run("Intel(R) UHD Graphics 630", "Linux")
	var store := DisplayPreferences.new(PREFS)
	_check("a legacy field defaults to full detail", store.config.tree_detail == "full" and store.config.ground_detail == "full")
	_check("fresh profile persists independent simple choices",
		store.apply_gpu_defaults(true) == OK and store.config.tree_detail == "simple" and store.config.ground_detail == "simple")
	_check("the lightweight GPU starts with the mountain rainbow unchecked", not store.config.mountain_rainbow)
	_check("the lightweight GPU starts with advanced glass disabled", not store.config.advanced_glass)
	var manual := store.config.duplicate()
	manual.tree_detail = "off"
	manual.mountain_rainbow = true
	manual.advanced_glass = true
	_check("manual tree, rainbow and glass choices persist independently of ground detail",
		store.save(manual) == OK and DisplayPreferences.new(PREFS).config == manual)
	manual.ground_detail = "ultra"
	_check("Ultra ground saves independently of tree detail",
		store.save(manual) == OK and DisplayPreferences.new(PREFS).config == manual)
	manual.ground_detail = "invalid"
	_check("invalid ground detail is rejected without losing tree choice",
		store.save(manual) == ERR_INVALID_DATA and DisplayPreferences.new(PREFS).config.tree_detail == "off")
	var older := ConfigFile.new()
	older.load(PREFS)
	older.erase_section_key("graphics", "mountain_rainbow")
	older.erase_section_key("graphics", "advanced_glass")
	for enabled: bool in [true, false]:
		older.set_value("graphics", "interactive_grass", enabled)
		older.set_value("meta", "gpu_defaults", {"interactive_grass": enabled})
		older.set_value("meta", "gpu_review", {adapter = "test", undo = {"interactive_grass": not enabled}})
		older.save(PREFS)
		var owned := {}
		var review := {}
		var migrated := DisplayPreferences.load_from(PREFS, owned, review)
		var expected := "high" if enabled else "off"
		_check("legacy grass switch, ownership and undo migrate together", migrated.interactive_grass == expected
			and owned.get("interactive_grass") == expected and review.undo.get("interactive_grass") == ("off" if enabled else "high"))
	older.load(PREFS)
	older.erase_section_key("meta", "gpu_defaults")
	older.erase_section_key("meta", "gpu_review")
	older.erase_section_key("graphics", "interactive_grass")
	older.save(PREFS)
	for adapter: String in ["Intel(R) UHD Graphics 630", "Apple M1 (Apple7)", "NVIDIA GeForce RTX 3090"]:
		DisplayPreferences.first_run_defaults = AutoGraphicsPolicy.first_run(adapter)
		var expected := adapter != "Intel(R) UHD Graphics 630"
		_check("missing rainbow and glass options and Restore use the hardware default for " + adapter,
			DisplayPreferences.new(PREFS).config.mountain_rainbow == expected
			and DisplayPreferences.recommended_defaults().mountain_rainbow == expected
			and DisplayPreferences.new(PREFS).config.advanced_glass == expected
			and DisplayPreferences.recommended_defaults().advanced_glass == expected)
	DisplayPreferences.first_run_defaults = AutoGraphicsPolicy.first_run("NVIDIA GeForce RTX 3090", "Linux")
	var legacy := DisplayPreferences.new(PREFS)
	_check("legacy Ultra ground alone does not retroactively enable grass",
		legacy.apply_gpu_defaults(false) == OK and legacy.config.ground_detail == "ultra"
		and legacy.config.interactive_grass == "off" and DisplayPreferences.recommended_defaults().interactive_grass == "high")
	DisplayPreferences.first_run_defaults = previous


func _test_adapter_review() -> void:
	_reset()
	var previous := DisplayPreferences.first_run_defaults
	var integrated := AutoGraphicsPolicy.first_run("Intel(R) UHD Graphics 630", "Windows", 1.0, 60.0,
		{compatibility_adaptation_supported = true})
	DisplayPreferences.first_run_defaults = integrated
	var store := DisplayPreferences.new(PREFS)
	_check("first GPU identity and automatic ownership are saved together", store.apply_gpu_defaults(true, "uhd 630") == OK)
	var manual := store.config.duplicate()
	manual.max_fps = 60
	manual.tree_detail = "off"
	_check("manual cap and trees release ownership", store.save(manual) == OK)
	DisplayPreferences.first_run_defaults = AutoGraphicsPolicy.first_run("NVIDIA GeForce RTX 3090", "Windows", 1.0, 60.0,
		{compatibility_adaptation_supported = true})
	var original := FileAccess.get_file_as_string(PREFS)
	store = DisplayPreferences.new(PREFS)
	_check("different GPU keeps disk and running choices until review", store.apply_gpu_defaults(false, "rtx 3090") == OK
		and store.config == manual and FileAccess.get_file_as_string(PREFS) == original)
	_check("manual Compatibility support preserves the old target until the new GPU recommendation is kept",
		store.config.dynamic_resolution_fps == 30 and store.config.render_scale == 75
		and DisplayPreferences.recommended_defaults().dynamic_resolution_fps == 0)
	var changes := store.adapter_review_changes()
	_check("preview proposes the untouched GPU bundle and preserves manual settings", changes.get("render_scale") == 100
		and changes.get("dynamic_resolution_fps") == 0 and changes.get("scene_detail") == "auto"
		and changes.get("ground_detail") == "ultra" and changes.get("interactive_grass") == "high"
		and changes.get("mountain_rainbow") == true
		and changes.get("advanced_glass") == true
		and not changes.has("max_fps") and not changes.has("tree_detail"))
	var accepted := manual.merged(changes, true)
	store.writable = false
	_check("failed Keep preserves the complete pending review", store.save_adapter_review(accepted, false) == ERR_FILE_NO_PERMISSION
		and store.config == manual and store.adapter_review_changes() == changes)
	store.writable = true
	_check("kept review stores only permitted changes", store.save_adapter_review(accepted, false) == OK and store.config == accepted)
	store = DisplayPreferences.new(PREFS)
	store.apply_gpu_defaults(false, "rtx 3090")
	_check("accepted review survives restart and offers undo", store.config == accepted and store.adapter_review_changes().is_empty()
		and store.adapter_review_changes(true).get("render_scale") == 75
		and store.adapter_review_changes(true).get("interactive_grass") == "off")
	var edited := accepted.duplicate()
	edited.ground_detail = "simple"
	store.save(edited)
	var undo := store.adapter_review_changes(true)
	_check("undo respects a later manual edit", not undo.has("ground_detail") and not undo.has("tree_detail"))
	_check("undo survives another restart on the same GPU", store.save_adapter_review(edited.merged(undo, true), true) == OK)
	store = DisplayPreferences.new(PREFS)
	store.apply_gpu_defaults(false, "rtx 3090")
	_check("reverted values stay chosen", store.config == manual and store.adapter_review_changes(true).is_empty())
	DisplayPreferences.first_run_defaults = previous


func _reset() -> void:
	for path: String in [PREFS, PREFS + ".bad", PREFS + ".bad.1", PREFS + ".bad.2"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if passed:
		return
	_failures += 1
	push_error("display preferences: %s" % label)
