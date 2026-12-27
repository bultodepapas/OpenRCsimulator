## SM-27. Home's smoke card: one press adds show smoke to the airplane and opens its options in place, like the
## parachutes. The row, the options and the dialog are home_option_card.gd's. app_root.gd saves each change.
extends "res://ui/home_option_card.gd"

const Choice := preload("res://app_state/smoke_choice.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const LABELS := {
	"outlet": {"all": "Wingtips and tail", "tips": "Wingtips", "tail": "Tail", "exhaust": "Exhaust", "motor": "Motor"},
	"colors": {"tricolor": "Tricolor", "white": "White", "red": "Red", "blue": "Blue", "green": "Green", "sunset": "Sunset",
		"candy": "Candy", "rainbow": "Rainbow"},
	"size": {"small": "Small", "medium": "Medium", "large": "Large"},
	"style": {"continuous": "Continuous", "puffs": "Puffs"},
}
## Drawn on the row while nothing is chosen.
const SAMPLE := {"outlet": "all", "colors": "tricolor", "size": "medium", "duration": "medium", "style": "continuous"}
const TITLES := {"outlet": "Outlet", "colors": "Colors", "size": "Size", "duration": "Duration", "style": "Style"}

## The pilot changed the smoke of this airplane. {} takes it off.
signal choice_changed(aircraft_id: String, choice: Dictionary)

## Returns the saved choice of an airplane, or {}.
var saved_choice := Callable()
var buttons := {} # one per Choice.KEYS

var _choice_now := {}
var _family := ""
var _hint: Label
var _controller_selected := false
var _smoke_control := ""
var _row_plume := Plume.new()
var _plume := Plume.new()


func _init() -> void:
	_build("ShowSmoke", "AddSmoke", _row_plume, "Smoke", "RemoveSmoke")
	_dialog_name = "ShowSmokeDialog"
	_dialog_title = "Smoke"
	_plume.wide = true
	_options.add_child(_plume)
	for key: String in Choice.KEYS:
		var button := _choice(_options, "Smoke" + key.capitalize(), "cycle")
		button.pressed.connect(_cycle.bind(key))
		buttons[key] = button
	_hint = Widgets.label("", "SecondaryLabel", true, false)
	_hint.name = "SmokeKey"
	_options.add_child(_hint)
	_refresh()


func reload() -> void:
	_family = Catalog.visual_family(_aircraft_id) if not _aircraft_id.is_empty() else ""
	var saved: Dictionary = saved_choice.call(_aircraft_id) if saved_choice.is_valid() and not _aircraft_id.is_empty() else {}
	_choice_now = Choice.fitted(saved, _family)
	_refresh()


## What a flight takes along: {} keeps the airplane's standard smoke.
func launch_choice() -> Dictionary:
	return _choice_now.duplicate()


func remove() -> void:
	_commit({})
	_set_open(false)
	row.grab_focus()


func rows() -> Array[Button]:
	var all: Array[Button] = [row, remove_button]
	all.append_array(buttons.values())
	return all


func small_texts() -> Array[Label]:
	return [_hint]


func _added() -> bool:
	return not _choice_now.is_empty()


func _first_option() -> Control:
	return buttons.colors


func _press_row() -> void:
	var adding := not _added()
	if adding:
		_commit(Choice.default_choice(_family))
	_set_open(true)
	if adding and not UiTheme.reduced_motion:
		_plume.blow()
	if in_place:
		_first_option().grab_focus()


func _cycle(key: String) -> void:
	var offered: Array = Choice.outlets(_family) if key == "outlet" else Choice.values(key)
	_commit(_choice_now.merged({key: _after(offered, _choice_now[key])}, true))


func _commit(next: Dictionary) -> void:
	_choice_now = next
	_refresh()
	choice_changed.emit(_aircraft_id, next.duplicate())


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _hint != null:
		_refresh()
	elif what == NOTIFICATION_THEME_CHANGED and _hint != null:
		_place_row_icon.call_deferred()


func _refresh() -> void:
	var offered := Choice.outlets(_family)
	row.disabled = offered.is_empty()
	_row_glyph.kind = "" if row.disabled else "open" if _added() else "add"
	_row_glyph.queue_redraw()
	if row.disabled:
		row.text = "%s\n%s" % [tr("Smoke"), tr("No smoke outlet on this airplane yet")]
	elif _added():
		row.text = "%s: %s" % [tr("Smoke"), _value("colors")]
	else:
		row.text = tr("Add smoke")
	_row_plume.show_choice(_choice_now if _added() else SAMPLE, _streams())
	_row_plume.modulate.a = 0.45 if row.disabled else 1.0
	_place_row_icon()
	if not _added():
		return
	_plume.show_choice(_choice_now, _streams())
	for key: String in Choice.KEYS:
		buttons[key].text = "%s: %s" % [tr(TITLES[key]), _value(key)]
	buttons.outlet.disabled = offered.size() < 2
	_refresh_control_hint()


