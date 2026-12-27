## SG-10. An optional airborne start on the trainer's own field.
extends "res://ui/home_option_card.gd"

const Glider := preload("res://vehicles/glider/glider_visual.gd")

signal choice_changed(choice: String)

var weather: Button
var _hint: Label
var _choice_id := ""


func _init() -> void:
	_build("Aerotow", "AddAerotow", TowIcon.new(), "AI aerotow", "RemoveAerotow")
	_dialog_name = "AerotowDialog"
	_dialog_title = "AI aerotow"
	weather = _choice(_options, "TowWeather", "cycle")
	weather.pressed.connect(_cycle)
	_hint = Widgets.label("", "SecondaryLabel", true, false)
	_options.add_child(_hint)
	_refresh()


func offered() -> bool:
	return _aircraft_id == Glider.ID


func restore(choice: String) -> void:
	_choice_id = choice if choice in ["calm", "breeze"] else ""
	_refresh()


func launch_choice() -> String:
	return _choice_id if offered() else ""


func summary() -> String:
	return tr("AI aerotow") + " · " + _conditions()


func rows() -> Array[Button]:
	return [row, remove_button, weather]


func small_texts() -> Array[Label]:
	return [_hint]


func _added() -> bool:
	return not _choice_id.is_empty()


func _first_option() -> Control:
	return weather


func _press_row() -> void:
	if not offered(): return
	if not _added(): _commit("calm")
	_set_open(true)
	if in_place: weather.grab_focus()


func _cycle() -> void:
	_commit("calm" if _choice_id == "breeze" else "breeze")


func remove() -> void:
	_commit("")
	_set_open(false)
	row.grab_focus()


func _commit(choice: String) -> void:
	restore(choice)
	choice_changed.emit(choice)


func _conditions() -> String:
	return tr("Light wind") if _choice_id == "breeze" else tr("Calm air")


func _notification(what: int) -> void:
	if _hint == null: return
	if what == NOTIFICATION_TRANSLATION_CHANGED: _refresh()
	elif what == NOTIFICATION_THEME_CHANGED: _place_row_icon.call_deferred()


func _refresh() -> void:
	row.text = summary() if _added() else tr("Add AI aerotow")
	_row_glyph.kind = "open" if _added() else "add"
	_row_glyph.queue_redraw()
	weather.text = _conditions()
	_hint.text = "Turbo Lumber · 40 m AGL\n" + tr("J   Release cable")
	_place_row_icon()


class TowIcon extends Control:
	func _init() -> void:
		custom_minimum_size.x = 62
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var centre := size * 0.5
		var ink := get_theme_color("font_color", "Button")
		draw_line(centre + Vector2(-13, 3), centre + Vector2(9, -3), Color("ffac49"), 2, true)
		for i in 2:
			var p := centre + (Vector2(-19, 4) if i == 0 else Vector2(16, -4))
			var half_span := 13 if i == 0 else 8
			draw_line(p + Vector2(-8, 0), p + Vector2(7, 0), ink, 3, true)
			draw_line(p + Vector2(1, -half_span), p + Vector2(1, half_span), ink, 3, true)
			draw_line(p + Vector2(-7, -4), p + Vector2(-7, 4), ink, 2, true)
