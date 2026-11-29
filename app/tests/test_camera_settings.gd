# CAM-17/29: camera preferences and orbit controls (docs/plans/camera-views.md).
#   - display.cfg [camera] round trip; a bad value falls back alone; files without the section keep defaults;
#   - a flight's start applies every preference; a change in Settings applies only what changed;
#   - the pilot FOV setting widens/narrows the law's ceiling smoothly; orbit sensitivity, inversion and easing;
#   - Settings' Camera page: every option, a live preview to the flight and Keep to display.cfg.
# Run: godot --headless --path . --script res://tests/test_camera_settings.gd
extends SceneTree

const Spec := preload("res://spec.gd")
const PilotCamera := preload("res://render/pilot_camera.gd")
const CameraRig := preload("res://render/camera/camera_rig.gd")
const CameraSettings := preload("res://render/camera/camera_settings.gd")
const OrbitView := preload("res://render/camera/orbit_view.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const SettingsScreen := preload("res://ui/settings_screen.gd")
const ScreenStack := preload("res://ui/screen_stack.gd")

const SPAN := 1.524

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_validation()
	_file_round_trip()
	_rig_application()
	_orbit_controls()
	await _settings_focus_lifetime()
	await _settings_page()
	print("all %d camera settings checks passed" % _count if _failures == 0 else "%d of %d failed" % [_failures, _count])
	quit(1 if _failures > 0 else 0)


func _validation() -> void:
	_check("defaults validate", CameraSettings.errors(CameraSettings.DEFAULTS).is_empty())
	_check("an empty dictionary means the defaults", CameraSettings.normalized({}) == CameraSettings.DEFAULTS)
	for bad: Dictionary in [{camera_view = "cockpit"}, {camera_fov = 51}, {camera_fov = "50"}, {camera_auto_zoom = 1},
			{camera_zoom_law = "fisheye"}, {camera_horizon_bias = "on"}, {camera_overhead_smoothing = 0}, {camera_magnifier = "big"},
			{camera_chase_distance = 3.0}, {camera_sensitivity = -1.0}, {camera_invert_y = "yes"}]:
		_check("rejects %s" % str(bad), not CameraSettings.errors(bad).is_empty())
	_check("an integer multiplier is accepted (1 = 100 %)", CameraSettings.errors({camera_sensitivity = 1}).is_empty())


func _file_round_trip() -> void:
	var path := "user://test_camera_settings_display.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var store := DisplayPreferences.new(path)
	_check("no file: camera defaults", CameraSettings.normalized(store.config) == CameraSettings.DEFAULTS)
	var prior := ConfigFile.new()
	prior.set_value("meta", "schema", DisplayPreferences.SCHEMA)
	for saved_fov: int in [65, 75, 90]:
		prior.set_value("camera", "onboard_hfov", saved_fov)
		prior.save(path)
		_check("a previously saved %d degree lens remains explicit" % saved_fov, DisplayPreferences.load_from(path).camera_onboard_hfov == saved_fov)
	var draft := store.config.duplicate(true)
	draft.merge({camera_view = "chase", camera_fov = 35, camera_auto_zoom = false, camera_chase_distance = 1.25,
		camera_sensitivity = 0.5, camera_invert_y = true, camera_zoom_law = "gentle", camera_horizon_bias = true,
		camera_overhead_smoothing = true}, true)
	_check("a camera draft saves", store.save(draft) == OK)
	var loaded := DisplayPreferences.load_from(path)
	_check("round trip keeps every camera value", CameraSettings.normalized(loaded) == CameraSettings.normalized(draft), str(CameraSettings.normalized(loaded)))
	var revision := "a".repeat(64)
	var optics := draft.duplicate(true)
	_check("independent local optics accept only installed control kinds",
		CameraSettings.set_mount_option(optics, "extra", revision, "front", "camera_gimbal_sensitivity", 1.5)
		and CameraSettings.set_mount_option(optics, "extra", revision, "tail", "camera_onboard_hfov", 65)
		and not CameraSettings.set_mount_option(optics, "extra", revision, "tail", "camera_gimbal_mode", "manual")
		and not CameraSettings.set_mount_option(optics, "extra", revision, "front", "camera_glass_strength", 75))
	_check("mount overrides survive a saved settings reload", store.save(optics) == OK
		and DisplayPreferences.load_from(path).camera_fpv_mount_settings == optics.camera_fpv_mount_settings)
	var creator_key := "creator:" + "c".repeat(64)
	var with_offset := optics.duplicate(true)
	var option := CameraSettings.CREATOR_ADVANCE
	_check("only a pinned Creator front accepts millimetres", not CameraSettings.set_mount_option(with_offset, "extra", revision, "front", option, 30)
		and not CameraSettings.set_mount_option(with_offset, creator_key, revision, "tail", option, 30)
		and not CameraSettings.set_mount_option(with_offset, creator_key, revision, "front", option, 101)
		and not CameraSettings.set_mount_option(with_offset, creator_key, revision, "front", option, 2.5)
		and CameraSettings.set_mount_option(with_offset, creator_key, revision, "front", option, 30))
	var stored := ConfigFile.new()
	stored.load(path)
	_check("ordinary camera overrides retain the v1 file contract", is_same(stored.get_value("fpv_mounts", "schema"), 1))
	_check("advanced Creator mount saves through the same store", store.save(with_offset) == OK)
	stored.load(path)
	_check("v2 pins the offset to its placement; older readers protect this section", is_same(stored.get_value("fpv_mounts", "schema"), 2)
		and CameraSettings.mount_overrides(DisplayPreferences.load_from(path), creator_key, revision, "front").get(option) == 30
		and CameraSettings.mount_overrides(DisplayPreferences.load_from(path), creator_key, "b".repeat(64), "front").is_empty())
	stored.set_value("fpv_mounts", "schema", 1)
	stored.save(path)
	_check("a v1 section cannot inject a Creator offset", CameraSettings.mount_overrides(DisplayPreferences.load_from(path), creator_key, revision, "front").is_empty())
	_check("zero erases only the offset and returns the saved section to v1",
		CameraSettings.set_mount_option(with_offset, creator_key, revision, "front", option, 0) and store.save(with_offset) == OK
		and DisplayPreferences.load_from(path).camera_fpv_mount_settings == optics.camera_fpv_mount_settings)
	stored.load(path)
	var mixed: Dictionary = stored.get_value("fpv_mounts", "settings")
	mixed.extra[revision].front.camera_onboard_hfov = -1
	stored.set_value("fpv_mounts", "settings", mixed)
	stored.save(path)
	var salvaged := DisplayPreferences.load_from(path)
	_check("one corrupt field preserves the other aircraft optics", salvaged.camera_fpv_mount_settings == optics.camera_fpv_mount_settings
		and "mount overrides" in salvaged.note and salvaged.camera_fov == draft.camera_fov)
	for unsupported: Variant in [3, 1.0, 2.0, "1"]:
		stored.set_value("fpv_mounts", "schema", unsupported)
		stored.save(path)
		var protected_bytes := FileAccess.get_file_as_bytes(path)
		var guarded := DisplayPreferences.new(path)
		_check("future or wrong-type mount schema %s survives both save paths" % var_to_str(unsupported),
			not guarded.writable and guarded.save(draft) == ERR_FILE_NO_PERMISSION
			and DisplayPreferences.save_to(path, draft) == ERR_FILE_NO_PERMISSION and protected_bytes == FileAccess.get_file_as_bytes(path))
	stored.erase_section("fpv_mounts")
	stored.save(path)
	var fpv := draft.duplicate()
	fpv.camera_view = "fpv"
	_check("FPV first-view preference round trips", store.save(fpv) == OK and DisplayPreferences.load_from(path).camera_view == "fpv")
	store.save(draft)
	var cfg := ConfigFile.new()
	cfg.load(path)
	_check("stored under [camera]", cfg.get_value("camera", "fov") == 35 and cfg.get_value("camera", "view") == "chase")
	cfg.set_value("camera", "fov", 999)
	cfg.save(path)
	loaded = DisplayPreferences.load_from(path)
	_check("one bad camera value falls back alone", loaded.camera_fov == CameraSettings.DEFAULTS.camera_fov
		and loaded.camera_view == "chase" and loaded.camera_sensitivity == 0.5 and "camera fov" in str(loaded.note), str(loaded.note))
	_check("other display settings survive a bad camera value", loaded.window_mode == draft.window_mode and loaded.msaa_3d == draft.msaa_3d)
	cfg.erase_section("camera")
	cfg.save(path)
	_check("a file from before CAM-17 keeps the camera defaults", CameraSettings.normalized(DisplayPreferences.load_from(path)) == CameraSettings.DEFAULTS)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _rig_application() -> void:
	var cam := PilotCamera.create(root, { north = 0.0, east = 0.0, down = 0.0, eye_height = 1.7 })
	var rig := CameraRig.new(cam, SPAN)
	var prefs := CameraSettings.normalized({camera_view = "orbit", camera_fov = 35, camera_auto_zoom = false,
		camera_chase_distance = 0.8, camera_sensitivity = 1.5, camera_invert_y = true})
	CameraSettings.apply_at_start(rig, prefs)
	_check("start: first view, auto-zoom, chase distance, FOV and orbit controls", rig.view == "orbit" and not rig.auto_zoom
		and is_equal_approx(rig.chase.zoom, 0.8) and rig.base_fov == 35.0 and rig.orbit.sensitivity == 1.5 and rig.orbit.invert_y)
	_check("start: pilot aids stay off by default", rig.zoom_law == "constant" and not rig.horizon_bias and not rig.overhead_smoothing)
	var aids := prefs.duplicate()
	aids.merge({camera_zoom_law = "gentle", camera_horizon_bias = true, camera_overhead_smoothing = true}, true)
	CameraSettings.apply_changes(rig, prefs, aids)
	_check("pilot aids apply live", rig.zoom_law == "gentle" and rig.horizon_bias and rig.overhead_smoothing)
	CameraSettings.apply_changes(rig, aids, prefs)
	# In flight the pilot changes view and turns auto-zoom on; a Settings change of the FOV must not undo either.
	rig.set_view("pilot")
	rig.toggle_auto_zoom()
	var changed := prefs.duplicate()
	changed.camera_fov = 45
	CameraSettings.apply_changes(rig, prefs, changed)
	_check("a live FOV change keeps the pilot's own view and Z state", rig.view == "pilot" and rig.auto_zoom and rig.base_fov == 45.0)
	rig.toggle_auto_zoom() # the pilot turns it off again (Z)
	var zoomed := changed.duplicate()
	zoomed.camera_auto_zoom = true
	CameraSettings.apply_changes(rig, changed, zoomed)
	_check("a live auto-zoom change applies", rig.auto_zoom)
	CameraSettings.apply_changes(rig, zoomed, changed)
	_check("and turning it off in Settings turns it off", not rig.auto_zoom)
	# The FOV ceiling: with auto-zoom off the pilot view shows the base FOV, reached smoothly after a change.
	var target := Vector3(0, 30, -60)
	var airplane := Transform3D(Basis.IDENTITY, target)
	for i in 240:
		rig.update(target, airplane, Basis.IDENTITY, 1.0 / 60.0, false, Callable())
	_check("pilot view shows the 45° setting", absf(cam.fov - 45.0) < 0.01, "%.3f" % cam.fov)
	rig.set_base_fov(30.0)
	rig.update(target, airplane, Basis.IDENTITY, 1.0 / 60.0, false, Callable())
	var first := cam.fov
	for i in 240:
		rig.update(target, airplane, Basis.IDENTITY, 1.0 / 60.0, false, Callable())
	_check("a new FOV setting is reached smoothly (no jump on the first frame)", absf(first - 45.0) < 1.0 and absf(cam.fov - 30.0) < 0.01, "%.3f then %.3f" % [first, cam.fov])
	# With auto-zoom on, the setting is the law's ceiling: a close airplane sees it, a far one the law's narrower FOV.
	rig.auto_zoom = true
	rig.update(target, airplane, Basis.IDENTITY, 1.0 / 60.0, false, Callable())
	_check("auto-zoom never widens past the setting", cam.fov <= 30.0 + 1e-3, "%.3f" % cam.fov)
	var far := Vector3(0, 60, -400)
	rig.update(far, Transform3D(Basis.IDENTITY, far), Basis.IDENTITY, 1.0 / 60.0, false, Callable())
	_check("far airplane: the law narrows below the setting", cam.fov < 30.0 - 5.0, "%.3f" % cam.fov)
	rig.reset_view()
	_check("Backspace keeps the setting (it resets zoom, not the FOV)", rig.base_fov == 30.0)
	rig.set_fpv_hfov_preference(75)
	_check("preference may arrive before the mount", rig.set_fpv_mount(Transform3D.IDENTITY, 90.0, 0.02) and rig.set_view("fpv"))
	rig.update(target, airplane, Basis.IDENTITY, 0.0, false, Callable())
	var cuts: int = root.get_meta(CameraRig.Reconstruction.HISTORY_RESET_META).notifications
	var aspect := root.get_visible_rect().size.aspect()
	_check("shared rig applies the startup projection", is_equal_approx(cam.fov, CameraRig.CameraMath.vertical_fov(75.0, aspect)))
	rig.set_fpv_hfov_preference(135)
	rig.update(target, airplane, Basis.IDENTITY, 0.0, false, Callable())
	rig.set_fpv_hfov_preference(0)
	rig.update(target, airplane, Basis.IDENTITY, 0.0, false, Callable())
	_check("wide and default share the admitted lens with one cut", root.get_meta(CameraRig.Reconstruction.HISTORY_RESET_META).notifications == cuts + 1
		and is_equal_approx(cam.fov, CameraRig.CameraMath.vertical_fov(90.0, aspect)))
	rig.set_fpv_hfov_preference(75)
	rig.clear_fpv_mount()
	_check("a replacement revalidates the saved preference against its own ceiling",
		rig.set_fpv_mount(Transform3D.IDENTITY, 68.0, 0.02) and rig.set_view("fpv"))
	rig.update(target, airplane, Basis.IDENTITY, 0.0, false, Callable())
	_check("replacement respects its narrower projection", is_equal_approx(cam.fov, CameraRig.CameraMath.vertical_fov(68.0, aspect)))
	cam.free()


func _orbit_controls() -> void:
	var orbit := OrbitView.new()
	orbit.configure(SPAN)
	var start := orbit.elevation_deg
	orbit.rotate(Vector2(0, 10))
	var down := orbit.elevation_deg - start
	orbit.reset()
	orbit.invert_y = true
	orbit.rotate(Vector2(0, 10))
	_check("invert flips the vertical drag", is_equal_approx(orbit.elevation_deg - start, -down) and down != 0.0)
	orbit.reset()
	orbit.invert_y = false
	orbit.sensitivity = 2.0
	orbit.rotate(Vector2(10, 0))
	_check("sensitivity scales the turn", is_equal_approx(orbit.azimuth_deg, -10.0 * OrbitView.DEGREES_PER_PIXEL * 2.0))
	# Easing: a wheel notch moves the camera over a few frames instead of in one jump; 98 % of the move in 0.3 s.
	orbit.reset()
	var target := Vector3(0, 30, 0)
	var before: Vector3 = orbit.update(target, Callable(), 1.0 / 60.0).position
	orbit.dolly(0.5)
	var first: Vector3 = orbit.update(target, Callable(), 1.0 / 60.0).position
	var settled := first
	for i in 17:
		settled = orbit.update(target, Callable(), 1.0 / 60.0).position
	var full := before.distance_to(target) * 0.5
	_check("a dolly eases: the first frame covers a fraction of the move", before.distance_to(first) < 0.3 * full, "%.3f of %.3f" % [before.distance_to(first), full])
	_check("and covers 98 % of it within 0.3 s", absf(settled.distance_to(target) - orbit.distance) < 0.02 * full, "%.3f m left" % absf(settled.distance_to(target) - orbit.distance))
	_check("easing across ±180° turns the short way", _short_way())


func _short_way() -> bool:
	var orbit := OrbitView.new()
	orbit.configure(SPAN)
	orbit.azimuth_deg = 170.0
	orbit.snap()
	orbit.azimuth_deg = -170.0
	var target := Vector3.ZERO
	var placed: Dictionary = orbit.update(target, Callable(), 1.0 / 60.0)
	var heading := rad_to_deg(atan2((placed.position as Vector3).x, -(placed.position as Vector3).z))
	return absf(angle_difference(deg_to_rad(heading), deg_to_rad(170.0))) < deg_to_rad(20.0) and absf(heading) > 160.0


## Exercise the same stack handoff as the quad, blimp and garage: Settings can close
## before its deferred category focus runs, leaving its controls alive but detached.
func _settings_focus_lifetime() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	root.add_child(viewport)
	var opener := Button.new()
	viewport.add_child(opener)
	opener.grab_focus()
	var stack := ScreenStack.new(viewport)
	var store := DisplayPreferences.new("user://test_camera_focus_lifetime.cfg")
	var fast := SettingsScreen.new(store, "en")
	fast.open_camera_category()
	stack.push("settings", fast, opener)
	stack.pop(false)
	await process_frame
	_check("rapid Settings close preserves the invoking control's focus", opener.has_focus() and not fast.is_inside_tree())
	fast.free()
	var screen := SettingsScreen.new(store, "en")
	screen.open_camera_category()
	stack.push("settings", screen, opener)
	await process_frame
	var category: Control = screen._category_picker if screen._category_picker.visible else screen._category_buttons[SettingsScreen.CATEGORIES.find("Camera")]
	_check("normal Settings entry focuses the selected Camera category", category.has_focus())
	_check("activity Camera shortcut opens onboard settings", not screen._fpv_section.folded)
	stack.pop()
	_check("closing the settled Camera page restores the same opener", opener.has_focus())
	viewport.queue_free()
	await process_frame


func _settings_page() -> void:
	var path := "user://test_camera_settings_page.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	root.add_child(viewport)
	var store := DisplayPreferences.new(path)
	var screen := SettingsScreen.new(store, "en")
	var previews: Array[Dictionary] = []
	screen.presentation_changed.connect(func(config: Dictionary) -> void: previews.append(config))
	viewport.add_child(screen)
	await process_frame
	screen._show_category(SettingsScreen.CATEGORIES.find("Camera"))
	await process_frame
	_check("general Camera page starts with the FPV section folded", screen._fpv_section.folded
		and screen._fpv_section.is_visible_in_tree() and not screen._osd_profile_picker.is_visible_in_tree())
	screen._fpv_section.expand()
	await screen._fpv_section.sort_children # Godot updates child visibility in its queued layout pass.
	_check("expanded FPV section exposes the instrument profile", screen._osd_profile_picker.is_visible_in_tree())
	var pickers := {"camera_view": screen._camera_view_picker, "camera_fov": screen._camera_fov_picker,
		"camera_chase_distance": screen._camera_chase_picker, "camera_sensitivity": screen._camera_sensitivity_picker}
	var complete := true
	for key: String in pickers:
		var picker: OptionButton = pickers[key]
		complete = complete and picker.is_visible_in_tree() and picker.get_item_metadata(picker.selected) == CameraSettings.DEFAULTS[key]
	_check("Camera page shows every option at its default", complete
		and screen._camera_zoom_picker.get_item_metadata(screen._camera_zoom_picker.selected) == "constant"
		and not screen._camera_invert_toggle.button_pressed
		and screen._camera_aids_picker.get_item_metadata(screen._camera_aids_picker.selected) == "off"
		and screen._camera_magnifier_picker.get_item_metadata(screen._camera_magnifier_picker.selected) == "off")
	var osd := screen._osd_profile_picker
	_check("secondary instruments stay out of the Off profile", not screen._osd_units_picker.is_visible_in_tree())
	osd.select(2)
	osd.item_selected.emit(2)
	_check("INAV-style enables screen and units without affecting the camera", previews.back().camera_osd_profile == "inav"
		and screen._osd_units_picker.is_visible_in_tree() and previews.back().camera_view == "pilot")
	screen._revert()
	_check("revert releases instrument preview", osd.selected == 0 and not screen._osd_units_picker.is_visible_in_tree())
	var mount_picker := screen._fpv_mount_picker
	_check("global Settings shows no unbound mount selector", not mount_picker.is_visible_in_tree())
	var observed := {aircraft = "", revision = "", mounts = [], selected = "", steerable = true,
		device = "radio-a", axes = []}
	screen.set_fpv_mount_context(observed, func() -> Dictionary: return observed)
	_check("unobserved radio axis is unavailable", screen._gimbal_axis_pickers.yaw.item_count == 1)
	observed.axes = [7]
	screen._process(0.5)
	_check("moving a spare channel offers it while Settings stays open", screen._gimbal_axis_pickers.yaw.item_count == 2
		and screen._gimbal_axis_pickers.yaw.get_item_metadata(1) == 7)
	observed.three_axis = true
	observed.hfov_min = 90.0
	observed.hfov_max = 150.0
	screen.set_fpv_mount_context(observed)
	_check("quad only offers its admitted lens range", screen._onboard_fov_picker.is_item_disabled(CameraSettings.ONBOARD_FOVS.find(65))
		and not screen._onboard_fov_picker.is_item_disabled(CameraSettings.ONBOARD_FOVS.find(150)))
	screen._draft.camera_gimbal_mode = "fixed"
	screen._draft.camera_vehicle_gimbal_mode = "stabilized_lock"
	screen._sync_fpv_rows()
	_check("three-axis stabilized override exposes the live controls", screen._gimbal_axis_pickers.yaw.get_parent().visible and screen._gimbal_sensitivity_picker.get_parent().visible)
	screen._draft.camera_gimbal_mode = "manual"
	screen._draft.camera_vehicle_gimbal_mode = "fixed"
	screen._sync_fpv_rows()
	_check("three-axis fixed override hides ineffective controls", not screen._gimbal_axis_pickers.yaw.get_parent().visible and not screen._gimbal_sensitivity_picker.get_parent().visible)
	screen._draft.camera_vehicle_gimbal_mode = "inherit"
	var revision := "a".repeat(64)
	screen.set_fpv_mount_context({aircraft = "extra", revision = revision, mounts = ["front", "tail"], selected = "front"})
	_check("Pause only offers the admitted FPV positions", mount_picker.is_visible_in_tree() and mount_picker.item_count == 2)
	mount_picker.select(1)
	mount_picker.item_selected.emit(1)
	var lens: OptionButton = screen._onboard_fov_picker
	var fallback := lens.item_count - 1
	_check("fixed lens offers crop and mount lens but refuses a wider field",
		not lens.is_item_disabled(CameraSettings.ONBOARD_FOVS.find(0)) and not lens.is_item_disabled(CameraSettings.ONBOARD_FOVS.find(75))
		and lens.is_item_disabled(CameraSettings.ONBOARD_FOVS.find(105)))
	_check("tail starts with the global lens and has no gimbal or glass", lens.selected == fallback
		and not screen._gimbal_mode_picker.get_parent().visible and not screen._glass_picker.get_parent().visible)
	screen._select_metadata(lens, 65)
	lens.item_selected.emit(lens.selected)
	_check("tail FOV edit leaves the base and another revision untouched", previews.back().camera_onboard_hfov == 0
		and CameraSettings.mount_controls(previews.back(), "extra", revision, "tail").camera_onboard_hfov == 65
		and CameraSettings.mount_controls(previews.back(), "extra", "b".repeat(64), "tail").camera_onboard_hfov == 0)
	mount_picker.select(0)
	mount_picker.item_selected.emit(0)
	_check("nose inherits even while the tail is customized", lens.selected == fallback)
	mount_picker.select(1)
	mount_picker.item_selected.emit(1)
	_check("returning to the tail restores its own lens", lens.get_item_metadata(lens.selected) == 65)
	lens.select(fallback)
	lens.item_selected.emit(fallback)
	_check("Default removes just this local override", previews.back().camera_fpv_mount_settings.is_empty())
	_check("tail preview is bound to the active aircraft and revision", CameraSettings.saved_fpv_mount(previews.back(), "extra", revision) == "tail"
		and CameraSettings.saved_fpv_mount(previews.back(), "extra", "b".repeat(64)) == "front"
		and CameraSettings.saved_fpv_mount(previews.back(), "other", revision) == "front")
	screen._revert()
	_check("reverting the preview selects the default nose", mount_picker.selected == 0 and previews.back().camera_fpv_mounts.is_empty())
	mount_picker.select(1)
	mount_picker.item_selected.emit(1)
	var both := screen.CAMERA_AIDS.find("both")
	screen._camera_aids_picker.select(both)
	screen._camera_aids_picker.item_selected.emit(both)
	_check("pilot view aids: Both turns on the horizon tilt and overhead smoothing", previews.back().camera_horizon_bias and previews.back().camera_overhead_smoothing)
	var horizon := screen.CAMERA_AIDS.find("horizon")
	screen._camera_aids_picker.select(horizon)
	screen._camera_aids_picker.item_selected.emit(horizon)
	_check("pilot view aids: the horizon alone", previews.back().camera_horizon_bias and not previews.back().camera_overhead_smoothing)
	var off := 0
	screen._camera_zoom_picker.select(off)
	screen._camera_zoom_picker.item_selected.emit(off)
	_check("auto zoom Off keeps the chosen law", previews.back().camera_auto_zoom == false and previews.back().camera_zoom_law == "constant")
	var partial := 2
	screen._camera_zoom_picker.select(partial)
	screen._camera_zoom_picker.item_selected.emit(partial)
	_check("a law turns auto zoom on with it", previews.back().camera_auto_zoom and previews.back().camera_zoom_law == "partial")
	_check("the default FOV is labelled as the default", screen._camera_fov_picker.get_item_text(screen._camera_fov_picker.selected) == "50° (default)")
	var index := CameraSettings.FOVS.find(35)
	screen._camera_fov_picker.select(index)
	screen._camera_fov_picker.item_selected.emit(index)
	_check("choosing 35° previews it live (no display trial)", not previews.is_empty() and previews.back().camera_fov == 35
		and screen._trial_deadline_msec == 0)
	osd.select(3)
	osd.item_selected.emit(3)
	screen._osd_screen_picker.select(3)
	screen._osd_screen_picker.item_selected.emit(3)
	screen._osd_units_picker.select(2)
	screen._osd_units_picker.item_selected.emit(2)
	screen._camera_invert_toggle.button_pressed = true
	screen._select_metadata(lens, 75)
	lens.item_selected.emit(lens.selected)
	screen.keep_changes()
	var saved := DisplayPreferences.load_from(path)
	screen._select_metadata(lens, 65)
	lens.item_selected.emit(lens.selected)
	screen._revert()
	_check("reverting a later preview restores the saved tail lens without changing the global base", lens.get_item_metadata(lens.selected) == 75
		and CameraSettings.mount_controls(saved, "extra", revision, "tail").camera_onboard_hfov == 75 and saved.camera_onboard_hfov == 0
		and CameraSettings.mount_controls(previews.back(), "extra", revision, "tail").camera_onboard_hfov == 75)
	_check("OSD profile, fourth screen and aviation units round-trip", saved.camera_osd_profile == "ardupilot"
		and saved.camera_osd_screen == 4 and saved.camera_osd_units == "aviation")
	_check("Keep stores the camera choices", saved.camera_fov == 35 and saved.camera_invert_y and saved.camera_zoom_law == "partial"
		and saved.camera_horizon_bias and not saved.camera_overhead_smoothing and CameraSettings.saved_fpv_mount(saved, "extra", revision) == "tail")
	screen.queue_free()
	viewport.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
