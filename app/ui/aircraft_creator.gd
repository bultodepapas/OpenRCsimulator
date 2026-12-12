extends Control
## Aircraft Creator wizard (AC-10): import a model, orient and size it, describe the aircraft and
## request a test flight.
##
## The screen only sends intents to the authoring document and shows its state: it never infers
## physics, assumes an axis, unit or datum, or scores readiness. The host composes this Control
## into the Workshop, routes Escape through `handle_back` and launches the flight on
## `test_fly_requested`. Text built here is translated with tr(); diagnostics are translated and
## formatted at this boundary.
##
## Persistence (AC-13/14): the wizard holds one session of the Creator store (`store_root`) while
## it is in the tree. It saves named drafts, keeps an automatic backup of unsaved work, opens drafts
## and saved aircraft from the library and publishes new aircraft versions. Store messages are
## complete player sentences and are shown as they are, translated. Saving never blocks a test
## flight: a view-only or unusable library only disables the saving controls and says why.

signal close_requested
signal test_fly_requested(payload: Dictionary)

const Widgets := preload("res://ui/widgets.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const UiScale := preload("res://ui/ui_scale.gd")
const R := preload("res://workshop/creator/result.gd")
const Limits := preload("res://workshop/creator/limits.gd")
const Authoring := preload("res://workshop/creator/authoring.gd")
const Definition := preload("res://workshop/creator/definition.gd")
const CreatorBytes := preload("res://workshop/creator/bytes.gd")
const Importer := preload("res://workshop/creator/source_importer.gd")
const InspectedSource := preload("res://workshop/creator/inspected_source.gd")
const LightingRig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const LightingProfile := preload("res://render/lighting/lighting_profile.gd")
const AircraftLights := preload("res://render/world/aircraft_lights.gd")
const VisualBuilder := preload("res://workshop/creator/visual_builder.gd")
const CompiledPublication := preload("res://workshop/creator/compiled_publication.gd")
const Store := preload("res://workshop/creator/store.gd")
const PreviewScript := preload("res://ui/aircraft_creator_preview.gd")
const LibraryScript := preload("res://ui/aircraft_creator_library.gd")
const PartsScript := preload("res://ui/aircraft_creator_parts.gd")
const ClearViewPackage := preload("res://workshop/creator/clearview/package.gd")
const ClearViewConverter := preload("res://workshop/creator/clearview/converter.gd")
const ClearViewSetup := preload("res://workshop/creator/clearview/setup.gd")
const FixedWingDonor := preload("res://workshop/creator/clearview/donor.gd")
const HeliDonor := preload("res://workshop/creator/clearview/heli_donor.gd")
const SourceObservations := preload("res://workshop/creator/clearview/observations.gd")
const SourceReportPanel := preload("res://ui/aircraft_creator_source_report.gd")
const InstallationPanel := preload("res://ui/aircraft_creator_installation.gd")
const PACKAGE_PROPOSAL := "Estimated package proposal. Choose a configuration on Import."
const ImportCancellation := preload("res://workshop/creator/clearview/cancellation.gd")
const PhoenixConverter := preload("res://workshop/creator/phoenix/converter.gd")
const PhoenixSetup := preload("res://workshop/creator/phoenix/setup.gd")

## Quiet time after the last change before the automatic backup is written.
const BACKUP_DELAY_S := 2.0
const NEEDS_NAME := "Give the aircraft a name in the box at the top before saving it."
const SAVED_AS_VERSION := "Saved as version %s"
const STATE_SAVED := "All changes saved"
const STATE_UNSAVED := "Unsaved changes"
const STATE_VIEW_ONLY := "View only"
const MOVING_VISUAL := "Controls simulated · bound parts move with them"
const OPEN_FAILED := "The model saved with this item could not be read again, so the current aircraft is unchanged."
const WAIT_FOR_IMPORT := "Wait until the model import has finished, then open the item again."
const LEAVE_TEXT := "This aircraft has changes that are not saved. Save them as a draft, discard them, or keep editing."
const RECOVERY_NAMED := "An automatic backup holds changes to \"%s\" that were never saved. Open it to continue where you left off, or discard it."
const RECOVERY_UNNAMED := "An automatic backup holds changes to an unnamed aircraft that were never saved. Open it to continue where you left off, or discard it."
## Paint swatches: caption and colour.
const SWATCHES: Array[Array] = [["White", "#f2f2f2"], ["Red", "#c62828"], ["Blue", "#1e4fa3"], ["Green", "#2e7d32"],
	["Black", "#1a1a1a"]]
const DEFAULT_PAINT := "#c62828"

## Below this logical width the preview and the inspector take turns instead of sitting side by side.
const NARROW_WIDTH := 1100.0
const RAIL_WIDTH := 300.0
const INSPECTOR_WIDTH := 640.0
const INSPECTOR_WIDTH_COMPACT := 500.0
const NOT_AVAILABLE := "Not available yet"
const NOT_A_NUMBER := "\"%s\" is not a number."
const ENTER_A_NUMBER := "Enter a number."
const NO_MODEL := "No model imported yet"
const STATIC_VISUAL := "Controls simulated · visual is static"
const ELECTRIC_PACKAGE := "4S · 800 Kv · 12×6 propeller — estimated"
## Power derived from a Phoenix model's propeller or jet thrust (`phoenix/physics.gd` ids).
const PHOENIX_POWER := "Propeller and motor from the Phoenix model — estimated installation"
## The installed estimated power package, by id (the setup chooses one per size class).
const POWER_LABELS := {
	"electric-4s-800kv-apc12x6-estimated-v1": ELECTRIC_PACKAGE,
	"electric-4s-800kv-apc12x6-pusher-estimated-v1": "4S · 800 Kv · 12×6 pusher propeller — estimated",
	"electric-3s-1250kv-9x6-estimated-v1": "3S · 1250 Kv · 9×6 propeller — estimated",
	"electric-3s-1250kv-9x6-pusher-estimated-v1": "3S · 1250 Kv · 9×6 pusher propeller — estimated",
	"electric-4s-1900kv-6x45-pusher-estimated-v1": "4S · 1900 Kv · 6×4.5 pusher propeller, in place of a ducted fan — estimated",
	"electric-6s-1200kv-7x5-pusher-estimated-v1": "6S · 1200 Kv · 7×5 pusher propeller, in place of a ducted fan — estimated",
}
const AXIS_CHOICES: PackedStringArray = ["+x", "-x", "+y", "-y", "+z", "-z"]
const UNIT_CHOICES: PackedStringArray = ["mm", "cm", "m", "in", "ft"]
const DATUM_NAMES: PackedStringArray = ["Datum X", "Datum Y", "Datum Z"]
const FORMAT_NAMES := {"stl-binary": "STL (binary)", "stl-ascii": "STL (text)", "glb": "GLB"}
# "Estimated value" and "Upward" are deliberate: the shorter "Estimated" and "Up" already exist in the
# catalogs with other meanings (a price, a retracted gear) and would be translated wrongly here.
const KIND_CHOICES: Array[Array] = [["estimated", "Estimated value"], ["measured", "Measured"], ["manual", "Manual"]]
## Inventory numbers: key of `set_item_raw`, caption and unit.
const ITEM_NUMBERS: Array[Array] = [["mass", "Mass", "kg"], ["x", "Aft", "m"], ["y", "Right", "m"], ["z", "Upward", "m"]]
## Subjects for diagnostics that name a group of the definition instead of one field.
const GROUP_LABELS := {
	"source_installation": "OpenRC configuration", "flight_qualification": "Flight qualification",
	"wing": "Wing", "horizontal_tail": "Tailplane", "vertical_tail": "Fin", "fuselage": "Fuselage",
	"equipment": "Equipment positions", "controls": "Control travel", "battery": "Battery",
	"inventory": "Inventory", "horizontal_tail/position": "Tailplane position",
	"vertical_tail/position": "Fin position", "equipment/hub_position": "Propeller hub position",
	"equipment/battery_position": "Battery position", "equipment/esc_position": "Speed controller position",
	"equipment/thrust_angles_deg": "Thrust angles",
}
## Read-outs of the compiler summary: caption, summary key, unit, decimals and display factor.
const READOUTS := {
	"mass": ["Total mass", "mass_kg", "kg", 3, 1.0],
	"cg": ["Centre of gravity (aft, right, up)", "cg_m", "m", 3, 1.0],
	"neutral_point": ["Neutral point (aft)", "neutral_point_x_m", "m", 3, 1.0],
	"static_margin": ["Static margin (of the mean chord)", "static_margin", "%", 1, 100.0],
	"wing_loading": ["Wing loading", "wing_loading_kg_m2", "kg/m²", 2, 1.0],
	"wing_area": ["Wing area", "wing_area_m2", "m²", 3, 1.0],
	"level_speed": ["Level flight speed", "level_speed_mps", "m/s", 1, 1.0],
	"stall_speed": ["Stall speed", "stall_speed_mps", "m/s", 1, 1.0],
	"static_thrust": ["Static thrust", "static_thrust_n", "N", 1, 1.0],
	"thrust_to_weight": ["Thrust to weight", "thrust_to_weight", "", 2, 1.0],
}
const MARKER_COLORS := {
	"datum": Color(1.0, 0.86, 0.2), "cg": Color(1.0, 0.36, 0.3), "neutral_point": Color(0.35, 0.72, 1.0),
	"hub": Color(0.55, 1.0, 0.45), "tailplane": Color(0.9, 0.55, 1.0), "fin": Color(1.0, 0.65, 0.25),
}


## One model inspection handed to a worker thread. Data only: the worker never touches a node.
class ImportJob extends RefCounted:
	var path := ""
	var generation := 0
	var task_id := -1
	var result := {}
	## Re-admission of stored source bytes instead of a file: what is being opened and its bytes.
	var bytes := PackedByteArray()
	var file_name := ""
	var opening := {}
	var phase := "ordinary"
	var package: ClearViewPackage
	var model_root := ""
	var cancellation := ImportCancellation.new()
	var annotations: Array = []
	var observations: SourceObservations.CheckedReport


## Inspections whose wizard was closed before they finished. Kept alive until their task is released.
static var _abandoned_jobs: Array[ImportJob] = []
static var _reap_scheduled := false

var _doc: Authoring
var _current := "import"
var _active := true
var _closing := false
var _refresh_queued := false
var _issues: Array = []
var _summary := {}
var _statuses := {}
var _known_labels := {}

# Shell.
var _name_edit: LineEdit
var _compact_bar: HBoxContainer
var _step_select: OptionButton
var _toggle_preview: Button
var _rail_scroll: ScrollContainer
var _rail_buttons := {}
var _preview: PreviewScript
var _inspector: PanelContainer
var _heading: Label
var _status_label: Label
var _scroll: ScrollContainer
var _pages := {}
var _reason_label: Label
var _note_panel: PanelContainer
var _note_label: Label
var _back_button: Button
var _continue_button: Button
var _test_fly_button: Button
var _file_dialog: FileDialog
var _confirm: ConfirmationDialog
var _confirm_text: Label
var _confirm_action := Callable()
var _compact := false
var _narrow := false
var _show_preview := false
var _cards: Array[Button] = []
var _field_edits := {}
var _field_errors := {}
var _readouts: Array[Dictionary] = []

# Import.
var _choose_button: Button
var _import_status: Label
var _import_details: Label
var _import_notes: VBoxContainer
var _source_report: SourceReportPanel
var _installation: InstallationPanel
var _configuration_cards: Array[Button] = []
var _configuration_notes: Array[Label] = []
var _import_errors: VBoxContainer
var _import_state := "idle"
var _import_file_name := ""
var _import_diagnostics: Array = []
var _import_generation := 0
var _discarded_imports := 0
var _job: ImportJob
var _shown_source: InspectedSource
## The shown source is a converted ClearView helicopter (read once per source).
var _shown_helicopter := false
var _preview_signature := ""
var _last_preview_paint := {}
var _preview_paint := VisualBuilder.Paint.Preview.new()
var _preview_placed := false
var _pending_clearview: ClearViewPackage
var _clearview_dialog: ConfirmationDialog
var _clearview_list: ItemList
var _cancel_import_button: Button
var _clearview_notes: Array = []

# Orient and size.
var _orient_missing: VBoxContainer
var _orient_controls: VBoxContainer
var _unplaced_hint: Label
var _nose_axis: OptionButton
var _up_axis: OptionButton
var _units: OptionButton
var _wingspan_edit: LineEdit
var _wingspan_error_label: Label
var _wingspan_text := ""
var _wingspan_problem := ""
var _scale_readout: Label
var _datum_edits: Array[LineEdit] = []
var _datum_texts: Array[String] = ["", "", ""]
var _datum_invalid: Array[bool] = [false, false, false]
var _datum_error: Label
var _pick_button: Button
var _pick_hint: Label
var _real_size: Label
var _orient_todo: Label

# Aircraft layout, weight and balance, review.
var _starting_button: Button
var _layout_model_note: Label
var _propose_button: Button
var _add_item_button: Button
var _inventory_note: Label
var _inventory_box: VBoxContainer
var _inventory_signature := "-"
var _item_rows := {}
var _item_texts := {}
var _rebuilding_items := false
var _review_sections := {}
var _issue_box: VBoxContainer
var _issue_signature := "-"
var _start_choice := "airborne"
var _field_badges := {}

# Moving parts and paint.
var _parts: PartsScript
var _motion_label: Label
var _preview_value := {}
var _animating := false
var _motion_time := 0.0
var _binding_key := ""
var _binding_check := {}
var _paint_cards := {}
var _led_kit: OptionButton
var _kit_fit_note: Label
var _kit_power: OptionButton
var _kit_preview_rig: LightingRig
var _kit_preview_seconds := 0.0
var _paint_picker: ColorPickerButton
var _picker_created := false
var _swatches: Array[Button] = []

# Library session.
## Store root for this wizard, set before it enters the tree. "" is `Store.DEFAULT_ROOT`.
var store_root := ""
var _store: Store
var _store_reason := ""
var _recovery_checked := false
var _opening := false
var _edit_generation := 0
var _backup_timer: Timer
var _save_button: Button
var _open_button: Button
var _save_state: Label
var _publish_button: Button
var _library: LibraryScript
var _leave_dialog: ConfirmationDialog
var _leave_proceed := Callable()
var _leave_cancel := Callable()
var _leave_pending := false
var _recovery_dialog: ConfirmationDialog
var _recovery_entry := {}


func _init() -> void:
	name = "AircraftCreator"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for entry: Dictionary in Authoring.FIELDS:
		_known_labels[str(entry.label)] = true
	for label: String in DATUM_NAMES:
		_known_labels[label] = true
	_known_labels["Known wingspan (m)"] = true
	_doc = Authoring.new()
	_doc.changed.connect(_on_doc_changed)
	_build()
	_show_step(_current)


func _ready() -> void:
	resized.connect(_apply_layout)
	visibility_changed.connect(_on_visibility_changed)
	reap_abandoned_imports()
	_apply_layout()
	_refresh()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_TREE:
			_open_store()
		NOTIFICATION_EXIT_TREE:
			_clear_kit_preview()
			_preview_signature = ""
			_close_store()
		NOTIFICATION_PREDELETE:
			# A running inspection finishes on its own; its result is never adopted.
			_closing = true
			_import_generation += 1
			if _job != null:
				_job.cancellation.cancel()
				_abandoned_jobs.append(_job)
				_job = null
				_schedule_import_reap()
			_pending_clearview = null
			_close_store()
		NOTIFICATION_TRANSLATION_CHANGED, NOTIFICATION_THEME_CHANGED:
			if _scroll != null and not _closing:
				for card: Button in _cards:
					_update_card_text(card)
				_parts.refresh_texts()
				_schedule_refresh()
				if what == NOTIFICATION_THEME_CHANGED:
					_apply_layout.call_deferred()


func _process(delta: float) -> void:
	if _job != null and WorkerThreadPool.is_task_completed(_job.task_id):
		WorkerThreadPool.wait_for_task_completion(_job.task_id)
		var job := _job
		_job = null
		_adopt_import(job)
	if _animating:
		_animate(delta)
	var lamps_playing := is_instance_valid(_kit_preview_rig) and _kit_power.selected > 0 and _active and _current == "paint_skins" and _preview.is_active() and _preview.is_visible_in_tree()
	if lamps_playing:
		_kit_preview_seconds += delta
		_advance_kit_preview()
	if _job == null and not _animating and not lamps_playing:
		set_process(false)


## Ctrl+S saves the draft while the wizard is the active, uncovered screen.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_S or not key.is_command_or_control_pressed() \
			or key.shift_pressed or key.alt_pressed:
		return
	if not _active or not is_visible_in_tree() or _modal_open():
		return
	get_viewport().set_input_as_handled()
	_on_save_pressed()


# --- Public interface -----------------------------------------------------------------------

## Status or refusal reason from the host, already translated. Shown beside Test fly.
func set_note(text: String) -> void:
	_note_label.text = text
	_note_panel.visible = not text.strip_edges().is_empty()


## True when the document differs from its last save (or was never saved and holds anything), or
## while a model is being imported. Follows the document's own save state.
func has_unsaved_changes() -> bool:
	return _doc.has_unsaved_changes() or _import_state in ["inspecting", "choosing"]


## Hides an open file dialog, confirmation, library, leave or recovery question, colour picker or
## list. A dismissed leave question counts as "Keep editing"; a dismissed recovery question keeps
## the backup for the next opening. True when something was dismissed.
func dismiss_modal_for_exit() -> bool:
	var dismissed := false
	if _clearview_dialog != null and _clearview_dialog.visible:
		cancel_import()
		dismissed = true
	if _file_dialog.visible:
		_file_dialog.hide()
		dismissed = true
	if _confirm.visible:
		_confirm.hide()
		_confirm_action = Callable()
		dismissed = true
	if _leave_dialog.visible:
		_leave_dialog.hide()
		_on_leave_choice("keep")
		dismissed = true
	if _recovery_dialog.visible:
		_recovery_dialog.hide()
		_recovery_entry = {}
		dismissed = true
	if _library.visible:
		_library.hide()
		dismissed = true
	if _picker_open():
		_paint_picker.get_popup().hide()
		dismissed = true
	for picker: OptionButton in _option_buttons():
		if picker.get_popup().visible:
			picker.get_popup().hide()
			dismissed = true
	return dismissed


## Leave guard for the host. Without unsaved changes `proceed` is called at once. Otherwise the
## player chooses: "Save draft and leave" saves the draft and calls `proceed` only when the save
## succeeded (a refusal is shown and `cancel` is called instead); "Discard changes" drops the
## automatic backup and calls `proceed`; "Keep editing", Escape, Back or `dismiss_modal_for_exit`
## call `cancel`. Exactly one of the two is called per request, never synchronously twice; a new
## request while the question is open cancels the earlier one first. The document is never
## reverted here: `proceed` is expected to close or replace it.
func confirm_leave(proceed: Callable, cancel: Callable = Callable()) -> void:
	_commit_focused_edit()
	if not has_unsaved_changes():
		if proceed.is_valid():
			proceed.call()
		return
	if _leave_dialog.visible:
		_leave_dialog.hide()
		_on_leave_choice("keep")
	if _closing or not is_inside_tree():
		if cancel.is_valid():
			cancel.call()
		return
	_leave_proceed = proceed
	_leave_cancel = cancel
	_leave_pending = true
	var saving := _can_save() and _import_state not in ["inspecting", "choosing"]
	var text := tr(LEAVE_TEXT)
	if not saving:
		text += "\n\n" + (tr(WAIT_FOR_IMPORT) if _import_state in ["inspecting", "choosing"] else _store_reason)
	_leave_dialog.dialog_text = text
	_leave_dialog.get_ok_button().disabled = not saving
	_leave_dialog.popup_centered_clamped(Vector2i(760, 300), 0.9)
	_update_preview_active()
	(_leave_dialog.get_ok_button() if saving else _leave_dialog.get_cancel_button()).grab_focus.call_deferred()


## Opens the library of drafts and saved aircraft.
func open_library() -> void:
	if _closing or not is_inside_tree() or _store == null:
		return
	if _import_state in ["inspecting", "choosing"]:
		set_note(tr(WAIT_FOR_IMPORT))
		return
	_library.set_message("" if _can_save() else _store_reason)
	_fill_library()
	_library.popup_centered_clamped(Vector2i(900, 640), 0.9)
	_update_preview_active()
	_library.focus_first.call_deferred()


## Save state for tests and the debug bridge: {state ("saved" | "unsaved" | "view_only"), writable,
## reason, draft_id, published_revision, opening}.
func save_state() -> Dictionary:
	var state := "view_only" if not _can_save() else ("unsaved" if has_unsaved_changes() else "saved")
	return {state = state, writable = _can_save(), reason = _store_reason, draft_id = _doc.draft_id,
		published_revision = _doc.published_revision, opening = _opening}


## Escape/Back from the host: closes the top popup, cancels an edit or a datum pick, or goes to the
## previous step. False on the first step with nothing open: the host then asks to close.
func handle_back() -> bool:
	if dismiss_modal_for_exit():
		return true
	var focused := _focused_edit()
	if focused != null and _restore_edit(focused):
		return true
	if _pick_button.button_pressed:
		_pick_button.button_pressed = false
		return true
	var index := Authoring.STEPS.find(_current)
	if index > 0:
		go_to_step(Authoring.STEPS[index - 1])
		focus_default.call_deferred()
		return true
	return false


## Focuses the first sensible control of the current step.
func focus_default() -> void:
	if _narrow and _show_preview:
		_set_show_preview(false)
	_focus_control(_default_focus(_current))


## The authoring document of this session.
func document() -> RefCounted:
	return _doc


func go_to_step(step_id: String) -> void:
	if not Authoring.STEPS.has(step_id):
		return
	_commit_focused_edit()
	if step_id != "orient_size" and _pick_button.button_pressed:
		_pick_button.button_pressed = false
	_show_step(step_id)
	_refresh()


func current_step() -> String:
	return _current


## The host clears this while another screen covers the wizard: the preview then ignores the pointer.
func set_active(active: bool) -> void:
	_active = active
	_update_preview_active()
	_update_animation()


func preview() -> Control:
	return _preview


## Starts importing a chosen file: what the file dialog calls. Replacing a model asks first.
func request_import(path: String) -> void:
	if _doc.source() == null:
		_start_import(path)
		return
	# Deferred: the file dialog that reported the path is still closing.
	_ask.call_deferred(tr("Replace the model?"),
		tr("Importing \"%s\" replaces the current model and resets its orientation, units and datum. The values entered for the aircraft are kept.") % path.get_file(),
		tr("Replace model"), _start_import.bind(path))


## State of the import for tests and the debug bridge: idle, inspecting, imported or failed.
func import_state() -> Dictionary:
	return {state = _import_state, file_name = _import_file_name, generation = _import_generation,
		discarded = _discarded_imports}


## Releases finished inspections whose wizard was closed meanwhile. Returns how many still run.
static func reap_abandoned_imports() -> int:
	var running: Array[ImportJob] = []
	for job: ImportJob in _abandoned_jobs:
		if WorkerThreadPool.is_task_completed(job.task_id):
			WorkerThreadPool.wait_for_task_completion(job.task_id)
		else:
			running.append(job)
	_abandoned_jobs = running
	return running.size()


## Cleanup survives a closed wizard; timer callbacks retain no UI node.
static func _schedule_import_reap() -> void:
	if _reap_scheduled or _abandoned_jobs.is_empty():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	_reap_scheduled = true
	tree.create_timer(0.05).timeout.connect(func() -> void:
		_reap_scheduled = false
		if reap_abandoned_imports() > 0:
			_schedule_import_reap())


# --- Import ---------------------------------------------------------------------------------

## Worker-thread body. Static and node-free: closing the wizard cannot invalidate it.
static func _inspect(job: ImportJob) -> void:
	if job.phase == "clearview_inventory":
		job.result = ClearViewPackage.capture(job.path, job.cancellation.is_cancelled)
		return
	if job.phase == "clearview_convert":
		job.result = ClearViewConverter.convert(job.package, job.model_root, job.cancellation.is_cancelled)
		if job.result.ok:
			job.annotations = job.result.diagnostics
			_inspect_observations(job,job.result.value.source)
		return
	if job.phase == "phoenix_convert":
		job.result = PhoenixConverter.convert(job.path, job.cancellation.is_cancelled)
		if job.result.ok:
			job.annotations = job.result.diagnostics
			_inspect_observations(job,job.result.value.source)
		return
	if not job.opening.is_empty():
		job.result = Importer.inspect_bytes(job.bytes, job.file_name)
		if job.result.ok:
			job.annotations = ClearViewConverter.source_notes(job.result.value) + PhoenixConverter.source_notes(job.result.value)
			_inspect_observations(job,job.result.value)
		return
	var captured: Dictionary = Importer.read_bounded(job.path)
	if captured.ok:
		captured = Importer.inspect_bytes(captured.value, job.path.get_file())
	job.result = captured
	if captured.ok:
		job.annotations = ClearViewConverter.source_notes(captured.value) + PhoenixConverter.source_notes(captured.value)
		_inspect_observations(job,captured.value)


static func _inspect_observations(job: ImportJob,source: InspectedSource) -> void:
	var report := SourceObservations.inspect(source)
	if report.ok:
		job.observations = report.value
		job.annotations.append_array(report.diagnostics)
	else:
		job.annotations.append(R.diagnostic(R.SOURCE_INVALID,SourceObservations.INVALID,"source","import",[],R.SEVERITY_WARNING))


static func _start_task(job: ImportJob) -> int:
	# The lambda holds the job, not a wizard: the job outlives a closed screen.
	return WorkerThreadPool.add_task(func() -> void: _inspect(job), false, "Aircraft Creator model inspection")


func _start_import(path: String) -> void:
	reap_abandoned_imports()
	if _pending_clearview != null or (_job != null and _job.phase != "ordinary"):
		set_note(tr("Wait for the current import, or cancel it first."))
		return
	for running: ImportJob in _abandoned_jobs:
		if running.phase != "ordinary":
			set_note(tr("The previous import is stopping. Try again in a moment."))
			return
	if _job != null:
		# A newer selection wins: the running inspection is left to finish and its result is dropped.
		_abandoned_jobs.append(_job)
		_job = null
		_discarded_imports += 1
		_schedule_import_reap()
		_opening = false
	_import_generation += 1
	var job := ImportJob.new()
	job.path = path
	job.generation = _import_generation
	if path.get_extension().to_lower() == "zip":
		job.phase = "clearview_inventory"
	elif path.get_extension().to_lower() == "mod":
		job.phase = "phoenix_convert"
	job.task_id = _start_task(job)
	_job = job
	_import_state = "inspecting"
	_import_file_name = path.get_file()
	_import_diagnostics = []
	set_process(true)
	_refresh()


func _adopt_import(job: ImportJob) -> void:
	reap_abandoned_imports()
	if _closing or job.generation != _import_generation:
		_discarded_imports += 1
		return
	var result: Dictionary = job.result
	if job.phase == "clearview_inventory" and result.get("ok", false):
		_show_clearview_package(result.value)
		return
	if job.phase == "clearview_convert" and result.get("ok", false):
		result = R.ok(result.value.source, result.diagnostics)
	var phoenix_placement := {}
	var phoenix_bindings := {}
	if job.phase == "phoenix_convert" and result.get("ok", false):
		phoenix_placement = result.value.placement
		phoenix_bindings = result.value.get("bindings", {})
		result = R.ok(result.value.source, result.diagnostics)
	if not job.opening.is_empty():
		_opening = false
		_commit_focused_edit()
		if _opening_edit_state() != job.opening.baseline:
			set_note(tr("The current draft changed while opening. Your changes were kept. Open the saved model again when ready."))
			_schedule_backup()
			_refresh()
			return
		if result.get("ok", false) and result.get("value") is InspectedSource:
			if _finish_open(str(job.opening.kind), job.opening.value, result.value,job.observations):
				_clearview_notes = job.annotations + _doc.restore_notes
				_refresh()
		else:
			set_note("\n".join(PackedStringArray([tr(OPEN_FAILED), _diagnostics_text(result.get("diagnostics", []))])).strip_edges())
			_refresh()
		return
	if result.get("ok", false) and result.get("value") is InspectedSource:
		_import_state = "imported"
		_import_diagnostics = []
		_doc.set_source(result.value,job.observations)
		_clearview_notes = job.annotations
		if not phoenix_placement.is_empty():
			# The decoded Phoenix model fixes its frame and metres; the datum is its main-wing root leading edge.
			_doc.set_axis("nose_axis", str(phoenix_placement.nose_axis))
			_doc.set_axis("up_axis", str(phoenix_placement.up_axis))
			_doc.set_units(str(phoenix_placement.units))
			if not (phoenix_placement.datum as Array).is_empty():
				_doc.set_datum(phoenix_placement.datum)
			# Hinge-aligned pivots from the decoded surfaces; the player still confirms them in Moving parts.
			if not phoenix_bindings.is_empty():
				var bound: Dictionary = VisualBuilder.validate_bindings(result.value, phoenix_bindings)
				if bound.ok:
					_doc.set_bindings(bound.value)
			# Decoded dimensions enter only through the explicit "Set up for flight" action (PhoenixSetup), which
			# declares the estimated configuration exactly as for ClearView models.
	else:
		_import_state = "failed"
		_import_diagnostics = result.get("diagnostics", [])
	_schedule_backup()
	_refresh()


## Cancel leaves the current document untouched and prevents any stale worker from adopting.
func cancel_import() -> void:
	_import_generation += 1
	_opening = false
	if _job != null:
		_job.cancellation.cancel()
		_abandoned_jobs.append(_job)
		_job = null
		_discarded_imports += 1
		_schedule_import_reap()
	_pending_clearview = null
	if _clearview_dialog != null:
		_clearview_dialog.hide()
	_import_state = "imported" if _doc.source() != null else "idle"
	_import_diagnostics = []
	_schedule_backup()
	_refresh()


func _show_clearview_package(package: ClearViewPackage) -> void:
	_pending_clearview = package
	var models := package.models()
	if models.size() == 1 and models[0].ok:
		_start_clearview_conversion(str(models[0].root))
		return
	_import_state = "choosing"
	_clearview_list.clear()
	var first := -1
	for model: Dictionary in models:
		var index := _clearview_list.item_count
		_clearview_list.add_item(str(model.name))
		_clearview_list.set_item_metadata(index, str(model.root))
		_clearview_list.set_item_disabled(index, not model.ok)
		_clearview_list.set_item_tooltip(index, _diagnostics_text(model.diagnostics))
		if model.ok and first < 0:
			first = index
	_clearview_dialog.get_ok_button().disabled = first < 0
	if first >= 0:
		_clearview_list.select(first)
	_clearview_dialog.popup_centered_clamped(Vector2i(680,480),0.9)
	_clearview_list.grab_focus.call_deferred()
	_refresh()


func _clearview_selected() -> void:
	var selected := _clearview_list.get_selected_items()
	if selected.is_empty() or _pending_clearview == null:
		return
	_start_clearview_conversion(str(_clearview_list.get_item_metadata(selected[0])))


func _start_clearview_conversion(root: String) -> void:
	var job := ImportJob.new()
	job.phase = "clearview_convert"
	job.generation = _import_generation
	job.package = _pending_clearview
	job.model_root = root
	_pending_clearview = null
	_clearview_dialog.hide()
	job.task_id = _start_task(job)
	_job = job
	_import_state = "inspecting"
	set_process(true)
	_refresh()


func _choose_model() -> void:
	if not is_inside_tree():
		return
	_file_dialog.title = tr("Choose a model")
	# Filter captions are plain text to the dialog: translate them each time it opens.
	var filters := PackedStringArray()
	for filter: String in PackedStringArray(["*.stl, *.glb, *.zip, *.mod ; 3D model"]) + Importer.FILE_FILTERS \
			+ PackedStringArray(["*.zip ; ClearView aircraft ZIP", "*.mod ; Phoenix RC model"]):
		var parts := filter.split(";", true, 1)
		if parts.size() == 2:
			filters.append("%s ; %s" % [parts[0].strip_edges(), tr(parts[1].strip_edges())])
		else:
			filters.append(filter)
	_file_dialog.filters = filters
	_file_dialog.current_file = ""
	_file_dialog.popup_centered_clamped(Vector2i(900, 600), 0.9)
	_update_preview_active()


# --- Construction ---------------------------------------------------------------------------

func _build() -> void:
	var background := PanelContainer.new()
	background.name = "CreatorBackground"
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(UiTheme.PANEL, 1.0)
	fill.content_margin_left = 24
	fill.content_margin_right = 24
	fill.content_margin_top = 16
	fill.content_margin_bottom = 16
	background.add_theme_stylebox_override("panel", fill)
	add_child(background)

	var column := VBoxContainer.new()
	column.name = "CreatorLayout"
	column.add_theme_constant_override("separation", 12)
	background.add_child(column)

	_build_header(column)
	_build_compact_bar(column)

	var body := HBoxContainer.new()
	body.name = "CreatorBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	column.add_child(body)
	_build_rail(body)
	_preview = PreviewScript.new()
	_preview.point_picked.connect(_on_point_picked)
	body.add_child(_preview)
	_build_inspector(body)

	_build_footer(column)
	_build_dialogs()


func _build_header(parent: Container) -> void:
	var header := HFlowContainer.new()
	header.name = "CreatorHeader"
	header.add_theme_constant_override("h_separation", 16)
	header.add_theme_constant_override("v_separation", 8)
	parent.add_child(header)
	var back := _button("Back to Workshop", "", "BackToWorkshop")
	back.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(back)
	var title := Widgets.label("Create aircraft", "TitleLabel")
	title.name = "CreatorTitle"
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)
	_name_edit = LineEdit.new()
	_name_edit.name = "AircraftName"
	_name_edit.placeholder_text = "Aircraft name"
	_name_edit.accessibility_name = tr("Aircraft name")
	_name_edit.max_length = Limits.NAME_CHARACTERS
	_name_edit.custom_minimum_size.x = 280
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(_on_name_changed)
	header.add_child(_name_edit)
	var badge := PanelContainer.new()
	badge.name = "ExperimentalBadge"
	badge.theme_type_variation = "Badge"
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_child(Widgets.label("Experimental · estimated", "SecondaryLabel"))
	header.add_child(badge)
	_open_button = _button("Open…", "", "OpenLibrary")
	_open_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_open_button.pressed.connect(_on_open_pressed)
	header.add_child(_open_button)
	_save_button = _button("Save draft", "", "SaveDraft")
	_save_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_save_button.tooltip_text = "Ctrl+S"
	_save_button.pressed.connect(_on_save_pressed)
	header.add_child(_save_button)
	_save_state = Widgets.label("", "SecondaryLabel", false)
	_save_state.name = "SaveState"
	_save_state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_save_state)


