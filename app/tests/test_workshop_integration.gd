extends SceneTree
## AE-08/10: real menu route, frozen reload, scaled render/CG and transactional return.
const AppRoot := preload("res://app_root.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Frames := preload("res://render/frames.gd")
const Builder := preload("res://render/airplane.gd")
const Shadow := preload("res://render/shadow.gd")
const Wreck := preload("res://render/crash/wreck.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Customization := preload("res://render/aircraft_customization.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Exposure := preload("res://render/world/exposure.gd")
const Preferences := preload("res://app_state/preferences.gd")
const World := preload("res://render/world/world.gd")
const Store := preload("res://workshop/store.gd")
const ScreenStack := preload("res://ui/screen_stack.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, condition: bool, detail := "") -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", label, " ", detail)
	else:
		print("ok   ", label)

func _run() -> void:
	var host := AppRoot.new()
	host.user_args = PackedStringArray()
	host.preferences_path = "user://test_workshop_integration.cfg"
	if FileAccess.file_exists(host.preferences_path):
		DirAccess.remove_absolute(host.preferences_path)
	var normal := Preferences.DEFAULTS.duplicate(true)
	normal.night_campfire = true
	normal.night_field_lighting = "airfield"
	normal.night_field_activation = "on"
	check("prepare complete night presentation", Preferences.save_to(host.preferences_path, normal) == OK)
	root.add_child(host)
	var ui := Driver.new(self)
	await ui.settle()
	host.home.workshop_button.grab_focus()
	await ui.tap(KEY_ENTER)
	check("Home keyboard opens Workshop", host.screens.is_top("workshop"))
	var editor: Node = host.screens.top()
	editor.set_recipe({scale = 0.5})
	editor.set_recipe({scale = 2.0, tank_capacity_multiplier = 1.25})
	var custom: Dictionary = editor.get_presentation()
	var slots: Dictionary = Customization.describe(Catalog.DEFAULT_ID).bindings
	custom.paint = [{"slot": slots.paint_slots[0].id, "color": "#327DE8FF", "pattern": "solid", "accent": "none"}]
	editor.set_presentation(custom)
	editor.get("_page_nodes").smoke.call("apply_preset", 2)
	var frozen_visual: Dictionary = editor.get_presentation()
	var editor_history_size: int = editor.get("_undo_history").size()
	var source: PackedByteArray = FileAccess.get_file_as_bytes(Catalog.entry(Catalog.DEFAULT_ID).data)
	var payload := {base_id = Catalog.DEFAULT_ID, base_bytes = source,
		recipe = {scale = 2.0, tank_capacity_multiplier = 1.25}}
	editor.call("_set_page", "compare")
	var preview: Control = editor.get("_preview")
	preview.call("set_standard_view", "side")
	preview.call("zoom_by", 1.2)
	var preview_state: Dictionary = preview.call("get_view_state")
	var trial_button := editor.find_child("TestFly", true, false) as Button
	trial_button.grab_focus()
	await ui.tap(KEY_ENTER)
	check("200% trial starts", host.flight != null and host.flight.startup_error.is_empty())
	if host.flight != null:
		var flight: Node = host.flight
		var session: Node = flight.session
		check("Home trial inherits untouched night options", flight.night_options == {
			field_lighting = "airfield", campfire = true, field_activation = "on"})
		session.physics_enabled = false
		session.sim.process_mode = Node.PROCESS_MODE_DISABLED
		check("trial has distinct physical identity", session.aircraft.model.id != Catalog.DEFAULT_ID)
		check("catalog visual identity is retained", flight.aircraft_id == Catalog.DEFAULT_ID)
		check("trial is airborne", session.start_choice == "airborne")
		var smoke_profile: Node3D = flight.get("_profile_smoke")
		var smoke_budget: Dictionary = smoke_profile.budget_info() if smoke_profile != null else {}
		check("trial consumes frozen cosmetics within one shared smoke budget",
			flight.workshop_trial.presentation_profile == frozen_visual
			and smoke_profile != null and flight.get("_smoke") == null
			and int(smoke_budget.get("budget_limit", 0)) == 768
			and int(smoke_budget.get("capacity", 0)) > 0
			and int(smoke_budget.get("capacity", 0)) <= int(smoke_budget.get("budget_limit", 0))
			and int(smoke_budget.get("show_emitters", 0)) == frozen_visual.smoke.size()
			and int(smoke_budget.get("source_emitters", -1)) == 0,
			str(smoke_budget))
		check("trace stores separate presentation identity", session.trace_meta().workshop_presentation.sha256 == flight.workshop_trial.presentation_identity.sha256)
		var base_raw: Dictionary = JSON.parse_string(source.get_string_from_utf8())
		var base_capacity_m3: float = float(base_raw.fuel_system.tanks[0].capacity.value) * 0.001
		var trial_tank: Dictionary = session.aircraft.model.fuel_system.tanks[0]
		var fuel_sample: Dictionary = session.mass_properties()
		check("trial session applies tank-size ratio and reports accepted total mass",
			is_equal_approx(trial_tank.capacity_m3, base_capacity_m3 * 8.0 * 1.25)
			and fuel_sample.get("ok", false) and not fuel_sample.get("finite_fuel", false)
			and fuel_sample.get("stores", []).is_empty()
			and is_equal_approx(float(fuel_sample.mass_kg), session.sim.mass)
			and is_equal_approx(float(fuel_sample.mass_kg), float(session.aircraft.model.mass_kg)),
			str({tank = trial_tank, fuel_sample = fuel_sample, start_fill = session.fuel_start_fill}))
		var hashing := HashingContext.new()
		hashing.start(HashingContext.HASH_SHA256)
		hashing.update(source)
		check("trial trace records exact source", session.trace_meta().workshop.base_sha256 == hashing.finish().hex_encode())
		var mass: float = session.sim.mass
		var fingerprint: String = session.aircraft.input_identity.sha256
		check("F5 resolves frozen candidate", not session.reload().begins_with("reload failed") and session.sim.mass == mass and session.aircraft.input_identity.sha256 == fingerprint)
		flight._render_pose(flight._current_pose(), session.surfaces(), 0.3)
		check("render pose preserves 200% scale", flight._airplane.root.scale.is_equal_approx(Vector3.ONE * 2.0))
		var datum: Vector2 = Builder.datum(Catalog.DEFAULT_ID) * 2.0
		var cg: Vector3 = Frames.cg_in_model_frame(session.aircraft.model.cg_le, datum.x, datum.y)
		check("scaled CG is the simulated world position", (flight._airplane.root.global_transform * (cg / 2.0)).distance_to(flight._current_pose().pos) < 0.0001)
		var visual := Builder.build(Catalog.DEFAULT_ID)
		check("camera extent follows scaled geometry", flight._extent.is_equal_approx(Shadow.model_extent(visual.root) * 2.0))
		visual.root.free()
		_check_wreck_scale(flight._airplane.root, Catalog.DEFAULT_ID, 2.0)
		host.open_pause()
		check("Pause identifies the frozen unsaved trial build",
			host.pause_menu.identity_label.text.contains("Testing unsaved build: Unsaved build")
			and not session.trace_meta().workshop.has("display_context"))
		var original_trial_text: String = host.pause_menu.identity_label.text
		host.restart_flight()
		check("trial restart keeps frozen identity and experimental mass", session.sim.tick == 0
			and session.sim.mass == mass and session.aircraft.input_identity.sha256 == fingerprint
			and host.flight == flight)
		host.open_pause()
		check("reopening Pause after restart retains the trial identity", host.pause_menu.identity_label.text == original_trial_text)
		host.end_flight()
		await ui.settle()
		check("return restores same editor instance", host.screens.top() == editor and host.flight == null)
		check("trial return preserves draft and edit history", editor.get_recipe().scale == 2.0
			and editor.get_recipe().tank_capacity_multiplier == 1.25
			and editor.get_presentation() == frozen_visual
			and editor.get("_undo_history").size() == editor_history_size)
		check("trial return restores page, camera and focused action",
			editor.get("_active_page") == "compare" and preview.call("get_view_state") == preview_state
			and root.gui_get_focus_owner() == trial_button and not editor.get("_trial_pending"))
		check("Home is still behind editor", host.home != null and host.home_scene.is_inside_tree())
		# An edited saved build must not be labelled as its untouched revision.
		editor.variants_root = "user://trial_identity_integration_%d" % Time.get_ticks_usec()
		editor.set_variant_name("Weekend Trainer")
		editor.save_named_variant()
		var saved_build: Array = Store.list_variants(editor.variants_root)
		check("saved trial fixture has one revision", saved_build.size() == 1 and int(saved_build[0].revision) == 1)
		editor.set_recipe({scale = 1.0})
		var workshop_surface: Control = ScreenStack._surface(editor)
		var freed_opener := Button.new()
		editor.add_child(freed_opener)
		workshop_surface.set("return_focus", freed_opener)
		freed_opener.free()
		check("trial fixture has a freed Workshop opener", not is_instance_valid(workshop_surface.get("return_focus")))
		# Exercise the separate return path too: this opener exists while the
		# screens are detached, then disappears during the trial.
		var home_surface: Control = ScreenStack._surface(host.home)
		var late_opener := Button.new()
		host.add_child(late_opener)
		home_surface.set("return_focus", late_opener)
		trial_button.grab_focus()
		trial_button.pressed.emit()
		check("edited saved build starts a trial", host.flight != null and host.flight.startup_error.is_empty())
		if host.flight != null:
			late_opener.free()
			host.open_pause()
			var identity_text: String = host.pause_menu.identity_label.text
			check("Pause distinguishes unsaved changes from their saved revision",
				identity_text.contains("Testing unsaved build: Weekend Trainer")
				and identity_text.contains("Based on saved build: Weekend Trainer · revision 1"))
			check("Test fly does not save changes or claim a pass", int(Store.list_variants(editor.variants_root)[0].revision) == 1
				and editor.has_unsaved_changes() and not identity_text.to_lower().contains("passed"))
			host.end_flight()
			await ui.settle()
			check("return keeps edited saved build unsaved", host.screens.top() == editor and editor.has_unsaved_changes())
			check("freed openers do not prevent usable editor focus", root.gui_get_focus_owner() == trial_button)
		elif is_instance_valid(late_opener):
			late_opener.free()
	for scale_value: float in [0.5, 2.0]:
		editor.set_aircraft("gp-extra-300s-60", true)
		editor.set_recipe({scale = scale_value})
		var scale_control := editor.find_child("Scale", true, false) as OptionButton
		var trial_control := editor.find_child("TestFly", true, false) as Button
		var scale_reason := editor.find_child("ScaleSupport", true, false) as Label
		check("Extra %.0f%% is blocked while finite-glow transforms remain fixed" % (scale_value * 100.0),
			scale_control != null and scale_control.disabled
			and trial_control != null and trial_control.disabled
			and scale_reason != null and scale_reason.text.contains("finite-glow installation data must remain fixed")
			and host.flight == null)
	# UI-40j: the Workshop reopens on the page last used in this app run.
	editor._set_page("lighting")
	host.close_workshop()
	await ui.settle()
	host.open_workshop()
	await ui.settle()
	var reopened: Node = host.screens.top()
	check("Workshop reopens on the page last used", reopened != editor and reopened.call("current_page") == "lighting",
		str(reopened.call("current_page")))
	reopened._set_page("setup")
	host.close_workshop()
	await ui.settle()
	host.home.set_start_choice("airborne")
	host.start_flight()
	check("original aircraft still starts", host.flight != null and host.flight.startup_error.is_empty())
	if host.flight != null:
		var original: Node = host.flight
		original.session.sim.process_mode = Node.PROCESS_MODE_DISABLED
		host.open_pause()
		check("ordinary flight Pause does not retain an earlier trial identity", not host.pause_menu.identity_label.text.contains("Testing unsaved build"))
		check("paused original accepts an independent sky", original.apply_sky_config(SkyConfig.for_preset("broken")).ok)
		original.remember_lighting_selection = false # Natural Random's temporary save scope.
		original.set_night_options("off", true, "off")
		original._env.tonemap_exposure = 2.7
		Exposure.set_value(2.7)
		host.open_workshop()
		await ui.settle()
		var checkpoint: Dictionary = original.session.sim.checkpoint()
		var editor_from_pause: Node = host.screens.top()
		var bad := payload.duplicate(true)
		bad.recipe.scale = 0.0
		host._start_workshop_trial(bad)
		check("invalid draft retains original flight and editor", host.flight == original and host.screens.top() == editor_from_pause)
		var retained_exposure: float = original._env.tonemap_exposure
		# Fail only after the previous flight was detached: scratch qualification ignores lighting,
		# the candidate Main refuses it (import closeout follow-up 02). Disposable injection.
		var log_path := "user://workshop_rollback_%d.orfl" % Time.get_ticks_usec()
		check("previous flight log starts", original.flight_log.start(log_path) == OK and original.flight_log.recording)
		var valid_lighting: Dictionary = original.lighting_config.duplicate(true)
		original.lighting_config = {mode = "invalid"}
		host._start_workshop_trial(payload)
		original.lighting_config = valid_lighting
		check("failed candidate startup preserves old flight and camera", host.flight == original and original.is_inside_tree() and root.get_camera_3d() == original._camera)
		check("failed candidate startup preserves old recorder", original.recorder != null and original.session.sim.tick == checkpoint.tick)
		var tick_before: int = original.session.sim.tick
		original.session.sim.step()
		check("failed candidate startup keeps the same log open for a later tick", original.flight_log.recording
			and original.flight_log.failure.is_empty() and original.flight_log.path == log_path
			and original.session.sim.tick == tick_before + 1)
		checkpoint = original.session.sim.checkpoint()
		check("failed candidate startup preserves adapted exposure", is_equal_approx(original._env.tonemap_exposure, retained_exposure) and is_equal_approx(Exposure.last, retained_exposure))
		payload.recipe.scale = 0.5
		# Direct CLI flight routes expose Workshop without constructing this Home service.
		var retained_display_preferences: Variant = host.display_preferences
		host.display_preferences = null
		host._start_workshop_trial(payload)
		host.display_preferences = retained_display_preferences
		check("50% trial from Pause starts independently", host.flight != original and not original.is_inside_tree())
		check("a committed trial finalizes the previous flight log once", host.flight == original or not original.flight_log.recording)
		if not original.flight_log.recording:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(log_path))
		check("trial starts without the Home display-preference service", host.flight != original
			and host.flight.startup_error.is_empty())
		if host.flight != original:
			check("trial inherits the temporary save scope and full night context", not host.flight.remember_lighting_selection
				and host.flight.night_options == original.night_options)
			var saved_before: PackedByteArray = FileAccess.get_file_as_bytes(host.preferences_path)
			var moon_before: Dictionary = World.moon_config()
			host.open_pause()
			host.open_time_of_day()
			host.time_of_day_dialog.applied_sky_config = SkyConfig.for_preset("clear")
			host.time_of_day_dialog.applied_night_options = host.flight.night_options.duplicate(true)
			var trial_moon := moon_before.duplicate(true)
			trial_moon.moon = "off"
			host.time_of_day_dialog.applied_moon_config = trial_moon
			await host._on_time_of_day_applied(host.flight.lighting_config.duplicate(true))
			check("trial can choose its own sky without changing normal defaults", host.flight.sky_config.preset == "clear"
				and FileAccess.get_file_as_bytes(host.preferences_path) == saved_before)
			host.end_flight()
			check("trial return preserves adapted exposure", is_equal_approx(original._env.tonemap_exposure, retained_exposure) and is_equal_approx(Exposure.last, retained_exposure))
			await ui.settle()
			check("return restores previous flight", host.flight == original and original.is_inside_tree())
			check("original tick and state preserved", original.session.sim.tick == checkpoint.tick and original.session.sim.state == checkpoint.state)
			check("previous flight remains paused", original.session.sim.paused)
			check("return restores original sky presentation", original.sky_config.preset == "broken" and Atmosphere.appearance_config().preset == "broken")
			check("return restores the retained Moon context", World.moon_config() == moon_before)
			check("Pause editor draft preserved", host.screens.top() == editor_from_pause)
	await ui.close_app(host)
	DirAccess.remove_absolute("user://test_workshop_integration.cfg")
	print("Workshop integration: %d failed" % failures)
	quit(1 if failures else 0)


func _check_wreck_scale(airplane: Node3D, visual_id: String, scale_value: float) -> void:
	# Preserve the same propeller phase and surface deflections in the reference.
	var original := airplane.duplicate(0) as Node3D
	original.scale = Vector3.ONE
	root.add_child(original)
	var baseline := Wreck.new()
	var scaled := Wreck.new()
	root.add_child(baseline)
	root.add_child(scaled)
	var prepared := baseline.prepare(original) and scaled.prepare(airplane)
	check("wreck geometry follows %s at %.0f%%" % [visual_id, scale_value * 100.0], prepared
		and scaled._whole_bounds.size.is_equal_approx(baseline._whole_bounds.size * scale_value))
	check("wreck rigid bodies keep unit scale", scaled._bodies.all(func(body: RigidBody3D) -> bool:
		return body.scale.is_equal_approx(Vector3.ONE)))
	scaled.free()
	baseline.free()
	original.free()
