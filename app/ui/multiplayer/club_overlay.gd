## Opt-in Club trial. Keep launch and resume actions outside the simulation.
extends CanvasLayer

const TraceRecovery := preload("res://ui/trace_recovery.gd")
const Loading := preload("res://ui/flight_loading.gd")
const Widgets := preload("res://ui/widgets.gd")
const UiTheme := preload("res://ui/ui_theme.gd")

signal cancel_requested
signal leave_requested
signal resume_requested
signal input_requested(device: int, generation: int)
signal restart_requested
signal end_requested

var _recovery := TraceRecovery.new()
var _decision: ConfirmationDialog
var loading := Loading.new()
var _menu := CenterContainer.new()
var _inputs := OptionButton.new()
var _apply := Widgets.button("Use selected controls", "", "ApplyControls")
var resume_button := Widgets.button("Resume", "PrimaryButton", "Resume")
var restart_button := Widgets.button("Restart", "", "Restart")
var leave_button := Widgets.button("Leave room and fly offline", "", "Leave")
var end_button := Widgets.button("End flight", "", "EndFlight")
var _bar := PanelContainer.new()
var _link := Label.new()
var _hint := Label.new()


func _ready() -> void:
	layer = 10
	add_child(loading)
	loading.configure(tr("Club field") + "   ·   Ugly Stik")
	loading.set_stage("Preparing resources")
	loading.cancel_requested.connect(func() -> void: cancel_requested.emit())
	var banner := CenterContainer.new()
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	banner.offset_top = 12
	banner.offset_bottom = 12
	banner.add_child(_bar)
	_bar.hide()
	_bar.theme = loading.surface.theme
	_bar.theme_type_variation = "Card"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var contents := VBoxContainer.new()
	contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(contents)
	for label: Label in [_link, _hint]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		contents.add_child(label)
	_hint.theme_type_variation = "SecondaryLabel"
	_menu.name = "ClubPause"
	_menu.theme = _bar.theme
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.hide()
	add_child(_menu)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "Card"
	_menu.add_child(panel)
	var controls := VBoxContainer.new()
	controls.custom_minimum_size.x = 380
	controls.add_theme_constant_override("separation", 12)
	panel.add_child(controls)
	controls.add_child(Widgets.label("Flight paused", "CardTitle"))
	_inputs.name = "RecoveryDevice"
	_inputs.fit_to_longest_item = false
	_inputs.clip_text = true
	_inputs.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	Widgets.fit_option_popup(_inputs)
	controls.add_child(_inputs)
	controls.add_child(_apply)
	_inputs.item_selected.connect(func(index: int) -> void: _apply.disabled = index <= 0)
	_apply.pressed.connect(_select_input)
	set_recovery(false, [])
	for button: Button in [resume_button, restart_button, leave_button, end_button]:
		controls.add_child(button)
	resume_button.pressed.connect(resume_requested.emit)
	restart_button.pressed.connect(restart_requested.emit)
	leave_button.pressed.connect(leave_requested.emit)
	end_button.pressed.connect(end_requested.emit)


func show_pause(online: bool) -> void:
	leave_button.visible = online
	_menu.show()
	if _inputs.visible:
		_inputs.grab_focus()
	else:
		resume_button.grab_focus()


func set_recovery(required: bool, devices: Array[Dictionary]) -> void:
	_inputs.get_popup().hide()
	_inputs.clear()
	_inputs.visible = required
	_apply.visible = required
	_apply.disabled = true
	resume_button.disabled = required
	if not required:
		return
	_inputs.add_item(tr("Controller lost. Choose controls…"))
	_inputs.set_item_disabled(0, true)
	_inputs.add_item(tr("Keyboard"))
	_inputs.set_item_metadata(1, {device = -1, generation = 0})
	for info: Dictionary in devices:
		if info.connected:
			_inputs.add_item("%d  ·  %s" % [info.id, info.name])
			_inputs.set_item_metadata(_inputs.item_count - 1, {device = info.id, generation = info.generation})
	_inputs.select(0)