func _build_compact_bar(parent: Container) -> void:
	_compact_bar = HBoxContainer.new()
	_compact_bar.name = "CompactBar"
	_compact_bar.add_theme_constant_override("separation", 12)
	_compact_bar.visible = false
	parent.add_child(_compact_bar)
	_step_select = OptionButton.new()
	_step_select.name = "StepSelect"
	_step_select.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_step_select.accessibility_name = tr("Step")
	_step_select.fit_to_longest_item = false
	_step_select.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_step_select.custom_minimum_size.x = 200
	_step_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for step: String in Authoring.STEPS:
		_step_select.add_item(str(Authoring.STEP_TITLES[step]))
	_step_select.item_selected.connect(func(index: int) -> void: go_to_step(Authoring.STEPS[index]))
	Widgets.fit_option_popup(_step_select)
	_compact_bar.add_child(_step_select)
	_toggle_preview = _button("Show preview", "", "TogglePreview")
	_toggle_preview.pressed.connect(func() -> void: _set_show_preview(not _show_preview))
	_toggle_preview.visible = false
	_compact_bar.add_child(_toggle_preview)


func _build_rail(parent: Container) -> void:
	_rail_scroll = ScrollContainer.new()
	_rail_scroll.name = "StepRail"
	_rail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rail_scroll.follow_focus = true
	_rail_scroll.custom_minimum_size.x = RAIL_WIDTH
	parent.add_child(_rail_scroll)
	var rail := VBoxContainer.new()
	rail.name = "StepButtons"
	rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rail.add_theme_constant_override("separation", 8)
	_rail_scroll.add_child(rail)
	var group := ButtonGroup.new()
	for step: String in Authoring.STEPS:
		var entry := _button("", "", "Step" + step.to_pascal_case())
		entry.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		entry.toggle_mode = true
		entry.button_group = group
		entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
		entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.pressed.connect(go_to_step.bind(step))
		rail.add_child(entry)
		_rail_buttons[step] = entry


