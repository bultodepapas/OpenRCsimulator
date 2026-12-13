## Trial-only choices. Like the start position, these never enter a recipe, saved build or recovery file.
extends VBoxContainer

const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const Mount := preload("res://accessories/parachute/toy_parachute_mount.gd")
const Widgets := preload("res://ui/widgets.gd")
const SIZES := ["small", "medium", "large"]
const LIGHTS := ["auto", "on", "off"]

signal preview_changed(config: Dictionary, hatch_open: bool)
signal canopy_preview_changed(index: int)

# Keep hidden slots and alternate colors when reducing the load or trying a solid fabric.
var _defaults := Loadout.default_slots(Loadout.ORDER.size())
var _slots: Array[Dictionary] = _defaults.duplicate(true)
var _solids: Array[bool] = []
var _selected := 0

var _enabled: CheckButton
var _unavailable: Label
var _options := VBoxContainer.new()
var _count := OptionButton.new()
var _lights := OptionButton.new()
var _swatches := HBoxContainer.new()
var _size := OptionButton.new()
var _primary := ColorPickerButton.new()
var _secondary := ColorPickerButton.new()
var _solid: CheckButton
var _reset := Widgets.button("Reset parachute", "QuietButton", "ToyParachuteReset")
var _batch: CheckButton
var _hatch: CheckButton
var _canopy: CheckButton
var _hint: Label


func _init() -> void:
	_enabled = _toggle(self, "ToyParachutesEnabled", "Fit cargo bay for trials")
	_unavailable = Widgets.label("", "SecondaryLabel", true)
	add_child(_unavailable)
	_options.add_theme_constant_override("separation", 8)
	add_child(_options)
	_solids.resize(_slots.size())
	for index in _slots.size():
		_count.add_item(str(index + 1), index + 1)
		_add_swatch(index)
	_count.item_selected.connect(_refresh.unbind(1))
	_field("Number of parachutes", "ToyParachuteCount", _count)
	for mode in ["Auto", "Always on", "Always off"]:
		_lights.add_item(mode)
	_lights.item_selected.connect(_refresh.unbind(1))
	_field("Parachute lights", "ToyParachuteLights", _lights)
	_batch = _toggle(_options, "ToyParachuteBatch", "Release all in sequence")
	_hatch = _toggle(_options, "ToyParachuteHatch", "Open hatch in preview")
	_options.add_child(HSeparator.new())
	_options.add_child(Widgets.label("Edit parachute", "SectionLabel", true))
	_options.add_child(_swatches)
	for caption in ["Small", "Medium", "Large"]:
		_size.add_item(caption)
	_size.item_selected.connect(func(index: int) -> void:
		_slots[_selected]["size"] = SIZES[index]
		_refresh())
	_field("Size", "ToyParachuteSize", _size)
	_color_field("Primary color", "ToyParachutePrimary", _primary, "primary")
	_solid = _toggle(_options, "ToyParachuteSolid", "Single color")
	_color_field("Alternate color", "ToyParachuteSecondary", _secondary, "secondary")
	_canopy = _toggle(_options, "ToyParachuteCanopy", "Preview canopy")
	_reset.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reset.pressed.connect(func() -> void:
		_slots[_selected] = _defaults[_selected].duplicate()
		_solids[_selected] = false
		_refresh())
	_options.add_child(_reset)
	_hint = Widgets.label("", "SecondaryLabel", true)
	_options.add_child(_hint)
	_options.add_child(Widgets.label("Carried toys do not affect airplane handling.", "SecondaryLabel", true))


