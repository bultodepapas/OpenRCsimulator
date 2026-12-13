## Trial-only choices. Like the start position, these never enter a recipe, saved build or recovery file.
extends VBoxContainer

const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const Mount := preload("res://accessories/parachute/toy_parachute_mount.gd")
const Widgets := preload("res://ui/widgets.gd")

signal preview_changed(config: Dictionary, hatch_open: bool)

var _enabled: CheckButton
var _unavailable: Label
var _options := VBoxContainer.new()
var _count := OptionButton.new()
var _swatches := HBoxContainer.new()
var _batch: CheckButton
var _hatch: CheckButton
var _hint: Label


func _init() -> void:
	_enabled = _toggle(self, "ToyParachutesEnabled", "Fit cargo bay for trials")
	_unavailable = Widgets.label("", "SecondaryLabel", true)
	add_child(_unavailable)
	_options.add_theme_constant_override("separation", 8)
	add_child(_options)
	_options.add_child(Widgets.label("Number of parachutes", "SectionLabel", true))
	_count.name = "ToyParachuteCount"
	for index in Loadout.ORDER.size():
		_count.add_item(str(index + 1), index + 1)
		_add_swatch(index)
	_count.item_selected.connect(_refresh.unbind(1))
	_options.add_child(_count)
	_options.add_child(_swatches)
	_batch = _toggle(_options, "ToyParachuteBatch", "Release all in sequence")
	_hatch = _toggle(_options, "ToyParachuteHatch", "Open hatch in preview")
	_hint = Widgets.label("", "SecondaryLabel", true)
	_options.add_child(_hint)
	_options.add_child(Widgets.label("Carried toys do not affect airplane handling.", "SecondaryLabel", true))


## Number each fabric sample so release order is also clear without distinguishing colors.
func _add_swatch(index: int) -> void:
	var cloth := StyleBoxFlat.new()
	cloth.bg_color = Color(Loadout.COLORS[index])
	cloth.set_corner_radius_all(4)
	var number := Widgets.label(str(index + 1), "SecondaryLabel")
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	number.add_theme_stylebox_override("normal", cloth)
	var luminance := cloth.bg_color.srgb_to_linear().get_luminance()
	number.add_theme_color_override("font_color", Color.BLACK if luminance > 0.18 else Color.WHITE)
	_swatches.add_child(number)


func _toggle(parent: VBoxContainer, node_name: String, caption: String) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.name = node_name
	toggle.text = caption
	toggle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.toggled.connect(_refresh.unbind(1))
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
	if new_build or _enabled.disabled:
		_enabled.set_pressed_no_signal(false)
		_hatch.set_pressed_no_signal(false)
		_refresh()


func close_preview() -> void:
	_hatch.button_pressed = false


func trial_config() -> Dictionary:
	if _enabled.disabled or not _enabled.button_pressed:
		return {}
	return {"count": _count.get_selected_id(), "batch": _batch.button_pressed}


func _refresh() -> void:
	for swatch: Label in _swatches.get_children():
		swatch.visible = swatch.get_index() < _count.get_selected_id()
	_batch.disabled = _count.get_selected_id() == 1
	if _batch.disabled:
		_batch.set_pressed_no_signal(false)
	var config := trial_config()
	_options.visible = not config.is_empty()
	_hint.text = "At Club field, press I in flight to release all parachutes in sequence." if _batch.button_pressed \
		else "At Club field, press I in flight to release one parachute."
	preview_changed.emit(config, _options.visible and _hatch.button_pressed)
