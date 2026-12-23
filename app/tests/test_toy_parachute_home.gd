## TPD-14a. Home's parachutes card: one press adds a load, options open in place or in a dialog, keyboard and gamepad reach
## every choice, and an airplane without a load costs nothing.
## Run: godot --headless --path app --script res://tests/test_toy_parachute_home.gd
extends SceneTree

const Home := preload("res://ui/home.gd")
const Store := preload("res://app_state/toy_load_store.gd")
const Choices := preload("res://ui/toy_load_choices.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const UiScale := preload("res://ui/ui_scale.gd")
const UiInput := preload("res://ui/ui_input.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const STIK := "jensen-das-ugly-stik-60"
const LANGUAGES := ["en", "es", "de", "fr", "it", "ru", "pt_BR", "zh_Hans", "ja"]

var _checks := 0
var _failures := 0
var _path := "user://test_toy_parachute_home_%d.json" % Time.get_ticks_usec()
var ui: UiDriver


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _resize(size: Vector2i, text := 1.0) -> void:
	UiTheme.text_scale = text
	root.size = size
	UiScale.apply(root)
	await _frames()


func _frames() -> void:
	for frame in 6: await process_frame


func _run() -> void:
	ui = UiDriver.new(self)
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	await _resize(Vector2i(1920, 1080))
	var home := Home.new()
	home.set_aircraft(STIK)
	root.add_child(home)
	home.parachutes.use_store(Store.new(_path))
	await _frames()
	await _card(home)
	await _keyboard(home)
	await _airplanes(home)
	await _layouts(home)
	await _dialog(home)
	home.free()
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(_path + suffix):
			DirAccess.remove_absolute(_path + suffix)
	UiTheme.text_scale = 1.0
	TranslationServer.set_locale(locale)
	print("Toy parachute Home: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _card(home: Home) -> void:
	var card := home.parachutes
	_check("the card sits under the field, as wide", card.is_visible_in_tree() and card.in_place
		and card.get_global_rect().position.y >= home._field_card.get_global_rect().end.y
		and is_equal_approx(card.size.x, home._field_card.size.x))
	_check("nothing fitted costs nothing", card.launch_load().is_empty() and card._pod == null and card._carrier == null
		and card._dialog == null and not card.is_processing() and not FileAccess.file_exists(_path))
	_check("it offers one action", card.row.text == "Add parachutes" and not card.row.disabled and not card._options.visible)
	card.row.pressed.emit()
	await _frames()
	_check("one press adds three medium bright toys", card.launch_load() == Choices.default_load() and Store.new(_path).toys(
		Store.aircraft_key(STIK)) == Choices.default_load())
	_check("its options open and the field folds", card.is_open() and card._options.is_visible_in_tree() and not card.row.visible
		and home._field_fold.is_visible_in_tree() and not home.landscape_button.visible and not home._conditions_row.visible)
	_check("the card stays on screen", home.get_global_rect().encloses(card.get_global_rect()), card.get_global_rect())
	_check("the weight is told", card._realism_note.text.contains(str(Choices.grams(card.launch_load()))) and card._hint.text.contains("I"))
	card.more_button.pressed.emit()
	_check("a fourth toy", card.launch_load().count == 4 and not card.more_button.disabled)
	var narrow := card.size.x
	for press in Choices.MAX_TOYS:
		card.more_button.pressed.emit()
	await _frames()
	_check("twelve, then no more, in the same card", card.launch_load().count == 12 and card.more_button.disabled
		and card.size.x == narrow, [card.launch_load().count, card.size.x, narrow])
	card._commit(Choices.with_count(card._toys, 4))
	card.size_button.pressed.emit()
	card.colors_button.pressed.emit()
	card.drop_button.pressed.emit()
	card.lights_button.pressed.emit()
	card.beacon_button.pressed.emit()
	card.blink_button.pressed.emit()
	card.realism_button.pressed.emit()
	var toys := card.launch_load()
	_check("each row changes one thing", Choices.size_of(toys) == "large" and Choices.palette_of(toys) == "sunset" and toys.batch
		and toys.lights == "on" and toys.beacon == "white" and toys.blink == "fast" and toys.realism, toys)
	card.lights_button.pressed.emit()
	_check("without lights there is no beacon to choose", card.launch_load().lights == "off" and card.beacon_button.disabled
		and card.blink_button.disabled and card.launch_load().beacon == "white")
	for press in 2:
		card.lights_button.pressed.emit()
	for press in Choices.Loadout.SHARED.beacon.size() - 2:
		card.beacon_button.pressed.emit()
	_check("a beacon that is off does not blink", card.launch_load().beacon == "off" and not card.beacon_button.disabled and card.blink_button.disabled)
	card.beacon_button.pressed.emit()
	card.beacon_button.pressed.emit()
	_check("and comes back", card.launch_load() == toys, card.launch_load())
	home._field_fold.pressed.emit()
	await _frames()
	_check("opening the field again closes the options", not card.is_open() and home.landscape_button.visible
		and home.landscape_button.has_focus() and not home._field_fold.visible)
	_check("one line says what is packed", card.row.text == "4 parachutes · Realism on", card.row.text)
	card.reload()
	_check("the next visit shows the same", card.row.text == "4 parachutes · Realism on" and card.launch_load() == toys)
	# Colours and sizes set toy by toy in the Workshop stay reachable while cycling.
	var custom := Choices.with_count(Choices.default_load(), 2)
	custom.slots[1].primary = "123456"
	custom.slots[1]["size"] = "small"
	card._store.put(Store.aircraft_key(STIK), custom)
	card.reload()
	card.row.pressed.emit()
	_check("mixed choices read as custom", card.size_button.text.contains("Custom") and card.colors_button.text.contains("Custom"))
	for press in Choices.PALETTES.size() + 1:
		card.colors_button.pressed.emit()
	for press in Choices.SIZES.size() + 1:
		card.size_button.pressed.emit()
	_check("a full cycle returns to them", card.launch_load() == custom, card.launch_load())
	card.remove_button.pressed.emit()
	await _frames()
	_check("Remove empties the pod", card.launch_load().is_empty() and card.row.text == "Add parachutes" and card.row.has_focus()
		and not card.is_open() and Store.new(_path).toys(Store.aircraft_key(STIK)).is_empty())


func _keyboard(home: Home) -> void:
	var card := home.parachutes
	home.start_button.grab_focus()
	await ui.tap(KEY_RIGHT)
	_check("Right from Start still reaches the field", home.landscape_button.has_focus())
	_check("Down reaches the card", await ui.down_to("AddParachutes", 8), ui.focus_name())
	await ui.tap(KEY_ENTER)
	await _frames()
	_check("Enter adds and focuses the toys", card.is_open() and card.more_button.has_focus(), ui.focus_name())
	var reached := {}
	for press in 16:
		reached[ui.focus_name()] = true
		await ui.tap(KEY_DOWN)
	for wanted: String in ["ParachuteSize", "ParachuteColors", "ParachuteDrop", "ParachuteLights", "ParachuteBeacon", "ParachuteBlink", "ParachuteRealism", "ParachuteWorkshop"]:
		_check("Down reaches " + wanted, reached.has(wanted), reached.keys())
	card.size_button.grab_focus()
	UiInput.set_gamepad(UiDriver.FAKE_DEVICE)
	await ui.joy_button(JOY_BUTTON_A)
	_check("the gamepad changes a row", Choices.size_of(card.launch_load()) == "large")
	UiInput.isolate_joypads()
	card.fewer_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_ENTER)
	_check("the last step hands focus over", card.launch_load().count == 1 and card.fewer_button.disabled and card.more_button.has_focus())
	await ui.tap(KEY_ESCAPE)
	await _frames()
	_check("Back closes the options first", not card.is_open() and card.row.has_focus(), ui.focus_name())
	await ui.tap(KEY_LEFT)
	_check("Left returns to the rail", home.start_button.has_focus(), ui.focus_name())
	card.row.grab_focus()
	await ui.tap(KEY_ESCAPE)
	_check("Back again focuses Fly without launching", home.fly_button.has_focus() and not home._fly_sent)
	for button: Button in [card.fewer_button, card.more_button]:
		_check("screen readers get a name", not button.accessibility_name.is_empty())
	card.remove()


func _airplanes(home: Home) -> void:
	var card := home.parachutes
	for id: String in ["extra-300-electric", "guaro3d-twin-porter", "moonrunner-x99"]:
		home.set_aircraft(id)
		await _frames()
		_check(id + " explains why not", card.row.is_visible_in_tree() and card.row.disabled
			and card.row.text.contains(Choices.refusal(id)) and card.launch_load().is_empty(), card.row.text)
	home.set_aircraft("xcell-60-research")
	await _frames()
	_check("helicopters have no card", not card.visible and card.launch_load().is_empty())
	home.set_aircraft(STIK)
	await _frames()
	_check("the airplane brings it back", card.is_visible_in_tree() and not card.row.disabled)
	# Realism above 15 % of the airplane is refused in words and keeps the rest of the load.
	Choices._mass_by_id[STIK] = 1.0
	card.row.pressed.emit()
	card.realism_button.pressed.emit()
	_check("a light airplane refuses Realism and says why", not card.launch_load().has("realism") and card.launch_load().count == 3
		and card._realism_note.text.contains("15%"), card._realism_note.text)
	Choices._mass_by_id.erase(STIK)
	card.remove()


func _layouts(home: Home) -> void:
	var card := home.parachutes
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		await _resize(size)
		for language: String in LANGUAGES:
			TranslationServer.set_locale(language)
			await _frames()
			card.row.pressed.emit()
			await _frames()
			var bounds := card.get_global_rect()
			_check("%s %s open card fits" % [size, language], card.is_open() and home.get_global_rect().encloses(bounds)
				and not bounds.intersects(home._field_card.get_global_rect())
				and is_equal_approx(bounds.size.x, home._field_card.size.x), [bounds, home._field_card.size])
			for button: Button in card.rows():
				if button.is_visible_in_tree():
					_check("%s %s %s is inside" % [size, language, button.name], bounds.encloses(button.get_global_rect()), button.get_global_rect())
			card.remove()
			await _frames()
	TranslationServer.set_locale("en")
	await _frames()


func _dialog(home: Home) -> void:
	var card := home.parachutes
	await _resize(Vector2i(1280, 720))
	card.row.grab_focus()
	home.show_update({"version": "1.0", "tag": "v1.0"})
	await _frames()
	_check("an update notice moves the card into the Flight page", not card.in_place and home._pages[0].is_ancestor_of(card)
		and card.is_visible_in_tree() and card.row.has_focus(), ui.focus_name())
	_check("the focused row is scrolled into view", home._scroll.get_global_rect().grow(1.0).encloses(card.row.get_global_rect()),
		[home._scroll.get_global_rect(), card.row.get_global_rect()])
	card.row.pressed.emit()
	await _frames()
	_check("there it opens a dialog", card._dialog != null and card._dialog.visible and card._scroll.is_ancestor_of(card._options)
		and card.row.is_visible_in_tree() and card.more_button.has_focus() and home.landscape_button.visible)
	card.lights_button.pressed.emit()
	card._dialog.hide()
	await _frames()
	_check("closing keeps the choices", not card.is_open() and card.launch_load().lights == "on" and card.row.text == "3 parachutes")
	_check("the longer row stays in view", home._scroll.get_global_rect().grow(1.0).encloses(card.row.get_global_rect()),
		[home._scroll.get_global_rect(), card.row.get_global_rect()])
	home.hide_update()
	await _frames()
	_check("and it moves back beside the airplane", card.in_place and card.get_parent() == home
		and home.get_global_rect().encloses(card.get_global_rect()) and is_equal_approx(card.global_position.x, home._field_card.global_position.x)
		and card.global_position.y >= home._field_card.get_global_rect().end.y, card.get_global_rect())
	for text: float in [1.5, 2.0]:
		await _resize(Vector2i(1280, 720), text)
		TranslationServer.set_locale("de")
		await _frames()
		card.row.pressed.emit()
		await _frames()
		_check("text ×%s: one line per button in the dialog" % text, not card.in_place and card._dialog.visible
			and card.remove_button.size.y < 70.0 * text and card.fewer_button.size.y < 70.0 * text and card.more_button.size.y < 70.0 * text
			and card._dialog.get_ok_button().size.y < 70.0 * text, [card._dialog.get_ok_button().size, card.remove_button.size, card.fewer_button.size, card.more_button.size])
		_check("text ×%s: the dialog fits the window" % text, Rect2i(Vector2i.ZERO, Vector2i(home.size)).encloses(Rect2i(card._dialog.position, card._dialog.size)),
			[card._dialog.position, card._dialog.size, home.size])
		card.close_options()
		TranslationServer.set_locale("en")
	await _resize(Vector2i(1280, 720))
	card.row.pressed.emit()
	_check("options open in place again", card._stack.is_ancestor_of(card._options) and card._options.is_visible_in_tree())
	card.remove()
