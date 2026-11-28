## Isolated OSD layout draft. The parent owns settings persistence and supplies its
## accepted value again after saving. Editing never reads live telemetry.
extends VBoxContainer

signal layout_changed(layouts: Dictionary)

const FlightOsd := preload("res://render/fpv/osd/flight_osd.gd")
const Profiles := preload("res://render/fpv/osd/osd_profiles.gd")
const Layout := Profiles.Layout
const PREVIEW_TIME_S := 375.0
const READINGS := {tas_mps = 25.0, eas_mps = 23.0, groundspeed_mps = 18.0,
	heading_deg = 30.0, course_deg = 34.0, climb_mps = 1.5, pack_current_a = 9.0,
	pack_power_w = 133.2, used_mah = 415.0, instant_mah_km = 138.9,
	gimbal = {mode = "manual", achieved_deg = Vector2(12, -8)},
	agl_m = 64.0, local_alt_m = -12.0, pack_voltage_v = 14.8, throttle_ratio = 0.61}

var _profile := "off"
var _screen := 1
var _units := "metric"
var _saved := {}
var _drafts := {}
var _selected := ""
var _refreshing := false
var _elements: OptionButton
var _visible_item: CheckButton
var _x: SpinBox
var _y: SpinBox
var _margin: SpinBox
var _scale: SpinBox
var _preview: FlightOsd
var _guides: Control
var _problems: Label
var _apply: Button


func _ready() -> void:
	var preview_title := Label.new()
	preview_title.text = tr("Layout preview · sample readings")
	add_child(preview_title)
	var panel := ColorRect.new()
	panel.color = Color(0.08, 0.12, 0.16)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(210, 210)
	panel.clip_contents = true
	add_child(panel)
	_preview = FlightOsd.new()
	panel.add_child(_preview)
	_preview.set_source(func() -> Dictionary: return READINGS)
	_guides = Control.new()
	panel.add_child(_guides)
	_guides.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guides.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guides.draw.connect(_draw_guides)
	_preview.resized.connect(_present)
	visibility_changed.connect(_present)
	var items := HFlowContainer.new()
	add_child(items)
	_elements = OptionButton.new()
	_elements.name = "Element"
	items.add_child(_elements)
	_elements.item_selected.connect(_choose)
	_visible_item = CheckButton.new()
	_visible_item.name = "ShowElement"
	_visible_item.text = tr("Show element")
	items.add_child(_visible_item)
	_visible_item.toggled.connect(func(value: bool) -> void: _edit_item("visible", value))
	var placement := HFlowContainer.new()
	add_child(placement)
	_x = _spinner(placement, "Column", 0, Layout.GRID.x - 1, func(value: float) -> void: _edit_item("x", int(value)))
	_y = _spinner(placement, "Row", 0, Layout.GRID.y - 1, func(value: float) -> void: _edit_item("y", int(value)))
	_margin = _spinner(placement, "Margin %", 0, Layout.MAX_MARGIN, func(value: float) -> void: _edit_page("margin", int(value)))
	_scale = _spinner(placement, "Text %", Layout.MIN_SCALE, Layout.MAX_SCALE, func(value: float) -> void: _edit_page("scale", int(value)))
	_problems = Label.new()
	_problems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_problems)
	var actions := HFlowContainer.new()
	add_child(actions)
	var reset := Button.new()
	reset.text = tr("Reset screen")
	actions.add_child(reset)
	reset.pressed.connect(reset_screen)
	_apply = Button.new()
	_apply.text = tr("Apply layout")
	actions.add_child(_apply)
	_apply.pressed.connect(apply_layout)
	_refresh()


func _spinner(parent: Control, caption: String, low: int, high: int, changed: Callable) -> SpinBox:
	var group := HBoxContainer.new()
	parent.add_child(group)
	var label := Label.new()
	label.text = tr(caption)
	group.add_child(label)
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.step = 1.0
	box.tooltip_text = tr(caption)
	group.add_child(box)
	box.value_changed.connect(changed)
	return box


