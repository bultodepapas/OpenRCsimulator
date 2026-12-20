## F4U-20-R3: a static gallery. Browsing and keyboard focus never request a 3D model.
## UI-40c: a try-on panel at the bottom-left, beside the model: choosing a paint applies it while the panel stays
## open, so the pilot compares paints on the aircraft itself; Done or Escape closes it.
extends CanvasLayer
const Screen = preload("res://ui/screen.gd")
const Widgets = preload("res://ui/widgets.gd")
const UiTheme = preload("res://ui/ui_theme.gd")
signal selected(id: String)
signal save_retry_requested
signal retry_requested
signal favorite_changed(id: Variant)
signal close_requested
signal create_skin_requested
signal load_skin_requested
var buttons: Array[Button] = []
var cancel_button: Button
var favorite_button: Button
var panel: PanelContainer
var scroll: ScrollContainer
var grid: GridContainer
var _screen: Control
var _selected_index := 0
var _priority := Widgets.GalleryFocus.new()
var _chosen := false
var _images: Dictionary[int, TextureRect] = {}
var _paths: Dictionary[int, String] = {}
var _previews: Dictionary = {}
var _pending: Array[int] = []
var _labels: Dictionary[int, Label] = {}
var _font_size := -1
var _focus_columns := 0
var _shell: VBoxContainer
var _backdrop: ColorRect
var _inspect: Button
var _skin_actions: Array[Button] = []
var _current := ""
var _favorite_id: Variant
var _choice_labels: Dictionary[int, String] = {}
var _scroll_body: VBoxContainer
var _save_retry: Button
var _preview_status: Label
var _retry_current := false

func _init(choices: Array = [], current := "", aircraft_name := "", previews: Dictionary = {}, shared_theme: Theme = null,
		custom_skins := false, favorite_id: Variant = null) -> void:
	name = "LiveryPicker"
	layer = 12
	_previews = previews
	_screen = Screen.mount(self, "Modal", shared_theme)
	_font_size = _screen.theme.get_font_size("font_size", "Button")
	_screen.escape_before_gui = true
	_screen.close_requested.connect(func() -> void: close_requested.emit())
	_backdrop = _screen.dim(0.18) # keep the model readable: this is a try-on panel, not a page over the scene
	panel = PanelContainer.new()
	panel.name = "PaintPanel"
	panel.theme_type_variation = "Card"
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_screen.add_child(panel)
	var shell := VBoxContainer.new()
	_shell = shell
	shell.add_theme_constant_override("separation", 12)
	panel.add_child(shell)
	shell.add_child(Widgets.label("Change skin", "TitleLabel", true))
	shell.add_child(Widgets.label(aircraft_name, "SectionLabel", true, false))
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	shell.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	# A few pixels under the last row: fractional scroll positions must still reveal the whole last card.
	_scroll_body = VBoxContainer.new()
	var scroll_body := _scroll_body
	scroll_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_body.add_theme_constant_override("separation", 0)
	scroll.add_child(scroll_body)
	scroll_body.add_child(grid)
	scroll_body.add_child(Widgets.gap(4))
	for index in choices.size():
		var choice: Dictionary = choices[index]
		var active: bool = choice.id == current or current.is_empty() and index == 0
		if active:
			_selected_index = index
			_current = str(choice.id)
		_choice_labels[index] = str(choice.label)
		var button := Widgets.button(str(choice.label), "", "Skin_" + str(choice.id))
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.tooltip_text = str(choice.label)
		button.set_meta("livery_id", str(choice.id))
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", _font_size)
		button.clip_text = false
		var path := str(choice.get("thumbnail", ""))
		if path.is_empty():
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.resized.connect(_fit_named_choice.bind(button))
			button.theme_changed.connect(_fit_named_choice.bind(button))
		else:
			_paths[index] = path
			_add_thumbnail(index, button, str(choice.label))
		button.pressed.connect(_choose.bind(str(choice.id)))
		_priority.watch(button, index)
		grid.add_child(button)
		buttons.append(button)
	if custom_skins:
		var actions := HFlowContainer.new()
		shell.add_child(actions)
		var create := Widgets.button("Create a skin", "", "CreateSkin")
		create.pressed.connect(func() -> void: create_skin_requested.emit())
		actions.add_child(create)
		var import_skin := Widgets.button("Load new skin…", "", "LoadSkin")
		import_skin.pressed.connect(func() -> void: load_skin_requested.emit())
		actions.add_child(import_skin)
		_skin_actions.assign([create, import_skin])
	_preview_status = Widgets.label("", "SecondaryLabel", true)
	_preview_status.name = "PaintPreviewStatus"
	_preview_status.hide()
	shell.add_child(_preview_status)
	_save_retry = Widgets.button("", "", "RetryPaintSave")
	_save_retry.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_save_retry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_retry.accessibility_live = 2
	_save_retry.hide()
	_save_retry.pressed.connect(func() -> void: save_retry_requested.emit())
	shell.add_child(_save_retry)
	var footer := HBoxContainer.new()
	shell.add_child(footer)
	favorite_button = Widgets.button("", "", "FavoritePaint")
	favorite_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	favorite_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	favorite_button.tooltip_text = "Set a favorite to use this paint at startup. Without a favorite, the game picks a random paint."
	favorite_button.disabled = choices.is_empty()
	favorite_button.pressed.connect(func() -> void: favorite_changed.emit(null if _favorite_id == _current else _current))
	footer.add_child(favorite_button)
	cancel_button = Widgets.button("Done", "PrimaryButton", "Done")
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.pressed.connect(func() -> void: close_requested.emit())
	footer.add_child(cancel_button)
	_favorite_id = null if favorite_id == null else _card_id(favorite_id)
	for index in buttons.size():
		_update_card(index)
	_update_favorite_button()
	_screen.resized.connect(_resize)
	_screen.theme_changed.connect(_resize)
	grid.sort_children.connect(_reveal_focused_choice, CONNECT_DEFERRED)
	scroll.resized.connect(_reveal_focused_choice, CONNECT_DEFERRED)
	if _images.is_empty():
		grid.minimum_size_changed.connect(_resize)
		panel.minimum_size_changed.connect(_resize)