func _build_inspector(parent: Container) -> void:
	_inspector = PanelContainer.new()
	_inspector.name = "Inspector"
	_inspector.theme_type_variation = "Card"
	_inspector.custom_minimum_size.x = INSPECTOR_WIDTH
	parent.add_child(_inspector)
	var column := VBoxContainer.new()
	column.name = "InspectorLayout"
	column.add_theme_constant_override("separation", 8)
	_inspector.add_child(column)
	_heading = Widgets.label("", "CardTitle", true, false)
	_heading.name = "StepHeading"
	column.add_child(_heading)
	_status_label = Widgets.label("", "SecondaryLabel", true, false)
	_status_label.name = "StepStatus"
	column.add_child(_status_label)
	_scroll = ScrollContainer.new()
	_scroll.name = "InspectorScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	var pages := VBoxContainer.new()
	pages.name = "StepPages"
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pages)
	for step: String in Authoring.STEPS:
		var page := VBoxContainer.new()
		page.name = "Page" + step.to_pascal_case()
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 12)
		page.visible = false
		pages.add_child(page)
		_pages[step] = page
	_build_import_page(_pages["import"])
	_build_orient_page(_pages["orient_size"])
	_build_layout_page(_pages["aircraft_layout"])
	_build_weight_page(_pages["weight_balance"])
	_build_power_page(_pages["power_mount"])
	_build_controls_page(_pages["controls_ground"])
	_build_paint_page(_pages["paint_skins"])
	_build_review_page(_pages["review_test"])


func _build_footer(parent: Container) -> void:
	var footer := HBoxContainer.new()
	footer.name = "CreatorFooter"
	footer.add_theme_constant_override("separation", 12)
	parent.add_child(footer)
	var messages := VBoxContainer.new()
	messages.name = "FooterMessages"
	messages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	messages.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(messages)
	_note_panel = PanelContainer.new()
	_note_panel.name = "CreatorNotePanel"
	_note_panel.theme_type_variation = "Notice"
	_note_panel.visible = false
	messages.add_child(_note_panel)
	_note_label = Widgets.label("", "", true, false)
	_note_label.name = "CreatorNote"
	_note_panel.add_child(_note_label)
	_reason_label = Widgets.label("", "SecondaryLabel", true, false)
	_reason_label.name = "TestFlyReason"
	_reason_label.visible = false
	messages.add_child(_reason_label)
	_back_button = _button("Back", "", "StepBack")
	_back_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_back_button.pressed.connect(_step_by.bind(-1))
	footer.add_child(_back_button)
	_continue_button = _button("Continue", "PrimaryButton", "StepContinue")
	_continue_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_continue_button.pressed.connect(_step_by.bind(1))
	footer.add_child(_continue_button)
	_publish_button = _button("Save aircraft", "", "SaveAircraft")
	_publish_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_publish_button.pressed.connect(_on_publish_pressed)
	_publish_button.visible = false
	footer.add_child(_publish_button)
	_test_fly_button = _button("Test fly", "PrimaryButton", "TestFly")
	_test_fly_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_test_fly_button.pressed.connect(_on_test_fly_pressed)
	_test_fly_button.visible = false
	footer.add_child(_test_fly_button)


func _build_dialogs() -> void:
	_clearview_dialog = ConfirmationDialog.new()
	_clearview_dialog.name = "ClearViewModelPicker"
	_clearview_dialog.title = tr("Choose a model")
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation", 12)
	_clearview_dialog.add_child(contents)
	var explanation := _label("Choose the aircraft to import from this ClearView ZIP.", "SecondaryLabel")
	explanation.name = "ClearViewExplanation"
	contents.add_child(explanation)
	_clearview_list = ItemList.new()
	_clearview_list.name = "ClearViewModels"
	_clearview_list.custom_minimum_size = Vector2(560,300)
	_clearview_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_clearview_list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_clearview_list.item_selected.connect(func(_index: int) -> void: _clearview_dialog.get_ok_button().disabled = false)
	contents.add_child(_clearview_list)
	_clearview_dialog.confirmed.connect(_clearview_selected)
	_clearview_dialog.canceled.connect(cancel_import)
	_clearview_dialog.visibility_changed.connect(_update_preview_active)
	add_child(_clearview_dialog)
	_file_dialog = FileDialog.new()
	_file_dialog.name = "ModelFileDialog"
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = false
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.filters = Importer.FILE_FILTERS
	_file_dialog.file_selected.connect(request_import)
	_file_dialog.visibility_changed.connect(_update_preview_active)
	add_child(_file_dialog)

	_confirm = ConfirmationDialog.new()
	_confirm.name = "CreatorConfirm"
	_confirm.confirmed.connect(_on_confirmed)
	_confirm.canceled.connect(func() -> void: _confirm_action = Callable())
	_confirm.visibility_changed.connect(_update_preview_active)
	var scroll := ScrollContainer.new()
	scroll.name = "ConfirmScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(420, 180)
	_confirm.add_child(scroll)
	_confirm_text = Widgets.label("", "", true, false)
	_confirm_text.name = "ConfirmText"
	_confirm_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_confirm_text)
	add_child(_confirm)

	_leave_dialog = ConfirmationDialog.new()
	_leave_dialog.name = "CreatorLeaveDialog"
	_leave_dialog.title = "Leave with unsaved changes?"
	_leave_dialog.ok_button_text = "Save draft and leave"
	_leave_dialog.cancel_button_text = "Keep editing"
	_leave_dialog.dialog_autowrap = true
	_leave_dialog.add_button("Discard changes", true, "discard")
	_leave_dialog.confirmed.connect(_on_leave_choice.bind("save"))
	_leave_dialog.custom_action.connect(func(action: StringName) -> void:
		if action == &"discard":
			# A cancel emitted while hiding is not an answer.
			var waiting := _leave_pending
			_leave_pending = false
			_leave_dialog.hide()
			_leave_pending = waiting
			_on_leave_choice("discard"))
	_leave_dialog.canceled.connect(_on_leave_choice.bind("keep"))
	_leave_dialog.visibility_changed.connect(_update_preview_active)
	add_child(_leave_dialog)

	_recovery_dialog = ConfirmationDialog.new()
	_recovery_dialog.name = "CreatorRecoveryDialog"
	_recovery_dialog.title = "Recover unsaved work?"
	_recovery_dialog.ok_button_text = "Open the recovered draft"
	_recovery_dialog.dialog_autowrap = true
	_recovery_dialog.add_button("Discard it", true, "discard")
	# Escape keeps the backup: it is offered again the next time the Creator opens.
	_recovery_dialog.get_cancel_button().visible = false
	_recovery_dialog.confirmed.connect(_on_recovery_open)
	_recovery_dialog.custom_action.connect(func(action: StringName) -> void:
		if action == &"discard":
			var entry := _recovery_entry
			_recovery_dialog.hide()
			_on_recovery_discard(entry))
	_recovery_dialog.canceled.connect(func() -> void:
		_recovery_entry = {}
		focus_default.call_deferred())
	_recovery_dialog.visibility_changed.connect(_update_preview_active)
	add_child(_recovery_dialog)

	_library = LibraryScript.new()
	_library.open_requested.connect(_on_library_open)
	_library.archive_requested.connect(_on_library_archive)
	_library.show_archived_toggled.connect(func(_on: bool) -> void: _fill_library())
	_library.visibility_changed.connect(_on_library_visibility)
	add_child(_library)

	_backup_timer = Timer.new()
	_backup_timer.name = "BackupTimer"
	_backup_timer.one_shot = true
	_backup_timer.wait_time = BACKUP_DELAY_S
	_backup_timer.timeout.connect(_write_backup)
	add_child(_backup_timer)


func _build_import_page(page: VBoxContainer) -> void:
	page.add_child(_label("Choose an STL, self-contained GLB, or ClearView ZIP model. A picture is not a 3D model."))
	_choose_button = _button("Choose model…", "PrimaryButton", "ChooseModel")
	_choose_button.pressed.connect(_choose_model)
	page.add_child(_choose_button)
	_cancel_import_button = _button("Cancel import", "", "CancelImport")
	_cancel_import_button.pressed.connect(cancel_import)
	_cancel_import_button.visible = false
	page.add_child(_cancel_import_button)
	_import_status = _label("", "", false)
	_import_status.name = "ImportStatus"
	page.add_child(_import_status)
	_import_errors = VBoxContainer.new()
	_import_errors.name = "ImportErrors"
	page.add_child(_import_errors)
	_import_details = _label("", "SecondaryLabel", false)
	_import_details.name = "ImportDetails"
	page.add_child(_import_details)
	_import_notes = VBoxContainer.new()
	_import_notes.name = "ImportNotes"
	page.add_child(_import_notes)
	_installation = InstallationPanel.new()
	_installation.choice_requested.connect(_choose_source_installation)
	_installation.setup_requested.connect(_ask_clearview_setup)
	_installation.helicopter_requested.connect(_ask_helicopter_flight)
	page.add_child(_installation)
	_source_report = SourceReportPanel.new()
	page.add_child(_source_report)


func _build_orient_page(page: VBoxContainer) -> void:
	_orient_missing = VBoxContainer.new()
	_orient_missing.name = "OrientNoModel"
	_orient_missing.add_theme_constant_override("separation", 12)
	page.add_child(_orient_missing)
	_orient_missing.add_child(_label("Import a model first", ""))
	var go := _button("Go to Import", "", "GoToImport")
	go.pressed.connect(_go_and_focus.bind("import"))
	_orient_missing.add_child(go)

	_orient_controls = VBoxContainer.new()
	_orient_controls.name = "OrientControls"
	_orient_controls.add_theme_constant_override("separation", 12)
	page.add_child(_orient_controls)
	var box := _orient_controls
	box.add_child(_label("Say how the model sits in its file. Nothing is assumed."))
	_unplaced_hint = _label("Until the placement is complete, the preview shows the model in the file's own axes.")
	_unplaced_hint.name = "UnplacedHint"
	box.add_child(_unplaced_hint)
	_nose_axis = _add_axis_row(box, "NoseAxis", "Model axis pointing to the nose", "nose_axis")
	_up_axis = _add_axis_row(box, "UpAxis", "Model axis pointing up", "up_axis")

	var unit_row := _row(box, "UnitsRow")
	unit_row.add_child(_label("Model units"))
	_units = OptionButton.new()
	_units.name = "Units"
	_units.add_item("Choose units")
	_units.set_item_metadata(0, "")
	for unit: String in UNIT_CHOICES:
		_units.add_item(unit)
		_units.set_item_metadata(_units.item_count - 1, unit)
		_units.set_item_auto_translate_mode(_units.item_count - 1, Node.AUTO_TRANSLATE_MODE_DISABLED)
	_units.item_selected.connect(_on_units_selected)
	Widgets.fit_option_popup(_units)
	unit_row.add_child(_units)

	box.add_child(_label("If the units are unknown, enter the real wingspan instead."))
	var span_row := _row(box, "KnownWingspanRow")
	span_row.add_child(_label("Known wingspan (m)"))
	_wingspan_edit = _number_edit("KnownWingspan", _commit_wingspan)
	span_row.add_child(_wingspan_edit)
	_wingspan_error_label = _label("", "ErrorLabel", false)
	_wingspan_error_label.name = "KnownWingspanError"
	_wingspan_error_label.visible = false
	box.add_child(_wingspan_error_label)
	_scale_readout = _label("", "SecondaryLabel", false)
	_scale_readout.name = "ScaleReadout"
	box.add_child(_scale_readout)

	box.add_child(Widgets.label("Datum: wing leading edge on the centreline", "SectionLabel", true))
	box.add_child(_label("Type the point in the model's own coordinates, or pick it on the preview."))
	var datum_row := HFlowContainer.new()
	datum_row.name = "DatumRow"
	datum_row.add_theme_constant_override("h_separation", 12)
	datum_row.add_theme_constant_override("v_separation", 8)
	box.add_child(datum_row)
	for axis: int in 3:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		datum_row.add_child(cell)
		cell.add_child(Widgets.label(["X", "Y", "Z"][axis], "SecondaryLabel", false, false))
		var edit := _number_edit(["DatumX", "DatumY", "DatumZ"][axis], _commit_datum)
		edit.accessibility_name = tr(DATUM_NAMES[axis])
		edit.custom_minimum_size.x = 120
		cell.add_child(edit)
		_datum_edits.append(edit)
	_datum_error = _label(ENTER_A_NUMBER, "ErrorLabel")
	_datum_error.name = "DatumError"
	_datum_error.visible = false
	box.add_child(_datum_error)
	_pick_button = _button("Pick on the preview", "", "PickDatum")
	_pick_button.toggle_mode = true
	_pick_button.toggled.connect(_on_pick_toggled)
	box.add_child(_pick_button)
	_pick_hint = _label("Click the wing leading edge at the centreline on the preview.")
	_pick_hint.name = "PickHint"
	_pick_hint.visible = false
	box.add_child(_pick_hint)

	box.add_child(Widgets.label("Real size", "SectionLabel", true))
	_real_size = _label("", "", false)
	_real_size.name = "RealSize"
	box.add_child(_real_size)
	_orient_todo = _label("", "SecondaryLabel", false)
	_orient_todo.name = "OrientTodo"
	box.add_child(_orient_todo)


func _build_layout_page(page: VBoxContainer) -> void:
	_configuration_notice(page,"SourceLayoutProposal")
	var grid := _card_grid(page, "LayoutCards", 2)
	var group := ButtonGroup.new()
	_configuration_cards.append(_add_card(grid, "LayoutConventional", "Conventional", "", group, true))
	_add_card(grid, "LayoutFlyingWing", "Flying wing", "", group, false, NOT_AVAILABLE)
	_add_card(grid, "LayoutCanard", "Canard", "", group, false, NOT_AVAILABLE)
	_add_card(grid, "LayoutVTail", "V-tail", "", group, false, NOT_AVAILABLE)
	_starting_button = _button("Use starting values…", "", "UseStartingValues")
	_starting_button.pressed.connect(_ask_starting_values)
	page.add_child(_starting_button)
	page.add_child(_label("Estimated starting values — correct them with your measurements."))
	_layout_model_note = _label("Flight dimensions are entered here; they do not reshape the visual model.")
	_layout_model_note.name = "LayoutModelNote"
	_layout_model_note.visible = false
	page.add_child(_layout_model_note)
	page.add_child(_label("Distances are in metres from the wing leading edge on the centreline."))
	_add_fields(page, "aircraft_layout")


func _build_weight_page(page: VBoxContainer) -> void:
	var notice := PanelContainer.new()
	notice.name = "PowerHardwareNotice"
	notice.theme_type_variation = "Notice"
	notice.add_child(_label("Power package hardware is added automatically"))
	page.add_child(notice)
	page.add_child(_label("The motor, propeller, speed controller and battery are not listed here. List everything else the airplane carries."))
	var actions := HFlowContainer.new()
	actions.name = "InventoryActions"
	actions.add_theme_constant_override("h_separation", 12)
	actions.add_theme_constant_override("v_separation", 8)
	page.add_child(actions)
	_propose_button = _button("Propose airframe items", "", "ProposeAirframe")
	_propose_button.pressed.connect(_on_propose_pressed)
	actions.add_child(_propose_button)
	_add_item_button = _button("Add item", "", "AddItem")
	_add_item_button.pressed.connect(_on_add_item_pressed)
	actions.add_child(_add_item_button)
	page.add_child(_label("Propose replaces items marked Estimated. Mark an item Measured or Manual to keep your values."))
	_inventory_note = _label("", "SecondaryLabel", false)
	_inventory_note.name = "InventoryNote"
	_inventory_note.visible = false
	page.add_child(_inventory_note)
	page.add_child(Widgets.label("Inventory", "SectionLabel", true))
	_inventory_box = VBoxContainer.new()
	_inventory_box.name = "InventoryList"
	_inventory_box.add_theme_constant_override("separation", 12)
	page.add_child(_inventory_box)
	page.add_child(Widgets.label("Battery position", "SectionLabel", true))
	_add_fields(page, "weight_balance")
	_add_readouts(page, "WeightReadout", ["mass", "cg", "neutral_point", "static_margin", "wing_loading"])


