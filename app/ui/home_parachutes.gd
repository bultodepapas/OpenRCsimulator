## TPD-14a. Home's parachutes card: one press packs a default load under the airplane and opens its options in place.
## The row, the options and the dialog are home_option_card.gd's. The load goes to toy_load_store.gd at once, and the pod
## hangs from the Home model without entering its preview cache.
extends "res://ui/home_option_card.gd"

const Choices := preload("res://ui/toy_load_choices.gd")
const Store := preload("res://app_state/toy_load_store.gd")

signal workshop_requested(from: Control)

## Returns the Home scene on show (ui/home_scene.gd), or null.
var scene_source := Callable()
var workshop_button: Button
var fewer_button: Button
var more_button: Button
var size_button: Button
var colors_button: Button
var drop_button: Button
var lights_button: Button
var beacon_button: Button
var blink_button: Button
var realism_button: Button

var _store := Store.new()
var _toys := {}
var _refusal := ""
var _realism_refused := false
var _custom_sizes: Array = [] # slots set toy by toy in the Workshop, kept in the cycles for this visit
var _custom_colors: Array = []
var _toys_label: Label
var _count_label: Label
var _realism_note: Label
var _hint: Label
var _release_control := ""
var _row_canopies := Canopies.new()
var _icons := Canopies.new()
var _pod: RefCounted
var _carrier: Node3D
var _pod_recipe: Array = []


func _init() -> void:
	_build("ToyParachutes", "AddParachutes", _row_canopies, "Parachutes", "RemoveParachutes")
	_dialog_name = "ToyParachutesDialog"
	_dialog_title = "Toy parachutes"
	var amount := HBoxContainer.new()
	amount.add_theme_constant_override("separation", 6)
	_icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amount.add_child(_icons)
	_toys_label = Widgets.label("Toys", "SecondaryLabel")
	_toys_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toys_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_toys_label.clip_text = true # a long word never widens the card; without room for it the icons speak
	_toys_label.resized.connect(_fit_toys_label)
	amount.add_child(_toys_label)
	fewer_button = _step(amount, "FewerParachutes", "−", -1)
	_count_label = Widgets.label("", "CardTitle", false, false)
	_count_label.custom_minimum_size.x = 26
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.add_child(_count_label)
	more_button = _step(amount, "MoreParachutes", "+", 1)
	_options.add_child(amount)
	size_button = _choice(_options, "ParachuteSize", "cycle")
	size_button.pressed.connect(_cycle_size)
	colors_button = _choice(_options, "ParachuteColors", "cycle")
	colors_button.pressed.connect(_cycle_colors)
	drop_button = _choice(_options, "ParachuteDrop", "cycle")
	drop_button.pressed.connect(func() -> void: _commit(Choices.with_option(_toys, "batch", not _toys.batch)))
	lights_button = _choice(_options, "ParachuteLights", "cycle")
	lights_button.pressed.connect(_cycle_shared.bind("lights"))
	beacon_button = _choice(_options, "ParachuteBeacon", "cycle")
	beacon_button.pressed.connect(_cycle_shared.bind("beacon"))
	blink_button = _choice(_options, "ParachuteBlink", "cycle")
	blink_button.pressed.connect(_cycle_shared.bind("blink"))
	realism_button = _choice(_options, "ParachuteRealism", "cycle")
	realism_button.pressed.connect(func() -> void: _commit(Choices.with_option(_toys, "realism", not _toys.get("realism", false))))
	_realism_note = Widgets.label("", "SecondaryLabel", true, false)
	_realism_note.name = "ParachuteRealismNote"
	_options.add_child(_realism_note)
	var foot := HBoxContainer.new()
	_hint = Widgets.label("", "SecondaryLabel", true, false)
	_hint.name = "ParachuteKey"
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_hint)
	workshop_button = Widgets.button("Workshop", "HomeChoice", "ParachuteWorkshop")
	Widgets.mark_row(workshop_button, "open")
	workshop_button.pressed.connect(_open_workshop)
	foot.add_child(workshop_button)
	_options.add_child(foot)
	_refresh()


func _step(parent: Control, node_name: String, text: String, change: int) -> Button:
	var button := Widgets.button(text, "", node_name)
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.custom_minimum_size.x = 40
	button.pressed.connect(func() -> void:
		_commit(Choices.with_count(_toys, int(_toys.count) + change))
		if button.disabled and button.has_focus():
			(more_button if change < 0 else fewer_button).grab_focus())
	parent.add_child(button)
	return button