func enable_inspection(step: Callable, pointer := Callable()) -> void:
	if pointer.is_valid():
		_backdrop.gui_input.connect(pointer)
	_inspect = Widgets.button("View", "", "InspectPaint")
	_inspect.tooltip_text = tr("Cycle camera")
	_inspect.accessibility_name = _inspect.tooltip_text
	_inspect.pressed.connect(step)
	var footer := favorite_button.get_parent()
	footer.add_child(_inspect)
	footer.move_child(_inspect, 0)


func showcase_area() -> Rect2:
	var left := maxf((panel.get_rect().end.x + 16.0) / maxf(1.0, _screen.size.x), 0.36)
	return Rect2(left, 0.1, 0.97 - left, 0.8)


func _fit_named_choice(button: Button) -> void:
	# The grid truncates fractional row minima but draws each button at a whole
	# pixel height. Round each row so even the last skin can scroll fully into view.
	button.custom_minimum_size.y = ceilf(button.get_minimum_size().y)

func _reveal_focused_choice() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and focused.get_parent() == grid:
		_reveal(focused)


## ensure_control_visible works in whole pixels; fractional layouts can leave a card a pixel short.
func _reveal(control: Control) -> void:
	scroll.ensure_control_visible(control)
	var overflow := control.get_global_rect().end.y - scroll.get_global_rect().end.y
	if overflow > 0.0:
		scroll.scroll_vertical += ceili(overflow)