func _build_power_page(page: VBoxContainer) -> void:
	_configuration_notice(page,"SourcePowerProposal")
	var cards := _card_grid(page, "PowerCards", 1)
	var group := ButtonGroup.new()
	_configuration_cards.append(_add_card(cards, "PowerElectric", "Electric", ELECTRIC_PACKAGE, group, true))
	_add_card(cards, "PowerGasoline", "Gasoline", "", group, false, NOT_AVAILABLE)
	_add_card(cards, "PowerGlow", "Glow", "", group, false, NOT_AVAILABLE)
	_add_fields(page, "power_mount")
	_add_readouts(page, "PowerReadout", ["static_thrust", "thrust_to_weight"])


func _build_controls_page(page: VBoxContainer) -> void:
	_add_fields(page, "controls_ground")
	var notice := PanelContainer.new()
	notice.name = "StaticVisualNotice"
	notice.theme_type_variation = "Notice"
	_motion_label = _label(STATIC_VISUAL)
	_motion_label.name = "MotionState"
	notice.add_child(_motion_label)
	page.add_child(notice)
	_parts = PartsScript.new()
	_parts.bindings_changed.connect(func(bound: Dictionary) -> void: _doc.set_bindings(bound))
	_parts.movement_toggled.connect(func(_on: bool) -> void: _update_animation())
	page.add_child(_parts)
	page.add_child(Widgets.label("Landing gear", "SectionLabel", true))
	_configuration_notice(page,"SourceGearProposal")
	var grid := _card_grid(page, "GearCards", 2)
	var group := ButtonGroup.new()
	_configuration_cards.append(_add_card(grid, "GearNone", "No gear", "", group, true))
	_add_card(grid, "GearTricycle", "Fixed tricycle", "", group, false, NOT_AVAILABLE)
	_add_card(grid, "GearTaildragger", "Taildragger", "", group, false, NOT_AVAILABLE)
	_add_card(grid, "GearRetractable", "Retractable", "", group, false, NOT_AVAILABLE)


func _configuration_notice(page: VBoxContainer,node_name: String) -> void:
	var notice := _label(PACKAGE_PROPOSAL,"SecondaryLabel")
	notice.name = node_name
	notice.visible = false
	page.add_child(notice)
	_configuration_notes.append(notice)


func _build_paint_page(page: VBoxContainer) -> void:
	var grid := _card_grid(page, "PaintCards", 2)
	var group := ButtonGroup.new()
	_paint_cards["original"] = _add_card(grid, "PaintOriginal", "Original", "The model's own colours", group, true)
	_paint_cards["solid"] = _add_card(grid, "PaintSolid", "Solid colour", "One colour over the whole model", group, false)
	for mode: String in _paint_cards:
		(_paint_cards[mode] as Button).pressed.connect(_on_paint_mode.bind(mode))
	var kit_row := _flow(page, "LedKitRow")
	kit_row.add_child(Widgets.label("Removable LED kit", "SecondaryLabel"))
	_led_kit = OptionButton.new()
	_led_kit.name = "CreatorLedKit"
	_led_kit.accessibility_name = tr("Removable LED kit")
	for caption: String in ["Use aircraft default", "None", "Fit automatically"]:
		_led_kit.add_item(tr(caption))
	Widgets.fit_option_popup(_led_kit)
	_led_kit.item_selected.connect(_on_led_kit)
	kit_row.add_child(_led_kit)
	_kit_power = OptionButton.new()
	_kit_power.name = "CreatorLampPower"
	_kit_power.tooltip_text = tr("Light switch for this preview")
	for mode: String in ["Lights off", "Navigation lights", "All lights"]:
		_kit_power.add_item(tr(mode))
	Widgets.fit_option_popup(_kit_power)
	_kit_power.item_selected.connect(func(_index: int) -> void: _apply_kit_power())
	kit_row.add_child(_kit_power)
	_kit_fit_note = _label("")
	_kit_fit_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_kit_fit_note)
	var colour_row := _flow(page, "PaintColorRow")
	var caption := Widgets.label("Paint colour", "SecondaryLabel")
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	colour_row.add_child(caption)
	_paint_picker = ColorPickerButton.new()
	_paint_picker.name = "PaintColor"
	Widgets.fit_color_picker_popup(_paint_picker)
	_paint_picker.edit_alpha = false
	_paint_picker.color = Color.html(DEFAULT_PAINT)
	_paint_picker.custom_minimum_size = Vector2(64, 36)
	_paint_picker.accessibility_name = tr("Paint colour")
	_paint_picker.tooltip_text = "Paint colour"
	_paint_picker.color_changed.connect(func(color: Color) -> void: _set_paint(color))
	_paint_picker.picker_created.connect(func() -> void: _picker_created = true)
	colour_row.add_child(_paint_picker)
	for swatch: Array in SWATCHES:
		var chip := _button("", "", "PaintSwatch" + str(swatch[0]))
		chip.custom_minimum_size = Vector2(44, 36)
		chip.tooltip_text = str(swatch[0])
		chip.accessibility_name = tr(str(swatch[0]))
		var fill := ColorRect.new()
		fill.color = Color.html(str(swatch[1]))
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fill.offset_left = 6
		fill.offset_top = 6
		fill.offset_right = -6
		fill.offset_bottom = -6
		chip.add_child(fill)
		chip.pressed.connect(_set_paint.bind(Color.html(str(swatch[1]))))
		colour_row.add_child(chip)
		_swatches.append(chip)
	var later := _card_grid(page, "PaintLaterCards", 2)
	var unavailable := ButtonGroup.new()
	_add_card(later, "PaintGenerate", "Generate paint", "", unavailable, false, NOT_AVAILABLE)
	_add_card(later, "PaintUpload", "Upload image", "", unavailable, false, NOT_AVAILABLE)
	_add_card(later, "PaintImportSkin", "Import skin", "", unavailable, false, NOT_AVAILABLE)


func _build_review_page(page: VBoxContainer) -> void:
	var notice := PanelContainer.new()
	notice.name = "EstimateNotice"
	notice.theme_type_variation = "Notice"
	notice.add_child(_label("Estimated aircraft — not a measurement of a real airplane."))
	page.add_child(notice)
	page.add_child(Widgets.label("Issues", "SectionLabel", true))
	_issue_box = VBoxContainer.new()
	_issue_box.name = "IssueList"
	_issue_box.add_theme_constant_override("separation", 8)
	page.add_child(_issue_box)
	page.add_child(Widgets.label("Start", "SectionLabel", true))
	var grid := _card_grid(page, "StartCards", 2)
	var group := ButtonGroup.new()
	_add_card(grid, "StartAirborne", "Airborne", "", group, true).set_meta("choice", "airborne")
	_add_card(grid, "StartHandLaunch", "Hand launch", "", group, false).set_meta("choice", "hand_launch")
	_add_card(grid, "StartRunway", "Runway", "", group, false).set_meta("choice", "runway")
	group.pressed.connect(func(card: BaseButton) -> void: _start_choice = str(card.get_meta("choice", "airborne")))
	page.add_child(Widgets.label("Summary", "SectionLabel", true))
	var sections := VBoxContainer.new()
	sections.name = "ReviewSections"
	sections.add_theme_constant_override("separation", 8)
	page.add_child(sections)
	for step: String in Authoring.STEPS:
		if step == "review_test":
			continue
		var line := _label("", "SecondaryLabel", false)
		line.name = "Review" + step.to_pascal_case()
		sections.add_child(line)
		_review_sections[step] = line
	_add_readouts(page, "ReviewReadout", ["mass", "cg", "neutral_point", "static_margin", "wing_area", "wing_loading",
		"level_speed", "stall_speed", "static_thrust", "thrust_to_weight"])


# --- Builders -------------------------------------------------------------------------------

## A wrapped label that takes the row's remaining width.
func _label(text: String, variation := "SecondaryLabel", translate := true) -> Label:
	var control := Widgets.label(text, variation, true, translate)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.x = 110
	return control


func _button(text: String, variation := "", node_name := "") -> Button:
	return Widgets.button(text, variation, node_name)


