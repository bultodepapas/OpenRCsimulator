## MGS-16: the Variants try-on panel. Lists the shape variants of the selected airframe (each its own catalog aircraft
## with its own model and flight data) as picture cards, bottom-left beside the model like the paint gallery.
## Choosing a card selects that aircraft at once and the panel stays open, so the pilot compares variants on the model
## itself; Done or Escape closes it. Thumbnails load one per frame. Only selection changes the model.
extends CanvasLayer
const Screen = preload("res://ui/screen.gd")
const Widgets = preload("res://ui/widgets.gd")
const UiTheme = preload("res://ui/ui_theme.gd")
signal selected(id: String)
signal retry_requested(id: String)
signal close_requested
var buttons: Array[Button] = []
var done_button: Button
var panel: PanelContainer
var grid: GridContainer
var _screen: Control
var _shell: VBoxContainer
var _scroll: ScrollContainer
var _current := ""
var _preview_status: Label
var _retry_current := false
var _labels: Dictionary[int, Label] = {}
var _captions: Dictionary[int, String] = {}
var _images: Dictionary[int, TextureRect] = {}
var _paths: Dictionary[int, String] = {}
var _pending: Array[int] = []
var _columns := 0
var _priority := Widgets.GalleryFocus.new()


## `choices`: [{id, label, summary?, thumbnail?}] in display order; `current` is the selected aircraft.
func _init(choices: Array = [], current := "", family_name := "", shared_theme: Theme = null) -> void:
	name = "VariantPicker"
	layer = 12
	_current = current
	_screen = Screen.mount(self, "Modal", shared_theme)
	_screen.escape_before_gui = true
	_screen.close_requested.connect(func() -> void: close_requested.emit())
	_screen.dim(0.18) # keep the model readable: a try-on panel, not a page over the scene
	panel = PanelContainer.new()
	panel.name = "VariantPanel"
	panel.theme_type_variation = "Card"
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_screen.add_child(panel)
	_shell = VBoxContainer.new()
	_shell.add_theme_constant_override("separation", 12)
	panel.add_child(_shell)
	_shell.add_child(Widgets.label("Variants", "TitleLabel", true))
	_shell.add_child(Widgets.label(family_name, "SectionLabel", true, false))
	_shell.add_child(Widgets.label("Each variant is its own airplane: its own wing, model and estimated flight data.",
		"SecondaryLabel", true))
	_preview_status = Widgets.label("", "SecondaryLabel", true)
	_preview_status.name = "VariantPreviewStatus"
	_preview_status.hide()
	_shell.add_child(_preview_status)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_shell.add_child(_scroll)
	grid = GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_scroll.add_child(grid)
	for index in choices.size():
		var choice: Dictionary = choices[index]
		var button := Widgets.button("", "", "Variant_" + str(choice.id))
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.set_meta("variant_id", str(choice.id))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = str(choice.get("summary", choice.label))
		_captions[index] = str(choice.label)
		_add_card(index, button, str(choice.get("summary", "")))
		var path := str(choice.get("thumbnail", ""))
		if not path.is_empty() and ResourceLoader.exists(path):
			_paths[index] = path
		button.pressed.connect(_choose.bind(str(choice.id)))
		_priority.watch(button, index)
		grid.add_child(button)
		buttons.append(button)
	var footer := HBoxContainer.new()
	_shell.add_child(footer)
	done_button = Widgets.button("Done", "PrimaryButton", "Done")
	done_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done_button.pressed.connect(func() -> void: close_requested.emit())
	footer.add_child(done_button)
	for index in buttons.size():
		_update_card(index)
	_screen.resized.connect(_resize)
	_screen.theme_changed.connect(_resize)


func _add_card(index: int, button: Button, summary: String) -> void:
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 8
	content.offset_right = -8
	content.offset_top = 8
	content.offset_bottom = -8
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(picture)
	_images[index] = picture
	var label := Widgets.label("", "", true, false)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(label)
	_labels[index] = label
	if not summary.is_empty():
		var detail := Widgets.label(summary, "SecondaryLabel", true, false)
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(detail)
	# Whole pixels: the grid truncates fractional row minima, which would cut the last card by a pixel.
	content.minimum_size_changed.connect(func() -> void: button.custom_minimum_size.y = ceilf(content.get_combined_minimum_size().y + 16))


