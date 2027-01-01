# UI-24 / VQ-06b: real settings transaction, native resolution recovery and EN/ES layout.
# Native optional captures: -- --graphics-captures=<new directory>
extends SceneTree

const UiDriver := preload("res://tests/ui_driver.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const AutoGraphicsPolicy := preload("res://render/auto_graphics_policy.gd")
const FieldDetail := preload("res://render/field_detail_preferences.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const RendererGuard := preload("res://app_state/renderer_guard.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const NvidiaReflex := preload("res://render/nvidia_reflex.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const PREFS := "user://test_advanced_graphics_settings.cfg"
var failures := 0
var checks := 0
var captures := ""
var ui: RefCounted

func _initialize() -> void:
	ui = UiDriver.new(self)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--graphics-captures="):
			captures = arg.trim_prefix("--graphics-captures=")
	_run.call_deferred()

func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)
	else:
		print("ok   ", label)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	_clean()
	var app: Node = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	if DisplayServer.get_name() != "headless":
		root.position = Vector2i(55, 85)
	app.open_settings()
	await ui.settle()
	var settings: CanvasLayer = app.screens.get_screen("settings")
	var initial_size := root.size
	var initial_position := root.position
	await _test_auto_preview_resize(app, settings, initial_size)
	await _test_skin_preview(app, settings)
	settings._resolution_picker.select(1)
	settings._resolution_picker.item_selected.emit(1)
	await ui.settle()
	_check("resolution starts recovery and is not saved", settings._trial_deadline_msec > Time.get_ticks_msec()
		and DisplayPreferences.load_from(PREFS + ".display").window_resolution == "auto")
	if DisplayServer.get_name() != "headless":
		_check("native resolution preview fits the desktop", root.mode == Window.MODE_WINDOWED
			and root.size.x <= 1280 and root.size.y <= 720)
	settings._resolution_picker.select(0)
	settings._resolution_picker.item_selected.emit(0)
	await ui.settle()
	if DisplayServer.get_name() != "headless":
		_check("selecting the saved option restores geometry before cancelling recovery", root.size == initial_size
			and root.position == initial_position and settings._trial_deadline_msec == 0)
	settings._resolution_picker.select(1)
	settings._resolution_picker.item_selected.emit(1)
	await ui.settle()
	settings._revert()
	await ui.settle()
	if DisplayServer.get_name() != "headless":
		_check("Revert restores automatic window dimensions", root.size == initial_size and root.position == initial_position)
	settings._window_mode_selected(1)
	await ui.settle()
	_check("fullscreen locks the window-size selector", settings._resolution_picker.disabled)
	if DisplayServer.get_name() != "headless":
		_check("native fullscreen is requested", root.mode == Window.MODE_FULLSCREEN)
	settings._trial_deadline_msec = Time.get_ticks_msec() - 1
	settings._process(0.0)
	await ui.settle()
	_check("fullscreen timeout restores the saved draft", settings._draft.window_mode == "windowed"
		and not settings._resolution_picker.disabled)
	if DisplayServer.get_name() != "headless":
		_check("fullscreen timeout restores native mode and size", root.mode == Window.MODE_WINDOWED and root.size == initial_size and root.position == initial_position)
	var dirt := settings.find_child("VehicleDirt", true, false) as OptionButton
	_check("vehicle dirt is opt-in", dirt.item_count == 4 and dirt.get_selected_metadata() == "off"
		and FieldDetail.vehicle_dirt == "off")
	for index: int in 4:
		var expected: String = ["off", "low", "medium", "high"][index]
		dirt.select(index)
		dirt.item_selected.emit(index)
		_check("vehicle dirt preview " + expected, FieldDetail.vehicle_dirt == expected
			and dirt.get_item_text(index) == tr(expected.capitalize())
			and DisplayPreferences.load_from(PREFS + ".display").vehicle_dirt == "off")
	settings._revert()
	_check("Revert restores the saved dirt level", dirt.get_selected_metadata() == "off" and FieldDetail.vehicle_dirt == "off")
	dirt.select(2)
	dirt.item_selected.emit(2)
	var glass_toggle := settings.find_child("AdvancedGlass", true, false) as CheckButton
	_check("advanced glass is enabled on a new profile", glass_toggle != null and glass_toggle.button_pressed and UiTheme.advanced_glass)
	glass_toggle.button_pressed = false
	settings._show_category(3)
	var rainbow: CheckButton = settings.find_child("MountainRainbow", true, false)
	var grass: OptionButton = settings.find_child("InteractiveGrass", true, false)
	_check("private profiles start without runway grass", grass.get_selected_metadata() == "off" and not FieldDetail.interactive_grass)
	_check("four ordered grass choices", grass.item_count == 4)
	for index in 4:
		grass.select(index)
		grass.item_selected.emit(index)
		_check("preview grass level %d" % index, settings._draft.interactive_grass == ["off", "low", "medium", "high"][index])
	grass.select(2)
	grass.item_selected.emit(2)
	_check("mountain rainbows are enabled on a new profile", rainbow.button_pressed and FieldDetail.mountain_rainbow)
	rainbow.button_pressed = false
	settings.keep_changes()
	_check("Keep saves vehicle dirt", FieldDetail.vehicle_dirt == "medium" and DisplayPreferences.load_from(PREFS + ".display").vehicle_dirt == "medium")
	_check("runway grass choice persists independently of the ground tier",
		DisplayPreferences.load_from(PREFS + ".display").interactive_grass == "medium")
	_check("disabling the mountain rainbow is saved for the next flight",
		not FieldDetail.mountain_rainbow and not DisplayPreferences.load_from(PREFS + ".display").mountain_rainbow)
	var parked_toggle := settings.find_child("ParkedAircraft", true, false) as CheckButton
	var pit_detail := settings.find_child("ParkedDetail", true, false) as OptionButton
	_check("a fresh Club layout contains parked models", parked_toggle.button_pressed and FieldDetail.parked_enabled())
	_check("automatic parked detail follows the loaded field tier", pit_detail.get_selected_metadata() == "auto"
		and FieldDetail.parked_detail("low") == "lightweight" and FieldDetail.parked_detail("balanced") == "standard"
		and FieldDetail.parked_detail("high") == "detailed")
	parked_toggle.button_pressed = false
	for index: int in range(1, pit_detail.item_count):
		pit_detail.select(index)
		pit_detail.item_selected.emit(index)
		var detail: String = pit_detail.get_item_metadata(index)
		settings.keep_changes()
		var saved := DisplayPreferences.load_from(PREFS + ".display")
		_check("Club pit override persists independently of membership: " + detail, saved.parked_detail == detail
			and not saved.parked_enabled and not FieldDetail.parked_enabled() and FieldDetail.parked_detail("low") == detail)
	var balloon_picker: OptionButton = settings.find_child("BalloonModel", true, false)
	_check("the Club balloon defaults to Automatic", balloon_picker.get_selected_metadata() == "auto")
	for index: int in balloon_picker.item_count:
		balloon_picker.select(index)
		balloon_picker.item_selected.emit(index)
		var requested := str(balloon_picker.get_item_metadata(index))
		for quality: String in ["low", "balanced", "high"]:
			var expected := requested
			if expected == "auto":
				expected = {"low": "off", "balanced": "classic", "high": "detailed"}[quality]
			_check("balloon %s at %s scenery quality" % [requested, quality],
				FieldDetail.balloon_model(quality) == expected)
		settings.keep_changes()
		_check("Keep saves balloon " + requested,
			DisplayPreferences.load_from(PREFS + ".display").balloon_model == requested)
	settings._scene_lights_picker.select(5)
	settings._scene_lights_picker.item_selected.emit(5)
	_check("Maximum previews without a display trial", settings._draft.scene_lights == "5"
		and settings._trial_deadline_msec == 0 and DisplayPreferences.load_from(PREFS + ".display").scene_lights == "auto")
	_check("the picker names the effective preview with Details closed",
		settings._scene_lights_caption.is_visible_in_tree() and settings._scene_lights_caption.text.contains(tr("5 Maximum")))
	settings._refresh_scene_lights_caption(PackedStringArray(["--managed-scene-lights", "--scene-lights=3"]))
	_check("launch override names both the saved request and the fixed lighting", settings._scene_lights_caption.text.contains(tr("5 Maximum"))
		and settings._scene_lights_caption.text.contains(tr("3 Balanced"))
		and settings._scene_lights_caption.text.contains(tr("The launch option fixes the preview and flight lighting.")))
	settings._refresh_scene_lights_caption()
	var home_field: AirfieldLighting
	for owner in get_nodes_in_group("scene_light_consumers"):
		if owner is AirfieldLighting and app.home_scene.is_ancestor_of(owner):
			home_field = owner
			break
	_check("Home registers its scene lighting owner for the Graphics preview", is_instance_valid(home_field))
	if is_instance_valid(home_field):
		home_field.set_activation("on")
		var maximum: Dictionary = home_field.get_meta("scene_light_budget")
		_check("the Home field applies the preview before Keep", maximum.ok and not maximum.grants.is_empty()
			and home_field.metered_light(Vector3(20.0, 0.0, -10.0)) > 0.0)
	settings._revert()
	_check("reverting a scene-light preview selects Automatic", settings._scene_lights_picker.selected == 0)
	settings._scene_lights_picker.select(1)
	settings._scene_lights_picker.item_selected.emit(1)
	if is_instance_valid(home_field):
		await process_frame # Home can withdraw aircraft lamps in the same presentation transaction.
		var essential: Dictionary = home_field.get_meta("scene_light_budget")
		_check("Essential clears direct field grants and exposure on the same Home world",
			essential.ok and essential.grants.is_empty() and is_zero_approx(home_field.metered_light(Vector3(20.0, 0.0, -10.0))))
		home_field.set_activation("auto")
	settings.keep_changes()
	_check("Keep records Essential separately from Automatic", DisplayPreferences.load_from(PREFS + ".display").scene_lights == "1")
	var reflex_status := NvidiaReflex.describe(str(settings._draft.nvidia_reflex))
	_check("Reflex default remains selected even when unsupported",
		settings._reflex_picker.get_item_metadata(settings._reflex_picker.selected) == "on")
	for index: int in settings._reflex_picker.item_count:
		var mode := str(settings._reflex_picker.get_item_metadata(index))
		_check("Reflex option follows reported capability: " + mode,
			settings._reflex_picker.is_item_disabled(index) == not NvidiaReflex.option_status(mode, reflex_status).available)
	settings._reflex_picker.select(0)
	settings._reflex_picker.item_selected.emit(0)
	_check("Reflex preview starts recovery and leaves saved On untouched", settings._draft.nvidia_reflex == "off"
		and settings._trial_deadline_msec > Time.get_ticks_msec()
		and DisplayPreferences.load_from(PREFS + ".display").nvidia_reflex == "on"
		and Reconstruction.describe(root).nvidia_reflex.requested == "off")
	settings._revert()
	_check("Reflex revert restores the prior request", settings._draft.nvidia_reflex == "on"
		and Reconstruction.describe(root).nvidia_reflex.requested == "on")
	settings._reflex_picker.select(0)
	settings._reflex_picker.item_selected.emit(0)
	settings.keep_changes()
	_check("Keep saves the Reflex request", DisplayPreferences.load_from(PREFS + ".display").nvidia_reflex == "off")
	settings._restore_graphics_defaults()
	settings.keep_changes()
	_check("graphics reset restores pit detail and preserves the Club obstacle choice",
		pit_detail.get_selected_metadata() == "auto" and not parked_toggle.button_pressed and not FieldDetail.parked_enabled())
	_check("graphics defaults restore Reflex On", DisplayPreferences.load_from(PREFS + ".display").nvidia_reflex == "on")
	_check("graphics defaults restore the mountain rainbow", rainbow.button_pressed and FieldDetail.mountain_rainbow)
	_check("graphics defaults turn vehicle dirt off", dirt.get_selected_metadata() == "off" and FieldDetail.vehicle_dirt == "off"
		and DisplayPreferences.load_from(PREFS + ".display").vehicle_dirt == "off")
	_check("generic graphics defaults turn interactive grass off", grass.get_selected_metadata() == "off" and not FieldDetail.interactive_grass)
	_check("graphics defaults restore advanced glass", glass_toggle.button_pressed and UiTheme.advanced_glass)
	_check("restoring graphics defaults returns the balloon to Automatic",
		balloon_picker.get_selected_metadata() == "auto" and FieldDetail.balloon_model("low") == "off"
		and FieldDetail.balloon_model("high") == "detailed" and DisplayPreferences.load_from(PREFS + ".display").balloon_model == "auto")
	var previous_recommendation := DisplayPreferences.first_run_defaults
	DisplayPreferences.first_run_defaults = AutoGraphicsPolicy.first_run("AMD Radeon RX 7900 XTX", "Windows")
	settings._restore_graphics_defaults()
	_check("high-end Restore previews Ultra grass without writing it",
		grass.get_selected_metadata() == "high" and FieldDetail.interactive_grass and settings._draft.ground_detail == "ultra"
		and DisplayPreferences.load_from(PREFS + ".display").interactive_grass == "off")
	settings._revert()
	_check("cancelling the preview recovers the saved grass choice", grass.get_selected_metadata() == "off" and not FieldDetail.interactive_grass)
	settings._restore_graphics_defaults()
	settings.keep_changes()
	var kept_grass := DisplayPreferences.load_from(PREFS + ".display")
	_check("Keep saves both high-end grass settings", kept_grass.interactive_grass == "high" and kept_grass.ground_detail == "ultra")
	DisplayPreferences.first_run_defaults = previous_recommendation
	settings._restore_graphics_defaults()
	settings.keep_changes()
	settings._show_category(3) # UI-24 T10: the report is rebuilt only while Graphics is visible.
	# VQ-07h-A7: the info tooltip explains Automatic's choice for this GPU and its measurement state.
	settings._refresh_graphics_info()
	var automatic_text: String = settings._graphics_summary.tooltip_text
	_check("graphics info tooltip explains Automatic for this GPU",
		automatic_text.contains(tr("Automatic for this GPU: %s mode, %s scene detail.").get_slice("%s", 0))
		and automatic_text.contains(tr("GPU estimate: %s.").get_slice("%s", 0)))
	_check("graphics info tooltip states the measurement",
		automatic_text.contains(tr("The next flight measures this GPU once and adjusts Automatic if needed."))
		or automatic_text.contains(tr("Measured in flight: %.1f ms of GPU time per frame (95th percentile).").get_slice("%", 0)))
	var defaults_button := settings.find_child("GraphicsDefaults", true, false) as Button
	_check("Restore graphics defaults says it measures this GPU again", defaults_button != null
		and defaults_button.tooltip_text == tr("Returns graphics settings to the recommendation for this GPU and measures it again on the next flight."))
	settings._vsync_picker.select(1)
	settings._vsync_picker.item_selected.emit(1)
	await ui.settle()
	if DisplayServer.get_name() != "headless":
		print("requested VSync off; platform effective mode: ", DisplayServer.window_get_vsync_mode())
		var effective_vsync := tr("On") if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED else tr("Off")
		_check("effective VSync is visible to the player", settings._graphics_summary.text.contains(
			tr("Output: %d × %d · VSync: %s") % [root.size.x, root.size.y, effective_vsync]))
	var reconstruction_caps := Reconstruction.runtime_capabilities()
	var saved_graphics: Dictionary = app.display_preferences.config.duplicate(true)
	var saved_auto := {"mode": root.scaling_3d_mode, "scale": root.scaling_3d_scale,
		"msaa": root.msaa_3d, "sharpness": root.fsr_sharpness,
		"slider_value": settings._fsr2_sharpness_slider.value, "slider_editable": settings._fsr2_sharpness_slider.editable}
	# Auto uses Spatial Quality from 1500 output rows, then 85% from 1177 rows, when Spatial is supported.
	var spatial := bool(reconstruction_caps.get("metalfx_spatial", false))
	var expected_auto := "metalfx_spatial_quality" if spatial and root.size.y >= 1500 \
		else ("metalfx_spatial_85" if spatial and root.size.y >= 1177 else "native")
	var expected_scale := (2.0 / 3.0) if expected_auto == "metalfx_spatial_quality" \
		else (0.85 if expected_auto == "metalfx_spatial_85" else 1.0)
	var expected_mode := int(reconstruction_caps.get("metalfx_spatial_mode", -1)) if expected_auto != "native" \
		else Viewport.SCALING_3D_MODE_BILINEAR
	var auto_receipt := Reconstruction.describe(root)
	_check("saved Auto viewport follows supported mode and output height",
		saved_graphics.reconstruction == "auto" and auto_receipt.requested == "auto"
		and auto_receipt.auto_selected == expected_auto and root.scaling_3d_mode == expected_mode
		and is_equal_approx(root.scaling_3d_scale, expected_scale) and root.msaa_3d == Viewport.MSAA_4X
		and is_equal_approx(root.fsr_sharpness, 0.2 if expected_auto == "native" else 0.0)
		and is_equal_approx(settings._fsr2_sharpness_slider.value, float(saved_graphics.fsr2_sharpness))
		and not settings._fsr2_sharpness_slider.editable)
	settings._msaa_picker.select(3)
	settings._msaa_picker.item_selected.emit(3)
	_check("8x MSAA reaches the real viewport", root.msaa_3d == Viewport.MSAA_8X)
	_check("reconstruction menu follows provider capabilities", settings._reconstruction_picker.disabled == not Reconstruction.options_available(reconstruction_caps))
	_check("1080p help compares Quality and Performance input sizes",
		settings._reconstruction_picker.tooltip_text.contains("1280 × 720")
		and settings._reconstruction_picker.tooltip_text.contains("960 × 540")
		and settings._reconstruction_picker.tooltip_text.contains("Quality keeps more input detail"))
	for index: int in settings._reconstruction_picker.item_count:
		var mode := str(settings._reconstruction_picker.get_item_metadata(index))
		var option := Reconstruction.option_status(mode, reconstruction_caps)
		_check("reconstruction option availability is provider-specific: " + mode,
			settings._reconstruction_picker.is_item_disabled(index) == not bool(option.available))
	var saved_reconstruction := str(settings._draft.reconstruction)
	settings._draft.reconstruction = "native"
	settings._on_graphics_option_changed()
	_check("Native preview uses full 3D resolution and the selected MSAA",
		root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR
		and is_equal_approx(root.scaling_3d_scale, 1.0) and root.msaa_3d == Viewport.MSAA_8X)
	_check("Native disables FSR sharpness and explains the saved value",
		not settings._fsr2_sharpness_slider.editable
		and settings._fsr2_sharpness_slider.focus_mode == Control.FOCUS_NONE
		and settings._fsr2_sharpness_slider.tooltip_text.contains("does not use FSR sharpness")
		and settings._fsr2_sharpness_slider.tooltip_text.contains("saved value is kept"))
	settings._draft.reconstruction = "dlss_quality"
	settings._on_graphics_option_changed()
	settings._shadow_group_button.button_pressed = true
	settings._refresh_graphics_info()
	var dlss_policy := Reconstruction.resolve("dlss_quality", reconstruction_caps)
	_check("DLSS preference remains selected regardless of availability",
		settings._reconstruction_picker.get_item_metadata(settings._reconstruction_picker.selected) == "dlss_quality")
	_check("DLSS sharpness slider stays disabled and explains its saved FSR value",
		not settings._fsr2_sharpness_slider.editable
		and settings._fsr2_sharpness_slider.focus_mode == Control.FOCUS_NONE
		and settings._fsr2_sharpness_slider.tooltip_text.contains(
			"inactive while Native is active" if dlss_policy.fallback else "DLSS controls its own reconstruction sharpness")
		and settings._fsr2_sharpness_slider.tooltip_text.contains("FSR2 or FSR3"))
	# AppRoot uses CanvasItems + Expand: the render target fills the native window, independently of UI canvas units.
	var current_output := root.size
	var expected_dimensions := tr("Estimated 3D input: %d × %d → Output: %d × %d") % [
		int(current_output.x * root.scaling_3d_scale), int(current_output.y * root.scaling_3d_scale),
		current_output.x, current_output.y]
	_check("graphics status shows requested and effective providers",
		settings._graphics_info.text.contains(tr("Reconstruction: Requested %s → Active %s")
			% [tr("DLSS · Quality"), tr("Native") if dlss_policy.fallback else tr("DLSS · Quality")]))
	_check("graphics status shows the current 3D input and output sizes",
		root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		and root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND
		and settings._graphics_info.text.contains(expected_dimensions))
	_check("unsupported provider explanation names the actual graphics limitation in player language",
		settings._reconstruction_unavailable_text("fsr3", "fsr3_support_missing").contains("game build")
		and not settings._reconstruction_unavailable_text("fsr3", "fsr3_support_missing").contains("native extension"))
	_check("FSR3 runtime rollback is described as a runtime failure",
		settings._reconstruction_unavailable_text("fsr3", "fsr3_runtime_failure").contains("could not continue")
		and not settings._reconstruction_unavailable_text("fsr3", "fsr3_runtime_failure").contains("does not report"))
	# Exercise a real viewport fallback receipt even on a DLSS-capable test device.
	var unavailable_caps := reconstruction_caps.duplicate(true)
	unavailable_caps.dlss = false
	Reconstruction.apply(root, settings._draft, unavailable_caps)
	settings._refresh_graphics_info()
	_check("fallback status says Native is active and the saved request is kept",
		settings._graphics_info.text.contains("Native rendering is active")
		and settings._graphics_info.text.contains("saved choice"))
	settings._draft.reconstruction = saved_reconstruction
	Reconstruction.apply(root, settings._draft)
	settings._sync_controls()
	settings._reconstruction_picker.select(_reconstruction_index(settings, "fsr2_quality"))
	settings._reconstruction_picker.item_selected.emit(_reconstruction_index(settings, "fsr2_quality"))
	settings._fsr2_sharpness_slider.value = 0.35
	_check("sharpening preview reaches viewport without saving", is_equal_approx(root.fsr_sharpness, 1.3)
		and DisplayPreferences.load_from(PREFS + ".display").fsr2_sharpness == 0.9)
	var fsr2_policy := Reconstruction.resolve("fsr2_quality", reconstruction_caps)
	_check("sharpening UI follows the effective FSR provider", settings._fsr2_sharpness_slider.editable
		== (reconstruction_caps.high and fsr2_policy.provider in ["fsr2", "fsr3"]))
	settings._fsr2_sharpness_slider.drag_started.emit()
	settings._fsr2_sharpness_slider.value = 0.5
	settings._fsr2_sharpness_slider.value = 0.6
	_check("drag updates its label without reconfiguring the renderer", is_equal_approx(root.fsr_sharpness, 1.3)
		and settings._fsr2_sharpness_value.text == "60 %")
	settings._fsr2_sharpness_slider.drag_ended.emit(true)
	_check("release applies the final sharpening preview", is_equal_approx(root.fsr_sharpness, 0.8))
	_check("reconstruction preview starts recovery without saving", settings._trial_deadline_msec > Time.get_ticks_msec()
		and DisplayPreferences.load_from(PREFS + ".display").reconstruction == DisplayPreferences.DEFAULTS.reconstruction)
	_check("FSR2 activates only when its provider is available and preserves saved MSAA choice", settings._draft.msaa_3d == 3
		and root.scaling_3d_mode == int(fsr2_policy.scaling_3d_mode)
		and root.msaa_3d == (Viewport.MSAA_DISABLED if fsr2_policy.temporal else Viewport.MSAA_8X))
	settings._trial_deadline_msec = Time.get_ticks_msec() - 1
	settings._process(0.0)
	_check("FSR2 timeout restores saved Auto viewport and MSAA",
		settings._draft.reconstruction == saved_graphics.reconstruction and settings._draft.msaa_3d == saved_graphics.msaa_3d
		and is_equal_approx(root.scaling_3d_scale, float(saved_auto.scale))
		and root.scaling_3d_mode == int(saved_auto.mode) and root.msaa_3d == int(saved_auto.msaa))
	_check("timeout restores saved sharpening and slider state",
		is_equal_approx(root.fsr_sharpness, float(saved_auto.sharpness))
		and is_equal_approx(settings._draft.fsr2_sharpness, float(saved_graphics.fsr2_sharpness))
		and is_equal_approx(settings._fsr2_sharpness_slider.value, float(saved_auto.slider_value))
		and settings._fsr2_sharpness_slider.editable == bool(saved_auto.slider_editable))
	for index: int in settings._reconstruction_picker.item_count:
		settings._reconstruction_picker.select(index)
		settings._reconstruction_picker.item_selected.emit(index)
		await ui.settle()
		var mode: String = settings._reconstruction_picker.get_item_metadata(index)
		_check("live reconstruction switch: " + mode, is_equal_approx(root.scaling_3d_scale,
			Reconstruction.resolve(mode, Reconstruction.runtime_capabilities()).scale))
	settings._revert()
	settings._vsync_picker.select(1)
	settings._vsync_picker.item_selected.emit(1)
	settings._msaa_picker.select(3)
	settings._msaa_picker.item_selected.emit(3)
	app.display_preferences.writable = false
	settings.keep_changes()
	_check("failed Keep preserves recovery and saved values", settings._trial_deadline_msec > Time.get_ticks_msec()
		and DisplayPreferences.load_from(PREFS + ".display").msaa_3d == 2)
	app.display_preferences.writable = true
	settings.keep_changes()
	settings.close()
	await ui.settle()
	app.open_settings()
	await ui.settle()
	settings = app.screens.get_screen("settings")
	_check("reopened settings keep accepted graphics values", settings._draft.msaa_3d == 3
		and settings._draft.vsync_mode == "disabled" and settings._trial_deadline_msec == 0)
	# A kept resolution becomes the next rollback checkpoint, including position.
	settings._resolution_picker.select(1)
	settings._resolution_picker.item_selected.emit(1)
	await ui.settle()
	settings.keep_changes()
	var kept_size := root.size
	var kept_position := root.position
	settings._resolution_picker.select(3)
	settings._resolution_picker.item_selected.emit(3)
	await ui.settle()
	settings._revert()
	await ui.settle()
	_check("Keep updates the geometry rollback checkpoint", root.size == kept_size and root.position == kept_position)
	settings._restore_graphics_defaults()
	settings.keep_changes()
	_check("restore defaults resets renderer and persistence", root.msaa_3d == Viewport.MSAA_4X
		and Engine.max_fps == 0 and DisplayPreferences.load_from(PREFS + ".display").vsync_mode == "enabled")
	if DisplayServer.get_name() != "headless":
		settings.close()
		await ui.settle()
		var normal_size := root.size
		var normal_position := root.position
		root.mode = Window.MODE_MAXIMIZED
		await create_timer(0.2).timeout
		app.open_settings()
		await ui.settle()
		settings = app.screens.get_screen("settings")
		settings._resolution_picker.select(3)
		settings._resolution_picker.item_selected.emit(3)
		await ui.settle()
		settings._revert()
		await ui.settle()
		_check("Revert restores a maximized window", root.mode == Window.MODE_MAXIMIZED)
		root.mode = Window.MODE_WINDOWED
		await create_timer(0.2).timeout
		_check("Restore Down retains the pre-preview normal rectangle", root.size == normal_size and root.position == normal_position)
		settings.close()
		await ui.settle()
		root.mode = Window.MODE_WINDOWED
		root.size = initial_size
		root.position = initial_position
		await ui.settle()
		app.open_settings()
		await ui.settle()
		settings = app.screens.get_screen("settings")
	if DisplayServer.get_name() != "headless":
		settings.close()
		await ui.settle()
		root.size = Vector2i(1100, 680)
		await ui.settle()
		app.open_settings()
		await ui.settle()
		settings = app.screens.get_screen("settings")
		settings._resolution_picker.select(0)
		settings._resolution_picker.item_selected.emit(0)
		await ui.settle()
		_check("Automatic preserves the manually resized window at transaction start", root.size == Vector2i(1100, 680))
		settings._revert()
		settings.close()
		await ui.settle()
		root.size = initial_size
		await ui.settle()
		app.open_settings()
		await ui.settle()
		settings = app.screens.get_screen("settings")
	for language: String in ["en", "es"]:
		app.set_language(language)
		for scale: float in [1.0, 2.0]:
			settings._draft.ui_scale = scale
			settings._on_presentation_option_changed()
			for category: int in [0, 3]:
				settings._show_category(category)
				await ui.settle()
				if category == 3:
					settings._reconstruction_picker.select(_reconstruction_index(settings, "fsr2_85")) # Custom 85% candidate, including captures.
					settings._reconstruction_picker.item_selected.emit(_reconstruction_index(settings, "fsr2_85"))
					settings._fsr2_sharpness_slider.value = 0.35
					await ui.settle()
					_check("sharpening slider has usable width", settings._fsr2_sharpness_slider.size.x >= 100.0)
				var bounds: Rect2 = settings._surface.get_global_rect()
				_check("%s %.0f%% category %d stays on screen" % [language, scale * 100, category],
					bounds.encloses(settings._layout_panel.get_global_rect())
					and bounds.encloses(settings._keep_button.get_global_rect()))
				for button: Button in settings._category_buttons:
					if button.is_visible_in_tree():
						_check("category button remains inside panel", settings._layout_panel.get_global_rect().encloses(button.get_global_rect()))
				if settings._category_picker.visible:
					_check("compact category selector stays on screen", bounds.encloses(settings._category_picker.get_global_rect()))
				_check("settings body remains usable", settings._scroll.size.y >= 60)
				if not captures.is_empty() and DisplayServer.get_name() != "headless":
					DirAccess.make_dir_recursive_absolute(captures)
					await RenderingServer.frame_post_draw
					_check("native capture saved", root.get_texture().get_image().save_png(captures.path_join("%s-%d-%d.png" % [language, int(scale * 100), category])) == OK)
	settings._revert()
	settings._fps_picker.select(2)
	settings._fps_picker.item_selected.emit(2)
	settings._msaa_picker.select(1)
	settings._msaa_picker.item_selected.emit(1)
	settings.keep_changes()
	settings.close()
	await ui.settle()
	if not await _close_confirmed_shell(app):
		_clean()
		quit(1)
		return
	# Recreate the actual shell with the same isolated store, not just a new settings dialog.
	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	_check("shell relaunch applies kept FPS and MSAA", Engine.max_fps == 60 and root.msaa_3d == Viewport.MSAA_2X)
	app.open_settings()
	await ui.settle()
	settings = app.screens.get_screen("settings")
	settings._reconstruction_picker.select(_reconstruction_index(settings, "fsr2_quality"))
	settings._reconstruction_picker.item_selected.emit(_reconstruction_index(settings, "fsr2_quality"))
	settings._fsr2_sharpness_slider.value = 0.0
	settings.keep_changes()
	settings.close()
	await ui.settle()
	_check("kept FSR2 preserves native MSAA preference", DisplayPreferences.load_from(PREFS + ".display").reconstruction == "fsr2_quality"
		and DisplayPreferences.load_from(PREFS + ".display").msaa_3d == 1)
	if not await _close_confirmed_shell(app):
		_clean()
		quit(1)
		return
	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	_check("shell relaunch applies FSR2 or safe native fallback", root.scaling_3d_mode ==
		int(Reconstruction.resolve("fsr2_quality", Reconstruction.runtime_capabilities()).scaling_3d_mode))
	_check("shell relaunch preserves disabled sharpening", root.fsr_sharpness == 2.0
		and DisplayPreferences.load_from(PREFS + ".display").fsr2_sharpness == 0.0)
	if not await _close_confirmed_shell(app):
		_clean()
		quit(1)
		return
	Engine.max_fps = 0
	root.msaa_3d = Viewport.MSAA_4X
	UiTheme.text_scale = 1.0
	TranslationServer.set_locale("en")
	_clean()
	print("advanced graphics: %d checks, %d failed" % [checks, failures])
	quit(0 if failures == 0 else 1)


## Shell recreation is not an OS quit: let the real responsiveness confirmers clear their own markers.
func _close_confirmed_shell(app: Node) -> bool:
	var path: String = app.renderer_guard_path
	var deadline := Time.get_ticks_msec() + 60000
	var state := RendererGuard.load_state(path)
	while (state.has("pending") or state.has("metalfx_pending")) and Time.get_ticks_msec() < deadline:
		await process_frame
		state = RendererGuard.load_state(path)
	var confirmed := not state.has("pending") and not state.has("metalfx_pending")
	_check("no pending renderer guard before closing shell", confirmed)
	await ui.close_app(app)
	return confirmed


func _test_skin_preview(app: Node, settings: CanvasLayer) -> void:
	var scene: Node = app.home_scene
	var selected: String = scene.requested_aircraft
	var paint: String = scene.requested_livery
	var original: Node3D = scene.airplane.root
	var picker: OptionButton = settings._skin_quality_picker
	var tier := "high" if SkinQuality.level() == "low" else "low"
	var index := DisplayPreferences.SKIN_QUALITIES.find(tier)
	picker.select(index)
	picker.item_selected.emit(index)
	var settled: bool = await ui.wait_until(func() -> bool: return not scene.preview_pending)
	_check("a skin draft updates the live Home model without a save or a display trial",
		settled and scene.preview_state() == "ready" and scene.airplane.root != original
		and scene._shown_quality == tier + "/" + tier and scene.requested_aircraft == selected
		and scene.requested_livery == paint and app.display_preferences.config.skin_quality == SkinQuality.FOLLOW
		and settings._trial_deadline_msec == 0)
	settings._revert()
	settled = await ui.wait_until(func() -> bool: return not scene.preview_pending)
	_check("Revert rebuilds the same paint at the saved tier", settled and scene.preview_state() == "ready"
		and SkinQuality.mode == SkinQuality.FOLLOW and scene._shown_quality == SkinQuality.signature()
		and scene.requested_aircraft == selected and scene.requested_livery == paint)


func _test_auto_preview_resize(app: Node, settings: CanvasLayer, initial_size: Vector2i) -> void:
	# A resize during a display trial must preserve the active preview rather than the saved configuration.
	settings._reconstruction_picker.select(_reconstruction_index(settings, "native"))
	settings._reconstruction_picker.item_selected.emit(_reconstruction_index(settings, "native"))
	root.size_changed.emit()
	await ui.settle()
	_check("saved Auto does not replace a Native preview on resize",
		app.display_preferences.config.reconstruction == "auto" and settings._draft.reconstruction == "native"
		and Reconstruction.describe(root).requested == "native"
		and root.get_meta(Reconstruction.CONFIG_META).reconstruction == "native")
	settings.keep_changes()
	_check("Native preview is saved for the inverse resize case", app.display_preferences.config.reconstruction == "native")
	settings._reconstruction_picker.select(_reconstruction_index(settings, "auto"))
	settings._reconstruction_picker.item_selected.emit(_reconstruction_index(settings, "auto"))
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1920, 1200) # cross an Auto threshold without requiring a particular desktop size
	Reconstruction.auto_output_size = Vector2i.ZERO
	root.size_changed.emit()
	await ui.settle()
	var receipt := Reconstruction.describe(root)
	_check("saved Native does not prevent an Auto preview from recomputing on resize",
		app.display_preferences.config.reconstruction == "native" and settings._draft.reconstruction == "auto"
		and receipt.requested == "auto" and Reconstruction.auto_output_size == root.size
		and receipt.auto_output_size == [root.size.x, root.size.y])
	if DisplayServer.get_name() == "headless":
		root.size = initial_size
		await ui.settle()
	settings.keep_changes() # restore the original default for the remaining graphics transaction tests


func _clean() -> void:
	for suffix: String in ["", ".bad", ".display", ".display.bad", ".renderer"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS + suffix))


## Select reconstruction options by value; list order is not part of the contract (DT-MAC-07b added "auto").
func _reconstruction_index(settings: Node, mode: String) -> int:
	for index: int in settings._reconstruction_picker.item_count:
		if str(settings._reconstruction_picker.get_item_metadata(index)) == mode:
			return index
	return -1