func _row(parent: Container, node_name: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = node_name
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	return row


func _card_grid(parent: Container, node_name: String, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = node_name
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	return grid


## A choice card. With a `reason` it is disabled and shows that reason as its second line.
func _add_card(parent: Container, node_name: String, title: String, detail: String, group: ButtonGroup,
		selected: bool, reason := "") -> Button:
	var card := _button("", "", node_name)
	card.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	card.toggle_mode = true
	card.alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.custom_minimum_size.x = 150
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_meta("title", title)
	card.set_meta("detail", detail)
	card.set_meta("reason", reason)
	if reason.is_empty():
		card.button_group = group
		card.set_pressed_no_signal(selected)
		card.toggled.connect(func(_pressed: bool) -> void: _update_card_text(card))
	else:
		card.disabled = true
		card.tooltip_text = reason
	_cards.append(card)
	_update_card_text(card)
	parent.add_child(card)
	return card


## The state is text, never colour alone: "Selected" or the reason a card is unavailable.
func _update_card_text(card: Button) -> void:
	var lines := PackedStringArray([tr(str(card.get_meta("title")))])
	var detail := str(card.get_meta("detail"))
	if not detail.is_empty():
		lines.append(tr(detail))
	var reason := str(card.get_meta("reason"))
	if not reason.is_empty():
		lines.append(tr(reason))
	elif card.button_pressed:
		lines.append(tr("Selected"))
	card.text = "\n".join(lines)


func _add_axis_row(parent: Container, node_name: String, caption: String, which: String) -> OptionButton:
	var row := _row(parent, node_name + "Row")
	row.add_child(_label(caption))
	var picker := OptionButton.new()
	picker.name = node_name
	picker.add_item("Choose…")
	picker.set_item_metadata(0, "")
	for axis: String in AXIS_CHOICES:
		picker.add_item(axis.to_upper())
		picker.set_item_metadata(picker.item_count - 1, axis)
		picker.set_item_auto_translate_mode(picker.item_count - 1, Node.AUTO_TRANSLATE_MODE_DISABLED)
	picker.item_selected.connect(_on_axis_selected.bind(picker, which))
	Widgets.fit_option_popup(picker)
	row.add_child(picker)
	return picker


## A LineEdit that commits on Enter and on focus loss and restores its text on Escape.
func _number_edit(node_name: String, commit: Callable) -> LineEdit:
	var edit := LineEdit.new()
	edit.name = node_name
	edit.custom_minimum_size.x = 140
	edit.placeholder_text = "Not set"
	edit.set_meta("commit", commit)
	edit.set_meta("origin", "")
	edit.set_meta("typed", false)
	edit.focus_entered.connect(func() -> void:
		if not bool(edit.get_meta("typed")):
			edit.set_meta("origin", edit.text))
	edit.text_changed.connect(func(_text: String) -> void:
		edit.set_meta("typed", true)
		_edit_generation += 1)
	edit.text_submitted.connect(func(_text: String) -> void: _commit_edit(edit))
	edit.focus_exited.connect(_commit_edit.bind(edit))
	edit.gui_input.connect(_on_edit_gui_input.bind(edit))
	return edit


func _add_fields(parent: Container, step: String) -> void:
	for entry: Dictionary in Authoring.fields_for(step):
		var path := str(entry.path)
		var holder := VBoxContainer.new()
		holder.name = "Row" + _pascal(path)
		holder.add_theme_constant_override("separation", 2)
		parent.add_child(holder)
		var row := _row(holder, "Line")
		row.add_child(_label(str(entry.label)))
		var edit := _number_edit("Field" + _pascal(path), _commit_field.bind(path))
		row.add_child(edit)
		var unit := Widgets.label(str(entry.unit), "SecondaryLabel", false, false)
		unit.custom_minimum_size.x = 44
		row.add_child(unit)
		# A starting value the player has not confirmed is marked until they type their own.
		var badge := _label("Estimated value", "SecondaryLabel")
		badge.name = edit.name + "Estimate"
		badge.visible = false
		holder.add_child(badge)
		edit.text_changed.connect(func(_text: String) -> void: badge.visible = false)
		var error := _label("", "ErrorLabel", false)
		error.name = edit.name + "Error"
		error.visible = false
		holder.add_child(error)
		_field_edits[path] = edit
		_field_errors[path] = error
		_field_badges[path] = badge


## A two-column read-out of compiler estimates. Absent values show a dash.
func _add_readouts(parent: Container, node_name: String, ids: Array) -> void:
	parent.add_child(Widgets.label("Estimated read-out", "SectionLabel", true))
	var grid := GridContainer.new()
	grid.name = node_name
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	parent.add_child(grid)
	for id: String in ids:
		var spec: Array = READOUTS[id]
		grid.add_child(_label(str(spec[0])))
		var value := Widgets.label("—", "", false, false)
		value.name = "Readout" + id.to_pascal_case()
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(value)
		_readouts.append({label = value, spec = spec})


static func _pascal(path: String) -> String:
	return path.replace("/", "_").to_pascal_case()


# --- Navigation and layout ------------------------------------------------------------------

func _show_step(step: String) -> void:
	_current = step
	for id: String in _pages:
		(_pages[id] as Control).visible = id == step
	for id: String in _rail_buttons:
		(_rail_buttons[id] as Button).set_pressed_no_signal(id == step)
	var index := Authoring.STEPS.find(step)
	_step_select.selected = index
	_back_button.visible = index > 0
	_continue_button.visible = index < Authoring.STEPS.size() - 1
	_test_fly_button.visible = index == Authoring.STEPS.size() - 1
	_publish_button.visible = _test_fly_button.visible
	_scroll.scroll_vertical = 0
	if step != "controls_ground" and _parts != null:
		_parts.stop_movement()


func _step_by(offset: int) -> void:
	var index := clampi(Authoring.STEPS.find(_current) + offset, 0, Authoring.STEPS.size() - 1)
	_go_and_focus(Authoring.STEPS[index])


func _go_and_focus(step: String) -> void:
	go_to_step(step)
	focus_default.call_deferred()


func _apply_layout() -> void:
	if _scroll == null or size.x <= 0.0 or size.y <= 0.0:
		return
	_compact = UiTheme.compact_layout or size.x < UiScale.COMPACT_WIDTH or size.y < UiScale.COMPACT_HEIGHT
	_narrow = size.x < NARROW_WIDTH
	_rail_scroll.visible = not _compact
	_compact_bar.visible = _compact
	_toggle_preview.visible = _narrow
	_toggle_preview.text = "Show details" if _show_preview else "Show preview"
	_preview.visible = not _narrow or _show_preview
	_inspector.visible = not _narrow or not _show_preview
	if _narrow:
		_inspector.custom_minimum_size.x = 0.0
		_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		_inspector.custom_minimum_size.x = INSPECTOR_WIDTH_COMPACT if _compact else INSPECTOR_WIDTH
		_inspector.size_flags_horizontal = Control.SIZE_FILL
	_update_preview_active()


func _set_show_preview(show_preview: bool) -> void:
	_show_preview = show_preview
	_apply_layout()


func _update_preview_active() -> void:
	if _preview == null or _file_dialog == null or _confirm == null or _library == null:
		return
	_preview.set_active(_active and is_visible_in_tree() and not _file_dialog.visible and not _confirm.visible
		and not _leave_dialog.visible and not _recovery_dialog.visible and not _library.visible and not _clearview_dialog.visible)
	_apply_kit_power()


func _on_visibility_changed() -> void:
	_update_preview_active()
	_update_animation()


## The colour picker's popup is created on first use only: asking for it earlier would build it.
func _picker_open() -> bool:
	return _picker_created and _paint_picker.get_popup().visible


## True while a dialog, colour picker or option list covers the wizard.
func _modal_open() -> bool:
	if _file_dialog.visible or _confirm.visible or _leave_dialog.visible or _recovery_dialog.visible or _library.visible \
			or _clearview_dialog.visible or _picker_open():
		return true
	for picker: OptionButton in _option_buttons():
		if picker.get_popup().visible:
			return true
	return false


func _default_focus(step: String) -> Control:
	match step:
		"import":
			return _choose_button
		"orient_size":
			return _nose_axis if _doc.source() != null else _orient_missing.get_node("GoToImport") as Control
		"aircraft_layout":
			return _starting_button
		"weight_balance":
			return _propose_button
		"paint_skins":
			return _pages[step].find_child("PaintOriginal", true, false) as Control
		"review_test":
			if not _test_fly_button.disabled:
				return _test_fly_button
			if _issue_box.get_child_count() > 0 and _issue_box.get_child(0) is Button:
				return _issue_box.get_child(0) as Control
			return _pages[step].find_child("StartAirborne", true, false) as Control
	var owned: Array[Dictionary] = Authoring.fields_for(step)
	return _field_edits.get(str(owned[0].path)) as Control if not owned.is_empty() else null


func _focus_control(target: Control) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree() or not target.is_visible_in_tree():
		return
	target.grab_focus()
	if _scroll.is_ancestor_of(target):
		_scroll.ensure_control_visible(target)


func _option_buttons() -> Array[OptionButton]:
	var found: Array[OptionButton] = [_step_select, _nose_axis, _up_axis, _units]
	for id: String in _item_rows:
		found.append(_item_rows[id].kind as OptionButton)
	found.append_array(_parts.pickers())
	return found


# --- Dialogs --------------------------------------------------------------------------------

func _ask(title: String, text: String, confirm_text: String, action: Callable) -> void:
	if _closing or not is_inside_tree():
		return
	_confirm.title = title
	_confirm.ok_button_text = confirm_text
	_confirm_text.text = text
	_confirm_action = action
	_confirm.popup_centered_clamped(Vector2i(720, 520), 0.9)
	_update_preview_active()


func _on_confirmed() -> void:
	var action := _confirm_action
	_confirm_action = Callable()
	if action.is_valid():
		action.call()


func _ask_starting_values() -> void:
	var values: Dictionary = _doc.starting_values()
	var lines := PackedStringArray([tr("These estimated values replace the current ones:"), ""])
	for entry: Dictionary in Authoring.FIELDS:
		if values.has(entry.path):
			lines.append("%s: %s %s" % [tr(str(entry.label)), Authoring.format_number(float(values[entry.path])), str(entry.unit)])
	# Marked as estimates: until the player types a value, the record does not call it theirs.
	_ask(tr("Use starting values?"), "\n".join(lines), tr("Use starting values"), _doc.apply_values.bind(values, true))


# --- Committing edits -----------------------------------------------------------------------

func _commit_edit(edit: LineEdit) -> void:
	if _closing or _rebuilding_items or not is_instance_valid(edit) or edit.is_queued_for_deletion():
		return
	(edit.get_meta("commit") as Callable).call()
	edit.set_meta("origin", edit.text)
	edit.set_meta("typed", false)


func _focused_edit() -> LineEdit:
	if not is_inside_tree():
		return null
	var focused := get_viewport().gui_get_focus_owner() as LineEdit
	return focused if focused != null and focused.has_meta("commit") and is_ancestor_of(focused) else null


func _commit_focused_edit() -> void:
	var focused := _focused_edit()
	if focused != null:
		_commit_edit(focused)


## Escape: back to the text from before this edit. False when there is nothing to undo.
func _restore_edit(edit: LineEdit) -> bool:
	var origin := str(edit.get_meta("origin", ""))
	if edit.text == origin:
		return false
	edit.text = origin
	edit.caret_column = origin.length()
	edit.set_meta("typed", false)
	# Shows an estimate marker again that typing had hidden.
	_schedule_refresh()
	return true


func _on_edit_gui_input(event: InputEvent, edit: LineEdit) -> void:
	# The field's own handling then ends the edit; an Escape with nothing to undo reaches the host.
	if event.is_action_pressed("ui_cancel") and _restore_edit(edit):
		edit.accept_event()


## Writes document text into an edit unless the player is typing in it.
func _show_text(edit: LineEdit, text: String) -> void:
	if edit.has_focus() and bool(edit.get_meta("typed", false)):
		return
	if edit.text != text:
		edit.text = text
	if not edit.has_focus():
		edit.set_meta("origin", text)


func _commit_field(path: String) -> void:
	var edit: LineEdit = _field_edits[path]
	if edit.text != _doc.raw(path):
		_doc.set_raw(path, edit.text)


## Keeps what the player typed while it still names the stored number.
static func _number_text(previous: String, value: float) -> String:
	var typed := Authoring.parse_number(previous)
	return previous if not is_nan(typed) and typed == value else Authoring.format_number(value)


# --- Orient and size ------------------------------------------------------------------------

func _on_axis_selected(index: int, picker: OptionButton, which: String) -> void:
	_doc.set_axis(which, str(picker.get_item_metadata(index)))
	_reapply_wingspan()


func _on_units_selected(index: int) -> void:
	_wingspan_text = ""
	_wingspan_problem = ""
	_doc.set_units(str(_units.get_item_metadata(index)))


## A scale derived from the wingspan depends on the axes: derive it again, or leave it unresolved.
func _reapply_wingspan() -> void:
	var known := Authoring.parse_number(_wingspan_text)
	if is_nan(known) or not _doc.units().is_empty():
		return
	if _doc.set_scale_from_wingspan(known):
		_wingspan_problem = ""
	else:
		_doc.set_units("")


func _commit_wingspan() -> void:
	var text := _wingspan_edit.text
	if text == _wingspan_text:
		return
	var from_wingspan := _doc.units().is_empty() and float(_doc.placement().unit_scale) > 0.0
	_wingspan_text = text
	_wingspan_problem = ""
	if text.strip_edges().is_empty():
		if from_wingspan:
			_doc.set_units("")
	else:
		var known := Authoring.parse_number(text)
		if is_nan(known):
			_wingspan_problem = NOT_A_NUMBER
		elif not _doc.set_scale_from_wingspan(known):
			_wingspan_problem = "Choose the nose and up axes first, then enter a wingspan above zero."
	_schedule_refresh()


func _commit_datum() -> void:
	var texts: Array[String] = []
	for edit: LineEdit in _datum_edits:
		texts.append(edit.text)
	if texts == _datum_texts:
		return
	_datum_texts = texts
	var point: Array = []
	for axis: int in 3:
		_datum_invalid[axis] = false
		if texts[axis].strip_edges().is_empty():
			continue
		var component := Authoring.parse_number(texts[axis])
		if is_nan(component):
			_datum_invalid[axis] = true
		else:
			point.append(component)
	if point.size() == 3:
		_doc.set_datum(point)
	elif not (_doc.placement().datum as Array).is_empty():
		# The three boxes no longer name a point: the datum is unresolved again.
		_doc.set_datum([])
	_schedule_refresh()


func _on_pick_toggled(pressed: bool) -> void:
	_preview.set_pick_mode(pressed)
	_pick_hint.visible = pressed
	if _narrow:
		_set_show_preview(pressed)


func _on_point_picked(source_point: Vector3) -> void:
	if not _pick_button.button_pressed or _doc.source() == null:
		return
	_pick_button.button_pressed = false
	_doc.set_datum([float(source_point.x), float(source_point.y), float(source_point.z)])


func _reset_orient_inputs() -> void:
	_wingspan_text = ""
	_wingspan_problem = ""
	_datum_texts = ["", "", ""]
	_datum_invalid = [false, false, false]
	for edit: LineEdit in _datum_edits:
		edit.set_meta("typed", false)
	_wingspan_edit.set_meta("typed", false)
	if _pick_button.button_pressed:
		_pick_button.button_pressed = false


# --- Inventory ------------------------------------------------------------------------------

func _on_propose_pressed() -> void:
	var before: Array = _doc.inventory()
	_doc.propose_inventory()
	var after: Array = _doc.inventory()
	var has_estimate := false
	for item: Dictionary in after:
		has_estimate = has_estimate or str(item.get("kind", "")) == "estimated"
	_set_inventory_note("" if has_estimate or after != before
		else tr("Nothing can be proposed yet. Enter the wing, tail and fuselage dimensions in Aircraft layout first."))


func _on_add_item_pressed() -> void:
	var id: String = _doc.add_item(tr("New item"))
	if id.is_empty():
		_set_inventory_note(tr("The inventory is full (%s items).") % Limits.INVENTORY_ITEMS)
		return
	_set_inventory_note("")
	_refresh()
	if _item_rows.has(id):
		_focus_control(_item_rows[id].name as Control)


func _set_inventory_note(text: String) -> void:
	_inventory_note.text = text
	_inventory_note.visible = not text.is_empty()


func _item(id: String) -> Dictionary:
	for item: Dictionary in _doc.inventory():
		if str(item.id) == id:
			return item
	return {}


static func _item_value(item: Dictionary, key: String) -> float:
	match key:
		"mass": return float(item.get("mass", 0.0))
		"x": return float(item.position[0])
		"y": return float(item.position[1])
	return float(item.position[2])


func _commit_item_number(id: String, key: String) -> void:
	if not _item_rows.has(id):
		return
	var edit: LineEdit = _item_rows[id][key]
	var slot := id + "/" + key
	if edit.text == str(_item_texts.get(slot, "")) and not _doc.is_item_invalid(id, key):
		return
	_item_texts[slot] = edit.text
	# Text that is not a number is kept by the document (dirty, saved, backed up and reopened);
	# the stored number is unchanged and the document's change signal refreshes the row.
	if not _doc.set_item_raw(id, key, edit.text):
		_schedule_refresh()


func _commit_item_name(id: String) -> void:
	if not _item_rows.has(id):
		return
	var edit: LineEdit = _item_rows[id].name
	if edit.text != str(_item(id).get("name", "")):
		_doc.set_item_name(id, edit.text)


func _remove_item(id: String) -> void:
	_doc.remove_item(id)
	_focus_control.call_deferred(_add_item_button)


func _rebuild_inventory(items: Array) -> void:
	_rebuilding_items = true
	for child: Node in _inventory_box.get_children():
		_inventory_box.remove_child(child)
		child.queue_free()
	_item_rows.clear()
	var live := {}
	for item: Dictionary in items:
		var id := str(item.id)
		for number: Array in ITEM_NUMBERS:
			live[id + "/" + str(number[0])] = true
		_add_item_row(id)
	for slot: String in _item_texts.keys():
		if not live.has(slot):
			_item_texts.erase(slot)
	if items.is_empty():
		_inventory_box.add_child(_label("No items yet. Propose the airframe items or add your own."))
	_rebuilding_items = false


func _add_item_row(id: String) -> void:
	var suffix := id.to_pascal_case()
	var holder := VBoxContainer.new()
	holder.name = "Item" + suffix
	holder.add_theme_constant_override("separation", 6)
	_inventory_box.add_child(holder)
	var top := _row(holder, "Title")
	top.add_theme_constant_override("separation", 8)
	var name_edit := _number_edit("ItemName" + suffix, _commit_item_name.bind(id))
	name_edit.placeholder_text = "Item name"
	name_edit.accessibility_name = tr("Item name")
	name_edit.max_length = Limits.NAME_CHARACTERS
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_edit)
	var remove := _button("Remove", "", "ItemRemove" + suffix)
	remove.pressed.connect(_remove_item.bind(id))
	top.add_child(remove)
	var row := {holder = holder, name = name_edit}
	# Evidence and mass on one line, the position on the next: each wraps on a narrow inspector.
	var evidence := _flow(holder, "Evidence")
	var kind := OptionButton.new()
	kind.name = "ItemKind" + suffix
	kind.accessibility_name = tr("Evidence")
	for choice: Array in KIND_CHOICES:
		kind.add_item(str(choice[1]))
		kind.set_item_metadata(kind.item_count - 1, str(choice[0]))
	kind.item_selected.connect(func(index: int) -> void: _doc.set_item_kind(id, str(kind.get_item_metadata(index))))
	Widgets.fit_option_popup(kind)
	evidence.add_child(kind)
	row["kind"] = kind
	var position_row := _flow(holder, "Position")
	for number: Array in ITEM_NUMBERS:
		var key := str(number[0])
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		(evidence if key == "mass" else position_row).add_child(cell)
		cell.add_child(Widgets.label(str(number[1]), "SectionLabel"))
		var edit := _number_edit("Item%s%s" % [key.capitalize(), suffix], _commit_item_number.bind(id, key))
		edit.custom_minimum_size.x = 92
		cell.add_child(edit)
		cell.add_child(Widgets.label(str(number[2]), "SectionLabel", false, false))
		row[key] = edit
	var error := _label(ENTER_A_NUMBER, "ErrorLabel")
	error.name = "ItemError" + suffix
	error.visible = false
	holder.add_child(error)
	row["error"] = error
	holder.add_child(HSeparator.new())
	_item_rows[id] = row


func _flow(parent: Container, node_name: String) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.name = node_name
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 6)
	parent.add_child(flow)
	return flow


# --- Test flight ----------------------------------------------------------------------------

func _on_test_fly_pressed() -> void:
	if _import_state in ["inspecting", "choosing"]:
		set_note(tr(WAIT_FOR_IMPORT))
		return
	_commit_focused_edit()
	_issues = _collect_issues()
	if not _issues.is_empty() or _import_state == "inspecting" or _opening:
		_refresh()
		return
	var compiled: Dictionary = _doc.compile()
	if not compiled.get("ok", false) or not compiled.get("value") is Object:
		set_note(_diagnostics_text(compiled.get("diagnostics", [])))
		return
	set_note("")
	var source: InspectedSource = _doc.source()
	var shown_name: String = _doc.name
	if shown_name.is_empty():
		shown_name = source.file_name().get_basename()
	test_fly_requested.emit({creator_candidate = compiled.value, creator_source = source,
		creator_placement = _doc.placement(), creator_name = shown_name, start_choice = _start_choice,
		creator_bindings = _doc.bindings(), creator_appearance = _doc.appearance()})


# --- Diagnostics ----------------------------------------------------------------------------

## Translates one diagnostic and fills its placeholders. Field labels and sentences among the
## arguments are translated (a file name has no catalog entry and stays as it is); numbers are
## shortened for reading.
func _diagnostic_text(entry: Dictionary) -> String:
	var message := tr(str(entry.get("message", "")))
	var arguments: Array = []
	var item_subject := str(entry.get("field", "")).begins_with(Authoring.ITEM_FIELD_PREFIX)
	for argument: Variant in entry.get("arguments", []):
		if typeof(argument) == TYPE_FLOAT:
			arguments.append(String.num(argument, 3))
		elif item_subject and typeof(argument) == TYPE_STRING and (argument as String).contains(" · "):
			# "<item name> · <caption>": the caption is a catalog entry, the item's name is the player's.
			var subject := (argument as String).rsplit(" · ", true, 1)
			arguments.append("%s · %s" % [subject[0], tr(subject[1])])
		elif typeof(argument) == TYPE_STRING and (_known_labels.has(argument) or (argument as String).contains(" ")):
			arguments.append(tr(argument))
		else:
			arguments.append(str(argument))
	if not arguments.is_empty() and message.count("%s") == arguments.size():
		message = message % arguments
	return message


func _diagnostics_text(diagnostics: Array) -> String:
	var lines := PackedStringArray()
	for entry: Variant in diagnostics:
		if entry is Dictionary:
			lines.append(_diagnostic_text(entry))
	return "\n".join(lines)


## Invalid text held by the screen (wingspan, datum): it blocks a test flight like an
## invalid typed field of the document.
func _local_issues() -> Array:
	var found: Array = []
	if not _wingspan_problem.is_empty():
		found.append(R.diagnostic(R.FIELD_INVALID, _wingspan_problem, "local/wingspan", "orient_size", ["Known wingspan (m)"]))
	for axis: int in 3:
		if _datum_invalid[axis]:
			found.append(R.diagnostic(R.FIELD_INVALID, NOT_A_NUMBER, "local/datum/%d" % axis, "orient_size", [DATUM_NAMES[axis]]))
	# Rejected inventory text belongs to the document; its issues() names those fields.
	for entry: Variant in _presentation_check().get("diagnostics", []):
		if entry is Dictionary and str((entry as Dictionary).get("severity", R.SEVERITY_ERROR)) == R.SEVERITY_ERROR:
			found.append(entry)
	return found


## Moving parts and paint checked by the visual builder: the presentation the trial would refuse.
## Cached per source, bindings and appearance. Returns {ok, diagnostics, note}; `note` is the
## builder's advice while parts are bound.
func _presentation_check() -> Dictionary:
	var source: InspectedSource = _doc.source()
	var bound: Dictionary = _doc.bindings()
	var look: Dictionary = _doc.appearance()
	var key := "%d|%s|%s" % [source.get_instance_id() if source != null else 0, str(bound), str(look)]
	if key == _binding_key:
		return _binding_check
	_binding_key = key
	var problems: Array = []
	var note := ""
	if source != null and not bound.is_empty():
		var checked: Dictionary = VisualBuilder.validate_bindings(source, bound)
		for entry: Variant in checked.diagnostics:
			if not entry is Dictionary:
				continue
			if str((entry as Dictionary).get("severity", R.SEVERITY_ERROR)) == R.SEVERITY_ERROR:
				problems.append(entry)
			elif note.is_empty():
				note = str((entry as Dictionary).get("message", ""))
	var painted: Dictionary = VisualBuilder.validate_appearance(look)
	if not painted.ok:
		problems.append_array(painted.diagnostics)
	_binding_check = {ok = problems.is_empty(), diagnostics = problems, note = note}
	return _binding_check


func _collect_issues() -> Array:
	var found: Array = _local_issues()
	found.append_array(_doc.issues())
	return found


## The step an issue belongs to, or "" when it names none.
func _issue_step(entry: Dictionary) -> String:
	var step := str(entry.get("step", ""))
	if Authoring.STEPS.has(step):
		return step
	var path := str(entry.get("field", ""))
	if path.begins_with("inventory"):
		return "weight_balance"
	for candidate: Dictionary in Authoring.FIELDS:
		if str(candidate.path) == path or str(candidate.path).begins_with(path + "/"):
			return str(candidate.step)
	return ""


## The control created for a field path, or null: the caller then falls back to the step.
func _focus_target(path: String) -> Control:
	if _field_edits.has(path):
		return _field_edits[path]
	if path == "bindings" or path.begins_with("bindings/"):
		return _parts.focus_target(path)
	if path.begins_with("appearance"):
		return _paint_cards.solid
	match path:
		"source_installation": return _installation.focus_target()
		"source": return _choose_button
		"placement/nose_axis": return _nose_axis
		"placement/up_axis": return _up_axis
		"placement/unit_scale": return _units
		"placement/datum": return _datum_edits[0]
		"local/wingspan": return _wingspan_edit
		"inventory": return _propose_button
	if path.begins_with(Authoring.ITEM_FIELD_PREFIX):
		var slot := path.trim_prefix(Authoring.ITEM_FIELD_PREFIX).rsplit("/", true, 1)
		if slot.size() == 2 and _item_rows.has(slot[0]):
			return _item_rows[slot[0]].get(slot[1]) as Control
	var parts := path.split("/")
	if path.begins_with("local/datum/"):
		return _datum_edits[clampi(int(parts[2]), 0, 2)]
	if parts[0] == "inventory" and parts.size() >= 2 and parts[1].is_valid_int():
		var items: Array = _doc.inventory()
		var index := int(parts[1])
		if index >= 0 and index < items.size() and _item_rows.has(str(items[index].id)):
			var row: Dictionary = _item_rows[str(items[index].id)]
			var key := "name"
			if parts.size() >= 3:
				key = str({"mass": "mass", "position": "x", "kind": "kind"}.get(parts[2], "name"))
			return row[key] as Control
	for candidate: Dictionary in Authoring.FIELDS:
		if str(candidate.path).begins_with(path + "/"):
			return _field_edits[str(candidate.path)]
	return null


