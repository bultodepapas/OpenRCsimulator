extends SceneTree
## AE-00-R2 opt-in diagnostic, outside app/test.sh. See the dated evidence for failing cases.
## Run with a disposable user data directory. No changes to the shipped library or profiles.
const Workshop := preload("res://ui/workshop.gd")
const AppRoot := preload("res://app_root.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Drafts := preload("res://workshop/draft_store.gd")
const Store := preload("res://workshop/store.gd")
const Bundle := preload("res://workshop/bundle.gd")
const Trial := preload("res://workshop/trial.gd")
const Schedule := preload("res://render/smoke/profile_smoke_schedule.gd")
const ThemePolicy := preload("res://ui/ui_theme.gd")
const Lights := preload("res://render/lighting/lighting_profile.gd")
const SIX := "stik-electric-6s"
const WING := "moonrunner-x99"
const BLIMP := "rc-blimp-5m"
var checks := 0
var failures := 0
var scratch := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
	print("PASS " if passed else "FAIL ", label, " ", detail)

func _settle() -> void:
	for frame in 5:
		await process_frame

func _run() -> void:
	if OS.get_environment("OPENRC_WORKSHOP_PROBE") != "isolated":
		printerr("Use an isolated user data directory and set OPENRC_WORKSHOP_PROBE=isolated.")
		quit(2)
		return
	scratch = "user://ae00_%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.size = Vector2i(1920, 1080)
	TranslationServer.set_locale("en")
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		if Catalog.is_player_selectable(entry.id):
			await _document(str(entry.id))
	await _document(BLIMP)
	await _launch(Catalog.DEFAULT_ID, true, false)
	await _launch(SIX, false, false)
	await _launch(SIX, true, false)
	await _launch(WING, false, true)
	print("AE-00-R2 complete checks=", checks, " failures=", failures)
	quit(1 if failures else 0)

func _document(id: String) -> void:
	var editor := Workshop.new()
	editor.initial_aircraft_id = id
	editor.variants_root = scratch + "/" + id + "/library"
	editor.recovery_root = scratch + "/" + id + "/recovery"
	editor.recovery_enabled = true
	root.add_child(editor)
	await _settle()
	var bindings: Dictionary = editor._presentation_bindings
	var slots: Array = bindings.get("paint_slots", [])
	_check(id + " stock", editor._base_id == id and editor.get_compiled().get("ok", false) and not slots.is_empty())
	if slots.is_empty() or editor._base_id != id:
		editor.free()
		return
	var support: Array[String] = []
	for key: String in ["scale", "weight", "power", "tank_capacity", "controls", "control_aileron", "control_elevator", "control_rudder"]:
		if editor._capabilities.get(key, false):
			support.append(key)
	print("CAP ", id, " ", support, " paint=", slots.size(), " smoke=", bindings.get("smoke_slots", []).size())
	var profile := editor.get_presentation()
	profile.paint = [{"slot": slots[0].id, "color": "#327DE8FF", "pattern": "solid", "accent": "none"}]
	editor.set_presentation(profile)
	editor.set_variant_name("Club 27")
	if id == BLIMP:
		editor._apply_scale(0.6)
		_check(id + " kg precision", editor._format_metric_number(0.001, 3) == "0.001", editor._format_metric_number(0.001, 3))
		editor._all_values.button_pressed = true
		editor._refresh_comparison()
		var labels: Array[String] = []
		for child in editor._comparison_grid.get_children():
			if child is Label:
				labels.append(child.text)
		_check(id + " Compare family", not labels.has("Constant wing loading") and "Buoyancy" in " ".join(labels))
	_check(id + " paint", editor.get_presentation().paint == profile.paint and editor.has_unsaved_changes())
	var wrote := editor._autosave_draft()
	var record := Drafts.load_snapshot(editor.recovery_root)
	_check(id + " draft write", wrote and record.exists, "" if wrote else editor._status_label.text)
	if record.exists:
		_check(id + " recovery preflight", record.ok and record.compatible and record.payload.presentation_profile == editor.get_presentation(),
			str(record.get("compatibility_errors", [])))
	var saved := editor._save_variant()
	var loaded := Store.load_variant(editor._saved_variant_id, editor.variants_root) if saved else {}
	_check(id + " named readback", saved and loaded.get("ok", false) and loaded.variant.presentation_profile == editor.get_presentation())
	if loaded.get("ok", false):
		var exported := Bundle.export_variant(loaded.variant)
		print("EXPORT ", id, " ", exported.ok, " ", exported.get("errors", []))
		editor.set_variant_name("Club 28")
		var updated := editor._autosave_draft()
		_check(id + " edit after save", updated, "" if updated else editor._status_label.text)
	var lit := Lights.preset("custom")
	for zone: Dictionary in lit.zones:
		zone.enabled = true
	editor._page_nodes.lighting._commit_lighting(lit)
	await _settle()
	var report: Dictionary = editor._preview.get_lighting_capability_report()
	var missing: Array[String] = []
	for zone: Dictionary in report.zones:
		if not zone.available:
			missing.append(zone.id + "/" + zone.reason)
	_check(id + " lighting report", report.state == "configured" and report.zones.size() == Lights.ZONE_IDS.size(),
		str([report.state, report.zones.size(), missing, editor.get_presentation().version]))
	if id == Catalog.DEFAULT_ID:
		_tips(editor)
	editor.free()
	await process_frame

func _tips(editor: Node) -> void:
	editor._page_nodes.smoke.apply_preset(8)
	var entries: Array[Dictionary] = []
	entries.assign(editor.get_presentation().smoke)
	var mounts := {}
	for slot: Dictionary in editor._presentation_bindings.smoke_slots:
		mounts[slot.id] = slot
	var scheduler := Schedule.new()
	_check("Alternating Tips fixture", entries.size() == 2 and scheduler.configure(entries, mounts))
	if scheduler.entries.size() != 2:
		return
	var samples: Array = []
	for tick in range(0, 240, 24):
		var result := scheduler.advance(tick, tick + 24, 1.0, {})
		if not result.ok:
			_check("tip schedule", false, scheduler.fault_reason())
			return
		if tick in [0, 120, 216]:
			var pair: Array[String] = []
			for entry in entries:
				var event: Dictionary = result.events[entry.slot].back() if tick == 216 else result.events[entry.slot].front()
				pair.append(event.color.to_html())
			samples.append(pair)
	_check("tips swap at 120 ticks", samples[0][0] != samples[0][1] and samples[0][0] == samples[1][1]
		and samples[0][1] == samples[1][0] and samples[2] == samples[0], str(samples))

	editor._page_nodes.smoke.apply_preset(7)
	var before: Dictionary = editor._page_nodes.smoke.current_entry()
	editor._page_nodes.smoke.edit_palette(1)
	var after: Dictionary = editor._page_nodes.smoke.current_entry()
	_check("Pastel Cloud add color keeps interval", before.palette.size() == 4 and after.palette.size() == 5
		and is_equal_approx(before.step_s, after.step_s), str([before.step_s, after.step_s]))

func _launch(id: String, ribbons: bool, runway: bool) -> void:
	var app := AppRoot.new()
	app.user_args = PackedStringArray()
	app.preferences_path = scratch + "_%s_%s.cfg" % [id, ribbons]
	app.update_check_url = "http://127.0.0.1:1/unavailable"
	root.add_child(app)
	await _settle()
	if runway:
		ThemePolicy.text_scale = 1.5
	app.open_workshop()
	await _settle()
	var editor: Node = app.screens.top()
	var label := "%s ribbons=%s runway=%s" % [id, ribbons, runway]
	if not app.screens.is_top("workshop") or not editor._load_catalog_aircraft(id, false):
		_check(label + " open", false)
		await Driver.new(self).close_app(app)
		return
	if ribbons:
		editor._page_nodes.smoke.apply_preset(2)
	if runway:
		var start := editor.find_child("WorkshopTrialStart", true, false) as OptionButton
		start.select(1)
		start.item_selected.emit(1)
		editor._toggle_compact_view()
	await _settle()
	var profile: Dictionary = editor.get_presentation()
	var frozen := Trial.freeze({base_id = id, base_bytes = editor._base_bytes, recipe = editor.get_recipe(), presentation_profile = profile})
	_check(label + " freeze", frozen.ok and profile.smoke.size() == (2 if ribbons else 0))
	if ribbons:
		_check(label + " preview pool", is_instance_valid(editor._preview._smoke))
	editor._request_trial()
	await _settle()
	if runway:
		_check(label + " refusal", app.flight == null and app.screens.is_top("workshop") and not editor._status_label.text.is_empty(),
			editor._status_label.text)
		_check(label + " compact fixture", editor._compact and editor._compact_view and editor._trial_button.is_visible_in_tree())
		_check(label + " refusal visible", editor._status_label.is_visible_in_tree())
	else:
		_check(label + " Test fly", app.flight != null and app.flight.startup_error.is_empty(),
			editor._status_label.text if app.flight == null else str(app.flight.startup_error))
		if app.flight != null:
			app._return_to_workshop()
			await _settle()
			_check(label + " return", app.screens.top() == editor and editor.get_presentation() == profile)
	await Driver.new(self).close_app(app)
