extends SceneTree
## AC-11: an unsaved Creator candidate flies through the real root and Main, then returns to the
## same Workshop screen. Rendering is headless; this checks ownership and wiring, not appearance.
const AppRoot := preload("res://app_root.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Importer := preload("res://workshop/creator/source_importer.gd")
const Authoring := preload("res://workshop/creator/authoring.gd")
const R := preload("res://workshop/creator/result.gd")
const Fixtures := preload("res://tests/creator_fixtures.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const CreatorVisual := preload("res://workshop/creator/visual_builder.gd")
const CreatorMount := preload("res://workshop/creator/fpv_mount.gd")
const CameraSettings := preload("res://render/camera/camera_settings.gd")
const CreatorTrial := preload("res://workshop/creator/trial.gd")
const RB := preload("res://physics/rigid_body.gd")

var failures := 0
## The Creator library of this run: a temporary folder, never the player's own.
var _store_root := ""
var _prefs_root := ""
var _default_library_existed := false


func _initialize() -> void:
	_default_library_existed = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://aircraft_creator"))
	_run.call_deferred()


func _remove_tree(path: String) -> void:
	for directory: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(directory))
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func check(label: String, condition: bool, detail := "") -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", label, " ", detail)


func _plane_stl() -> PackedByteArray:
	var triangles: Array = [
		[[0, 500, 0], [-40, -700, 0], [40, -700, 0]],
		[[-750, 100, 0], [750, 100, 0], [0, 200, 0]],
		[[0, -700, 0], [0, -620, 0], [0, -700, 120]],
	]
	var bytes := PackedByteArray()
	bytes.resize(84 + 50 * triangles.size())
	bytes.encode_u32(80, triangles.size())
	var offset := 84
	for triangle: Array in triangles:
		offset += 12
		for vertex: Array in triangle:
			for component: int in 3:
				bytes.encode_float(offset, float(vertex[component]))
				offset += 4
		offset += 2
	return bytes


func _payload(start: String) -> Dictionary:
	var document := Authoring.new()
	var admitted: Dictionary = Importer.inspect_bytes(_plane_stl(), "plane.stl")
	if not admitted.ok:
		return {}
	document.set_source(admitted.value)
	document.set_axis("nose_axis", "+y")
	document.set_axis("up_axis", "+z")
	document.set_units("mm")
	document.set_datum([0.0, 200.0, 0.0])
	document.apply_values(document.starting_values(), true)
	document.propose_inventory()
	var compiled: Dictionary = document.compile()
	if not compiled.ok:
		printerr("\n".join(R.texts(compiled)))
		return {}
	return {creator_candidate = compiled.value, creator_source = document.source(),
		creator_placement = document.placement(), creator_name = "Flow test", start_choice = start}


func _run() -> void:
	var host := AppRoot.new()
	host.user_args = PackedStringArray()
	_prefs_root = "user://creator_flow_settings_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_prefs_root)) != OK:
		host.free()
		quit(1)
		return
	host.preferences_path = _prefs_root.path_join("player.cfg")
	root.add_child(host)
	var ui := Driver.new(self)
	await ui.settle()
	host.home.workshop_button.grab_focus()
	await ui.tap(KEY_ENTER)
	check("Workshop opens", host.screens.is_top("workshop"))
	var editor: Node = host.screens.top()
	check("Workshop offers the Creator", editor.find_child("OpenCreator", true, false) is Button)
	_store_root = "user://creator_flow_store_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	editor.creator_store_root = _store_root

	var payload: Dictionary = _payload("airborne")
	check("candidate prepared", not payload.is_empty())
	if payload.is_empty():
		_finish(host)
		return

	# Unsupported start: refused before anything is built, and never substituted.
	var runway: Dictionary = payload.duplicate()
	runway.start_choice = "runway"
	editor.trial_requested.emit(runway)
	check("runway start is refused for a gearless Creator aircraft", host.flight == null and host.screens.top() == editor)

	# A dictionary posing as an accepted candidate is refused.
	var forged: Dictionary = payload.duplicate()
	forged.creator_candidate = {ok = true}
	editor.trial_requested.emit(forged)
	check("a forged candidate is refused", host.flight == null and host.screens.top() == editor)

	var first_revision := ""
	for start: String in ["airborne", "hand_launch"]:
		payload.start_choice = start
		editor.trial_requested.emit(payload)
		check(start + ": trial starts", host.flight != null and host.flight.startup_error.is_empty(),
			"" if host.flight == null else str(host.flight.startup_error))
		if host.flight == null:
			continue
		var flight: Node = host.flight
		var session: Node = flight.session
		check(start + ": the compiled aircraft flies, not a catalog entry", str(flight.aircraft_id).begins_with("user-aircraft-")
			and not Catalog.has(flight.aircraft_id) and str(session.aircraft.model.id) == str(flight.aircraft_id))
		check(start + ": requested start kept", str(session.start_choice) == start and str(session.start_error).is_empty())
		var backend: Dictionary = session.stage_backend_status()
		check(start + ": reference evaluator pinned, native never requested", str(backend.requested) == "gdscript_reference"
			and str(backend.identity.backend) == "gdscript_reference")
		check(start + ": finite battery from the frozen record", str(session.aircraft.model.propulsion.get("battery", {}).get("kind", "")) == "ocv_resistance")
		var airplane: Dictionary = flight.get("_airplane")
		var visual: Node3D = airplane.get("root")
		check(start + ": runtime visual is in the world", visual != null and visual.is_inside_tree() and str(visual.name) == "airplane"
			and visual.find_child("stl_mesh", true, false) is MeshInstance3D and airplane.propeller is Node3D)
		check(start + ": the Workshop waits detached", not host.screens.is_top("workshop"))
		for _frame: int in 30:
			await process_frame
		var state: PackedFloat64Array = session.sim.state
		var finite := true
		for index: int in state.size():
			finite = finite and is_finite(state[index])
		check(start + ": flight state stays finite", finite and str(session.sim.fault_reason).is_empty())
		check(start + ": visual follows the simulated pose", visual.global_position.is_finite() and visual.global_position.length() > 0.0)
		var revision := _check_static_fpv(flight, start)
		if first_revision.is_empty():
			first_revision = revision
		else:
			check("the same installed appearance keeps its optical revision across starts", revision == first_revision)
		host.open_pause()
		check(start + ": Pause opens over the trial", host.screens.is_top("pause"))
		check(start + ": Pause names the unsaved aircraft under test", host.pause_menu.identity_label.text.contains("Flow test"),
			host.pause_menu.identity_label.text)
		host.end_flight()
		await ui.settle()
		check(start + ": returns to the same Workshop screen", host.flight == null and host.screens.top() == editor)
	await _tampered_trial(payload)
	await _bound_flight(host, editor, ui, payload)
	await _wizard_journey(host, editor, ui)
	_finish(host)


## Known geometry of the three imported STL triangles. +Y is the nose, +Z up,
## units are mm and the leading-edge datum is (0, 200, 0) mm.
func _check_static_fpv(flight: Node, start: String) -> String:
	var context: Dictionary = flight.fpv_mount_context()
	check(start + ": only the estimated nose is installed", context.mounts == ["front"] and context.selected == "front"
		and context.provenance == "estimated" and context.aircraft == "creator:" + str(flight._airplane.creator_source_sha256)
		and context.revision.length() == 64)
	if not context.mounts.has("front"):
		return ""
	var descriptor: Dictionary = flight._fpv_mounts.front
	check(start + ": estimated lens has two axes and a span-scaled near plane", descriptor.provenance == "estimated"
		and descriptor.look_limits_deg == Vector2(12, 8) and is_equal_approx(descriptor.near_m, 0.015))
	var original_view: String = flight._rig.view
	check(start + ": FPV selects through the flight rig", flight._rig.set_view("fpv") and flight._rig.can_drag_fpv())
	flight._render_pose(flight._pose_of(flight.session.sim.state), flight.session.surfaces(), 0.0)
	var body: Node3D = flight._airplane.root
	var camera: Camera3D = flight._camera
	var local := body.global_transform.affine_inverse() * camera.global_transform
	check(start + ": the rendered eye is centred and ahead of the measured nose", absf(local.origin.x) < 0.001
		and absf(local.origin.y - 0.060) < 0.001 and local.origin.z < -0.33 and local.origin.z > -0.52
		and local.basis.is_equal_approx(Basis.IDENTITY) and is_equal_approx(camera.near, 0.015))
	var config: Dictionary = flight.camera_preferences.duplicate(true)
	var original := config.duplicate(true)
	CameraSettings.set_mount_option(config, flight.aircraft_id, context.revision, "front", "camera_onboard_hfov", 65)
	CameraSettings.set_mount_option(config, context.aircraft, "a".repeat(64), "front", "camera_onboard_hfov", 65)
	flight.apply_camera_preferences(config)
	check(start + ": settings on the physical ID or another placement do not reach the imported model", flight._rig._fpv_hfov_deg == 90.0)
	CameraSettings.set_mount_option(config, context.aircraft, context.revision, "front", "camera_onboard_hfov", 75)
	flight.apply_camera_preferences(config)
	check(start + ": the verified source and placement own their lens", flight._rig._fpv_hfov_deg == 75.0
		and not flight.select_fpv_mount("cockpit") and not flight.select_fpv_mount("tail"))
	flight._refresh_fpv_mount()
	check(start + ": refreshing the installation preserves the source-bound lens", flight.fpv_mount_context().revision == context.revision
		and flight._rig.view == "fpv" and flight._rig._fpv_hfov_deg == 75.0)
	flight.apply_camera_preferences(original)
	flight._rig.set_view(original_view)
	return context.revision


## Main verifies a Creator trial itself: a frozen dictionary edited after freezing never flies.
func _tampered_trial(payload: Dictionary) -> void:
	var trial: Dictionary = CreatorTrial.freeze(payload)
	check("tamper: trial freezes", trial.get("ok", false))
	if not trial.get("ok", false):
		return
	var edited: Dictionary = trial.duplicate(true)
	edited.data.model.mass_kg = 0.05
	var flight: Node = load("res://main.tscn").instantiate()
	flight.aircraft_id = str(trial.identity.aircraft_id)
	flight.workshop_trial = edited
	flight.start_choice = "airborne"
	flight.interactive_start = true
	root.add_child(flight)
	await process_frame
	check("tamper: Main refuses an edited frozen trial", not str(flight.startup_error).is_empty() and flight.session == null,
		str(flight.startup_error))
	flight.queue_free()
	await process_frame


## AC-15/AC-17 through the real root and Main: a GLB with bound parts and solid paint flies with
## its surfaces following the simulated deflections and its propeller turning with the shaft.
func _bound_flight(host: Node, editor: Node, ui: RefCounted, stl_payload: Dictionary) -> void:
	var admitted: Dictionary = Importer.inspect_bytes(Fixtures.airplane_glb(), "plane.glb")
	check("bound: GLB fixture admitted", admitted.ok)
	if not admitted.ok:
		return
	var payload := {creator_candidate = stl_payload.creator_candidate, creator_source = admitted.value,
		creator_placement = Fixtures.AIRPLANE_PLACEMENT.duplicate(true), creator_name = "Bound parts",
		creator_bindings = Fixtures.airplane_bindings(), creator_appearance = {"mode": "solid", "color": "#2a6fdb"},
		start_choice = "airborne"}
	await _static_glb_flight(host, editor, ui, payload)
	var broken: Dictionary = payload.duplicate()
	broken.creator_bindings = Fixtures.airplane_bindings()
	broken.creator_bindings.controls.rudder[0].node = 99
	editor.trial_requested.emit(broken)
	check("bound: a binding to a missing part is refused before anything is built", host.flight == null and host.screens.top() == editor)
	editor.trial_requested.emit(payload)
	check("bound: trial starts", host.flight != null and host.flight.startup_error.is_empty(),
		"" if host.flight == null else str(host.flight.startup_error))
	if host.flight == null:
		return
	var flight: Node = host.flight
	var airplane: Dictionary = flight.get("_airplane")
	check("bound: moving surfaces and propeller have no static estimate", flight.fpv_mount_context().mounts.is_empty()
		and not flight._rig.set_view("fpv") and not flight.select_fpv_mount("front"))
	check("bound: the articulated runtime visual flies", bool(airplane.get("articulated", false)) and bool(airplane.get("has_propeller", false))
		and (airplane.get("hinges", {}) as Dictionary).size() == 5
		and str(airplane.model_manifest.builder.adapter) == "creator_articulated")
	var pivot: Node3D = airplane.get("propeller")
	var rest := {}
	for key: Variant in airplane.hinges:
		rest[key] = (airplane.hinges[key].node as Node3D).transform
	var angle_before: float = pivot.rotation.z
	for _frame: int in 30:
		await process_frame
	check("bound: the propeller turns with the shaft", pivot.is_inside_tree() and not is_equal_approx(pivot.rotation.z, angle_before))
	var painted := 0
	var meshes := 0
	for node: Node in (airplane.root as Node).find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		for surface: int in instance.mesh.get_surface_count():
			var material := instance.get_active_material(surface) as BaseMaterial3D
			# The speed-driven blur disc brings its own material; the model's surfaces carry the paint.
			if material != null and material.albedo_color.is_equal_approx(Color("#2a6fdb")):
				painted += 1
			meshes += 1
	check("bound: the solid paint reaches the flying model", painted == 8, "%d of %d surfaces" % [painted, meshes])
	# A held roll command moves the bound ailerons; the unbound structure stays put.
	var session: Node = flight.session
	session.input_enabled = false
	var moved := 0
	for _frame: int in 40:
		session.sim.inputs[0] = 0.8
		await process_frame
	for key: Variant in airplane.hinges:
		var hinge: Dictionary = airplane.hinges[key]
		if str(hinge.role).begins_with("aileron") and not (hinge.node as Node3D).transform.is_equal_approx(rest[key]):
			moved += 1
	check("bound: both ailerons follow the simulated deflection", moved == 2, "%d moved" % moved)
	var state: PackedFloat64Array = session.sim.state
	var finite := true
	for index: int in state.size():
		finite = finite and is_finite(state[index])
	check("bound: flight state stays finite", finite and str(session.sim.fault_reason).is_empty())
	host.end_flight()
	await ui.settle()
	check("bound: returns to the same Workshop screen", host.flight == null and host.screens.top() == editor)


## A GLB containing named hinges and blades remains static when there are no actual bindings.
func _static_glb_flight(host: Node, editor: Node, ui: RefCounted, articulated: Dictionary) -> void:
	var payload := articulated.duplicate()
	payload.erase("creator_bindings")
	var source: RefCounted = payload.creator_source
	var built := CreatorVisual.build_preview(source, payload.creator_placement, {}, payload.creator_appearance)
	if not built.ok:
		check("GLB camera preview builds", false)
		return
	var base := CreatorMount.preview(built.value, source, payload.creator_placement, {})
	(built.value.root as Node3D).free()
	check("GLB workshop preview offers the estimated front", not base.is_empty())
	if base.is_empty():
		return
	var config: Dictionary = host.display_preferences.config.duplicate(true)
	var before := config.duplicate(true)
	check("GLB advance saves by source and placement", CameraSettings.set_mount_option(config, base.aircraft, base.revision, "front",
		CameraSettings.CREATOR_ADVANCE, 48) and host.display_preferences.save(config) == OK)
	editor.trial_requested.emit(payload)
	var flight: Node = host.flight
	check("static GLB enters the real flight with its saved advance", flight != null and flight.fpv_mount_context().provenance == "user_override"
		and flight.fpv_mount_context().revision == base.revision)
	if flight != null:
		var offset: Vector3 = flight._rig._fpv_mount.origin - base.mount.origin
		check("GLB applies 48 mm once in the placed model frame", offset.is_equal_approx(Vector3.FORWARD * 0.048))
		host.end_flight()
		await ui.settle()
	check("restore the test's original settings", host.display_preferences.save(before) == OK)


## The player's own route: Workshop -> Create aircraft -> import a file -> place it -> starting
## values -> Test fly -> Pause -> back in the same wizard with the same document.
func _wizard_journey(host: Node, editor: Node, ui: RefCounted) -> void:
	var path := "user://creator-flow-test-%d.stl" % Time.get_ticks_usec()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(_plane_stl())
	file.close()
	var open_button := editor.find_child("OpenCreator", true, false) as Button
	open_button.grab_focus()
	open_button.pressed.emit()
	await ui.settle()
	check("wizard: opens inside the Workshop screen", editor.creator_active() and host.screens.is_top("workshop"))
	var wizard: Control = editor.find_child("AircraftCreator", true, false) as Control
	check("wizard: the stock editor is hidden underneath", wizard != null and not (editor.find_child("WorkshopPanel", true, false) as Control).visible)
	if wizard == null:
		return
	check("wizard: a fresh Creator has nothing to lose", not editor.has_unsaved_changes() or not wizard.has_unsaved_changes())
	wizard.request_import(path)
	var deadline := Time.get_ticks_msec() + 20000
	while str(wizard.import_state().state) == "inspecting" and Time.get_ticks_msec() < deadline:
		await process_frame
	var document: RefCounted = wizard.document()
	check("wizard: model imported from a file", document.source() != null, str(wizard.import_state()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if document.source() == null:
		return
	document.set_axis("nose_axis", "+y")
	document.set_axis("up_axis", "+z")
	document.set_units("mm")
	document.set_datum([0.0, 200.0, 0.0])
	document.apply_values(document.starting_values(), true)
	document.propose_inventory()
	await ui.settle()
	check("wizard: unsaved work is reported to the host", editor.has_unsaved_changes())
	wizard.go_to_step("review_test")
	await ui.settle()
	var test_fly := wizard.find_child("TestFly", true, false) as Button
	check("wizard: Test fly is offered once nothing blocks it", test_fly != null and not test_fly.disabled and document.issues().is_empty(),
		"\n".join(R.texts({diagnostics = document.issues()})))
	if test_fly == null or test_fly.disabled:
		return
	var revision: int = document.revision
	var toggle := wizard.find_child("EditFpvPosition", true, false) as Button
	var advance := wizard.find_child("FpvAdvance", true, false) as SpinBox
	var apply := wizard.find_child("ApplyFpvAdvance", true, false) as Button
	var cancel := wizard.find_child("CancelFpvAdvance", true, false) as Button
	var reset := wizard.find_child("ResetFpvAdvance", true, false) as Button
	var preview_pane := wizard.find_child("TogglePreview", true, false) as Button
	await _show_creator_pane(preview_pane, wizard._preview, ui)
	check("wizard: only the admitted rigid model gets its editor", toggle != null and toggle.visible and advance != null)
	if toggle == null or not toggle.visible or advance == null:
		return
	toggle.button_pressed = true
	var base: Dictionary = wizard._fpv_estimate
	var saved := func() -> int:
		var settings := DisplayPreferences.load_from(host.display_preferences.path)
		return CameraSettings.mount_overrides(settings, base.aircraft, base.revision, "front").get(CameraSettings.CREATOR_ADVANCE, 0)
	advance.value = 3.2
	check("wizard: pending edit updates the preview marker", wizard._preview._markers.any(func(item: Dictionary) -> bool:
		return item.has("hfov_deg") and item.position.is_equal_approx(base.mount.origin + Vector3.FORWARD * 0.032)))
	cancel.pressed.emit()
	toggle.button_pressed = true
	check("wizard: Cancel restores the saved position", advance.value == 0.0 and saved.call() == 0)
	advance.value = 4.8
	await ui.settle()
	host.display_preferences.writable = false
	apply.pressed.emit()
	check("wizard: failed Apply retains the draft and reports the failure", saved.call() == 0 and is_equal_approx(advance.value, 4.8)
		and wizard._preview.editing_fpv_position() and wizard._preview._fpv_save_error.is_visible_in_tree()
		and str(ERR_FILE_NO_PERMISSION) in wizard._preview._fpv_save_error.text,
		"value %s, file %s, error %s" % [advance.value, saved.call(), wizard._preview._fpv_save_error.text])
	host.display_preferences.writable = true
	var numeric_input := advance.get_line_edit()
	numeric_input.grab_focus()
	numeric_input.edit()
	numeric_input.text = "4.8"
	apply.pressed.emit()
	check("wizard: Apply commits typed millimetres without changing the aircraft", saved.call() == 48 and document.revision == revision,
		"value %s, file %s, error %s" % [advance.value, saved.call(), wizard._preview._fpv_save_error.text])
	await _show_creator_pane(preview_pane, test_fly, ui)
	test_fly.grab_focus()
	test_fly.pressed.emit()
	check("wizard: the trial starts from the button", host.flight != null and host.flight.startup_error.is_empty())
	if host.flight == null:
		return
	check("wizard: the imported aircraft is flying with the previewed installation",
		str(host.flight.aircraft_id).begins_with("user-aircraft-") and host.flight.fpv_mount_context().provenance == "user_override"
		and host.flight.fpv_mount_context().revision == base.revision
		and host.flight._rig._fpv_mount.origin.is_equal_approx(base.mount.origin + Vector3.FORWARD * 0.048))
	for _frame: int in 10:
		await process_frame
	host.open_pause()
	host.end_flight()
	await ui.settle()
	check("wizard: return lands in the same wizard", host.flight == null and host.screens.top() == editor and editor.creator_active()
		and editor.find_child("AircraftCreator", true, false) == wizard)
	check("wizard: the document survived the flight unchanged", wizard.document() == document and document.revision == revision
		and document.source() != null and str(wizard.current_step()) == "review_test")

	await _show_creator_pane(preview_pane, wizard._preview, ui)
	toggle.button_pressed = true
	reset.pressed.emit()
	check("wizard: Reset is still a preview until Apply", advance.value == 0.0 and saved.call() == 48)
	apply.pressed.emit()
	check("wizard: applying zero restores the estimate on disk", saved.call() == 0)
	await _show_creator_pane(preview_pane, test_fly, ui)
	test_fly.pressed.emit()
	check("wizard: relaunch restores the estimated position", host.flight != null and host.flight.fpv_mount_context().provenance == "estimated"
		and host.flight._rig._fpv_mount.origin.is_equal_approx(base.mount.origin))
	if host.flight != null:
		host.end_flight()
		await ui.settle()

	# Escape walks back one step at a time; it never drops the aircraft from a later step.
	editor.call("_request_close")
	await ui.settle()
	var leave := editor.find_child("CreatorLeaveDialog", true, false) as ConfirmationDialog
	check("wizard: Escape steps back inside the wizard", editor.creator_active() and str(wizard.current_step()) == "paint_skins"
		and leave != null and not leave.visible)
	check("wizard: the library of this run is the temporary one", bool(wizard.save_state().writable)
		and DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_store_root)), str(wizard.save_state()))
	# Leaving with unsaved work asks first, in the wizard's own three-way question; keeping the work keeps the wizard.
	wizard.close_requested.emit()
	await ui.settle()
	check("wizard: leaving asks before anything is dropped", leave != null and leave.visible and editor.creator_active())
	if leave != null:
		leave.get_cancel_button().pressed.emit()
		await ui.settle()
		check("wizard: Keep editing keeps the aircraft", editor.creator_active() and not leave.visible and wizard.document().source() != null)
		# The host's own navigation guard reaches the same question.
		var outcome := {proceeded = 0, cancelled = 0}
		editor.request_navigation("Back to Home", func() -> void: outcome.proceeded += 1, func() -> void: outcome.cancelled += 1)
		await ui.settle()
		check("wizard: navigating away asks the same question", leave.visible and outcome.proceeded == 0)
		leave.get_cancel_button().pressed.emit()
		await ui.settle()
		check("wizard: staying cancels the navigation", outcome.cancelled == 1 and outcome.proceeded == 0 and editor.creator_active())
		editor.call("_request_creator_close")
		await ui.settle()
		check("wizard: closing asks again", leave.visible)
		leave.custom_action.emit(&"discard")
		await ui.settle()
	check("wizard: discarding returns to the stock editor", not editor.creator_active()
		and (editor.find_child("WorkshopPanel", true, false) as Control).visible and host.screens.top() == editor)
	# Discarded work leaves no automatic backup behind: a new Creator has nothing to recover.
	editor.open_creator()
	await ui.settle()
	var fresh: Control = editor.find_child("AircraftCreator", true, false) as Control
	var recovery := editor.find_child("CreatorRecoveryDialog", true, false) as Window
	check("wizard: a discarded aircraft is not offered for recovery", fresh != null and fresh != wizard
		and (recovery == null or not recovery.visible) and not fresh.has_unsaved_changes())
	editor.close_creator()
	await ui.settle()


func _finish(host: Node) -> void:
	if host.screens.is_top("workshop"):
		host.close_workshop()
	host.queue_free()
	await process_frame
	await process_frame
	if not _prefs_root.is_empty():
		_remove_tree(ProjectSettings.globalize_path(_prefs_root))
	if not _store_root.is_empty():
		_remove_tree(ProjectSettings.globalize_path(_store_root))
		check("the temporary library is removed", not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_store_root)))
	check("the player's own library was not touched", not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://aircraft_creator"))
		or _default_library_existed)
	print("Creator flow: %d failures" % failures)
	quit(1 if failures else 0)


## Narrow layouts alternate between the preview and the review form.
func _show_creator_pane(switcher: Button, target: Control, ui: RefCounted) -> void:
	if not target.is_visible_in_tree() and switcher.is_visible_in_tree():
		switcher.pressed.emit()
		await ui.settle()
