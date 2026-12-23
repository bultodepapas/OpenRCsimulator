## TPD-14c. Flight setup → Toy parachutes: the load Home's card edits, with a size and colours for each toy.
## The Workshop owns undo and saving; a load never enters a recipe, a saved build or the recovery draft's own file.
extends VBoxContainer

const Choices := preload("res://ui/toy_load_choices.gd")
const KeyLabels := preload("res://ui/key_labels.gd")
const Widgets := preload("res://ui/widgets.gd")

## The pilot changed the load; {} takes the pod off.
signal load_changed(toys: Dictionary)
signal preview_changed(config: Dictionary, hatch_open: bool)
signal canopy_preview_changed(index: int)

# Keep hidden slots and alternate colors when reducing the load or trying a solid fabric.
var _defaults := Choices.palette_slots("bright", Choices.MAX_TOYS, "medium")
var _slots: Array = _defaults.duplicate(true)
var _solids: Array[bool] = []
var _selected := 0
var _refusal := ""
var _airplane_kg := 0.0

var _enabled: CheckButton
var _unavailable: Label
var _options := VBoxContainer.new()
var _count := OptionButton.new()
var _shared := {"lights": OptionButton.new(), "beacon": OptionButton.new(), "blink": OptionButton.new()}
var _swatches := GridContainer.new()
var _size := OptionButton.new()
var _primary := ColorPickerButton.new()
var _secondary := ColorPickerButton.new()
var _solid: CheckButton
var _reset := Widgets.button("Reset parachute", "QuietButton", "ToyParachuteReset")
var _batch: CheckButton
var _hatch: CheckButton
var _canopy: CheckButton
var _realism: CheckButton
var _realism_note: Label
var _hint: Label


func _init() -> void:
	_enabled = _toggle(self, "ToyParachutesEnabled", "Add parachutes")
	_unavailable = Widgets.label("", "SecondaryLabel", true)
	add_child(_unavailable)
	_options.add_theme_constant_override("separation", 8)
	add_child(_options)
	_solids.resize(_slots.size())
	for index in _slots.size():
		_count.add_item(str(index + 1), index + 1)
		_add_swatch(index)
	_count.item_selected.connect(_edited.unbind(1))
	_field("Number of parachutes", "ToyParachuteCount", _count)
	for field: Array in [["lights", "Parachute lights", "ToyParachuteLights", Choices.LIGHT_LABELS],
			["beacon", "Beacon", "ToyParachuteBeacon", Choices.BEACON_LABELS], ["blink", "Blinking", "ToyParachuteBlink", Choices.BLINK_LABELS]]:
		for id: String in Choices.Loadout.SHARED[field[0]]:
			_shared[field[0]].add_item(field[3][id])
		_shared[field[0]].item_selected.connect(_edited.unbind(1))
		_field(field[1], field[2], _shared[field[0]])
	_batch = _toggle(_options, "ToyParachuteBatch", "Release all in sequence")
	_hatch = _toggle(_options, "ToyParachuteHatch", "Open hatch in preview")
	_options.add_child(HSeparator.new())
	_options.add_child(Widgets.label("Edit parachute", "SectionLabel", true))
	_swatches.columns = 4
	_options.add_child(_swatches)
	for id: String in Choices.SIZES:
		_size.add_item(Choices.SIZE_LABELS[id])
	_size.item_selected.connect(func(index: int) -> void:
		_slots[_selected]["size"] = Choices.SIZES[index]
		_edited())
	_field("Size", "ToyParachuteSize", _size)
	_color_field("Primary color", "ToyParachutePrimary", _primary, "primary")
	_solid = _toggle(_options, "ToyParachuteSolid", "Single color")
	_color_field("Alternate color", "ToyParachuteSecondary", _secondary, "secondary")
	_canopy = _toggle(_options, "ToyParachuteCanopy", "Preview canopy")
	_reset.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reset.pressed.connect(func() -> void:
		_slots[_selected] = _defaults[_selected].duplicate()
		_solids[_selected] = false
		_edited())
	_options.add_child(_reset)
	_options.add_child(HSeparator.new())
	_realism = _toggle(_options, "ToyParachuteRealism", "Realism")
	_realism_note = Widgets.label("", "SecondaryLabel", true, false)
	_options.add_child(_realism_note)
	_hint = Widgets.label("", "SecondaryLabel", true, false)
	_options.add_child(_hint)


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
			_edited())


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
		var slot: Dictionary = _slots[index]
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
		if toggle == _hatch or toggle == _canopy:
			_refresh()
		else:
			_edited())
	parent.add_child(toggle)
	return toggle