func _ready() -> void:
	_resize()
	for index: int in _paths:
		_pending.append(index)
	if not _pending.is_empty():
		get_tree().process_frame.connect(_load_next_thumbnail, CONNECT_ONE_SHOT)
	_focus_current.call_deferred()


func _load_next_thumbnail() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or _pending.is_empty():
		return
	var index := _priority.target(buttons, get_viewport())
	if not _pending.has(index):
		index = _pending.front()
	_pending.erase(index)
	_images[index].texture = load(_paths[index]) as Texture2D
	if not _pending.is_empty():
		get_tree().process_frame.connect(_load_next_thumbnail, CONNECT_ONE_SHOT)


func _focus_current() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	for button in buttons:
		if button.get_meta("variant_id") == _current:
			button.grab_focus()
			return
	done_button.grab_focus()


func _resize() -> void:
	if not is_inside_tree():
		return
	var available := _screen.size - Vector2(48, 48)
	var max_width := maxf(available.x * 0.5, minf(available.x * 0.74, 560.0 * UiTheme.text_scale))
	panel.custom_minimum_size = Vector2(minf(820.0, max_width), minf(available.y, 640.0 * maxf(UiTheme.text_scale, 1.0)))
	grid.columns = (3 if panel.custom_minimum_size.x >= 700.0 else 2) if UiTheme.text_scale < 1.5 else 1
	for picture: TextureRect in _images.values():
		picture.custom_minimum_size.y = 110 if UiTheme.text_scale < 1.5 else 72
	panel.offset_left = 24.0
	panel.offset_right = 24.0 + panel.custom_minimum_size.x
	panel.offset_bottom = -24.0
	panel.offset_top = -24.0 - panel.custom_minimum_size.y
	if _columns != grid.columns:
		_columns = grid.columns
		_sync_focus()


func _sync_focus() -> void:
	var columns := grid.columns
	for index in buttons.size():
		var button := buttons[index]
		button.focus_neighbor_left = button.get_path_to(buttons[index - 1] if index % columns > 0 else button)
		button.focus_neighbor_right = button.get_path_to(buttons[index + 1] if index % columns < columns - 1 and index + 1 < buttons.size() else button)
		button.focus_neighbor_top = button.get_path_to(buttons[index - columns] if index >= columns else button)
		button.focus_neighbor_bottom = button.get_path_to(buttons[index + columns] if index + columns < buttons.size() else done_button)
	if not buttons.is_empty():
		done_button.focus_neighbor_top = done_button.get_path_to(buttons.back())


func _choose(id: String) -> void:
	if id != _current:
		selected.emit(id)
	elif _retry_current:
		retry_requested.emit(id)


func preview_variant() -> String:
	var index := _priority.target(buttons, get_viewport())
	if index < 0:
		return ""
	var id := str(buttons[index].get_meta("variant_id"))
	return id if id != _current else ""


func set_preview_state(state: String) -> void:
	_preview_status.accessibility_live = 2 if state == "failed" else 1
	_preview_status.text = "Loading aircraft preview…" if state == "loading" else "Aircraft preview could not be loaded."
	_preview_status.visible = state != "ready"
	var failed := state == "failed"
	if failed != _retry_current:
		_retry_current = failed
		for index in buttons.size():
			if buttons[index].get_meta("variant_id") == _current:
				_update_card(index)
				break


## Marks the active card after the aircraft changed. Keeps the pilot's focus and scroll position.
func mark_selected(id: String) -> void:
	if id == _current:
		return
	var previous := _current
	_current = id
	for index in buttons.size():
		var card := str(buttons[index].get_meta("variant_id"))
		if card == previous or card == id:
			_update_card(index)


func _update_card(index: int) -> void:
	var button := buttons[index]
	var active: bool = button.get_meta("variant_id") == _current
	button.theme_type_variation = "PrimaryButton" if active else ""
	var caption := _captions[index]
	var selected_text := tr("Retry") if _retry_current else tr("Selected")
	button.accessibility_name = caption + (" · " + selected_text if active else "")
	_labels[index].text = ("✓ " if active else "") + caption + (" · " + selected_text if active and _retry_current else "")