## One file for the whole app; tests and tools keep the default store in memory.
func use_store(store: Store) -> void:
	_store = store
	reload()


## Reads the load again: the Workshop edits the same one.
func reload() -> void:
	_refusal = Choices.refusal(_aircraft_id) if not _aircraft_id.is_empty() else ""
	_toys = _store.toys(Store.aircraft_key(_aircraft_id)) if not _aircraft_id.is_empty() else {}
	_custom_sizes = []
	_custom_colors = []
	_realism_refused = false
	_refresh()


func _added() -> bool:
	return not _toys.is_empty()


func _first_option() -> Control:
	return more_button


## What a flight takes along: {} without a pod, or on an airplane that cannot carry one.
func launch_load() -> Dictionary:
	return _toys.duplicate(true) if _refusal.is_empty() else {}


func remove() -> void:
	_commit({})
	_set_open(false)
	row.grab_focus()


## Buttons that take Home's responsive font and height.
func rows() -> Array[Button]:
	return [row, size_button, colors_button, drop_button, lights_button, beacon_button, blink_button, realism_button, workshop_button, remove_button,
		fewer_button, more_button]


func small_texts() -> Array[Label]:
	return [_toys_label, _realism_note, _hint]


func _fit_toys_label() -> void:
	var font := _toys_label.get_theme_font("font")
	var needed := font.get_string_size(tr(_toys_label.text), HORIZONTAL_ALIGNMENT_LEFT, -1, _toys_label.get_theme_font_size("font_size")).x
	_toys_label.self_modulate.a = float(needed <= _toys_label.size.x + 1.0)


func first_control() -> Control:
	return remove_button if _open and in_place else row


func _press_row() -> void:
	var adding := _toys.is_empty()
	if adding:
		_commit(Choices.default_load())
	_set_open(true)
	if adding and not UiTheme.reduced_motion:
		_icons.open_up()
	if in_place:
		more_button.grab_focus()


func _open_workshop() -> void:
	var from: Control = workshop_button if in_place else row
	if not in_place:
		_set_open(false)
	workshop_requested.emit(from)


func _commit(next: Dictionary) -> void:
	_realism_refused = false
	if next.get("realism", false) and Choices.too_heavy(next, Choices.airplane_kg(_aircraft_id)):
		next = Choices.with_option(next, "realism", false)
		_realism_refused = true
	_toys = next
	_store.put(Store.aircraft_key(_aircraft_id), next)
	_refresh()


## Sizes and colours are remembered apart: cycling one of them must not replace the other's own choices.
func _remember_custom() -> void:
	if Choices.size_of(_toys).is_empty():
		_custom_sizes = Choices.slots_of(_toys)
	if Choices.palette_of(_toys).is_empty():
		_custom_colors = Choices.slots_of(_toys)


func _custom_with(custom: Array, keys: Array) -> Dictionary:
	var slots := Choices.slots_of(_toys)
	for i in mini(slots.size(), custom.size()):
		for key: String in keys:
			slots[i][key] = custom[i][key]
	return Choices.with_slots(_toys, slots)


func _cycle_shared(key: String) -> void:
	_commit(Choices.with_option(_toys, key, _after(Choices.Loadout.SHARED[key], Choices.shared(_toys, key))))


func _cycle_size() -> void:
	_remember_custom()
	var values: Array = Choices.SIZES.duplicate()
	if Choices.size_of(_custom_with(_custom_sizes, ["size"])).is_empty():
		values.append("")
	var next: String = _after(values, Choices.size_of(_toys))
	_commit(_custom_with(_custom_sizes, ["size"]) if next.is_empty() else Choices.with_size(_toys, next))


func _cycle_colors() -> void:
	_remember_custom()
	var values: Array = Choices.PALETTES.keys()
	if Choices.palette_of(_custom_with(_custom_colors, ["primary", "secondary"])).is_empty():
		values.append("")
	var next: String = _after(values, Choices.palette_of(_toys))
	_commit(_custom_with(_custom_colors, ["primary", "secondary"]) if next.is_empty() else Choices.with_palette(_toys, next))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _hint != null:
		_refresh()
	elif what == NOTIFICATION_THEME_CHANGED and _hint != null:
		_place_row_icon.call_deferred()
	elif what == NOTIFICATION_EXIT_TREE:
		_drop_pod()
	elif what == NOTIFICATION_ENTER_TREE:
		sync_pod.call_deferred()