func _add_thumbnail(index: int, button: Button, caption: String) -> void:
	# The native button keeps its accessible name. The visible caption wraps below the image.
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color.TRANSPARENT)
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
	var label := Widgets.label(caption, "", true, false)
	label.add_theme_font_size_override("font_size", _font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(label)
	_labels[index] = label
	# Whole pixels: the grid truncates fractional row minima, which would cut the last card by a pixel.
	content.minimum_size_changed.connect(func() -> void: button.custom_minimum_size.y = ceilf(content.get_combined_minimum_size().y + 16))

func _ready() -> void:
	_resize()
	_focus_selected.call_deferred()
	for index: int in _paths:
		if _previews.has(_paths[index]): _images[index].texture = _previews[_paths[index]]
		else: _pending.append(index)
	if not _pending.is_empty(): get_tree().process_frame.connect(_load_next_preview, CONNECT_ONE_SHOT)

func _load_next_preview() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or _pending.is_empty(): return
	# One small texture per frame: opening the gallery never synchronously uploads
	# thirteen textures. Home owns a bounded cache for reopening this aircraft's gallery.
	# A scroll or keyboard jump changes priority without starting another loader.
	var index := _selected_index
	if not _pending.has(index):
		index = _priority.target(buttons, get_viewport())
	if not _pending.has(index):
		index = _pending.front()
		var visible_area := scroll.get_global_rect()
		for candidate in _pending:
			if visible_area.intersects(buttons[candidate].get_global_rect()):
				index = candidate
				break
	_pending.erase(index)
	var texture := load(_paths[index]) as Texture2D
	_images[index].texture = texture
	_previews[_paths[index]] = texture
	if not _pending.is_empty(): get_tree().process_frame.connect(_load_next_preview, CONNECT_ONE_SHOT)

func _focus_selected() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	await get_tree().process_frame
	if not is_inside_tree() or is_queued_for_deletion(): return
	if buttons.is_empty(): cancel_button.grab_focus()
	else:
		buttons[_selected_index].grab_focus()
		_reveal(buttons[_selected_index])
		# Wrapped captions settle a layout pass later in the narrower try-on panel.
		await get_tree().process_frame
		if is_inside_tree() and not is_queued_for_deletion() and buttons[_selected_index].has_focus():
			_reveal(buttons[_selected_index])

func _resize() -> void:
	if not is_inside_tree(): return
	var available := _screen.size - Vector2(48, 48)
	_shell.add_theme_constant_override("separation", 6 if available.y < 760.0 else 12)
	# UI-40c: about half the width at most, anchored bottom-left so the model stays visible to the right.
	var max_width := maxf(available.x * 0.5, minf(available.x * 0.74, 560.0 * UiTheme.text_scale))
	if _images.is_empty():
		grid.columns = 1
		panel.custom_minimum_size = Vector2(minf(minf(560 * UiTheme.text_scale, max_width), available.x),
			minf(available.y, ceilf(panel.get_minimum_size().y + _scroll_body.get_combined_minimum_size().y)))
	else:
		panel.custom_minimum_size = Vector2(minf(880, max_width), available.y)
		grid.columns = (4 if panel.custom_minimum_size.x >= 760 else 3) if UiTheme.text_scale < 1.5 else 2
		for picture: TextureRect in _images.values():
			picture.custom_minimum_size.y = 84 if UiTheme.text_scale < 1.5 else 56
	panel.offset_left = 24.0
	panel.offset_right = 24.0 + panel.custom_minimum_size.x
	panel.offset_bottom = -24.0
	panel.offset_top = -24.0 - panel.custom_minimum_size.y
	# Theme replacement also happens on a live viewport/compact-layout change.
	# Explicit card font overrides must follow it, not retain the opening size.
	var font_size := _screen.theme.get_font_size("font_size", "Button")
	if _font_size != font_size:
		_font_size = font_size
		for button in buttons:
			button.add_theme_font_size_override("font_size", font_size)
		for label: Label in _labels.values():
			label.add_theme_font_size_override("font_size", font_size)
	if _focus_columns != grid.columns:
		_focus_columns = grid.columns
		_sync_focus()

func _sync_focus() -> void:
	var footer: Array[Button] = _skin_actions.duplicate()
	if _save_retry.visible: footer.append(_save_retry)
	if _inspect != null: footer.append(_inspect)
	if not favorite_button.disabled:
		footer.append(favorite_button)
	footer.append(cancel_button)
	for index in buttons.size():
		var button := buttons[index]
		button.focus_neighbor_left = button.get_path_to(buttons[index - 1] if index % grid.columns > 0 else button)
		button.focus_neighbor_right = button.get_path_to(buttons[index + 1] if index % grid.columns < grid.columns - 1 and index + 1 < buttons.size() else button)
		button.focus_neighbor_top = button.get_path_to(buttons[index - grid.columns] if index >= grid.columns else button)
		button.focus_neighbor_bottom = button.get_path_to(buttons[index + grid.columns] if index + grid.columns < buttons.size() else footer[0])
		button.focus_previous = button.get_path_to(buttons[index - 1] if index > 0 else cancel_button)
		button.focus_next = button.get_path_to(buttons[index + 1] if index + 1 < buttons.size() else footer[0])
	for index in footer.size():
		footer[index].focus_next = footer[index].get_path_to(footer[index + 1] if index + 1 < footer.size() else buttons[0] if not buttons.is_empty() else footer[0])
		footer[index].focus_previous = footer[index].get_path_to(footer[index - 1] if index > 0 else buttons.back() if not buttons.is_empty() else cancel_button)
	if not buttons.is_empty():
		favorite_button.focus_neighbor_right = favorite_button.get_path_to(cancel_button)
		cancel_button.focus_neighbor_left = cancel_button.get_path_to(favorite_button)
		cancel_button.focus_neighbor_top = cancel_button.get_path_to(buttons.back())
		cancel_button.focus_next = cancel_button.get_path_to(buttons[0])

func _choose(id: String) -> void:
	if id == _current:
		if _retry_current:
			retry_requested.emit()
		return
	selected.emit(id)


## The first card can represent the empty factory paint.
func preview_card() -> int:
	if buttons.is_empty(): return -1
	var index := _priority.target(buttons, get_viewport())
	if index >= 0 and index != _selected_index:
		return index
	return (_selected_index + 1) % buttons.size() if buttons.size() > 1 else -1


## Pressing the active card retries only a failed preview.
func set_preview_state(state: String) -> void:
	_preview_status.accessibility_live = 2 if state == "failed" else 1
	_preview_status.text = "Loading aircraft preview…" if state == "loading" else "Aircraft preview could not be loaded."
	_preview_status.visible = state != "ready"
	var failed := state == "failed"
	if _retry_current != failed and not buttons.is_empty():
		_retry_current = failed
		_update_card(_selected_index)


## A save retry writes the active settings without trying on a paint or toggling its favorite again.
func set_save_error(error: Error) -> void:
	var failed := error != OK
	var was_visible := _save_retry.visible
	if failed:
		_save_retry.text = tr("Could not save settings (error %d).") % error + " " + tr("Retry save")
		_save_retry.accessibility_name = _save_retry.text
	elif is_inside_tree() and _save_retry.has_focus() and not buttons.is_empty():
		buttons[_selected_index].grab_focus()
	_save_retry.visible = failed
	if was_visible != failed and is_inside_tree():
		_sync_focus()


func set_favorite(id: Variant) -> void:
	var previous: Variant = _favorite_id
	_favorite_id = null if id == null else _card_id(id)
	for index in buttons.size():
		var paint: String = buttons[index].get_meta("livery_id")
		if paint == previous or paint == _favorite_id:
			_update_card(index)
	_update_favorite_button()


## Aircraft rendering identifies the factory scheme as "" even when its catalog card has a named ID.
func _card_id(id: String) -> String:
	return str(buttons[0].get_meta("livery_id")) if id.is_empty() and not buttons.is_empty() else id


## Only the previous and current cards change appearance. Keep the pilot's focus and scroll position.
func mark_selected(id: String) -> void:
	var next := _card_id(id)
	if next == _current:
		return
	for index in buttons.size():
		if buttons[index].get_meta("livery_id") == next:
			var previous := _selected_index
			_current = next
			_selected_index = index
			_update_card(previous)
			_update_card(index)
			_update_favorite_button()
			return


func _update_favorite_button() -> void:
	favorite_button.text = "Remove favorite" if _favorite_id == _current else "Add favorite"


func _update_card(index: int) -> void:
	var button := buttons[index]
	var paint: String = button.get_meta("livery_id")
	var active := paint == _current
	var favorite: bool = paint == _favorite_id
	button.theme_type_variation = "PrimaryButton" if active else ""
	var label: String = _choice_labels[index]
	var caption := ("★ " if favorite else "") + label
	var selected_text := tr("Retry") if _retry_current else tr("Selected")
	button.text = caption + ("\n" + selected_text if active else "")
	button.accessibility_name = label + (" · " + tr("Favorite") if favorite else "") + (" · " + selected_text if active else "")
	if _labels.has(index):
		_labels[index].text = ("✓ " if active else "") + caption + (" · " + selected_text if active and _retry_current else "")
