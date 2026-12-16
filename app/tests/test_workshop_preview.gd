extends SceneTree

const PreviewScript := preload("res://ui/workshop_preview.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const AIRCRAFT_ID := "jensen-das-ugly-stik-60"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _settle(frames := 3) -> void:
	for _index: int in frames:
		await process_frame


func _run() -> void:
	await _check_creator_return()
	root.size = Vector2i(1280, 720)
	var preview := PreviewScript.new() as Control
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(preview)
	await _settle()
	preview.set_aircraft(AIRCRAFT_ID, 1.0)
	await _settle()
	_check_reflection_reference(preview)

	var model_root := preview.get("_airplane_root") as Node3D
	var model_bounds: AABB = preview.get("_model_bounds")
	var viewport := preview.get("_viewport") as SubViewport
	var camera := preview.get("_camera") as Camera3D
	var grid := preview.get("_grid") as MeshInstance3D
	var size_label := preview.find_child("PreviewSizeLabel", true, false) as Label
	_check("builds an independent still model and viewport", is_instance_valid(model_root)
		and is_instance_valid(viewport) and viewport.own_world_3d
		and preview.find_child("Simulation", true, false) == null)
	_check("preview stays idle outside one-shot viewport redraws", not preview.is_processing()
		and not preview.is_physics_processing()
		and viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS,
		"update_mode=%d" % viewport.render_target_update_mode)
	_check("fits every model bound inside the inspection viewport", _all_bounds_fit(preview, 1.0, 0.90), _projected_bounds_text(preview, 1.0))
	_check("size label names the actual scale and span", size_label != null
		and size_label.text.contains("100%") and size_label.text.contains("span")
		and size_label.tooltip_text.contains("0.50 m"), size_label.text if size_label != null else "missing label")
	var default_width_fraction := _projected_mesh_width_fraction(preview)
	_check("default inspection uses the target width while retaining margin",
		default_width_fraction >= 0.55 and default_width_fraction <= 0.75,
		"projected width fraction=%.3f" % default_width_fraction)
	var previous_text_scale := UiTheme.text_scale
	UiTheme.text_scale = 2.0
	preview._on_theme_changed()
	var inspect_button := preview.find_child("InspectMode", true, false) as Button
	var side_button := preview.find_child("CompareSide", true, false) as Button
	var original_button := preview.find_child("CompareOriginal", true, false) as Button
	var draft_button := preview.find_child("CompareDraft", true, false) as Button
	var reset_button := preview.find_child("ResetView", true, false) as Button
	var camera_menu_button := preview.find_child("CameraMenuButton", true, false) as Button
	var badge_panel := preview.find_child("PreviewSizeBadge", true, false) as Control
	_check("preview controls and size badge follow the shared 200% text scale",
		is_equal_approx(inspect_button.get_theme_font_size("font_size"), UiTheme._font_size(14))
		and is_equal_approx(size_label.get_theme_font_size("font_size"), UiTheme._font_size(15)))
	_check("200% toolbar keeps the comparison side and camera reachable without wrapping duplicates",
		side_button.visible and camera_menu_button.visible and not original_button.visible
		and not draft_button.visible and not reset_button.visible,
		"side=%s camera=%s original=%s draft=%s reset=%s" % [side_button.visible, camera_menu_button.visible,
		original_button.visible, draft_button.visible, reset_button.visible])
	_check("200% size badge grows to fit its span text inside the preview",
		badge_panel.size.x > 260.0 and preview.get_global_rect().encloses(badge_panel.get_global_rect()),
		"badge=%s preview=%s" % [badge_panel.get_global_rect(), preview.get_global_rect()])
	preview.set_view_mode("compare")
	preview.set_comparison_original(false)
	side_button.grab_focus()
	await _key(KEY_ENTER)
	_check("single high-scale comparison control toggles Original and Draft",
		bool(preview.get_view_state().comparison_original) and side_button.text == "Original")
	preview.set_view_mode("inspect")
	UiTheme.text_scale = previous_text_scale
	preview._on_theme_changed()
	await _settle()
	_check("grid uses the declared half-meter world spacing", _grid_spacing_is_world_units(grid))
	for extreme_scale: float in [0.1, 0.35, 0.5, 2.0, 2.25, 5.0]:
		preview.set_aircraft(AIRCRAFT_ID, extreme_scale)
		await _settle()
		_check("qualified %.0f%% scale retains all model bounds" % (extreme_scale * 100.0),
			is_equal_approx(float(preview.get("_requested_scale")), extreme_scale)
			and _all_bounds_fit(preview, extreme_scale, 0.90), _projected_bounds_text(preview, extreme_scale))

	preview.set_aircraft(AIRCRAFT_ID, 0.6)
	await _settle()
	var recipe_scale_before := float(preview.get("_requested_scale"))
	var inspect_distance := camera.position.length()
	_check("Inspect refits the effective draft scale without changing its value",
		is_equal_approx(recipe_scale_before, 0.6) and _all_bounds_fit(preview, 0.6, 0.90), _projected_bounds_text(preview, 0.6))

	preview.set_view_mode("compare")
	await _settle()
	var compare_distance := camera.position.length()
	var compare_camera_position := camera.position
	var compare_camera_basis := camera.basis
	var pair_grid := preview.get("_grid") as MeshInstance3D
	_check("Compare fits the larger original member and keeps draft scale intact",
		compare_distance > inspect_distance and is_equal_approx(float(preview.get("_requested_scale")), recipe_scale_before)
		and _all_bounds_fit(preview, 0.6, 0.90), _projected_bounds_text(preview, 0.6))

	preview.set_comparison_original(true)
	await _settle()
	var original_root := preview.get("_airplane_root") as Node3D
	_check("original toggle shows 100% at the identical camera and grid",
		is_equal_approx(original_root.scale.x, 1.0)
		and camera.position.distance_to(compare_camera_position) < 0.0001
		and camera.basis.is_equal_approx(compare_camera_basis)
		and preview.get("_grid") == pair_grid
		and _all_bounds_fit(preview, 1.0, 0.90), _projected_bounds_text(preview, 1.0))
	_check("comparison size label reports original span in world units",
		size_label.text.begins_with("Original") and size_label.text.contains("100%")
		and size_label.text.contains("span"), size_label.text)

	preview.set_comparison_original(false)
	await _settle()
	var draft_root := preview.get("_airplane_root") as Node3D
	_check("draft toggle shows its actual 60% scale without refitting the pair",
		is_equal_approx(draft_root.scale.x, 0.6)
		and camera.position.distance_to(compare_camera_position) < 0.0001
		and _all_bounds_fit(preview, 0.6, 0.90), _projected_bounds_text(preview, 0.6))
	_check("switching view mode leaves the recipe value unchanged",
		is_equal_approx(float(preview.get("_requested_scale")), recipe_scale_before))

	for standard_view: String in ["front", "side", "top"]:
		preview.set_standard_view(standard_view)
		await _settle(1)
		_check("%s standard view retains all tips" % standard_view,
			_all_bounds_fit(preview, 0.6, 0.90), _projected_bounds_text(preview, 0.6))

	preview.zoom_by(4.0)
	await _settle(1)
	_check("zoom clamps while retaining all projected bounds", _all_bounds_fit(preview, 0.6, 0.95), _projected_bounds_text(preview, 0.6))
	preview.orbit_by(725.0, 400.0)
	var orbit_state: Dictionary = preview.get_view_state()
	_check("orbit wraps yaw and clamps pitch", float(orbit_state.yaw_deg) >= 0.0 and float(orbit_state.yaw_deg) < 360.0
		and is_equal_approx(float(orbit_state.pitch_deg), 88.0))
	preview.restore_view_state({"mode": "compare", "comparison_original": true,
		"yaw_deg": 45.0, "pitch_deg": 15.0, "zoom": 1.2, "standard_view": "custom"})
	await _settle(1)
	var restored: Dictionary = preview.get_view_state()
	_check("view state restore preserves presentation state only",
		restored.mode == "compare" and bool(restored.comparison_original)
		and is_equal_approx(float(restored.yaw_deg), 45.0)
		and is_equal_approx(float(restored.pitch_deg), 15.0)
		and is_equal_approx(float(restored.zoom), 1.2)
		and is_equal_approx(float(preview.get("_requested_scale")), recipe_scale_before))
	preview.reset_view()
	await _settle(1)
	var reset_state: Dictionary = preview.get_view_state()
	_check("Reset restores the default angle and zoom without changing Compare selection",
		reset_state.mode == "compare" and bool(reset_state.comparison_original)
		and is_equal_approx(float(reset_state.zoom), 1.0)
		and is_equal_approx(float(reset_state.yaw_deg), 165.0)
		and is_equal_approx(float(reset_state.pitch_deg), 15.0))

	preview.grab_focus()
	var before_keyboard: Dictionary = preview.get_view_state()
	await _key(KEY_RIGHT)
	var after_keyboard: Dictionary = preview.get_view_state()
	_check("focused arrow keys orbit without a pointer",
		not is_equal_approx(float(before_keyboard.yaw_deg), float(after_keyboard.yaw_deg)))
	var front_button := preview.find_child("ViewFront", true, false) as Button
	front_button.grab_focus()
	await _key(KEY_ENTER)
	_check("focusable standard-view controls activate from the keyboard",
		is_equal_approx(float(preview.get_view_state().yaw_deg), 180.0)
		and is_equal_approx(float(preview.get_view_state().pitch_deg), 0.0))
	_check("Front standard view looks toward the aircraft's -Z nose",
		(camera.position.z < 0.0) and is_equal_approx(float(preview.get_view_state().yaw_deg), 180.0),
		"camera=%s state=%s" % [camera.position, preview.get_view_state()])
	var orbit_left_button := preview.find_child("OrbitLeft", true, false) as Button
	orbit_left_button.grab_focus()
	await _key(KEY_ENTER)
	_check("focusable orbit controls provide a pointer-free menu-pad action",
		is_equal_approx(float(preview.get_view_state().yaw_deg), 170.0))

	# Mouse input starts only over aircraft pixels; toolbar and outside movement do not orbit.
	preview.set_view_mode("inspect")
	preview.set_standard_view("front")
	await _settle(1)
	var view_rect: Rect2 = (preview.get("_viewport_container") as Control).get_global_rect()
	var center := view_rect.get_center()
	var camera_button := preview.find_child("OrbitLeft", true, false) as Button
	var camera_button_center := camera_button.get_global_rect().get_center()
	var before_camera_button_drag: Dictionary = preview.get_view_state()
	await _mouse_button(camera_button_center, MOUSE_BUTTON_LEFT, true)
	await _mouse_motion(center)
	await _mouse_button(center, MOUSE_BUTTON_LEFT, false)
	var after_camera_button_drag: Dictionary = preview.get_view_state()
	_check("camera toolbar drag does not orbit the model beneath its overlay",
		is_equal_approx(float(after_camera_button_drag.yaw_deg), float(before_camera_button_drag.yaw_deg))
		and is_equal_approx(float(after_camera_button_drag.pitch_deg), float(before_camera_button_drag.pitch_deg)))
	var outside := Vector2(center.x, maxf(view_rect.end.y + 8.0, root.size.y - 4.0))
	var keyboard_before: Dictionary = preview.get_view_state()
	await _mouse_button(center, MOUSE_BUTTON_LEFT, true)
	await _mouse_motion(center + Vector2(24.0, 12.0))
	await _mouse_button(center + Vector2(24.0, 12.0), MOUSE_BUTTON_LEFT, false)
	var dragged: Dictionary = preview.get_view_state()
	_check("mouse drag inside the viewport orbits the aircraft",
		not is_equal_approx(float(dragged.yaw_deg), float(keyboard_before.yaw_deg))
		and not is_equal_approx(float(dragged.pitch_deg), float(keyboard_before.pitch_deg)))

	var outside_start := Vector2(center.x, 24.0)
	var before_outside_drag: Dictionary = preview.get_view_state()
	await _mouse_button(outside_start, MOUSE_BUTTON_LEFT, true)
	await _mouse_motion(center)
	await _mouse_button(center, MOUSE_BUTTON_LEFT, false)
	var after_outside_drag: Dictionary = preview.get_view_state()
	_check("drag that starts outside the image does not change the camera",
		is_equal_approx(float(after_outside_drag.yaw_deg), float(before_outside_drag.yaw_deg))
		and is_equal_approx(float(after_outside_drag.pitch_deg), float(before_outside_drag.pitch_deg)))

	var before_wheel: float = float(preview.get_view_state().zoom)
	await _mouse_button(center, MOUSE_BUTTON_WHEEL_UP, true)
	await _mouse_button(center, MOUSE_BUTTON_WHEEL_UP, false)
	var after_wheel: float = float(preview.get_view_state().zoom)
	_check("mouse wheel zooms only inside the viewport", after_wheel > before_wheel)
	var outside_zoom_before: float = after_wheel
	await _mouse_button(outside_start, MOUSE_BUTTON_WHEEL_UP, true)
	await _mouse_button(outside_start, MOUSE_BUTTON_WHEEL_UP, false)
	_check("mouse wheel over toolbar does not change zoom",
		is_equal_approx(float(preview.get_view_state().zoom), outside_zoom_before))

	var widescreen_layout := PreviewScript.new() as Control
	widescreen_layout.position = Vector2(50.0, 180.0)
	widescreen_layout.size = Vector2(680.0, 368.0)
	root.add_child(widescreen_layout)
	await _settle()
	var widescreen_image := widescreen_layout.find_child("PreviewImage", true, false) as Control
	_check("720p preview retains at least 320 px of image height",
		widescreen_image.size.y >= 320.0,
		"image=%s preview=%s" % [widescreen_image.size, widescreen_layout.size])
	widescreen_layout.queue_free()
	await process_frame
	root.size = Vector2i(960, 540)
	var short_layout := PreviewScript.new() as Control
	short_layout.custom_minimum_size.x = 0.0
	short_layout.custom_minimum_size.y = 0.0
	short_layout.position = Vector2(50.0, 180.0)
	short_layout.size = Vector2(280.0, 140.0)
	UiTheme.text_scale = 2.0
	root.add_child(short_layout)
	await _settle()
	var short_image := short_layout.find_child("PreviewImage", true, false) as Control
	var short_camera_button := short_layout.find_child("CameraMenuButton", true, false) as Button
	var short_camera_menu := short_layout.find_child("CameraControlsMenu", true, false) as PopupMenu
	var short_notice := short_layout.find_child("CompactPreviewNotice", true, false) as Control
	_check("short preview keeps a camera menu and an explicit inspection-size notice reachable",
		short_camera_button.visible and short_notice.visible and short_camera_menu.get_item_count() >= 10
		and short_layout.get_global_rect().encloses(short_camera_button.get_global_rect()),
		"preview=%s image=%s camera=%s" % [short_layout.size, short_image.size, short_camera_button.get_global_rect()])
	var narrow_toolbar_top := float(short_layout.get("_viewport_container").get("offset_top"))
	short_layout.size.x = 680.0
	await _settle()
	var wide_toolbar_top := float(short_layout.get("_viewport_container").get("offset_top"))
	_check("200% toolbar refits when the preview widens across a row-wrap breakpoint",
		wide_toolbar_top < narrow_toolbar_top and short_camera_button.get_global_rect().end.x <= short_layout.get_global_rect().end.x,
		"narrow top=%.1f wide top=%.1f" % [narrow_toolbar_top, wide_toolbar_top])
	short_camera_button.grab_focus()
	await _key(KEY_ENTER)
	await _settle(2)
	_check("compact camera popup opens from its focused menu-pad control", short_camera_menu.visible)
	_check("large-font camera popup uses scaled text and stays below the window height cap",
		is_equal_approx(short_camera_menu.get_theme_font_size("font_size"), UiTheme._font_size(14))
		and short_camera_menu.max_size.y <= root.size.y - 24
		and short_camera_menu.size.y <= short_camera_menu.max_size.y,
		"font=%s size=%s max=%s window=%s" % [short_camera_menu.get_theme_font_size("font_size"), short_camera_menu.size,
		short_camera_menu.max_size, root.size])
	short_camera_menu.hide()
	short_layout.queue_free()
	await process_frame
	UiTheme.text_scale = previous_text_scale

	root.size = Vector2i(380, 250)
	await _settle()
	var compact_preview_rect := preview.get_global_rect()
	var compact_image := preview.find_child("PreviewImage", true, false) as Control
	var compact_toolbar := preview.find_child("PreviewControls", true, false) as Control
	var compact_camera_toolbar := preview.find_child("CameraControls", true, false) as Control
	var compact_layout_fits := compact_image.size.y > 80.0 and compact_preview_rect.encloses(compact_image.get_global_rect())
	compact_layout_fits = compact_layout_fits and compact_preview_rect.encloses(compact_camera_toolbar.get_global_rect())
	for control_name: String in ["InspectMode", "CompareMode", "CompareOriginal", "CompareDraft", "ResetView",
			"ViewFront", "ViewSide", "ViewTop", "OrbitLeft", "OrbitUp", "OrbitDown", "OrbitRight", "ZoomOut", "ZoomIn"]:
		var control := preview.find_child(control_name, true, false) as Control
		compact_layout_fits = compact_layout_fits and is_instance_valid(control)
		if is_instance_valid(control):
			compact_layout_fits = compact_layout_fits and compact_preview_rect.encloses(control.get_global_rect())
	_check("compact preview keeps image and every pointer-free control inside its bounds", compact_layout_fits,
		"preview=%s toolbar=%s image=%s" % [compact_preview_rect, compact_toolbar.get_global_rect() if compact_toolbar != null else Rect2(), compact_image.get_global_rect() if compact_image != null else Rect2()])
	_check("compact resize retains all model bounds at the saved zoom", _all_bounds_fit(preview, 0.6, 0.95), _projected_bounds_text(preview, 0.6))
	root.size = Vector2i(1280, 720)
	await _settle()

	await _settle(5)
	_check("one-shot preview rendering settles to idle", not preview.is_processing()
		and viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS,
		"update_mode=%d" % viewport.render_target_update_mode)
	preview.queue_free()
	await process_frame
	print("workshop preview checks: %d failures" % _failures)
	quit(_failures)


func _check_creator_return() -> void:
	root.size = Vector2i(1920, 1080)
	var library := "user://test_preview_reveal_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var workshop := preload("res://ui/workshop.gd").new()
	workshop.initial_aircraft_id = AIRCRAFT_ID
	workshop.variants_root = library.path_join("variants")
	workshop.creator_store_root = library.path_join("creator")
	root.add_child(workshop)
	await _settle(5)
	var preview := workshop._preview
	var viewport := preview._viewport
	var original_size := viewport.size
	var camera_pose := preview._camera.transform
	_check("wide Workshop has a visible model before opening Creator",
		preview.is_visible_in_tree() and is_instance_valid(preview._airplane_root))
	workshop.open_creator()
	await _settle()
	_check("Creator hides the stock viewport", workshop.creator_active() and not preview.is_visible_in_tree()
		and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	workshop.close_creator()
	await _settle()
	_check("same-size Creator return restores one-shot preview", preview.is_visible_in_tree()
		and viewport.size == original_size and preview._camera.transform == camera_pose
		and viewport.render_target_update_mode == SubViewport.UPDATE_ONCE,
		"size=%s mode=%d" % [viewport.size, viewport.render_target_update_mode])

	# A second cover or a Play command may arrive before the revealed canvas draws.
	preview.hide()
	preview.show()
	preview.hide()
	await _settle()
	_check("a covered preview stays disabled after a rapid reveal",
		viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	preview.set_view_mode("compare")
	preview.set_comparison_original(true)
	_check("hidden comparison validates its lighting without scheduling a draw",
		preview.get_lighting_capability_report().state == "original"
		and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	preview.set_comparison_original(false)
	preview.set_view_mode("inspect")
	preview.set_preview_night(true) # Auto needs powered lamps to require continuous redraws.
	preview.show()
	preview.toggle_playback()
	await _settle()
	_check("playback on reveal keeps the viewport live", preview.is_processing()
		and preview._playhead_tick > 0 and viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	preview.hide()
	_check("covering playback stops the preview clock", not preview.is_processing())
	workshop.queue_free()
	await _settle()
	_remove_library(ProjectSettings.globalize_path(library))


func _remove_library(path: String) -> void:
	for directory: String in DirAccess.get_directories_at(path):
		_remove_library(path.path_join(directory))
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _check_reflection_reference(preview: Control) -> void:
	var environment := preview.get("_preview_environment") as Environment
	var day_sky := environment.sky
	_check("day preview provides a local reflection environment", day_sky != null
		and environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY)
	if day_sky == null:
		return
	_check("reflection reference is bounded and completes its radiance in one update",
		day_sky.radiance_size == Sky.RADIANCE_SIZE_128 and day_sky.process_mode == Sky.PROCESS_MODE_QUALITY)
	var material := day_sky.sky_material as PanoramaSkyMaterial
	_check("reflection reference uses a static panorama rather than light-driven sky inputs", material != null)
	if material != null:
		var panorama := material.panorama as GradientTexture2D
		_check("reflection panorama has a small fixed HDR allocation", panorama != null
			and panorama.width == 128 and panorama.height == 64 and panorama.use_hdr)
	var camera: Camera3D = preview.get("_camera")
	var camera_transform := camera.transform
	var view_state: Dictionary = preview.get_view_state()
	for cycle in 3:
		preview.set_preview_night(true)
		_check("night cycle %d retains the original flat-background reflection" % cycle,
			environment.sky == null and environment.reflected_light_source == Environment.REFLECTION_SOURCE_BG
			and environment.background_color == PreviewScript.NIGHT_BACKGROUND
			and is_equal_approx(environment.tonemap_exposure, 8.0))
		preview.set_preview_night(false)
		_check("day cycle %d reuses the same reflection resource" % cycle,
			environment.sky == day_sky and environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY
			and environment.background_mode == Environment.BG_COLOR
			and environment.background_color == PreviewScript.BACKGROUND
			and environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR
			and is_equal_approx(environment.tonemap_exposure, 0.65))
	_check("day/night leaves the inspection camera and view state intact", camera.transform == camera_transform
		and preview.get_view_state() == view_state)
	_check("reflection reference adds no reflection probe or processing loop",
		preview.find_children("*", "ReflectionProbe", true, false).is_empty() and not preview.is_processing())


func _all_bounds_fit(preview: Control, scale: float, maximum_half_extent: float) -> bool:
	var bounds: AABB = preview.get("_model_bounds")
	var rig := preview.get("_rig") as Node3D
	var camera := preview.get("_camera") as Camera3D
	var size: Vector2 = camera.get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return false
	for corner_index: int in 8:
		var model_point := (bounds.get_endpoint(corner_index) - bounds.get_center()) * scale
		var point: Vector3 = rig.global_transform * model_point
		if camera.is_position_behind(point):
			return false
		var screen := camera.unproject_position(point)
		var normalized := Vector2(screen.x / size.x, screen.y / size.y)
		if normalized.x < (1.0 - maximum_half_extent) * 0.5 - 0.01 or normalized.x > 1.0 - (1.0 - maximum_half_extent) * 0.5 + 0.01:
			return false
		if normalized.y < (1.0 - maximum_half_extent) * 0.5 - 0.01 or normalized.y > 1.0 - (1.0 - maximum_half_extent) * 0.5 + 0.01:
			return false
	return true


func _projected_bounds_text(preview: Control, scale: float) -> String:
	var bounds: AABB = preview.get("_model_bounds")
	var rig := preview.get("_rig") as Node3D
	var camera := preview.get("_camera") as Camera3D
	var size: Vector2 = camera.get_viewport().get_visible_rect().size
	var points: Array[Vector2] = []
	for corner_index: int in 8:
		var point: Vector3 = rig.global_transform * ((bounds.get_endpoint(corner_index) - bounds.get_center()) * scale)
		points.append(camera.unproject_position(point) / size)
	return "size=%s bounds=%s" % [size, points]


func _projected_mesh_width_fraction(preview: Control) -> float:
	var airplane_root := preview.get("_airplane_root") as Node3D
	var camera := preview.get("_camera") as Camera3D
	var size: Vector2 = camera.get_viewport().get_visible_rect().size
	var minimum_x := INF
	var maximum_x := -INF
	for node: Node in airplane_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if not mesh_instance.is_visible_in_tree() or mesh_instance.mesh == null:
			continue
		for surface_index: int in mesh_instance.mesh.get_surface_count():
			var arrays: Array = mesh_instance.mesh.surface_get_arrays(surface_index)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for vertex: Vector3 in vertices:
				var point: Vector3 = mesh_instance.global_transform * vertex
				if camera.is_position_behind(point):
					continue
				var screen := camera.unproject_position(point)
				minimum_x = minf(minimum_x, screen.x)
				maximum_x = maxf(maximum_x, screen.x)
	return (maximum_x - minimum_x) / size.x


func _grid_spacing_is_world_units(grid_instance: MeshInstance3D) -> bool:
	if not is_instance_valid(grid_instance) or grid_instance.mesh == null:
		return false
	var vertex_array: Array = grid_instance.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = vertex_array[Mesh.ARRAY_VERTEX]
	return vertices.size() > 7 and is_equal_approx(vertices[4].x - vertices[0].x, 0.5)


func _mouse_button(position: Vector2, button_index: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button_index
	event.pressed = pressed
	event.position = position
	event.global_position = position
	Input.parse_input_event(event)
	await process_frame


func _mouse_motion(position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	event.relative = Vector2(24.0, 12.0)
	Input.parse_input_event(event)
	await process_frame


func _key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame
