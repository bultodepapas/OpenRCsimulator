extends SceneTree
## Two-process diagnostic. Use a new disposable profile and the commands in AE-00-R3.
## Only the synthetic rollback directory is deliberately damaged. No editor points at it.
const Workshop := preload("res://ui/workshop.gd")
const Drafts := preload("res://workshop/draft_store.gd")
const Store := preload("res://workshop/store.gd")
const Trial := preload("res://workshop/trial.gd")
const Compiler := preload("res://workshop/compiler.gd")
const Presentation := preload("res://workshop/presentation.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FLEET := [Catalog.DEFAULT_ID, "stik-electric-6s", "moonrunner-x99", "rc-blimp-5m"]
const BLUE := "#327DE8FF"
var base_dir := ""
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
	print("PASS " if passed else "FAIL ", label, " ", detail)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var tag := OS.get_environment("OPENRC_R3_TOKEN")
	if args.size() != 1 or args[0] not in ["seed", "inspect"] or tag.length() != 32 or not tag.is_valid_hex_number(false):
		printerr("Use a fresh 32-hex OPENRC_R3_TOKEN and either seed or inspect.")
		quit(2)
		return
	base_dir = "user://ae00r3_" + tag
	var seed := args[0] == "seed"
	if DirAccess.dir_exists_absolute(base_dir) == seed:
		printerr("Seed needs a new root. Inspect needs the same disposable profile as seed.")
		quit(2)
		return
	TranslationServer.set_locale("en")
	root.size = Vector2i(1920, 1080)
	for id: String in FLEET:
		for saved: bool in [false, true]:
			var key := id + ("-edited" if saved else "-new")
			if seed:
				await _seed(id, key, saved)
			else:
				await _inspect(id, key, saved)
	if not seed:
		for same_evaluator: bool in [false, true]:
			await _trial(same_evaluator)
		await _inputs_and_smoke()
		_rollback_fixture()
	print("AE-00-R3 ", args[0], " checks=", checks, " failures=", failures)
	quit(1 if failures else 0)

func _editor(id: String, key: String, recover := true) -> Node:
	var editor := Workshop.new()
	editor.initial_aircraft_id = id
	editor.variants_root = base_dir.path_join(key).path_join("library")
	editor.recovery_root = base_dir.path_join(key).path_join("recovery")
	editor.recovery_enabled = recover
	root.add_child(editor)
	var limit := Time.get_ticks_msec() + 5000
	while not editor.is_node_ready() or (recover and not is_instance_valid(editor._recovery_timer)):
		if Time.get_ticks_msec() >= limit:
			printerr("Editor did not initialize: ", key)
			quit(2)
			return editor
		await process_frame
	return editor

func _seed(id: String, key: String, saved: bool) -> void:
	var editor := await _editor(id, key)
	var slots: Array = editor._presentation_bindings.get("paint_slots", [])
	if editor._base_id != id or slots.is_empty():
		_check(key + " fixture", false)
		editor.free()
		return
	if saved:
		editor.set_variant_name("Original")
		_check(key + " original", editor._save_variant())
	var profile: Dictionary = editor.get_presentation()
	profile.paint = [{"slot": slots[0].id, "color": BLUE, "pattern": "solid", "accent": "none"}]
	editor.set_presentation(profile)
	editor.set_variant_name("Paint test")
	var ticks := [0]
	editor._recovery_timer.timeout.connect(func() -> void: ticks[0] += 1)
	await create_timer(1.1).timeout
	_check(key + " input and debounce", editor.get_presentation().paint == profile.paint
		and editor.has_unsaved_changes() and ticks[0] == 1, editor._status_label.text)
	# Do not invoke flush, navigation or Save on teardown. Inspect only what the timer wrote.
	editor.free()
	await process_frame

func _inspect(id: String, key: String, saved: bool) -> void:
	var editor := await _editor(Catalog.DEFAULT_ID, key)
	var record := Drafts.load_snapshot(editor.recovery_root)
	var offered: bool = editor._recovery_pending and is_instance_valid(editor._recovery_dialog) \
		and editor._recovery_dialog.visible and not editor._recovery_dialog.get_ok_button().disabled
	var restored := false
	if offered:
		editor._request_recovery_restore()
		var limit := Time.get_ticks_msec() + 3000
		while editor._recovery_pending and Time.get_ticks_msec() < limit:
			await process_frame
		var paint: Array = editor.get_presentation().paint
		restored = editor._base_id == id and paint.size() == 1 and paint[0].color == BLUE \
			and paint[0].slot == editor._presentation_bindings.paint_slots[0].id \
			and editor._variant_name.text == "Paint test" and editor._saved_variant_id == "" \
			and editor._saved_variant_revision == 0 and editor.has_unsaved_changes() and not editor._recovery_pending
	_check(key + " detached restore", restored, str([record.exists, record.compatible, offered,
		record.get("compatibility_errors", [])]))
	var entries := Store.list_variants(editor.variants_root)
	_check(key + " named state", (entries.size() == 1 and entries[0].revision == 1 and entries[0].name == "Original")
		if saved else entries.is_empty())
	editor.free()
	await process_frame

func _trial(same: bool) -> void:
	var label := "same evaluator" if same else "first override"
	var editor := await _editor(Catalog.DEFAULT_ID, label.replace(" ", "-"), false)
	if same:
		editor.set_recipe({"control_multiplier_elevator": 1.05})
	editor.set_variant_name("A")
	if not editor._save_variant():
		_check(label + " save", false, editor._status_label.text)
		editor.free()
		return
	var id: String = editor._saved_variant_id
	var original := Store.load_variant(id, editor.variants_root)
	var original_root: String = editor.variants_root.path_join(id)
	var primary := original_root.path_join("manifest.json")
	var revision := original_root.path_join("revisions/00000001.json")
	var manifest_sha := FileAccess.get_sha256(primary)
	var revision_sha := FileAccess.get_sha256(revision)
	editor.set_recipe({"control_multiplier_elevator": 1.10})
	var requests: Array[Dictionary] = []
	editor.trial_requested.connect(func(payload: Dictionary) -> void: requests.append(payload))
	editor._request_trial()
	if requests.size() != 1 or not original.ok:
		_check(label + " request", false)
	else:
		var payload := requests[0]
		var version := Compiler.version_for(payload.base, payload.recipe)
		var frozen := Trial.freeze(payload)
		_check(label + " setup", (payload.compiler_version == version) == same
			and payload.recipe.get("control_multiplier_elevator") == 1.10 and payload.variant_id == id)
		if same:
			_check(label + " freeze edited B", frozen.ok and frozen.display_context.state == "modified"
				and frozen.identity.compiler == version, str([payload.compiler_version, version, frozen.errors]))
		else:
			_check("saved compiler mismatch refused", not frozen.ok
				and str(frozen.errors).contains("different Workshop compiler version"),
				str([payload.compiler_version, version, frozen.errors]))
			# Controlled payload experiment only. There is no corresponding button in the current UI.
			var proposed: Dictionary = payload.duplicate(true)
			proposed.variant_id = ""
			proposed.variant_revision = 0
			proposed.compiler_version = version
			proposed.display_input.baseline = {}
			var detached := Trial.freeze(proposed)
			_check("detached input freezes without saved ancestry", detached.get("ok", false)
				and detached.identity.compiler == version and detached.display_context.state == "unsaved"
				and detached.identity.ancestor_variant_id.is_empty() and detached.identity.ancestor_revision == 0)
			editor.reject_start("Diagnostic finished the first request.")
			editor.set_variant_name("B")
			editor.save_variant_copy()
			editor._request_trial()
			var copy := Trial.freeze(requests[1]) if requests.size() == 2 else {}
			_check("explicit copy receives new identity and freezes", copy.get("ok", false)
				and copy.identity.compiler == version and copy.display_context.state == "saved"
				and copy.identity.ancestor_variant_id != id and copy.identity.ancestor_revision == 1
				and copy.identity.ancestor_variant_id == editor._saved_variant_id)
		var after := Store.load_variant(id, editor.variants_root)
		_check(label + " preserved A", after.ok and after.variant.revision == 1
			and after.variant.recipe == original.variant.recipe and after.variant.base_bytes == original.variant.base_bytes
			and after.variant.compiler_version == original.variant.compiler_version
			and not manifest_sha.is_empty() and not revision_sha.is_empty()
			and FileAccess.get_sha256(primary) == manifest_sha and FileAccess.get_sha256(revision) == revision_sha)
	editor.free()
	await process_frame

func _inputs_and_smoke() -> void:
	var editor := await _editor(Catalog.DEFAULT_ID, "interaction", false)
	var number: LineEdit = editor._factor_inputs.control_multiplier_elevator
	number.text = "unfinished"
	number.text_changed.emit(number.text)
	_check("pending override setup", not editor._edit_valid() and editor._pending_numbers.has("control_multiplier_elevator"))
	var slider: HSlider = editor._factor_sliders.control_multiplier
	slider.drag_started.emit()
	slider.value = 1.2
	slider.drag_ended.emit(true)
	_check("global drag preserves unfinished elevator", number.text == "unfinished" and not editor._edit_valid()
		and editor._pending_numbers.has("control_multiplier_elevator"), str([number.text, editor._edit_valid()]))
	var bindings: Dictionary = editor._presentation_bindings
	var profile := Presentation.defaults(bindings)
	profile.smoke = []
	for slot: Dictionary in bindings.smoke_slots:
		var entry := Presentation.smoke_v2_defaults()
		entry.merge({"slot": slot.id, "enabled": slot.kind == "show", "color": "#FF3030FF",
			"amount": 0.6, "width_m": 0.15, "lifetime_s": 8.0, "shape": "ribbon", "mode": "hold",
			"burst_s": 0.0, "pulse_period_s": 0.0, "pulse_duty": 0.0, "palette": [], "step_s": 0.0}, true)
		profile.smoke.append(entry)
	var active := 0
	for entry: Dictionary in profile.smoke:
		if entry.enabled:
			active += 1
	var accepted := Presentation.validate(profile, bindings)
	_check("four shows and disabled source", profile.version == 4 and profile.smoke.size() == 5
		and active == 4 and accepted.ok, str(accepted.errors))
	for entry: Dictionary in profile.smoke:
		entry.enabled = true
	var refused := Presentation.validate(profile, bindings)
	_check("fifth enabled must fail", not refused.ok and str(refused.errors).contains("four enabled"))
	editor.free()
	await process_frame

func _rollback_fixture() -> void:
	# A speculative next envelope in today's directory. Never mutate a real recovery record.
	var old := base_dir.path_join(Catalog.DEFAULT_ID + "-new/recovery")
	var copy := base_dir.path_join("synthetic")
	var directory := copy.path_join(Drafts.RECOVERY_DIRECTORY)
	if DirAccess.dir_exists_absolute(directory) or DirAccess.make_dir_recursive_absolute(directory) != OK:
		_check("fresh rollback folder", false)
		return
	var original := old.path_join(Drafts.RECOVERY_DIRECTORY).path_join(Drafts.SNAPSHOT_FILE)
	var primary := directory.path_join(Drafts.SNAPSHOT_FILE)
	var backup := directory.path_join(Drafts.BACKUP_FILE)
	if DirAccess.copy_absolute(original, backup) != OK:
		_check("backup fixture", false)
		return
	var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(backup))
	envelope.version = Drafts.VERSION + 1
	var file := FileAccess.open(primary, FileAccess.WRITE)
	if file == null:
		_check("primary fixture", false)
		return
	file.store_string(JSON.stringify(envelope))
	file.close()
	var digest := FileAccess.get_sha256(primary)
	var selected := Drafts.load_snapshot(copy)
	_check("synthetic vNext with v1 backup", selected.ok and selected.recovered_from_backup
		and selected.digest == FileAccess.get_sha256(backup) and not digest.is_empty())
	if selected.ok and selected.recovered_from_backup:
		var discarded := Drafts.discard_snapshot(copy, selected.digest)
		_check("unreviewed primary survives old-reader discard", FileAccess.file_exists(primary)
			and FileAccess.get_sha256(primary) == digest, str([discarded.ok, FileAccess.file_exists(primary)]))