func set_controller(profile: Dictionary, device: Dictionary) -> void:
	_controller_selected = not profile.is_empty()
	var bindings := preload("res://input/controller_actions.gd").effective_bindings(profile, {smoke = true})
	_smoke_control = preload("res://ui/controller_prompts.gd").equipment_prompt(profile, device, "smoke_toggle", bindings, true)
	_refresh_control_hint()


func _refresh_control_hint() -> void:
	var control := _smoke_control if _controller_selected else KeyLabels.label(KEY_H)
	_hint.text = tr("Toggle smoke pump") + " · " + (tr("Assign in Controls") if control.is_empty() else control)


func _value(key: String) -> String:
	if key == "duration":
		return "%d s" % Choice.DURATIONS[_choice_now.duration]
	if key == "outlet" and _choice_now.outlet == "all" and not Choice.outlets(_family).has("tail"):
		return tr("Wingtips and motor")
	return tr(LABELS[key][_choice_now[key]])


func _streams() -> int:
	return Choice.streams(_choice_now.outlet, _family) if _added() else 3


## The chosen smoke as little streams: one per outlet, in the real colors and with their relative size, length and style.
class Plume extends Control:
	const SPAN := {"small": 0.6, "medium": 0.85, "large": 1.15}
	const REACH := {"short": 0.5, "medium": 0.75, "long": 1.0}
	const BANDS := 6 # color changes, and puffs, along one stream
	## Fills the card's width instead of the small room of a row icon.
	var wide := false
	var blown := 1.0:
		set(value):
			blown = value
			queue_redraw()
	var _shown := {}
	var _count := 3
	var _tween: Tween

	func _init() -> void:
		name = "Plume"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func show_choice(choice: Dictionary, streams: int) -> void:
		_shown = choice
		_count = streams
		var cell := 26.0 * minf(UiTheme.text_scale, 1.5)
		custom_minimum_size = Vector2(0.0 if wide else cell * 1.5 + 6.0, cell * (1.6 if wide else 0.9))
		queue_redraw()

	func blow() -> void:
		if _tween != null:
			_tween.kill()
		blown = 0.0
		_tween = create_tween()
		_tween.tween_property(self, "blown", 1.0, 0.7)

	func _draw() -> void:
		if _shown.is_empty():
			return
		var count := _count
		var lane := custom_minimum_size.y / 3.0
		var radius: float = lane * 0.5 * SPAN[_shown.size]
		# The row's icon has no room for lengths: it always reaches across.
		var length: float = (size.x - lane) * REACH[_shown.duration] if wide else size.x - lane - 8.0
		var steps := maxi(12, ceili(length / 2.0))
		for stream in count:
			var colors := Choice.stream_colors(_shown.colors, stream, count)
			var y := size.y * 0.5 + (stream - (count - 1) * 0.5) * lane * (2.0 if count == 2 else 1.0)
			for i in steps:
				if float(i) / steps > blown:
					break
				# One slice, faded across its width. Slices share their edges and never overlap.
				var color := Color(colors[int(float(i) / steps * BANDS) % colors.size()])
				var outline := PackedVector2Array()
				var tints := PackedColorArray()
				for corner: Vector2 in [Vector2(0, -1), Vector2(1, -1), Vector2(1, 1), Vector2(0, 1)]:
					var age := (i + corner.x) / steps
					outline.append(Vector2(lane * 0.5 + length * age, y + corner.y * radius * _spread(age)))
					tints.append(Color(color, lerpf(0.95, 0.08, age)))
				if outline[1].distance_to(outline[2]) + outline[0].distance_to(outline[3]) > 0.5:
					draw_primitive(outline, tints, PackedVector2Array())

	## Half the height of a stream at one age. Puffs are rounded, with a gap after each.
	func _spread(age: float) -> float:
		var spread := lerpf(0.4, 1.0, sqrt(age))
		if _shown.style != "puffs":
			return spread
		var across := fposmod(age * BANDS, 1.0) / 0.75
		return 0.0 if across >= 1.0 else spread * sqrt(1.0 - pow(2.0 * across - 1.0, 2.0))
