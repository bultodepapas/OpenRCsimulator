## MP-PUB-02b. The opt-in trial owns invitation validation and flight admission.
## This surface only collects a local choice. Nothing is saved on this screen.
extends Control

const Screen := preload("res://ui/screen.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const Widgets := preload("res://ui/widgets.gd")
const FIELD := preload("res://assets/sky/weather/previews/fair_cumulus.png")

signal join_requested(directory: String, runway: bool, device: int)
signal exit_requested

var directory_edit := LineEdit.new()
var browse_button: Button
var start_option := OptionButton.new()
var device_option := OptionButton.new()
var join_button: Button
var exit_button: Button
var message_label: Label

var _screen := Screen.new()
var _panel := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _body := VBoxContainer.new()
var _controls_hint: Label
var _picker: FileDialog
var _armed := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.theme = UiTheme.build()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.escape_before_gui = true
	_screen.dismiss_option_popup_first = true
	_screen.close_requested.connect(_exit)
	add_child(_screen)
	var field := TextureRect.new()
	field.texture = FIELD
	field.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	field.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	field.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(field)
	_screen.dim(0.48)
	_screen.center(20.0).add_child(_panel)
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 16)
	_panel.add_child(shell)
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(_scroll)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	_build_form()
	_build_actions(shell)
	resized.connect(_resize_panel)
	_resize_panel()
	Input.joy_connection_changed.connect(_devices_changed)
	_close()


func _build_form() -> void:
	var heading := Widgets.label(tr("EXPERIMENTAL MULTIPLAYER   /   UP TO FOUR PILOTS"), "SectionLabel", true)
	heading.add_theme_color_override("font_color", UiTheme.FOCUS)
	_body.add_child(heading)
	var title := Widgets.button_row()
	var field := Widgets.label(tr("Club field"), "HeaderLabel")
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(field)
	var badge := PanelContainer.new()
	badge.theme_type_variation = "Badge"
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_child(Widgets.label(tr("Stock Ugly Stik"), "SecondaryLabel"))
	title.add_child(badge)
	_body.add_child(title)
	_body.add_child(Widgets.label(tr("The airplanes pass through each other without colliding."), "SecondaryLabel", true))
	_body.add_child(HSeparator.new())
	_body.add_child(Widgets.label(tr("Choose your own invitation folder from a trusted host."), "", true))
	var path := Widgets.button_row()
	directory_edit.name = "InvitationDirectory"
	directory_edit.placeholder_text = tr("Invitation folder path")
	directory_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	directory_edit.clear_button_enabled = true
	directory_edit.text_changed.connect(_refresh_actions.unbind(1))
	path.add_child(directory_edit)
	browse_button = Widgets.button(tr("Browse…"), "", "Browse")
	browse_button.pressed.connect(_browse)
	path.add_child(browse_button)
	_body.add_child(path)
	var options := Widgets.button_row(18)
	_add_option(options, tr("Start position"), start_option, "Start")
	start_option.add_item(tr("In the air"))
	start_option.add_item(tr("On the runway"))
	_add_option(options, tr("Flight controls"), device_option, "Device")
	device_option.item_selected.connect(_refresh_actions.unbind(1))
	_body.add_child(options)
	_controls_hint = Widgets.label("", "SecondaryLabel", true)
	_body.add_child(_controls_hint)
	_body.add_child(Widgets.label(tr("Keyboard actions   ·   P to fly or resume   ·   Esc to pause   ·   R to restart   ·   F8 to leave"), "SecondaryLabel", true))


func _add_option(row: HBoxContainer, title: String, option: OptionButton, node_name: String) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(Widgets.label(title, "SecondaryLabel"))
	option.name = node_name
	option.fit_to_longest_item = false
	option.clip_text = true
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	Widgets.fit_option_popup(option)
	column.add_child(option)
	row.add_child(column)


func _build_actions(shell: VBoxContainer) -> void:
	# Keep the sharing notice with the button, even when the form scrolls.
	var notice := PanelContainer.new()
	notice.theme_type_variation = "Notice"
	notice.add_child(Widgets.label(tr("The host sees your network address. Joining shares your airplane’s position, orientation and motion with the host and other pilots under a pilot number."), "SecondaryLabel", true))
	shell.add_child(notice)
	message_label = Widgets.label("", "SecondaryLabel", true, false)
	message_label.name = "Message"
	message_label.add_theme_color_override("font_color", UiTheme.CAUTION)
	shell.add_child(message_label)
	var actions := Widgets.button_row()
	exit_button = Widgets.button(tr("Exit"), "", "Exit")
	exit_button.pressed.connect(_exit)
	actions.add_child(exit_button)
	join_button = Widgets.button(tr("Join field"), "PrimaryButton", "Join")
	join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_button.pressed.connect(_join)
	actions.add_child(join_button)
	shell.add_child(actions)