func _refresh() -> void:
	var packed := not _toys.is_empty() and _refusal.is_empty()
	row.disabled = not _refusal.is_empty()
	_row_glyph.kind = "" if row.disabled else "open" if packed else "add"
	_row_glyph.queue_redraw()
	if row.disabled:
		row.text = "%s\n%s" % [tr("Parachutes"), tr(_refusal)]
	elif packed:
		var count := int(_toys.count)
		row.text = tr("1 parachute") if count == 1 else tr("%d parachutes") % count
		if _toys.get("realism", false):
			row.text += " · " + tr("Realism on")
	else:
		row.text = tr("Add parachutes")
	var sample := Choices.slots_of(_toys) if packed else Choices.palette_slots("sunset", 1, "medium")
	_row_canopies.show_slots(sample)
	_row_icon.modulate.a = 0.45 if row.disabled else 1.0
	_place_row_icon()
	if packed:
		_refresh_options()
	sync_pod()


func _refresh_options() -> void:
	var count := int(_toys.count)
	_icons.show_slots(Choices.slots_of(_toys))
	_count_label.text = str(count)
	_fit_toys_label.call_deferred() # after the icons take their room
	fewer_button.disabled = count <= 1
	more_button.disabled = count >= Choices.MAX_TOYS
	fewer_button.accessibility_name = tr("Fewer parachutes")
	more_button.accessibility_name = tr("More parachutes")
	fewer_button.tooltip_text = fewer_button.accessibility_name
	more_button.tooltip_text = more_button.accessibility_name
	var size_id := Choices.size_of(_toys)
	var palette := Choices.palette_of(_toys)
	size_button.text = "%s: %s" % [tr("Size"), tr(Choices.SIZE_LABELS.get(size_id, "Custom"))]
	colors_button.text = "%s: %s" % [tr("Colors"), tr(Choices.PALETTES[palette][0]) if not palette.is_empty() else tr("Custom")]
	drop_button.text = "%s: %s" % [tr("Drop"), tr("All together") if _toys.batch else tr("One by one")]
	drop_button.disabled = count == 1
	lights_button.text = "%s: %s" % [tr("Lights"), tr(Choices.LIGHT_LABELS[Choices.shared(_toys, "lights")])]
	beacon_button.text = "%s: %s" % [tr("Beacon"), tr(Choices.BEACON_LABELS[Choices.shared(_toys, "beacon")])]
	beacon_button.disabled = Choices.shared(_toys, "lights") == "off"
	blink_button.text = "%s: %s" % [tr("Blinking"), tr(Choices.BLINK_LABELS[Choices.shared(_toys, "blink")])]
	blink_button.disabled = not Choices.blinks(_toys)
	realism_button.text = "%s: %s" % [tr("Realism"), tr("On") if _toys.get("realism", false) else tr("Off")]
	_realism_note.text = tr("Too heavy for this airplane: the load is above 15% of its weight.") if _realism_refused \
		else tr("+%d g and a little drag. Lighter after each drop.") % Choices.grams(_toys)
	_refresh_release_hint()


func set_controller(profile: Dictionary, device: Dictionary) -> void:
	var bindings := preload("res://input/controller_actions.gd").effective_bindings(profile, {toy_release = true})
	_release_control = preload("res://ui/controller_prompts.gd").equipment_prompt(profile, device, "toy_release", bindings, true)
	if _added():
		_refresh_release_hint()


func _refresh_release_hint() -> void:
	var key := KeyLabels.label(KEY_I)
	if not _release_control.is_empty():
		key += " / " + _release_control
	_hint.text = tr("Press %s to drop") % key
	if _store.state == "newer":
		_hint.text += "\n" + tr("Saved by a newer version. Changes last for this session only.")


