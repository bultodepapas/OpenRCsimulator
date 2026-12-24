## Home's card for something the pilot adds to the airplane: one row that adds it with a press, and options that open in
## place. The parachutes (home_parachutes.gd) and the smoke (home_smoke.gd) are two of these.
## Home owns placement (home.gd `_place_extras`): beside the airplane the options open inside the card; where there is
## no room the card is a row on the Flight page and the options open in a dialog.
extends PanelContainer

const Widgets := preload("res://ui/widgets.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const KeyLabels := preload("res://ui/key_labels.gd")

signal opened_changed

var row: Button
var remove_button: Button
## Beside the airplane (true) or a row on the Flight page (false).
var in_place := true

var _aircraft_id := ""
var _open := false
var _stack := VBoxContainer.new()
var _options := VBoxContainer.new()
var _heading: Label
var _row_icon: Control
var _row_glyph: RowMark
var _icon_space := ImageTexture.new()
var _dialog: AcceptDialog
var _dialog_name := ""
var _dialog_title := ""
var _scroll: ScrollContainer


## The row, its drawn icon, and the head of the options. Each card adds its own options after this.
func _build(card_name: String, row_name: String, icon: Control, heading: String, remove_name: String) -> void:
	name = card_name
	theme_type_variation = "Card"
	_stack.name = card_name.trim_suffix("s") + "Rows"
	add_child(_stack)
	row = _choice(_stack, row_name, "")
	row.pressed.connect(_press_row)
	row.icon = _icon_space
	_row_icon = icon
	_row_icon.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	row.add_child(_row_icon)
	_row_glyph = RowMark.new()
	row.add_child(_row_glyph)

	_options.name = card_name.trim_suffix("s") + "Options"
	_options.add_theme_constant_override("separation", 2)
	_options.hide()
	_stack.add_child(_options)
	var head := HBoxContainer.new()
	_heading = Widgets.label(heading, "SectionLabel")
	_heading.uppercase = true
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_heading)
	remove_button = Widgets.button("Remove", "QuietButton", remove_name)
	remove_button.pressed.connect(remove)
	head.add_child(remove_button)
	_options.add_child(head)


# --- What each card answers ---

## Is it on the airplane now?
func _added() -> bool:
	return false


func _press_row() -> void:
	pass


func remove() -> void:
	pass


## Reads the saved choice again.
func reload() -> void:
	pass


## Buttons that take Home's responsive font and height.
func rows() -> Array[Button]:
	return [row, remove_button]


func small_texts() -> Array[Label]:
	return []


## Takes the focus when the options open.
func _first_option() -> Control:
	return remove_button


# --- Shared behavior ---

## The airplane Home shows, or "" while another kind of vehicle is selected: those have no card.
func show_aircraft(id: String) -> void:
	if id != _aircraft_id:
		_aircraft_id = id
		_set_open(false)
		reload()


func offered() -> bool:
	return not _aircraft_id.is_empty()


func _choice(parent: Control, node_name: String, glyph: String) -> Button:
	var button := Widgets.button("", "HomeChoice", node_name)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # built with tr()
	if not glyph.is_empty():
		Widgets.mark_row(button, glyph)
	parent.add_child(button)
	return button


func is_open() -> bool:
	return _open


func close_options() -> void:
	var restore := _open and _options.is_visible_in_tree() and _options.is_ancestor_of(get_viewport().gui_get_focus_owner()) \
		if is_inside_tree() and get_viewport().gui_get_focus_owner() != null else false
	_set_open(false)
	if restore:
		row.grab_focus()


## The options keep their own wrapping: Home wraps every text of a page, which would crush this card's buttons.
func owns_layout(control: Control) -> bool:
	return _options.is_ancestor_of(control) or (_dialog != null and _dialog.is_ancestor_of(control))


func set_in_place(value: bool) -> void:
	if value == in_place:
		return
	_set_open(false)
	in_place = value
	if value:
		remove_theme_stylebox_override("panel")
	else:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new()) # the Flight page already is a panel of rows


func _set_open(value: bool) -> void:
	value = value and _added()
	if value == _open:
		return
	_open = value
	if in_place:
		row.visible = not value
		_options.visible = value
	elif value:
		_open_dialog()
	else:
		_close_dialog()
	opened_changed.emit()


func _open_dialog() -> void:
	if _dialog == null:
		_dialog = AcceptDialog.new()
		_dialog.name = _dialog_name
		_dialog.exclusive = true
		_scroll = ScrollContainer.new()
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_scroll.follow_focus = true
		_dialog.add_child(_scroll)
		_dialog.visibility_changed.connect(func() -> void:
			if not _dialog.visible: _set_open(false))
		add_child(_dialog)
	_dialog.title = tr(_dialog_title)
	_dialog.ok_button_text = tr("Close")
	_options.reparent(_scroll, false)
	_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_options.show()
	var width := int(440 * UiTheme.text_scale)
	_dialog.popup_centered_clamped(Vector2i(width, 400), 0.84)
	_first_option().grab_focus()
	# The wrapped texts know their height only at the dialog's real width.
	await get_tree().process_frame
	if _dialog.visible:
		var frame := _dialog.size.y - int(_scroll.size.y)
		_dialog.popup_centered_clamped(Vector2i(width, int(_options.get_combined_minimum_size().y) + frame), 0.84)


func _close_dialog() -> void:
	if _options.get_parent() != _stack:
		_options.reparent(_stack, false)
	_options.hide()
	if _dialog != null and _dialog.visible:
		_dialog.hide()


static func _after(values: Array, value: Variant) -> Variant:
	return values[(values.find(value) + 1) % values.size()]


## The button's own icon slot reserves the width, so its text wraps beside the drawn icon. The text sets the height.
func _place_row_icon() -> void:
	var room := Vector2i(ceili(_row_icon.custom_minimum_size.x), 1)
	if room.x > 0 and _icon_space.get_width() != room.x:
		_icon_space.set_image(Image.create_empty(room.x, 1, false, Image.FORMAT_RGBA8))
	var left := row.get_theme_stylebox("normal").content_margin_left
	_row_icon.offset_left = left
	_row_icon.offset_right = left + room.x


## Row glyphs of widgets.gd plus "add" (a plus) and "" (nothing).
class RowMark extends Widgets.RowGlyph:
	func _draw() -> void:
		if kind == "add":
			var c := size * 0.5
			var color := get_theme_color("font_color", "Button")
			draw_line(c - Vector2(6, 0), c + Vector2(6, 0), color, 2.0)
			draw_line(c - Vector2(0, 6), c + Vector2(0, 6), color, 2.0)
		elif not kind.is_empty():
			super()