func _resize_panel() -> void:
	var available := size - Vector2(40, 40)
	_panel.custom_minimum_size = Vector2(minf(1000.0, available.x), minf(760.0, available.y))
	_body.add_theme_constant_override("separation", 8 if size.y < 820.0 else 16)


func open(directory: String = "", runway: bool = false, device: int = -1, message: String = "") -> void:
	_close()
	directory_edit.text = directory
	start_option.select(1 if runway else 0)
	message_label.text = message
	message_label.visible = not message.is_empty()
	_refresh_devices(device)
	show()
	_screen.open()
	_scroll.scroll_vertical = 0
	set_process(true)
	_process(0.0)


# Wait out menu activation inputs, without requiring a radio's throttle axis to center.
func _process(_delta: float) -> void:
	if Input.is_action_pressed("ui_accept") or Input.is_action_pressed("ui_cancel") \
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	set_process(false)
	_armed = true
	_refresh_actions()
	browse_button.grab_focus()


func _devices_changed(_device: int, _connected: bool) -> void:
	if visible:
		_refresh_devices(_selected_device())


func _refresh_devices(selected: int) -> void:
	device_option.get_popup().hide()
	device_option.clear()
	device_option.add_item(tr("Keyboard"))
	device_option.set_item_metadata(0, -1)
	var index := 0
	for id: int in Input.get_connected_joypads():
		var item := device_option.item_count
		device_option.add_item("%d  ·  %s" % [id, Input.get_joy_name(id)])
		device_option.set_item_metadata(item, id)
		if id == selected:
			index = item
	if selected != -1 and index == 0:
		index = device_option.item_count
		device_option.add_item(tr("Device %d disconnected") % selected)
		device_option.set_item_metadata(index, selected)
		device_option.set_item_disabled(index, true)
	device_option.select(index)
	_refresh_actions()


func _selected_device() -> int:
	return device_option.get_item_metadata(device_option.selected)


func _refresh_actions() -> void:
	var device := _selected_device()
	var missing := device != -1 and device not in Input.get_connected_joypads()
	if missing:
		_controls_hint.text = tr("Choose a connected controller or the keyboard to join.")
	elif device == -1:
		_controls_hint.text = tr("Arrows for pitch and roll   ·   A / D for rudder   ·   W / S for throttle")
	else:
		_controls_hint.text = tr("Configure the controller in Controls first. Center the sticks and lower the throttle.")
	browse_button.disabled = not _armed
	exit_button.disabled = not _armed
	join_button.disabled = not _armed or missing or directory_edit.text.strip_edges().is_empty()


func _browse() -> void:
	if not _armed or _picker != null:
		return
	_picker = FileDialog.new()
	_picker.title = tr("Choose your invitation folder")
	_picker.access = FileDialog.ACCESS_FILESYSTEM
	_picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_picker.use_native_dialog = true
	_picker.exclusive = true
	_picker.dir_selected.connect(_picked)
	_picker.canceled.connect(_dismiss_picker)
	add_child(_picker)
	_picker.popup_centered_ratio(0.75)


func _picked(path: String) -> void:
	_dismiss_picker()
	directory_edit.text = path
	_refresh_actions()


func _dismiss_picker() -> void:
	if _picker != null:
		_picker.dir_selected.disconnect(_picked)
		_picker.canceled.disconnect(_dismiss_picker)
		_picker.queue_free()
		_picker = null


func _join() -> void:
	_refresh_actions()
	if join_button.disabled or _picker != null:
		return
	_close()
	join_requested.emit(directory_edit.text.strip_edges(), start_option.selected == 1, _selected_device())


func _exit() -> void:
	if not _armed or _picker != null:
		return
	_close()
	exit_requested.emit()


func _close() -> void:
	_armed = false
	set_process(false)
	_dismiss_picker()
	_screen.close(false)
	_screen.set_active(false)
	hide()