func _field(caption: String, node_name: String, control: Button) -> void:
	var row := HBoxContainer.new()
	var label := Widgets.label(caption, "SecondaryLabel", true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	control.name = node_name
	control.tooltip_text = caption
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_stretch_ratio = 1.3
	if control is OptionButton:
		control.fit_to_longest_item = false
		control.clip_text = true
		Widgets.fit_option_popup(control)
	row.add_child(control)
	_options.add_child(row)


func _color_field(caption: String, node_name: String, button: ColorPickerButton, key: String) -> void:
	_field(caption, node_name, button)
	button.edit_alpha = false
	button.custom_minimum_size.y = 34
	Widgets.fit_color_picker_popup(button)
	button.picker_created.connect(func() -> void:
		var picker := button.get_picker()
		for slot: Dictionary in _defaults:
			picker.add_preset(Color(slot.primary))
		picker.add_preset(Color(_defaults[0].secondary)))
	# Commit once, even when the pilot drags across hundreds of shades.
	button.popup_closed.connect(func() -> void:
		var hex := button.color.to_html(false)
		if _slots[_selected][key] != hex:
			_slots[_selected][key] = hex
			_refresh())


## The number stays on the native button surface, legible even with two custom dark colors.
func _add_swatch(index: int) -> void:
	var button := Widgets.button(str(index + 1), "HomeTab", "ToyParachuteSlot%d" % (index + 1))
	button.toggle_mode = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 40
	button.pressed.connect(func() -> void:
		_selected = index
		_refresh())
	button.draw.connect(func() -> void:
		var slot := _slots[index]
		var width := button.size.x * 0.20
		var height := button.size.y - 18.0
		button.draw_rect(Rect2(8, 9, width, height), Color(slot.primary))
		button.draw_rect(Rect2(button.size.x - width - 8, 9, width, height),
			Color(slot.primary if _solids[index] else slot.secondary)))
	_swatches.add_child(button)


func _toggle(parent: VBoxContainer, node_name: String, caption: String) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.name = node_name
	toggle.text = caption
	toggle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.toggled.connect(func(active: bool) -> void:
		if toggle == _solid:
			_solids[_selected] = active
		elif toggle == _hatch and active:
			_canopy.set_pressed_no_signal(false)
		elif toggle == _canopy and active:
			_hatch.set_pressed_no_signal(false)
		_refresh())
	parent.add_child(toggle)
	return toggle


## Browsing the library leaves the current build alone. A rejected fit clears the opt-in.
func configure(aircraft_id: String, model_scale: float, new_build: bool) -> void:
	_enabled.disabled = Mount.resolve(aircraft_id, model_scale).is_empty()
	_enabled.visible = not _enabled.disabled
	_unavailable.visible = _enabled.disabled
	if _enabled.disabled:
		_unavailable.text = "No cargo bay fits this aircraft." if Mount.resolve(aircraft_id).is_empty() \
			else "Increase the aircraft size to fit the cargo bay."
	if new_build:
		_count.select(_count.get_item_index(3))
		_batch.set_pressed_no_signal(false)
		_lights.select(0)
		_selected = 0
		_slots = _defaults.duplicate(true)
		_solids.fill(false)
	if new_build or _enabled.disabled:
		_enabled.set_pressed_no_signal(false)
		_refresh()


func close_preview() -> void:
	if _hatch.button_pressed or _canopy.button_pressed:
		_hatch.set_pressed_no_signal(false)
		_canopy.set_pressed_no_signal(false)
		_refresh()


func trial_config() -> Dictionary:
	if _enabled.disabled or not _enabled.button_pressed:
		return {}
	var count := _count.get_selected_id()
	var config := {"count": count, "batch": _batch.button_pressed}
	var slots := _slots.slice(0, count, 1, true)
	for index in count:
		if _solids[index]:
			slots[index].secondary = slots[index].primary
	if slots != _defaults.slice(0, count):
		config.slots = slots
	if _lights.selected != 0:
		config.lights = LIGHTS[_lights.selected]
	return config


func _refresh() -> void:
	var count := _count.get_selected_id()
	_selected = mini(_selected, count - 1)
	for swatch: Button in _swatches.get_children():
		swatch.visible = swatch.get_index() < count
		swatch.set_pressed_no_signal(swatch.get_index() == _selected)
		swatch.queue_redraw()
	var slot := _slots[_selected]
	_size.select(SIZES.find(slot["size"]))
	_primary.color = Color(slot.primary)
	_secondary.color = Color(slot.secondary)
	_solid.set_pressed_no_signal(_solids[_selected])
	_secondary.get_parent().visible = not _solid.button_pressed
	_reset.disabled = slot == _defaults[_selected] and not _solid.button_pressed
	_batch.disabled = count == 1
	if _batch.disabled:
		_batch.set_pressed_no_signal(false)
	var config := trial_config()
	_options.visible = not config.is_empty()
	if config.is_empty():
		_hatch.set_pressed_no_signal(false)
		_canopy.set_pressed_no_signal(false)
	_hint.text = "At Club field, press I in flight to release all parachutes in sequence." if _batch.button_pressed \
		else "At Club field, press I in flight to release one parachute."
	preview_changed.emit(config, _hatch.button_pressed)
	canopy_preview_changed.emit(_selected if _canopy.button_pressed else -1)
