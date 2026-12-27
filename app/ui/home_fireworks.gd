## Show toys share the Home extras layout. Preview parts stay outside the cached aircraft.
extends "res://ui/home_option_card.gd"

const Choice := preload("res://app_state/firework_choice.gd")
signal choice_changed(id: String, choice: String)

var saved_choice := Callable()
var scene_source := Callable()
var load_button: Button
var _selected := ""
var _hint: Label
var _preview: Node3D


func _init() -> void:
	_build("ToyFireworks", "AddFireworks", Starburst.new(), "Fireworks", "RemoveFireworks")
	_dialog_name = "ToyFireworksDialog"
	_dialog_title = "Toy fireworks"
	load_button = _choice(_options, "FireworkLoad", "cycle")
	load_button.pressed.connect(func() -> void: _commit(_after(Choice.LOADS.keys(), _selected)))
	_hint = Widgets.label("", "SecondaryLabel", true, false)
	_options.add_child(_hint)
	_refresh()


func offered() -> bool:
	return Choice.SEATS.has(_aircraft_id)


func reload() -> void:
	var saved: Variant = saved_choice.call(_aircraft_id) if offered() and saved_choice.is_valid() else ""
	_selected = saved if Choice.valid(_aircraft_id, saved) else ""
	_refresh()
	sync_preview()


func launch_choice() -> String:
	return _selected


func _added() -> bool:
	return not _selected.is_empty()


func _first_option() -> Control:
	return load_button


func rows() -> Array[Button]:
	return [row, remove_button, load_button]


func small_texts() -> Array[Label]:
	return [_hint]


func _press_row() -> void:
	if not offered():
		return
	if not _added():
		_commit("both")
	_set_open(true)
	if in_place:
		load_button.grab_focus()


func remove() -> void:
	_commit("")
	_set_open(false)
	row.grab_focus()


func _commit(next: String) -> void:
	_selected = next
	_refresh()
	sync_preview()
	choice_changed.emit(_aircraft_id, next)


func _refresh() -> void:
	_row_glyph.kind = "open" if _added() else "add"
	_row_glyph.queue_redraw()
	row.text = tr(Choice.LOADS[_selected]) if _added() else tr("Add fireworks")
	_place_row_icon()
	if _added():
		load_button.text = tr(Choice.LOADS[_selected])
		_hint.text = tr("In flight, press %s to drop a toy bomb or %s to launch a rocket. Visual effects only.") % [
			KeyLabels.label(KEY_X), KeyLabels.label(KEY_M)]


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _hint != null:
		_refresh()
	elif what == NOTIFICATION_THEME_CHANGED and _hint != null:
		_place_row_icon.call_deferred()
	elif what == NOTIFICATION_EXIT_TREE:
		_clear_preview()
	elif what == NOTIFICATION_ENTER_TREE:
		sync_preview.call_deferred()


func _clear_preview() -> void:
	if is_instance_valid(_preview):
		_preview.free()
	_preview = null


func sync_preview() -> void:
	_clear_preview()
	if not _added() or not is_inside_tree() or not scene_source.is_valid():
		return
	var scene: Node3D = scene_source.call()
	if not is_instance_valid(scene) or scene.airplane.get("aircraft_id", "") != _aircraft_id:
		return
	_preview = Node3D.new()
	_preview.name = "FireworkPreview"
	scene.add_child(_preview)
	_preview.transform = scene.airplane.root.transform
	load("res://render/toy_fireworks.gd").mount(_aircraft_id, _selected, _preview, _preview)


class Starburst extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(42, 28)

	func _draw() -> void:
		var center := Vector2(15, size.y * 0.5)
		for i in 12:
			var ray := Vector2.RIGHT.rotated(i * TAU / 12)
			var tint := Color("ffbb35") if i % 2 else Color("ef5362")
			draw_line(center + ray * 4, center + ray * (9 if i % 2 else 12), tint, 2, true)
		draw_circle(center, 2.5, Color("ffdf96"))