func configure(profile: String, screen: int, units: String, layouts: Dictionary = {}) -> bool:
	if not Profiles.valid_config(profile, screen, units) or not Profiles.valid_layouts(layouts):
		return false
	_saved = layouts.duplicate(true)
	_profile = profile
	_screen = screen
	_units = units
	var key := Layout.page_key(profile, screen)
	if _drafts.has(key) and _drafts[key] == Layout.page(_saved, profile, screen):
		_drafts.erase(key)
	visible = profile != "off"
	if is_node_ready():
		_refresh()
	return true


func _page() -> Dictionary:
	return _drafts.get(Layout.page_key(_profile, _screen), Layout.page(_saved, _profile, _screen))


func _set_page(page: Dictionary) -> void:
	var key := Layout.page_key(_profile, _screen)
	if page == Layout.page(_saved, _profile, _screen):
		_drafts.erase(key)
	else:
		_drafts[key] = page
	_refresh()


func _edit_item(key: String, value: Variant) -> void:
	if _refreshing or _profile == "off" or _selected.is_empty():
		return
	var page := _page().duplicate(true)
	var items: Dictionary = page.get("items", {})
	var item: Dictionary = items.get(_selected, {})
	item[key] = value
	items[_selected] = item
	page.items = items
	_set_page(page)


func _edit_page(key: String, value: int) -> void:
	if _refreshing or _profile == "off":
		return
	var page := _page().duplicate(true)
	page[key] = value
	_set_page(page)


func reset_screen() -> void:
	if _profile != "off":
		_set_page({})


## A failed write leaves the same draft available for retry.
func apply_layout() -> void:
	if _profile == "off" or not _drafts.has(Layout.page_key(_profile, _screen)):
		return
	var next := Layout.with_page(_saved, _profile, _screen, _page())
	if Profiles.valid_layouts(next):
		layout_changed.emit(next)


func _choose(index: int) -> void:
	if _profile == "off" or index < 0 or index >= _elements.item_count:
		return
	_selected = str(_elements.get_item_metadata(index))
	_refresh()


func _refresh() -> void:
	if _profile == "off":
		hide()
		return
	_refreshing = true
	var page := _page()
	var ids: Array = Layout.element_ids(_profile)
	if _selected not in ids:
		_selected = Layout.SCREENS[_profile][_screen - 1][0]
	_elements.clear()
	for id: String in ids:
		_elements.add_item(tr(Layout.LABELS[id]))
		_elements.set_item_metadata(_elements.item_count - 1, id)
	_elements.select(ids.find(_selected))
	_visible_item.set_pressed_no_signal(_selected in Layout.visible_ids(_profile, _screen, page))
	var rect := Layout.footprint(_profile, _selected, page, Layout.WIDTHS[_selected])
	_x.set_value_no_signal(rect.position.x)
	_y.set_value_no_signal(rect.position.y)
	_margin.set_value_no_signal(page.get("margin", Layout.DEFAULT_MARGIN))
	_scale.set_value_no_signal(page.get("scale", Layout.DEFAULT_SCALE))
	var issues := Layout.problems(_profile, _screen, page)
	_problems.text = "\n".join(issues)
	_problems.visible = not issues.is_empty()
	_apply.disabled = not issues.is_empty() or not _drafts.has(Layout.page_key(_profile, _screen))
	_preview.configure_preview(_profile, _screen, _units, page)
	_present()
	_refreshing = false


func _present() -> void:
	if _profile != "off" and _preview.is_inside_tree() and is_visible_in_tree():
		_preview.present(true, 0, PREVIEW_TIME_S)
		_guides.queue_redraw()


func _draw_guides() -> void:
	if _profile == "off" or _selected.is_empty():
		return
	var page := _page()
	var bounds := Profiles.grid_rect(Rect2(Vector2.ZERO, _guides.size), page.get("margin", Layout.DEFAULT_MARGIN))
	if not bounds.has_area():
		return
	var cell := bounds.size / Vector2(Layout.GRID)
	var rect := Layout.footprint(_profile, _selected, page, Layout.WIDTHS[_selected])
	_guides.draw_rect(bounds, Color(0.6, 0.72, 0.78, 0.75), false, 1.0)
	_guides.draw_rect(Rect2(bounds.position + Vector2(rect.position) * cell, Vector2(rect.size) * cell),
		Color(1.0, 0.77, 0.29), false, 2.0)
