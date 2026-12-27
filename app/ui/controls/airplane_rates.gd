## Pause owns the modal lifetime. Values stay in this draft until Save succeeds.
extends CenterContainer

const Rates := preload("res://input/airplane_rates.gd")
const Actions := preload("res://input/controller_actions.gd")
const Prompts := preload("res://ui/controller_prompts.gd")
const Commands := preload("res://input/commands.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Widgets := preload("res://ui/widgets.gd")
const COLORS := [Color("#63d9f3"), Color("#ffce69"), Color("#89e4aa")]
const LABELS := ["Aileron", "Elevator", "Rudder"]
signal finished
var session: Node
var kind: String
var base: Dictionary
var draft: Dictionary
var level: String
var tabs: Array[Button] = []
var fields := {}
var error_label: Label
var scroll: ScrollContainer
var column: VBoxContainer
var grid: GridContainer


class RateGraph extends Control:
	var travel := 1.0
	var expo := 0.0
	var tint: Color

	func _draw() -> void:
		var line := Color(1, 1, 1, 0.16)
		for i in 5:
			var x := size.x * i / 4.0
			var y := size.y * i / 4.0
			draw_line(Vector2(x, 0), Vector2(x, size.y), line)
			draw_line(Vector2(0, y), Vector2(size.x, y), line)
		draw_dashed_line(Vector2(0, size.y), Vector2(size.x, 0), Color(1, 1, 1, 0.4))
		var points := PackedVector2Array()
		for i in 65:
			var x := i / 64.0
			points.append(Vector2(size.x * x, size.y * (1.0 - travel * Commands.expo(x, expo))))
		draw_polyline(points, tint, 2.5, true)
		draw_circle(points[32], 4.0, tint)
		draw_circle(points[-1], 3.0, tint)


func _init(flight: Node) -> void:
	session = flight
	kind = Rates.input_kind(session.radio)
	base = Rates.defaults(session.aircraft.model.controls, session.radio)
	draft = session.rate_tuning.overrides.get(kind, {}).duplicate(true)
	name = "AirplaneRates"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(scroll)
	var card := PanelContainer.new()
	card.theme_type_variation = "Sidebar"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(card)
	column = VBoxContainer.new()
	column.custom_minimum_size.x = 800
	column.add_theme_constant_override("separation", 14)
	card.add_child(column)
	var id: String = session.rate_tuning.aircraft_id
	var device := tr(str({"radio": "Radio", "keyboard": "Keyboard", "gamepad": "Gamepad", "joystick": "Joystick"}[kind]))
	_text(column, Catalog.entry(id).get("name", id) + "   /   " + device, "SectionLabel")
	_text(column, tr("Dual rates and expo"), "TitleLabel")
	var bar := HBoxContainer.new()
	column.add_child(bar)
	var names := ["D/R · Low", "D/R · Medium", "D/R · High"] if kind == "gamepad" else ["Rates: normal", "Rates: sport", "Rates: full"]
	for i in names.size():
		var tab := Widgets.button(names[i], "QuietButton")
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.pressed.connect(select_level.bind(Rates.LEVELS[i]))
		bar.add_child(tab)
		tabs.append(tab)
	grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 12)
	column.add_child(grid)
	for heading: String in ["", "Travel", "Expo", "50% →"]:
		_text(grid, tr(heading) if not heading.is_empty() else "", "SectionLabel")
	for i in Rates.AXES.size():
		var axis: String = Rates.AXES[i]
		if not base.normal.has(axis):
			continue
		var caption := tr(LABELS[i])
		if session.throws_deg().has("elevon"):
			caption = tr("Roll" if i == 0 else "Pitch")
		_text(grid, caption, "SectionTitle").modulate = COLORS[i]
		for suffix: String in ["", "_expo"]:
			var field := axis + suffix
			var spin := SpinBox.new()
			spin.name = field
			spin.min_value = 1 if suffix.is_empty() else 0
			spin.max_value = 100
			spin.step = 0.1
			spin.suffix = "%"
			spin.custom_minimum_size.x = 148
			spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spin.tooltip_text = caption + " · " + (tr("Travel") if suffix.is_empty() else tr("Expo"))
			spin.value_changed.connect(_edit.bind(axis, field))
			var cell := VBoxContainer.new()
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(cell)
			cell.add_child(spin)
			var slider := HSlider.new()
			slider.min_value = spin.min_value
			slider.max_value = 100
			slider.step = 1
			slider.scrollable = false
			slider.tooltip_text = spin.tooltip_text
			slider.custom_minimum_size.y = 24
			slider.value_changed.connect(func(value: float) -> void: spin.value = value)
			cell.add_child(slider)
			fields[field + "_slider"] = slider
			fields[field] = spin
		var preview := HBoxContainer.new()
		grid.add_child(preview)
		var curve := RateGraph.new()
		curve.tint = COLORS[i]
		curve.custom_minimum_size = Vector2(112, 60)
		preview.add_child(curve)
		fields[axis + "_curve"] = curve
		fields[axis + "_half"] = _text(preview, "", "KeyLabel")
		fields[axis + "_half"].custom_minimum_size.x = 86
	_text(column, tr("Travel sets the maximum. Expo softens the centre. The graph shows one side of the stick before trim."), "SecondaryLabel", true)
	_text(column, tr("Save for this aircraft and input only. Reset restores this tab. Select the active rate in Pause or during flight."), "SecondaryLabel", true)
	_text(column, _binding_help(), "SectionLabel", true)
	error_label = _text(column, "", "ErrorLabel", true)
	error_label.hide()
	var actions := HBoxContainer.new()
	column.add_child(actions)
	for item: String in ["Reset", "Cancel", "Save"]:
		var button := Widgets.button(item, "PrimaryButton" if item == "Save" else "QuietButton", item)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_action.bind(item))
		actions.add_child(button)
	resized.connect(_fit)
	select_level(session.rate_profile)