func _select_input() -> void:
	if not _menu.visible or not _inputs.visible or _apply.disabled or _inputs.selected <= 0 or _decision:
		return
	var choice: Dictionary = _inputs.get_item_metadata(_inputs.selected)
	input_requested.emit(choice.device, choice.generation)


func hide_pause() -> void:
	_inputs.get_popup().hide()
	_menu.hide()


func stage(text: String) -> void:
	if loading:
		loading.set_stage(text)


func finish_loading() -> void:
	if loading:
		loading.set_committing()
		loading.queue_free()
		loading = null
		_bar.show()


func update_traffic(pilot: int, online: bool, traffic: String, delayed: bool) -> void:
	var caption := tr("Offline")
	if online:
		caption = tr("Club field") + "   ·   " + tr("Pilot %d") % pilot
		if not traffic.is_empty():
			caption += "   ·   " + traffic
	if _link.text != caption:
		_link.text = caption
		_link.add_theme_color_override("font_color", UiTheme.FOCUS if online and not delayed else UiTheme.CAUTION)
		_bar.reset_size()


func update_hint(hint: String) -> void:
	if _hint.text != hint:
		_hint.text = hint
		_hint.visible = not hint.is_empty()
		_bar.reset_size()


func _input(event: InputEvent) -> void:
	# The Club trial has no selected menu controller. Do not let a pad
	# claiming the default UI actions resume or dismiss another pilot's hold.
	if _menu.visible and event is InputEventJoypadButton and event.pressed:
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed:
		return
	# Main has standalone shortcuts for P, profile edits and model reload.
	# A network trial owns its input binding and installed configuration.
	var key: Key = event.physical_keycode
	if _decision:
		return
	if _menu.visible and key == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if not event.echo:
			hide_pause() # Dismiss the menu without resuming.
		return
	if key not in [KEY_P, KEY_K, KEY_J, KEY_F5, KEY_F8] and not (loading and key == KEY_ESCAPE):
		return
	get_viewport().set_input_as_handled()
	if event.echo:
		return
	if loading:
		if key in [KEY_ESCAPE, KEY_F8]:
			cancel_requested.emit()
	elif key == KEY_P:
		resume_requested.emit()
	elif key == KEY_F8:
		leave_requested.emit()


## Match the shell's recording-generation guard. Hold the flight while the
## pilot decides. A later recording can never be discarded by an old prompt.
func resolve_trace(recorder: RefCounted, done: Callable) -> void:
	var saved := _recovery.save_if_recording(recorder)
	if saved.ok:
		done.call(true)
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = tr("Recording not saved")
	dialog.dialog_text = tr("The recording was not saved (error %d). Retry saving, discard this recording and continue, or stay.") % saved.error
	dialog.theme = UiTheme.build()
	dialog.exclusive = true
	dialog.get_ok_button().text = tr("Stay")
	dialog.get_cancel_button().hide()
	dialog.add_button(tr("Retry save"), false, "retry")
	dialog.add_button(tr("Discard recording and continue"), true, "discard")
	var finish := func(action: StringName) -> void:
		if dialog != _decision:
			return
		var proceed := false
		if action == &"retry":
			proceed = _recovery.retry(recorder, saved.generation).ok
		elif action == &"discard":
			proceed = _recovery.discard(recorder, saved.generation)
		if not proceed and action != &"stay" and _recovery.generation_of(recorder) == saved.generation:
			return
		_decision = null
		dialog.hide()
		dialog.queue_free()
		done.call(proceed)
	dialog.custom_action.connect(finish)
	dialog.confirmed.connect(finish.bind(&"stay"))
	dialog.canceled.connect(finish.bind(&"stay"))
	dialog.close_requested.connect(finish.bind(&"stay"))
	_decision = dialog
	add_child(dialog)
	dialog.popup_centered_clamped(Vector2i(620, 200), 0.9)