## What an issue is about, for messages such as "This value is required." that do not say.
func _issue_subject(entry: Dictionary) -> String:
	var path := str(entry.get("field", ""))
	if not (entry.get("arguments", []) as Array).is_empty() and str(entry.get("message", "")).begins_with("\"%s\""):
		return ""
	var known: Dictionary = Authoring.field(path)
	if not known.is_empty():
		return tr(str(known.label))
	if GROUP_LABELS.has(path):
		return tr(str(GROUP_LABELS[path]))
	var parts := path.split("/")
	if parts[0] == "inventory" and parts.size() >= 2 and parts[1].is_valid_int():
		var items: Array = _doc.inventory()
		var index := int(parts[1])
		if index >= 0 and index < items.size():
			return str(items[index].get("name", items[index].id))
	return ""


func _issue_text(entry: Dictionary) -> String:
	var text := _diagnostic_text(entry)
	var subject := _issue_subject(entry)
	if not subject.is_empty():
		text = "%s: %s" % [subject, text]
	var step := _issue_step(entry)
	if not step.is_empty():
		text = "%s · %s" % [tr(str(Authoring.STEP_TITLES[step])), text]
	return text


func _go_to_issue(entry: Dictionary) -> void:
	var step := _issue_step(entry)
	if step.is_empty():
		return
	go_to_step(step)
	if _narrow and _show_preview:
		_set_show_preview(false)
	var target := _focus_target(str(entry.get("field", "")))
	if not is_instance_valid(target) or not target.is_visible_in_tree():
		target = _default_focus(step)
	_focus_control.call_deferred(target)


# --- Refresh --------------------------------------------------------------------------------

func _schedule_refresh() -> void:
	if _refresh_queued or _closing:
		return
	_refresh_queued = true
	_refresh.call_deferred()


## Shows the document's state. Never moves focus and never rewrites text being typed.
func _refresh() -> void:
	_refresh_queued = false
	if _closing or _scroll == null:
		return
	var source: InspectedSource = _doc.source()
	if source != _shown_source:
		_shown_source = source
		_shown_helicopter = HeliDonor.is_helicopter(source)
		_reset_orient_inputs()
	var pending := _doc.needs_source_installation()
	var busy := _opening or _import_state in ["inspecting","choosing"]
	_installation.show_state(source.get_instance_id() if source != null else 0,_doc.revision,
		_doc.source_installation_proposal(),not pending,busy,_shown_helicopter,Authoring.Installation.provider(source))
	for card: Button in _configuration_cards:
		if card.name == "PowerElectric":
			card.set_meta("detail", _power_label())
		card.disabled = pending
		card.set_pressed_no_signal(not pending)
		card.set_meta("reason",PACKAGE_PROPOSAL if pending else "")
		_update_card_text(card)
	for notice: Label in _configuration_notes:
		notice.visible = pending
	if (_doc.placement().datum as Array).size() == 3:
		# A complete datum, typed or picked, supersedes text that was not a number.
		_datum_invalid = [false, false, false]
	_issues = _collect_issues()
	_summary = _doc.summary()
	_refresh_steps()
	_sync_preview()
	_sync_markers()
	match _current:
		"import": _refresh_import()
		"orient_size": _refresh_orient()
		"aircraft_layout":
			_layout_model_note.visible = _preview_placed
			_refresh_fields(_current)
		"weight_balance":
			_refresh_inventory()
			_refresh_fields(_current)
		"controls_ground":
			_refresh_fields(_current)
			_refresh_parts()
		"paint_skins": _refresh_paint()
		"review_test": _refresh_review()
		_: _refresh_fields(_current)
	_refresh_readouts()
	_refresh_footer()
	_refresh_save_state()


func _refresh_steps() -> void:
	for index: int in Authoring.STEPS.size():
		var step: String = Authoring.STEPS[index]
		var title := tr(str(Authoring.STEP_TITLES[step]))
		_statuses[step] = _doc.step_status(step)
		var status := tr(str(_statuses[step]))
		(_rail_buttons[step] as Button).text = "%d. %s\n%s" % [index + 1, title, status]
		_step_select.set_item_text(index, "%d. %s — %s" % [index + 1, title, status])
		if step == _current:
			_heading.text = title
			_status_label.text = tr("Status: %s") % status


func _refresh_footer() -> void:
	var reason := ""
	if _import_state in ["inspecting", "choosing"]:
		reason = tr("Inspecting model…")
	elif _opening:
		reason = tr("Opening…")
	elif not _issues.is_empty():
		reason = tr("Test fly is available once the issues listed above are resolved.")
	_test_fly_button.disabled = not reason.is_empty()
	_test_fly_button.tooltip_text = reason
	_reason_label.text = reason
	_reason_label.visible = _test_fly_button.visible and not reason.is_empty()
	# Publishing needs what a test flight needs, a compiled aircraft, and a library that can be written.
	var publish_reason := reason if not reason.is_empty() else ("" if _can_save() else _store_reason)
	if publish_reason.is_empty() and _doc.source_installation_proposal().size() > 0:
		publish_reason = tr(Authoring.Installation.publish_unavailable(_doc.source()))
	if publish_reason.is_empty():
		var compiled: Dictionary = _doc.compile()
		if not compiled.get("ok", false):
			publish_reason = _diagnostics_text(compiled.get("diagnostics", []))
	_publish_button.disabled = not publish_reason.is_empty()
	_publish_button.tooltip_text = publish_reason


## "All changes saved", "Unsaved changes" or "View only", and whether the saving controls work.
func _refresh_save_state() -> void:
	if _save_state == null:
		return
	var writable := _can_save()
	_save_state.text = STATE_VIEW_ONLY if not writable else (STATE_UNSAVED if has_unsaved_changes() else STATE_SAVED)
	_save_state.tooltip_text = "" if writable else _store_reason
	_save_button.disabled = not writable or _opening or _import_state in ["inspecting", "choosing"]
	_save_button.tooltip_text = "Ctrl+S" if writable else _store_reason
	var open_reason := ""
	if _store == null:
		open_reason = _store_reason
	elif _import_state in ["inspecting", "choosing"] or _opening:
		open_reason = tr(WAIT_FOR_IMPORT) if _import_state in ["inspecting", "choosing"] else tr("Opening…")
	_open_button.disabled = not open_reason.is_empty()
	_open_button.tooltip_text = open_reason
	_choose_button.disabled = _opening or _import_state in ["inspecting", "choosing"]


func _refresh_fields(step: String) -> void:
	# Inline messages for values that are set: an empty field is listed in Review, not painted red.
	var messages := {}
	for entry: Variant in _issues:
		if not entry is Dictionary or str((entry as Dictionary).get("code", "")) == R.FIELD_INVALID \
				and str((entry as Dictionary).get("message", "")) == NOT_A_NUMBER:
			continue
		var target := _focus_target(str((entry as Dictionary).get("field", "")))
		if target != null and not messages.has(target):
			messages[target] = _diagnostic_text(entry)
	for entry: Dictionary in Authoring.fields_for(step):
		var path := str(entry.path)
		var edit: LineEdit = _field_edits[path]
		var error: Label = _field_errors[path]
		_show_text(edit, _doc.raw(path))
		(_field_badges[path] as Label).visible = _doc.is_estimated(path) \
			and not (edit.has_focus() and bool(edit.get_meta("typed", false)))
		if _doc.is_invalid(path):
			error.text = tr(ENTER_A_NUMBER)
			error.visible = true
		elif _doc.value(path) != null and messages.has(edit):
			error.text = str(messages[edit])
			error.visible = true
		else:
			error.visible = false


func _refresh_import() -> void:
	var source: InspectedSource = _doc.source()
	_choose_button.text = "Replace model…" if source != null else "Choose model…"
	_cancel_import_button.visible = _import_state in ["inspecting", "choosing"]
	match _import_state:
		"inspecting":
			_import_status.text = "%s\n%s" % [tr("Inspecting model…"), _import_file_name]
		"choosing":
			_import_status.text = tr("Choose an aircraft from the ClearView ZIP")
		"failed":
			_import_status.text = "%s\n%s" % [tr("The model could not be imported"), _import_file_name]
			if source != null:
				_import_status.text += "\n" + tr("The current model is unchanged.")
		_:
			_import_status.text = tr("Model imported") if source != null else tr(NO_MODEL)
	_fill_lines(_import_errors, _import_diagnostics if _import_state == "failed" else [], "ErrorLabel", false)
	_fill_lines(_import_notes, (source.notes() + _clearview_notes) if source != null else [], "SecondaryLabel", true)
	_source_report.show_context(_doc.review_source_observations())
	if source == null:
		_import_details.text = ""
		_import_details.visible = false
		return
	var low: PackedFloat64Array = source.bounds_min()
	var high: PackedFloat64Array = source.bounds_max()
	var format := str(FORMAT_NAMES.get(source.format(), source.format()))
	_import_details.visible = true
	_import_details.text = "\n".join(PackedStringArray([
		tr("File: %s") % source.file_name(),
		tr("Format: %s") % tr(format),
		tr("Triangles: %s") % source.triangle_count(),
		tr("Size in model units: %s × %s × %s") % [_plain(high[0] - low[0]), _plain(high[1] - low[1]), _plain(high[2] - low[2])],
		tr("File size: %s") % String.humanize_size(source.byte_length()),
	]))


## One wrapped line per diagnostic. Admission notes carry their severity as a word.
func _fill_lines(box: VBoxContainer, diagnostics: Array, variation: String, with_severity: bool) -> void:
	var lines := PackedStringArray()
	for entry: Variant in diagnostics:
		if not entry is Dictionary:
			continue
		var text := _diagnostic_text(entry)
		if with_severity:
			var warning: bool = str((entry as Dictionary).get("severity", "")) == R.SEVERITY_WARNING
			text = (tr("Warning: %s") if warning else tr("Note: %s")) % text
		lines.append(text)
	var signature := "\n".join(lines)
	if str(box.get_meta("shown", "")) == signature and box.get_child_count() == lines.size():
		return
	box.set_meta("shown", signature)
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for line: String in lines:
		box.add_child(_label(line, variation, false))


static func _plain(value: float) -> String:
	return String.num(value, 3)


func _refresh_orient() -> void:
	var source: InspectedSource = _doc.source()
	_orient_missing.visible = source == null
	_orient_controls.visible = source != null
	if source == null:
		return
	var placement: Dictionary = _doc.placement()
	_unplaced_hint.visible = not _preview_placed
	_select_metadata(_nose_axis, str(placement.nose_axis))
	_select_metadata(_up_axis, str(placement.up_axis))
	_select_metadata(_units, _doc.units())
	_show_text(_wingspan_edit, _wingspan_text)
	_wingspan_error_label.visible = not _wingspan_problem.is_empty()
	if not _wingspan_problem.is_empty():
		_wingspan_error_label.text = tr(ENTER_A_NUMBER) if _wingspan_problem == NOT_A_NUMBER else tr(_wingspan_problem)
	var scale := float(placement.unit_scale)
	_scale_readout.visible = scale > 0.0
	_scale_readout.text = tr("Scale: 1 model unit = %s m") % String.num(scale, 6)

	var datum: Array = placement.datum
	var any_invalid := false
	for axis: int in 3:
		if datum.size() == 3:
			_datum_texts[axis] = _number_text(_datum_texts[axis], float(datum[axis]))
		_show_text(_datum_edits[axis], _datum_texts[axis])
		any_invalid = any_invalid or _datum_invalid[axis]
	_datum_error.visible = any_invalid

	var bounds: Dictionary = _doc.placed_bounds()
	_real_size.text = _real_size_text(bounds) if not bounds.is_empty() \
		else tr("Choose the axes, the units and the datum to see the real size.")
	var resolved: Dictionary = _doc.placement_result()
	_orient_todo.visible = not resolved.ok
	_orient_todo.text = "" if resolved.ok else _diagnostics_text(resolved.diagnostics)


func _real_size_text(bounds: Dictionary) -> String:
	return tr("Span %s m · Length %s m · Height %s m") % [
		"%.2f" % (float(bounds.max[1]) - float(bounds.min[1])),
		"%.2f" % (float(bounds.max[0]) - float(bounds.min[0])),
		"%.2f" % (float(bounds.max[2]) - float(bounds.min[2]))]


func _select_metadata(picker: OptionButton, value: String) -> void:
	for index: int in picker.item_count:
		if str(picker.get_item_metadata(index)) == value:
			if picker.selected != index:
				picker.selected = index
			return
	picker.selected = 0


func _refresh_inventory() -> void:
	var items: Array = _doc.inventory()
	var ids := PackedStringArray()
	for item: Dictionary in items:
		ids.append(str(item.id))
	var signature := ",".join(ids)
	if signature != _inventory_signature:
		_inventory_signature = signature
		_rebuild_inventory(items)
	for item: Dictionary in items:
		var id := str(item.id)
		var row: Dictionary = _item_rows[id]
		_show_text(row.name as LineEdit, str(item.get("name", "")))
		_select_metadata(row.kind as OptionButton, str(item.get("kind", "manual")))
		var flagged := false
		for number: Array in ITEM_NUMBERS:
			var key := str(number[0])
			var slot := id + "/" + key
			if _doc.is_item_invalid(id, key):
				flagged = true
				_item_texts[slot] = _doc.item_invalid_text(id, key)
			else:
				_item_texts[slot] = _number_text(str(_item_texts.get(slot, "")), _item_value(item, key))
			_show_text(row[key] as LineEdit, str(_item_texts[slot]))
		(row.error as Label).visible = flagged


func _refresh_readouts() -> void:
	for readout: Dictionary in _readouts:
		var label: Label = readout.label
		if label.is_visible_in_tree() or not is_inside_tree():
			label.text = _readout_text({} if _doc.needs_source_installation() else _summary, readout.spec)


## The one-click ClearView setup, confirmed first: it states what is estimated and what is kept.
func _ask_clearview_setup(revision: int) -> void:
	if _opening or _import_state in ["inspecting","choosing"]:
		return
	var phoenix: bool = Authoring.Installation.provider(_doc.source()) == "phoenix"
	var setup: Dictionary = PhoenixSetup.propose(_doc.source(), Authoring.span_domain()) if phoenix \
		else ClearViewSetup.propose(_doc.source(), Authoring.span_domain())
	if phoenix and not setup.ok:
		# The ClearView donors read the ClearView frame and geometry; a Phoenix model keeps its own route.
		set_note(_diagnostics_text(setup.diagnostics))
		_refresh()
		return
	if not setup.ok and str(setup.diagnostics[0].message) == ClearViewSetup.ELEVONS:
		# An elevon flying wing has a donor instead: the stock X8 physics with this model's look.
		var donor: Dictionary = FixedWingDonor.propose(_doc.source())
		if donor.ok:
			var donor_lines := PackedStringArray([tr(donor.value.message) % String.num(float(donor.value.flown_span_m), 1),
				tr(FixedWingDonor.SCALE_NOTE) % [String.num(float(donor.value.source_span_m), 2),
				String.num(100.0 * float(donor.value.flown_span_m) / float(donor.value.source_span_m), 0)]])
			_ask(tr(FixedWingDonor.CONFIRM_TITLE), "\n\n".join(donor_lines), tr(FixedWingDonor.CONFIRM_BUTTON),
				_fly_donor.bind(_doc.source(), donor.value))
			return
	if not setup.ok:
		set_note(_diagnostics_text(setup.diagnostics))
		_refresh()
		_offer_trainer(_diagnostics_text(setup.diagnostics))
		return
	# Consequential differences first: a changed size or an assumed propeller.
	var lines := PackedStringArray()
	var domain: Array = setup.value.get("span_range", [])
	if bool(setup.value.get("scaled", false)) and domain.size() == 2:
		lines.append(tr(ClearViewSetup.SCALED) % [String.num(float(setup.value.source_span_m), 2), String.num(float(domain[0]), 1),
			String.num(float(domain[1]), 1), String.num(float(setup.value.flown_span_m), 2),
			String.num(100.0 * float(setup.value.flown_span_m) / float(setup.value.source_span_m), 0)])
	if not bool(setup.value.get("propeller_found", true)):
		lines.append(tr(ClearViewSetup.NO_PROPELLER))
	# The size class applies only while the estimated configuration is still to be declared.
	if int(setup.value.get("range_index", -1)) == 0 and _doc.needs_source_installation():
		lines.append(tr(ClearViewSetup.PARK_FLYER))
	if bool(setup.value.get("biplane", false)):
		lines.append(tr(ClearViewSetup.BIPLANE))
	if bool(setup.value.get("throws_fitted", false)):
		lines.append(tr(PhoenixSetup.THROWS_FITTED))
	if bool(setup.value.get("planform_fitted", false)):
		lines.append(tr(PhoenixSetup.PLANFORM_FITTED) % [String.num(float(setup.value.source_taper), 2),
			String.num(float(setup.value.source_aspect), 1)])
	lines.append_array([tr(PhoenixSetup.CONFIRM_FRAME if phoenix else ClearViewSetup.CONFIRM_FRAME),
		tr(ClearViewSetup.CONFIRM_ESTIMATES), tr(Authoring.Installation.estimated_flight(_doc.source()))])
	_ask(tr("Set up this model for flight?"), "\n\n".join(lines), tr("Set up for flight"),
		_apply_clearview_setup.bind(setup.value, revision))


## A ClearView helicopter flies on the X-Cell .60 donor physics, confirmed first: only its appearance is used.
func _ask_helicopter_flight(revision: int) -> void:
	if _opening or _import_state in ["inspecting","choosing"] or revision != _doc.revision:
		return
	var source: InspectedSource = _doc.source()
	if not HeliDonor.is_helicopter(source):
		return
	_ask(tr(HeliDonor.CONFIRM_TITLE), tr(HeliDonor.CONFIRM) + "\n\n" + tr(HeliDonor.CONFIRM_PLACEMENT), tr(HeliDonor.ACCEPT),
		_fly_helicopter.bind(source))