func _binding_help() -> String:
	var radio: Object = session.radio
	if radio.has_rate_switch():
		return tr("Dual-rate switch") + "   ·   " + tr("Controls") + " → " + tr("Extra channels")
	var keys := "N"
	var route := tr("Pause") + " → " + tr("Dual rates and expo")
	if radio.connected:
		var binding: Dictionary = Actions.effective_bindings(radio.profile).get("rates_toggle", {})
		if binding.get("type", "unbound") != "unbound":
			var family: String = radio.profile.get("presentation", {}).get("glyph_family", "auto")
			keys += "   /   " + Prompts.prompt(binding, family, radio.prompt_info, radio.profile).text
		route = tr("Controls") + " → " + tr("Buttons") + " → " + tr("Dual rates and expo")
	return keys + "   ·   " + route


func _fit() -> void:
	var compact := size.y < 840
	column.add_theme_constant_override("separation", 3 if compact else 14)
	grid.add_theme_constant_override("v_separation", 4 if compact else 12)
	scroll.custom_minimum_size = Vector2(1180 if compact else 1000, 880).min(size - Vector2(32, 32))


func _text(parent: Control, caption: String, style: String, wrap := false) -> Label:
	var label := Label.new()
	label.text = caption
	label.theme_type_variation = style
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func select_level(selected: String) -> void:
	level = selected
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(Rates.LEVELS[i] == level)
		tabs[i].theme_type_variation = "PrimaryButton" if Rates.LEVELS[i] == level else "QuietButton"
	for field: String in base[level]:
		fields[field].set_value_no_signal(100.0 * draft.get(level, {}).get(field, base[level][field]))
	for axis: String in Rates.AXES:
		if fields.has(axis):
			_preview(axis)


func _preview(axis: String) -> void:
	for field: String in [axis, axis + "_expo"]:
		fields[field + "_slider"].set_value_no_signal(fields[field].value)
	var graph: RateGraph = fields[axis + "_curve"]
	graph.travel = fields[axis].value / 100.0
	graph.expo = fields[axis + "_expo"].value / 100.0
	graph.queue_redraw()
	fields[axis + "_half"].text = "  %.1f%%" % (100 * graph.travel * Commands.expo(0.5, graph.expo))


func _edit(value: float, axis: String, field: String) -> void:
	if not draft.has(level):
		draft[level] = {}
	# Preserve the exact aircraft fraction when only expo was edited.
	if not draft[level].has(axis):
		draft[level][axis] = base[level][axis]
		draft[level][axis + "_expo"] = base[level][axis + "_expo"]
	draft[level][field] = value / 100.0
	_preview(axis)


func _action(action: String) -> void:
	if action == "Reset":
		draft.erase(level)
		select_level(level)
		return
	if action == "Save":
		if not session.rate_profile_available() or Rates.input_kind(session.radio) != kind:
			return
		if session.rate_tuning.save(kind, draft) != OK:
			error_label.text = tr("Could not save settings.")
			error_label.show()
			return
	finished.emit()