## Whether the airplane on the bench can carry the pod. One that cannot keeps its load for later.
func configure(aircraft_id: String, model_scale: float, airplane_kg: float) -> void:
	_refusal = Choices.refusal(aircraft_id, model_scale)
	_airplane_kg = airplane_kg
	_enabled.disabled = not _refusal.is_empty()
	_enabled.visible = not _enabled.disabled
	_unavailable.visible = _enabled.disabled
	_unavailable.text = _refusal
	_refresh()


## Shows a load without reporting it as an edit. The choices of a load taken off stay ready for the next one.
func set_load(toys: Dictionary) -> void:
	_enabled.set_pressed_no_signal(not toys.is_empty())
	if not toys.is_empty():
		var slots := Choices.slots_of(toys)
		_count.select(slots.size() - 1)
		_batch.set_pressed_no_signal(toys.batch)
		for key: String in _shared:
			_shared[key].select(Choices.Loadout.SHARED[key].find(Choices.shared(toys, key)))
		_realism.set_pressed_no_signal(toys.get("realism", false))
		for i in slots.size():
			# Keep the alternate colour that "Single color" hides.
			_solids[i] = slots[i].primary == slots[i].secondary
			if _solids[i]:
				slots[i].secondary = _slots[i].secondary
			_slots[i] = slots[i]
	_refresh()


## Another build: forget the hidden choices of the previous one.
func new_build(toys: Dictionary) -> void:
	_slots = _defaults.duplicate(true)
	_solids.fill(false)
	_selected = 0
	_hatch.set_pressed_no_signal(false)
	_canopy.set_pressed_no_signal(false)
	_count.select(2)
	for key: String in _shared:
		_shared[key].select(0)
	_batch.set_pressed_no_signal(false)
	_realism.set_pressed_no_signal(false)
	set_load(toys)


func close_preview() -> void:
	if _hatch.button_pressed or _canopy.button_pressed:
		_hatch.set_pressed_no_signal(false)
		_canopy.set_pressed_no_signal(false)
		_refresh()


func packed_load() -> Dictionary:
	if not _enabled.button_pressed:
		return {}
	var slots := _slots.slice(0, _count.get_selected_id(), 1, true)
	for index in slots.size():
		if _solids[index]:
			slots[index].secondary = slots[index].primary
	var options := {batch = _batch.button_pressed, realism = _realism.button_pressed}
	for key: String in _shared:
		options[key] = Choices.Loadout.SHARED[key][_shared[key].selected]
	return Choices.make(slots, options)


## What this airplane can take along now.
func trial_config() -> Dictionary:
	var toys := packed_load() if _refusal.is_empty() else {}
	return Choices.with_option(toys, "realism", false) if toys.get("realism", false) and _too_heavy(toys) else toys


func _too_heavy(toys: Dictionary) -> bool:
	return Choices.too_heavy(toys, _airplane_kg)


func _edited() -> void:
	_refresh()
	load_changed.emit(packed_load())


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _hint != null:
		_refresh()


func _refresh() -> void:
	var count := _count.get_selected_id()
	_selected = mini(_selected, count - 1)
	for swatch: Button in _swatches.get_children():
		swatch.visible = swatch.get_index() < count
		swatch.set_pressed_no_signal(swatch.get_index() == _selected)
		swatch.queue_redraw()
	var slot: Dictionary = _slots[_selected]
	_size.select(Choices.SIZES.find(slot["size"]))
	_primary.color = Color(slot.primary)
	_secondary.color = Color(slot.secondary)
	_solid.set_pressed_no_signal(_solids[_selected])
	_secondary.get_parent().visible = not _solid.button_pressed
	_reset.disabled = slot == _defaults[_selected] and not _solid.button_pressed
	_batch.disabled = count == 1
	if _batch.disabled:
		_batch.set_pressed_no_signal(false)
	var config := trial_config()
	_shared.beacon.disabled = _shared.lights.selected == Choices.Loadout.SHARED.lights.find("off")
	_shared.blink.disabled = not Choices.blinks(packed_load())
	_options.visible = not config.is_empty()
	if config.is_empty():
		_hatch.set_pressed_no_signal(false)
		_canopy.set_pressed_no_signal(false)
	var toys := packed_load()
	if not toys.is_empty():
		_realism_note.text = tr("Too heavy for this airplane: the load is above 15% of its weight.") \
			if _realism.button_pressed and _too_heavy(toys) \
			else tr("+%d g and a little drag. Lighter after each drop.") % Choices.grams(toys)
	_hint.text = tr("Press %s to drop") % KeyLabels.label(KEY_I)
	preview_changed.emit(config, _hatch.button_pressed)
	canopy_preview_changed.emit(_selected if _canopy.button_pressed else -1)