## The donor flight request: no compiled aircraft, only the admitted appearance and its shown name.
func _fly_helicopter(source: InspectedSource) -> void:
	if source != _doc.source() or _closing:
		return
	var shown_name: String = _doc.name if not _doc.name.is_empty() else source.file_name().get_basename()
	set_note("")
	test_fly_requested.emit({creator_helicopter = {source = source, name = shown_name},
		start_choice = "airborne" if _start_choice == "airborne" else "ground"})


func _power_label() -> String:
	var id := str(_doc.definition().get("power_package", ""))
	if id.begins_with("phoenix-v1|"):
		return PHOENIX_POWER
	return str(POWER_LABELS.get(id, ELECTRIC_PACKAGE))


func _fly_donor(source: InspectedSource, donor: Dictionary) -> void:
	# Donors read the ClearView frame and geometry: no other provider may reach them.
	if source != _doc.source() or _closing or Authoring.Installation.provider(source) != "clearview":
		return
	var shown_name: String = _doc.name if not _doc.name.is_empty() else source.file_name().get_basename()
	set_note("")
	var hand: bool = _start_choice == "hand_launch" and donor.donor_id == FixedWingDonor.FLYING_WING_DONOR
	test_fly_requested.emit({creator_donor = {source = source, name = shown_name, donor_id = donor.donor_id,
		placement = (donor.placement as Dictionary).duplicate(true), appearance = _doc.appearance()},
		start_choice = "hand_launch" if hand else "airborne"})


## Last resort when the estimated configuration cannot fly this model: offer the stock trainer physics
## with the model's appearance, stating why. Nothing in the draft changes.
func _offer_trainer(reason: String) -> void:
	var source: InspectedSource = _doc.source()
	if source == null or HeliDonor.is_helicopter(source) or Authoring.Installation.provider(source) != "clearview":
		return
	var donor: Dictionary = FixedWingDonor.propose(source, true)
	if donor.ok and str(donor.value.donor_id) == FixedWingDonor.AIRSHIP_DONOR:
		_ask(tr(FixedWingDonor.AIRSHIP_TITLE), tr(FixedWingDonor.AIRSHIP) % reason, tr(FixedWingDonor.AIRSHIP_BUTTON),
			_fly_airship.bind(source))
		return
	if not donor.ok or str(donor.value.donor_id) != FixedWingDonor.TRAINER_DONOR:
		return
	var text: String = tr(FixedWingDonor.TRAINER) % [reason, String.num(float(donor.value.flown_span_m), 2)]
	text += "\n\n" + tr(FixedWingDonor.SCALE_NOTE) % [String.num(float(donor.value.source_span_m), 2),
		String.num(100.0 * float(donor.value.flown_span_m) / float(donor.value.source_span_m), 0)]
	_ask(tr(FixedWingDonor.TRAINER_TITLE), text, tr(FixedWingDonor.TRAINER_BUTTON), _fly_donor.bind(source, donor.value))


## The blimp donor request: the stock RC blimp physics with this model's appearance, from the blimp's start.
func _fly_airship(source: InspectedSource) -> void:
	if source != _doc.source() or _closing or Authoring.Installation.provider(source) != "clearview":
		return
	var shown_name: String = _doc.name if not _doc.name.is_empty() else source.file_name().get_basename()
	set_note("")
	test_fly_requested.emit({creator_airship = {source = source, name = shown_name}, start_choice = "airborne"})


func _apply_clearview_setup(setup: Dictionary, revision: int) -> void:
	var applied: Dictionary = _doc.apply_clearview_setup(setup, revision)
	if applied.ok:
		_clearview_notes = _clearview_notes.filter(func(note: Variant) -> bool:
			return not (note is Dictionary and str(note.get("message", "")) in [Authoring.PHOENIX_DERIVATION_RESET, Authoring.PHOENIX_RESIZED]))
	if not applied.ok:
		set_note(_diagnostics_text(applied.diagnostics))
	elif bool(applied.value.get("scaled", false)):
		set_note(tr(ClearViewSetup.DONE) + " " + tr(ClearViewSetup.SCALED_DONE) % String.num(float(applied.value.flown_span_m), 2))
	else:
		set_note(tr(ClearViewSetup.DONE))
	_refresh()
	# The estimate is complete but the compiler refuses it (a body too long, a balance out of range):
	# the reason stays in the note, and the trainer physics are offered so the model still flies.
	var compiled: Dictionary = _doc.compile() if applied.ok else applied
	if not compiled.ok and Authoring.Installation.provider(_doc.source()) == "clearview":
		_offer_trainer.call_deferred(_diagnostics_text(compiled.diagnostics))


func _choose_source_installation(proposal: Dictionary,revision: int) -> void:
	if _opening or _import_state in ["inspecting","choosing"]:
		return
	var selected := _doc.choose_source_installation(proposal,revision,true)
	if not selected.ok:
		set_note(_diagnostics_text(selected.diagnostics))
	_refresh()


static func _readout_text(summary: Dictionary, spec: Array) -> String:
	var value: Variant = summary.get(str(spec[1]))
	var decimals: int = spec[3]
	var factor: float = spec[4]
	var parts := PackedStringArray()
	if value is Array or value is PackedFloat64Array:
		for component: Variant in value:
			parts.append(("%." + str(decimals) + "f") % (float(component) * factor))
	elif typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		parts.append(("%." + str(decimals) + "f") % (float(value) * factor))
	if parts.is_empty():
		return "—"
	return ("%s %s" % [", ".join(parts), str(spec[2])]).strip_edges()


## AC-21: an aircraft with landing gear rolls from the runway and is never thrown; one without gear is
## hand launched and cannot take off. A selection that becomes unavailable falls back to Airborne.
func _refresh_start_cards() -> void:
	var geared := not _doc.landing_gear().is_empty()
	var airborne := _pages.get("review_test", null).find_child("StartAirborne", true, false) as Button if _pages.has("review_test") else null
	for pair: Array in [["StartHandLaunch", "hand_launch", not geared, "Needs no landing gear"], ["StartRunway", "runway", geared, "Needs landing gear"]]:
		var card := _pages["review_test"].find_child(str(pair[0]), true, false) as Button if _pages.has("review_test") else null
		if card == null:
			continue
		var usable: bool = pair[2]
		card.disabled = not usable
		card.tooltip_text = "" if usable else tr(str(pair[3]))
		card.set_meta("reason", "" if usable else str(pair[3]))
		if usable and card.button_group == null and airborne != null:
			card.button_group = airborne.button_group
			card.toggled.connect(func(_pressed: bool) -> void: _update_card_text(card))
		if not usable and _start_choice == str(pair[1]):
			_start_choice = "airborne"
			if airborne != null:
				airborne.button_pressed = true
		_update_card_text(card)


func _refresh_review() -> void:
	_refresh_start_cards()
	for step: String in _review_sections:
		(_review_sections[step] as Label).text = "%s — %s\n%s" % [tr(str(Authoring.STEP_TITLES[step])),
			tr(str(_statuses.get(step, ""))), _section_detail(step)]
	var texts := PackedStringArray()
	for entry: Variant in _issues:
		if entry is Dictionary:
			texts.append(_issue_text(entry))
	var signature := "\n".join(texts)
	if signature == _issue_signature:
		return
	_issue_signature = signature
	for child: Node in _issue_box.get_children():
		_issue_box.remove_child(child)
		child.queue_free()
	if texts.is_empty():
		_issue_box.add_child(_label("No open issues."))
		return
	var index := 0
	for entry: Variant in _issues:
		if not entry is Dictionary:
			continue
		if _issue_step(entry).is_empty():
			_issue_box.add_child(_label(texts[index], "ErrorLabel", false))
		else:
			var jump := _button(texts[index], "", "Issue%d" % index)
			jump.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			jump.alignment = HORIZONTAL_ALIGNMENT_LEFT
			jump.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			jump.pressed.connect(_go_to_issue.bind((entry as Dictionary).duplicate(true)))
			_issue_box.add_child(jump)
		index += 1


func _section_detail(step: String) -> String:
	var source: InspectedSource = _doc.source()
	if step in ["aircraft_layout","power_mount","controls_ground"] and _doc.needs_source_installation():
		return tr(PACKAGE_PROPOSAL)
	match step:
		"import":
			return source.file_name() if source != null else tr(NO_MODEL)
		"orient_size":
			var bounds: Dictionary = _doc.placed_bounds()
			return _real_size_text(bounds) if not bounds.is_empty() else tr("Not placed yet")
		"aircraft_layout":
			var span: Variant = _doc.value("wing/span")
			return tr("Conventional") if span == null else "%s · %s %s m" % [tr("Conventional"), tr("Wingspan"), _plain(float(span))]
		"weight_balance":
			return tr("%s inventory items") % _doc.inventory().size()
		"power_mount":
			return "%s · %s" % [tr("Electric"), tr(_power_label())]
		"controls_ground":
			return "%s · %s" % [tr("No gear"), tr(_motion_text())]
	var look: Dictionary = _doc.appearance()
	if str(look.get("mode", "")) == "solid":
		return "%s · %s" % [tr("Solid colour"), str(look.get("color", ""))]
	return tr("Original")


## The true state of the visual controls: bound parts move, otherwise the visual is static.
func _motion_text() -> String:
	var bound: Dictionary = _doc.bindings()
	var moving := bound.has("propeller") or not (bound.get("controls", {}) as Dictionary).is_empty()
	return MOVING_VISUAL if moving and _presentation_check().ok and _doc.source() != null else STATIC_VISUAL


# --- Preview --------------------------------------------------------------------------------

## Only geometry, placement, bindings and installation rebuild the preview. Paint updates reuse the mounted model.
## Bindings the builder refuses are listed as issues on the Controls step; the preview then shows
## the model without moving parts rather than no model.
func _sync_preview() -> void:
	var source: InspectedSource = _doc.source()
	var placement: Dictionary = _doc.placement()
	var bound: Dictionary = _doc.bindings()
	var look: Dictionary = _doc.appearance()
	var validated: Dictionary = VisualBuilder.validate_appearance(look)
	if not validated.ok:
		_clear_kit_preview()
		_preview_signature = ""
		_preview_placed = false
		_preview_value = {}
		_preview.show_message(_diagnostics_text(validated.diagnostics))
		_update_animation()
		return
	var signature := "" if source == null else "%d|%s|%s|%s" % [source.get_instance_id(), str(placement), str(bound), str(look.get("led_kit", ""))]
	if signature == _preview_signature:
		if not _preview_value.is_empty() and look != _last_preview_paint:
			_preview_paint.apply(_preview_value.model, look)
			_last_preview_paint = look
			_preview.refresh()
		return
	_clear_kit_preview()
	_preview_signature = signature
	_preview_paint = VisualBuilder.Paint.Preview.new()
	_last_preview_paint = look
	_preview_placed = false
	_preview_value = {}
	if source == null:
		_preview.clear()
		_update_animation()
		return
	var built: Dictionary = VisualBuilder.build_preview(source, placement, bound)
	if not built.ok and not bound.is_empty():
		built = VisualBuilder.build_preview(source, placement)
	if not built.ok:
		_preview.show_message(_diagnostics_text(built.diagnostics))
		_update_animation()
		return
	_preview_placed = bool(built.value.placed)
	_preview.show_root(built.value.root)
	_preview_value = built.value
	_preview_paint.apply(_preview_value.model, look)
	if _preview_placed and not _shown_helicopter and look.get("led_kit", "") == "fitted_v1":
		var profile := LightingProfile.defaults()
		profile.version = LightingProfile.INSTALLATION_VERSION
		profile["installation"] = "fitted"
		_kit_preview_rig = LightingRig.new()
		if _kit_preview_rig.configure(_preview_value.root, profile).ok:
			_preview_value["led_kit"] = _kit_preview_rig.kit
			_apply_kit_power()
		else:
			_clear_kit_preview()
	_update_animation()


func _clear_kit_preview() -> void:
	if is_instance_valid(_kit_preview_rig):
		_kit_preview_rig.dispose()
		_kit_preview_rig.free()
		_kit_preview_rig = null
	_kit_preview_seconds = 0.0


func _apply_kit_power() -> void:
	if not is_instance_valid(_kit_preview_rig):
		return
	var powered := _active and _current == "paint_skins" and _preview.is_active()
	var mode: String = ["off", "nav", "all"][_kit_power.selected] if powered else "off"
	_kit_preview_rig.set_mode(mode, 1.0)
	_advance_kit_preview()
	if mode != "off":
		set_process(true)


func _advance_kit_preview() -> void:
	_kit_preview_rig.advance(floorf(_kit_preview_seconds * 240.0) / 240.0, {"exposure": 1.0, "effects_allowed": false})
	_preview.refresh()


func _sync_markers() -> void:
	var markers: Array = []
	var placement: Dictionary = _doc.placement()
	if _doc.source() != null and _preview_placed:
		markers.append({name = tr("Datum"), position = Vector3.ZERO, color = MARKER_COLORS.datum})
		var summary: Dictionary = _summary
		var cg: Variant = summary.get("cg_m")
		if (cg is Array or cg is PackedFloat64Array) and cg.size() == 3:
			markers.append({name = tr("CG"), position = _model_point(float(cg[0]), float(cg[1]), float(cg[2])),
				color = MARKER_COLORS.cg})
		if summary.has("neutral_point_x_m"):
			markers.append({name = tr("Neutral point"), position = _model_point(float(summary.neutral_point_x_m), 0.0, 0.0),
				color = MARKER_COLORS.neutral_point})
		_add_value_marker(markers, tr("Propeller hub"), "equipment/hub_position", true, MARKER_COLORS.hub)
		_add_value_marker(markers, tr("Tailplane"), "horizontal_tail/position", false, MARKER_COLORS.tailplane)
		_add_value_marker(markers, tr("Fin"), "vertical_tail/position", false, MARKER_COLORS.fin)
	elif _doc.source() != null and (placement.datum as Array).size() == 3:
		# Not placed yet: the preview shows the file's own axes, so the datum is drawn where it was typed.
		var datum: Array = placement.datum
		markers.append({name = tr("Datum"), position = Vector3(float(datum[0]), float(datum[1]), float(datum[2])),
			color = MARKER_COLORS.datum})
	_preview.set_markers(markers)


## A marker at a position typed in the leading-edge frame. Tail positions have no lateral value.
func _add_value_marker(markers: Array, caption: String, path: String, lateral: bool, color: Color) -> void:
	var aft: Variant = _doc.value(path + "/0")
	var right: Variant = _doc.value(path + "/1") if lateral else 0.0
	var up: Variant = _doc.value(path + "/2")
	if aft == null or right == null or up == null:
		return
	markers.append({name = caption, position = _model_point(float(aft), float(right), float(up)), color = color})


static func _model_point(aft: float, right: float, up: float) -> Vector3:
	return VisualBuilder.structural_to_model(PackedFloat64Array([aft, right, up]))


# --- Moving parts and paint -----------------------------------------------------------------

func _refresh_parts() -> void:
	_parts.show_model(_doc.source(), _doc.placement(), _doc.bindings())
	var checked: Dictionary = _presentation_check()
	var by_field := {}
	for entry: Variant in checked.diagnostics:
		var field := str((entry as Dictionary).get("field", ""))
		if (field == "bindings" or field.begins_with("bindings/")) and not by_field.has(field):
			by_field[field] = _diagnostic_text(entry)
	var note := str(checked.note)
	_parts.show_problems(by_field, tr(note) if not note.is_empty() else "")
	_motion_label.text = _motion_text()


func _refresh_paint() -> void:
	var look: Dictionary = _doc.appearance()
	_led_kit.get_parent().visible = not _shown_helicopter
	_kit_power.visible = is_instance_valid(_kit_preview_rig)
	_led_kit.select(["", "none_v1", "fitted_v1"].find(look.get("led_kit", "")))
	var warnings := PackedStringArray()
	if look.get("led_kit") == "fitted_v1" and not _shown_helicopter:
		if not _preview_placed:
			warnings.append(tr("The model orientation, size or datum is not confirmed."))
		elif _preview_value.has("led_kit"):
			warnings = _preview_value.led_kit.get_meta("layout_warnings", PackedStringArray())
	_kit_fit_note.text = "\n".join(warnings)
	_kit_fit_note.visible = not warnings.is_empty()
	var solid := str(look.get("mode", "")) == "solid"
	for mode: String in _paint_cards:
		var card: Button = _paint_cards[mode]
		if card.button_pressed != ((mode == "solid") == solid):
			card.set_pressed_no_signal((mode == "solid") == solid)
			_update_card_text(card)
	var shown := str(look.get("color", ""))
	if solid and shown.length() == 7 and shown.substr(1).is_valid_hex_number() and _paint_picker.color != Color.html(shown):
		_paint_picker.color = Color.html(shown)


func _on_led_kit(index: int) -> void:
	var look: Dictionary = _doc.appearance()
	if index == 0:
		look.erase("led_kit")
	else:
		look["led_kit"] = "none_v1" if index == 1 else "fitted_v1"
	_doc.set_appearance(look)


func _on_paint_mode(mode: String) -> void:
	if mode == "solid":
		_set_paint(_paint_picker.color)
	elif str(_doc.appearance().get("mode", "")) != "original":
		var chosen: Dictionary = _doc.appearance()
		chosen.mode = "original"
		chosen.erase("color")
		_doc.set_appearance(chosen)


## Paints the whole model one colour: the card, the picker and the preview follow.
func _set_paint(color: Color) -> void:
	var opaque := Color(color.r, color.g, color.b, 1.0)
	if _paint_picker.color != opaque:
		_paint_picker.color = opaque
	var chosen: Dictionary = _doc.appearance()
	chosen.mode = "solid"
	chosen["color"] = "#" + opaque.to_html(false).to_lower()
	if _doc.appearance() != chosen:
		_doc.set_appearance(chosen)