## Hang the pod from the model on show. A Node3D of ours carries it at the model's pose, so the cached model, its
## measured bounds and its lamps never include it. Home calls this whenever a preview becomes ready.
func sync_pod() -> void:
	var scene: Node3D = scene_source.call() if scene_source.is_valid() else null
	var toys := launch_load()
	if toys.is_empty() or not is_inside_tree() or not is_instance_valid(scene) or not scene.is_inside_tree() \
			or scene.airplane.get("aircraft_id", "") != _aircraft_id:
		_drop_pod()
		return
	var model: Node3D = scene.airplane.root
	var seat := Choices.Mount.resolve(_aircraft_id)
	var recipe := [scene.get_instance_id(), seat.recipe, toys.slots]
	if recipe != _pod_recipe or not is_instance_valid(_carrier):
		_drop_pod()
		_carrier = Node3D.new()
		_carrier.name = "ToyPodCarrier"
		scene.add_child(_carrier)
		_pod = load("res://render/toy_parachute_view.gd").new()
		if not _pod.setup_preview(_carrier, Vector3(0, seat.mount_up, seat.mount_aft), Choices.Loadout.recipes(toys),
				seat.pod_scale, seat.filler).is_empty():
			_drop_pod() # its models are missing
			return
		# Home's close inspection shows only this layer.
		load("res://render/camera/magnifier.gd").tag(_carrier)
		_pod_recipe = recipe
	_carrier.transform = model.transform


func _drop_pod() -> void:
	if _pod != null:
		_pod.dispose()
	_pod = null
	if is_instance_valid(_carrier):
		_carrier.queue_free()
	_carrier = null
	_pod_recipe = []


## Little canopies in the toys' real colours and relative sizes. More than four overlap in the room of four.
class Canopies extends Control:
	const SPAN := {"tiny": 0.62, "small": 0.76, "medium": 0.9, "large": 1.04, "extra_large": 1.16, "giant": 1.28}
	const ROOM := 4
	const GORES := 5
	const STEPS := 7
	var opening := 1.0:
		set(value):
			opening = value
			queue_redraw()
	var _slots: Array = []
	var _tween: Tween

	func _init() -> void:
		name = "Canopies"
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func show_slots(slots: Array) -> void:
		_slots = slots
		var cell := 26.0 * minf(UiTheme.text_scale, 1.5)
		custom_minimum_size = Vector2(cell * mini(slots.size(), ROOM) + 6.0, cell * 1.15)
		queue_redraw()

	func open_up() -> void:
		if _tween != null:
			_tween.kill()
		opening = 0.0
		_tween = create_tween()
		_tween.tween_property(self, "opening", 1.0, 0.55)

	func _draw() -> void:
		var cell := (custom_minimum_size.x - 6.0) / clampi(_slots.size(), 1, ROOM)
		var stride := cell * minf(1.0, (ROOM - 1.0) / maxi(_slots.size() - 1, 1))
		var top := (size.y - custom_minimum_size.y) * 0.5
		for i in _slots.size():
			# One after another, like the drop itself.
			var spread := smoothstep(0.0, 1.0, clampf(opening * (1.0 + 0.3 * (_slots.size() - 1)) - 0.3 * i, 0.0, 1.0))
			_canopy(Vector2(cell * 0.5 + stride * i, top), cell, _slots[i], spread)

	func _canopy(at: Vector2, cell: float, slot: Dictionary, spread: float) -> void:
		var radius: float = 0.5 * cell * SPAN[slot["size"]]
		var skirt := at + Vector2(0, cell * 0.60)
		var reach := Vector2(radius * lerpf(0.2, 1.0, spread), radius * lerpf(1.1, 0.95, spread))
		var toy := at + Vector2(0, cell * 1.02)
		var line := Color(UiTheme.TEXT_2, 0.75)
		for side: float in [-1.0, -0.33, 0.33, 1.0]:
			draw_line(skirt + Vector2(reach.x * side, 0), toy, line, 1.0, true)
		draw_circle(toy, cell * 0.085, Color(slot.primary), true, -1.0, true)
		for gore in GORES:
			var from := lerpf(-1.0, 1.0, float(gore) / GORES)
			var to := lerpf(-1.0, 1.0, float(gore + 1) / GORES)
			var outline := PackedVector2Array()
			for step in STEPS:
				var angle := PI * 0.5 * step / (STEPS - 1)
				outline.append(skirt + Vector2(from * sin(angle) * reach.x, -cos(angle) * reach.y))
			outline.append(skirt + Vector2((from + to) * 0.5 * reach.x, -reach.y * 0.12))
			for step in range(STEPS - 1, 0, -1):
				var angle := PI * 0.5 * step / (STEPS - 1)
				outline.append(skirt + Vector2(to * sin(angle) * reach.x, -cos(angle) * reach.y))
			var cloth := Color(slot.primary if gore % 2 == 0 else slot.secondary)
			draw_colored_polygon(outline, cloth)
			draw_polyline(outline, cloth, 1.0, true)