## Runs the moving-part demo only while it is asked for, the Controls step and the preview are
## shown and the wizard is active, and something is bound. No per-frame work otherwise.
func _update_animation() -> void:
	if _parts == null or _preview == null:
		return
	_apply_kit_power()
	if _parts.is_movement_on() and (not _active or _current != "controls_ground" or not is_visible_in_tree()):
		_parts.stop_movement()
	var run := _parts.is_movement_on() and _preview.is_visible_in_tree() and bool(_preview_value.get("articulated", false))
	if run == _animating:
		return
	_animating = run
	if run:
		_motion_time = 0.0
		set_process(true)
	else:
		_pose_neutral()


func _animate(delta: float) -> void:
	_motion_time += delta
	if _preview_value.is_empty():
		return
	var phase := _motion_time * 2.0
	VisualBuilder.pose_preview(_preview_value, {"roll": sin(phase), "pitch": sin(phase * 0.7 + 1.0),
		"yaw": sin(phase * 0.5 + 2.0)}, _motion_time * 12.0)
	if _preview_value.has("led_kit"):
		AircraftLights.update_dynamic(_preview_value.led_kit, _preview_value.root, 1.0)
	_preview.refresh()


func _pose_neutral() -> void:
	if _preview_value.is_empty() or not is_instance_valid(_preview_value.get("root")):
		return
	VisualBuilder.pose_preview(_preview_value, {}, 0.0)
	if _preview_value.has("led_kit"):
		AircraftLights.update_dynamic(_preview_value.led_kit, _preview_value.root, 1.0)
	_preview.refresh()


# --- Library session ------------------------------------------------------------------------

func _open_store() -> void:
	if _store != null or _closing:
		return
	var opened: Dictionary = Store.open(store_root if not store_root.is_empty() else Store.DEFAULT_ROOT)
	var notes := _diagnostics_text(opened.get("diagnostics", []))
	if opened.get("ok", false) and opened.get("value") is Store:
		_store = opened.value
		_store_reason = "" if _store.is_writer() else (notes if not notes.is_empty() else tr(Store.M_VIEW_ONLY))
	else:
		_store_reason = notes
	if not notes.is_empty():
		set_note(notes)
	_refresh_save_state()
	if _can_save() and not _recovery_checked:
		_check_recovery.call_deferred()


## Leaving the tree: unsaved work waiting for its backup is written first, then the lock is released.
func _close_store() -> void:
	if _store == null:
		return
	if _backup_timer != null and not _backup_timer.is_stopped():
		_backup_timer.stop()
		_write_backup(true)
	_store.close()
	_store = null
	_store_reason = ""


func _can_save() -> bool:
	return _store != null and _store.is_writer() and not _store.needs_reopen()


## Shows a refused store call as the store worded it. Nothing in the document changes.
func _store_failed(result: Dictionary) -> void:
	if _store != null and _store.needs_reopen():
		_store_reason = tr(Store.M_REOPEN)
	set_note(_diagnostics_text(result.get("diagnostics", [])))
	_refresh_save_state()


func _draft_record() -> Dictionary:
	var source: InspectedSource = _doc.source()
	return {"draft_id": _doc.draft_id, "name": _doc.name,
		"aircraft_uuid": _doc.aircraft_uuid() if _doc.published_revision > 0 else "",
		"snapshot": _doc.snapshot(_current),
		"source_bytes": source.source_bytes() if source != null else PackedByteArray(),
		"source_file_name": source.file_name() if source != null else ""}


func _on_save_pressed() -> void:
	_save_draft()


## Saves the named draft. False when the name is missing or the store refused; the reason is shown.
func _save_draft() -> bool:
	if _opening or _import_state in ["inspecting", "choosing"]:
		set_note(tr(WAIT_FOR_IMPORT))
		return false
	_commit_focused_edit()
	if not _can_save():
		set_note(_store_reason)
		return false
	if _doc.name.is_empty():
		set_note(tr(NEEDS_NAME))
		_focus_control.call_deferred(_name_edit)
		return false
	var saved: Dictionary = _store.save_draft(_draft_record(), _doc.saved_record_sha256)
	if not saved.ok:
		_store_failed(saved)
		return false
	_doc.mark_saved(str(saved.value.record_sha256))
	_drop_backup()
	set_note("")
	_refresh_save_state()
	return true


func _on_doc_changed() -> void:
	_schedule_refresh()
	_schedule_backup()


func _on_name_changed(text: String) -> void:
	_doc.name = text.strip_edges()
	_schedule_backup()
	_refresh_save_state()


func _schedule_backup() -> void:
	if _closing or _backup_timer == null or not _backup_timer.is_inside_tree() or not _can_save():
		return
	_backup_timer.start(BACKUP_DELAY_S)


## Writes the automatic backup of unsaved work. Waits while a dialog is open or a model is read.
func _write_backup(leaving := false) -> void:
	if not _can_save() or not _doc.has_unsaved_changes():
		return
	if not leaving and (_job != null or _pending_clearview != null):
		_backup_timer.start(BACKUP_DELAY_S)
		return
	if not leaving and _modal_open():
		_backup_timer.start(BACKUP_DELAY_S)
		return
	var saved: Dictionary = _store.save_recovery(_draft_record(), _backup_hash(_doc.draft_id))
	if not saved.ok:
		_store_failed(saved)


## Record hash of the backup slot of a draft, or "" when it has none.
func _backup_hash(draft_id: String) -> String:
	for entry: Dictionary in _store.list_recovery():
		if str(entry.draft_id) == draft_id:
			return str(entry.record_sha256)
	return ""


func _named_hash(draft_id: String) -> String:
	for entry: Dictionary in _store.list_drafts(true):
		if str(entry.draft_id) == draft_id:
			return str(entry.record_sha256)
	return ""


## The work was saved or discarded: its backup is no longer needed.
func _drop_backup() -> void:
	_backup_timer.stop()
	if not _can_save():
		return
	var current := _backup_hash(_doc.draft_id)
	if current.is_empty():
		return
	var cleared: Dictionary = _store.clear_recovery(_doc.draft_id, current)
	if not cleared.ok:
		_store_failed(cleared)


## Once per opening: a backup newer than its named draft, or of a draft never saved by name, is offered.
func _check_recovery() -> void:
	if _recovery_checked or _closing or not _can_save() or not is_inside_tree():
		return
	_recovery_checked = true
	var named := {}
	for row: Dictionary in _store.list_drafts(true):
		named[str(row.draft_id)] = row
	for entry: Dictionary in _store.list_recovery():
		var id := str(entry.draft_id)
		if id == _doc.draft_id:
			continue
		var draft: Dictionary = named.get(id, {})
		if not draft.is_empty() and int(entry.updated_unix) < int(draft.updated_unix):
			continue
		_recovery_entry = entry.duplicate()
		var title := str(draft.get("name", ""))
		_recovery_dialog.dialog_text = tr(RECOVERY_NAMED) % title if not title.is_empty() else tr(RECOVERY_UNNAMED)
		_recovery_dialog.popup_centered_clamped(Vector2i(760, 300), 0.9)
		_update_preview_active()
		_recovery_dialog.get_ok_button().grab_focus.call_deferred()
		return


func _on_recovery_open() -> void:
	var entry := _recovery_entry
	_recovery_entry = {}
	if entry.is_empty() or _store == null:
		return
	var loaded: Dictionary = _store.load_recovery(str(entry.draft_id))
	if not loaded.ok:
		set_note(_diagnostics_text(loaded.diagnostics))
		return
	confirm_leave(_begin_open.bind("recovery", loaded.value))


func _on_recovery_discard(entry: Dictionary) -> void:
	_recovery_entry = {}
	if not entry.is_empty() and _can_save():
		var cleared: Dictionary = _store.clear_recovery(str(entry.draft_id), str(entry.record_sha256))
		if not cleared.ok:
			_store_failed(cleared)
	focus_default.call_deferred()


func _on_open_pressed() -> void:
	open_library()


func _fill_library() -> void:
	if _store == null:
		return
	var archived := _library.show_archived()
	_library.populate(_store.list_drafts(archived), _store.list_aircraft(archived), _can_save(), _store_reason)


func _on_library_visibility() -> void:
	_update_preview_active()
	if not _library.visible and is_inside_tree() and not _closing:
		_return_focus_from_library.call_deferred()


func _return_focus_from_library() -> void:
	if _closing or _opening or _modal_open():
		return
	_focus_control(_open_button)


func _load_entry(kind: String, id: String) -> Dictionary:
	if _store == null:
		return R.fail(R.DEPENDENCY_MISSING, Store.M_VIEW_ONLY)
	match kind:
		"draft": return _store.load_draft(id)
		"aircraft": return _store.load_aircraft(id, 0)
	return _store.load_recovery(id)


## A damaged entry is reported inside the library and costs nothing else.
func _on_library_open(kind: String, id: String) -> void:
	if _job != null or _pending_clearview != null:
		_library.set_message(tr(WAIT_FOR_IMPORT))
		return
	var loaded: Dictionary = _load_entry(kind, id)
	if not loaded.ok:
		_library.set_message(_diagnostics_text(loaded.diagnostics))
		return
	_library.hide()
	if not has_unsaved_changes():
		_begin_open(kind, loaded.value)
		return
	# Saving first may change what is stored: the entry is read again after the question.
	confirm_leave(_begin_open_by_id.bind(kind, id))


func _on_library_archive(kind: String, id: String, archived: bool) -> void:
	if not _can_save():
		_library.set_message(_store_reason)
		return
	var changed: Dictionary = _store.set_archived(kind, id, archived)
	if not changed.ok:
		if _store.needs_reopen():
			_store_reason = tr(Store.M_REOPEN)
		_library.set_message(_diagnostics_text(changed.diagnostics))
		_refresh_save_state()
		return
	_library.set_message("")
	_fill_library()
	_library.focus_first()


func _begin_open_by_id(kind: String, id: String) -> void:
	var loaded: Dictionary = _load_entry(kind, id)
	if not loaded.ok:
		set_note(_diagnostics_text(loaded.diagnostics))
		return
	_begin_open(kind, loaded.value)


## Re-admits the stored model on the worker, then rebuilds the document from its snapshot.
func _begin_open(kind: String, value: Dictionary) -> void:
	if _closing:
		return
	if _job != null or _pending_clearview != null:
		set_note(tr(WAIT_FOR_IMPORT))
		return
	_commit_focused_edit()
	var bytes: PackedByteArray = value.get("source_bytes", PackedByteArray())
	if bytes.is_empty():
		_finish_open(kind, value, null)
		return
	_import_generation += 1
	var job := ImportJob.new()
	job.bytes = bytes
	job.file_name = str(value.get("source_file_name", ""))
	job.opening = {"kind": kind, "value": value, "baseline": _opening_edit_state()}
	job.generation = _import_generation
	job.task_id = _start_task(job)
	_job = job
	_opening = true
	set_process(true)
	_refresh()


## User typing includes invalid UI-owned text. Display-cache refreshes are not edits.
func _opening_edit_state() -> Dictionary:
	return {document = _doc.snapshot(), typed_revision = _edit_generation}


## A fresh document is restored and only replaces the current one when everything succeeded.
func _finish_open(kind: String, value: Dictionary, source: InspectedSource,observations: SourceObservations.CheckedReport = null) -> bool:
	var fresh := Authoring.new()
	var saved_snapshot: Variant = value.get("snapshot", {})
	var restored: Dictionary = fresh.restore(saved_snapshot if saved_snapshot is Dictionary else {}, source,observations)
	if not restored.ok:
		set_note(_diagnostics_text(restored.diagnostics))
		_refresh()
		return false
	var stored_definition: Variant = value.get("definition")
	var versioned_stored: bool = stored_definition is Dictionary and typeof(stored_definition.get("format")) == TYPE_STRING \
		and stored_definition.format in [Definition.SOURCE_FORMAT,Definition.INSTALLATION_FORMAT,Definition.SERVO_FORMAT]
	var versioned_restored: bool = fresh.definition().get("format") in [Definition.SOURCE_FORMAT,Definition.INSTALLATION_FORMAT,Definition.SERVO_FORMAT]
	if kind == "aircraft" and (versioned_stored or versioned_restored
			or value.has("compile_binding") or value.has("record_format")
			or CompiledPublication.raw_has_servo_declaration(value.get("raw_bytes"))):
		var matched: Dictionary = CompiledPublication.match_document(fresh, value)
		if not matched.ok:
			set_note(_diagnostics_text(matched.diagnostics))
			_refresh()
			return false
	if source != null and fresh.servo_integration().is_empty() and not fresh.bindings().is_empty():
		# Stored numbers come back as floats: the normalized copy writes the same content as before.
		var bound: Dictionary = VisualBuilder.validate_bindings(source, fresh.bindings())
		if bound.ok:
			fresh.set_bindings(bound.value)
	match kind:
		"draft":
			fresh.draft_id = str(value.draft_id)
			fresh.mark_saved(str(value.record_sha256))
		"recovery":
			fresh.draft_id = str(value.draft_id)
			fresh.saved_record_sha256 = _named_hash(fresh.draft_id) if _store != null else ""
		"aircraft":
			# A new draft of this aircraft: Save aircraft publishes the next version.
			fresh.published_revision = int(value.revision)
	_adopt_document(fresh, str(restored.value))
	set_note("")
	return true


func _adopt_document(fresh: Authoring, step: String) -> void:
	_commit_focused_edit()
	if is_inside_tree():
		get_viewport().gui_release_focus()
	_doc.changed.disconnect(_on_doc_changed)
	_doc = fresh
	_doc.changed.connect(_on_doc_changed)
	_backup_timer.stop()
	_name_edit.text = _doc.name
	var source: InspectedSource = _doc.source()
	_import_state = "imported" if source != null else "idle"
	_import_file_name = source.file_name() if source != null else ""
	_import_diagnostics = []
	_reset_orient_inputs()
	_shown_source = source
	_shown_helicopter = HeliDonor.is_helicopter(source)
	_item_texts.clear()
	_inventory_signature = "-"
	_issue_signature = "-"
	_set_inventory_note("")
	for path: String in _field_edits:
		(_field_edits[path] as LineEdit).set_meta("typed", false)
	_parts.stop_movement()
	go_to_step(step if Authoring.STEPS.has(step) else _current)
	focus_default.call_deferred()


func _on_publish_pressed() -> void:
	if _opening or _import_state in ["inspecting", "choosing"]:
		set_note(tr(WAIT_FOR_IMPORT))
		return
	_commit_focused_edit()
	if not _can_save():
		set_note(_store_reason)
		return
	# A ClearView model is published only with its confirmed OpenRC configuration, even when this
	# handler is called without pressing the button.
	if _doc.needs_source_installation():
		set_note(tr(Authoring.Installation.blocked(_doc.source())))
		return
	if _doc.name.is_empty():
		set_note(tr(NEEDS_NAME))
		_focus_control.call_deferred(_name_edit)
		return
	# UI-owned invalid buffers must block a direct handler call as well as the disabled button.
	_issues = _collect_issues()
	if not _issues.is_empty():
		_refresh()
		return
	var published: Dictionary
	if not _doc.servo_integration().is_empty():
		var captured: Dictionary = CompiledPublication.capture(_doc, _current)
		if not captured.ok:
			set_note(_diagnostics_text(captured.diagnostics))
			return
		published = _store.publish_compiled_aircraft(captured.value, _doc.published_revision)
	else:
		var compiled: Dictionary = _doc.compile()
		var source: InspectedSource = _doc.source()
		if not compiled.get("ok", false) or not compiled.get("value") is Object or source == null:
			set_note(_diagnostics_text(compiled.get("diagnostics", [])))
			return
		var candidate: Object = compiled.value
		var definition := Definition.validate_complete(_doc.definition())
		if not definition.ok or CreatorBytes.encode(definition.value).value.sha256 != candidate.call("definition_sha256"):
			set_note(tr("The compiled definition changed. Review the aircraft and save again."))
			return
		var publication := {"aircraft_uuid": _doc.aircraft_uuid(), "name": _doc.name, "definition": definition.value,
			"raw_bytes": candidate.call("raw_bytes"), "source_bytes": source.source_bytes(),
			"source_file_name": source.file_name(), "placement": _doc.placement(), "bindings": _doc.bindings(),
			"appearance": _doc.appearance(), "snapshot": _doc.snapshot(_current)}
		published = _store.publish_aircraft(publication, _doc.published_revision)
	if not published.ok:
		_store_failed(published)
		return
	var revision := int(published.value.revision)
	_doc.published_revision = revision
	var lines := PackedStringArray([tr(SAVED_AS_VERSION) % revision])
	# The draft follows: it now names the aircraft and the version it became.
	var saved: Dictionary = _store.save_draft(_draft_record(), _doc.saved_record_sha256)
	if saved.ok:
		_doc.mark_saved(str(saved.value.record_sha256))
		_drop_backup()
	else:
		lines.append(_diagnostics_text(saved.diagnostics))
	set_note("\n".join(lines))
	_refresh()


func _on_leave_choice(choice: String) -> void:
	var proceed := _leave_proceed
	var cancel := _leave_cancel
	if not _leave_pending:
		return
	_leave_pending = false
	_leave_proceed = Callable()
	_leave_cancel = Callable()
	_update_preview_active()
	match choice:
		"save":
			if _save_draft():
				if proceed.is_valid():
					proceed.call()
			elif cancel.is_valid():
				cancel.call()
		"discard":
			_drop_backup()
			if proceed.is_valid():
				proceed.call()
		_:
			if cancel.is_valid():
				cancel.call()
			focus_default.call_deferred()
