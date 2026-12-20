# UI-06d-R2: launch captions stay inside Home and refresh after a live locale change.
extends SceneTree

const UiDriver := preload("res://tests/ui_driver.gd")
const UiScale := preload("res://ui/ui_scale.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
var _checks := 0
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var script: Script = load("res://ui/home.gd")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--home="): script = load(arg.trim_prefix("--home="))
	var locale := TranslationServer.get_locale()
	UiTheme.compact_layout = true
	var home: Control = script.new()
	root.size = Vector2i(1280, 720)
	home.set_aircraft("xcell-60-research")
	home.start_requested.connect(home.set_start_choice)
	root.add_child(home)
	var driver := UiDriver.new(self)
	for lang in ["en", "es", "en"]:
		TranslationServer.set_locale(lang)
		# No set_aircraft/set_start_choice after this locale change: the notification must refresh it.
		for frame in range(6): await process_frame
		_check("%s pad caption follows live locale" % lang, home.start_button.text == TranslationServer.translate("Start: helicopter pad"))
		_check("%s startup instructions follow live locale" % lang, home.limits_label.text == TranslationServer.translate("Experimental helicopter. On the pad: arm, release hold, wait for RPM, then raise collective."))
		_check("%s launch tooltip follows live locale" % lang, home.start_button.tooltip_text == TranslationServer.translate("Choose a stopped rotor on the pad or a trimmed practice hover."))
		_check_layout(home, lang + " pad")
		home.start_button.grab_focus()
		await driver.tap(KEY_ENTER)
		for frame in range(6): await process_frame
		_check("%s Enter selects hover" % lang, home.start_choice == "airborne" and home.start_button.text == TranslationServer.translate("Start: hover"))
		_check("%s selection retains focus" % lang, home.start_button.has_focus())
		_check_layout(home, lang + " hover")
		await driver.tap(KEY_ENTER)
		for frame in range(6): await process_frame
		_check("%s Enter returns to pad" % lang, home.start_choice == "runway")
	# The same wrapping policy covers both airplane launch captions; the former half-power choice is the airborne
	# start (D6e-R4: every launch is trimmed for 50 % throttle).
	for lang in ["en", "es"]:
		TranslationServer.set_locale(lang)
		home.set_aircraft("jensen-das-ugly-stik-60")
		home.set_start_choice("airborne_half_power")
		for frame in range(6): await process_frame
		_check("%s former half-power choice is the trimmed airborne start" % lang, home.start_choice == "airborne"
			and home.start_button.text == TranslationServer.translate("Start: in the air"))
		_check_layout(home, lang + " airplane")
		home.set_start_choice("runway")
		for frame in range(6): await process_frame
		_check("%s runway choice is restored" % lang, home.start_choice == "runway")
		_check_layout(home, lang + " airplane runway")
	await _check_field_setup(home, driver)
	home.free()
	await _check_return_hangar(script)
	await _check_clock_focus(script)
	TranslationServer.set_locale(locale)
	print("Home launch layout: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check_field_setup(home: Control, driver: RefCounted) -> void:
	var card: Control = home.get_node("FieldSetup")
	var rail: Control = home.get_node("HomeRail")
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = size
		UiScale.apply(root)
		for lang in ["en", "es", "de", "fr", "it", "ru", "pt_BR", "zh_Hans", "ja"]:
			TranslationServer.set_locale(lang)
			for frame in 6: await process_frame
			var area: Rect2 = home.showcase_area()
			var bounds := card.get_global_rect()
			_check("%s %s field setup leaves the aircraft clear" % [size, lang],
				card.is_visible_in_tree() and home.get_global_rect().encloses(bounds)
				and not bounds.intersects(home.get_node("HeaderActions").get_global_rect())
				and area.has_area() and area.position.x * size.x >= rail.get_global_rect().end.x
				and area.end.x * size.x <= bounds.position.x)
			_check("%s %s shows time and aircraft actions without scrolling" % [size, lang],
				bounds.encloses(home.time_button.get_global_rect())
				and home._scroll.get_global_rect().encloses(home._change_aircraft.get_global_rect()))
		home.start_button.grab_focus()
		await driver.tap(KEY_RIGHT)
		_check("Right from Start reaches the field", home.landscape_button.has_focus())
		await driver.tap(KEY_LEFT)
		_check("Left from the field returns to Start", home.start_button.has_focus())
		await driver.tap(KEY_UP)
		_check("Up from Start reaches Change aircraft", home._change_aircraft.has_focus())
		await driver.tap(KEY_ENTER)
		_check("Change aircraft opens Hangar and hides field setup", home.is_hangar_shown() and not card.visible)
		home.hangar_search.grab_focus()
		home.hangar_search.edit()
		await driver.tap(KEY_ESCAPE)
		_check("first Esc ends a Hangar search edit", home.is_hangar_shown() and not home.hangar_search.is_editing())
		await driver.tap(KEY_ESCAPE)
		_check("Back from Hangar restores Flight and focuses Fly", card.visible and home.fly_button.has_focus())
		home._select_page(2)
		home.statistics_button.grab_focus()
		await driver.tap(KEY_ESCAPE)
		_check("Back from Practice restores Flight", card.visible and home.fly_button.has_focus())
		home._details_button.grab_focus()
		await driver.tap(KEY_ENTER)
		await driver.tap(KEY_ESCAPE)
		_check("Back from flight details closes the section and restores focus",
			not home._flight_details.visible and home._details_button.has_focus())
		home.time_button.grab_focus()
		root.size = Vector2i(1024, 768)
		UiScale.apply(root)
		for frame in 6: await process_frame
		_check("resizing into the rail preserves time focus", home.time_button.has_focus()
			and rail.is_ancestor_of(home.time_button) and not card.visible)
		root.size = size
		UiScale.apply(root)
		for frame in 6: await process_frame
		_check("restoring the field card preserves time focus", home.time_button.has_focus()
			and card.is_ancestor_of(home.time_button) and card.visible)
		home.show_update({"version": "1.0", "tag": "v1.0"})
		for frame in 6: await process_frame
		_check("a release notice moves the focused field selector into the rail", not card.visible
			and home.time_button.has_focus() and rail.is_ancestor_of(home.time_button))
		home.hide_update()
		for frame in 6: await process_frame
		_check("dismissing the notice restores field layout and focus", card.visible
			and home.time_button.has_focus() and card.is_ancestor_of(home.time_button))
		await driver.tap(KEY_ESCAPE)
		_check("Back from the clock focuses Fly without launching", home.fly_button.has_focus() and not home._fly_sent)
	TranslationServer.set_locale("en")


## A staged return from Pause opens the Hangar on the same frame that Home enters the tree.
func _check_return_hangar(script: Script) -> void:
	root.size = Vector2i(1920, 1080)
	UiScale.apply(root)
	var home: Control = script.new()
	home.set_aircraft("jensen-das-ugly-stik-60")
	root.add_child(home)
	home.open_aircraft_catalog("jensen-das-ugly-stik-60")
	for pixels: Vector2i in [Vector2i(1920, 1080), Vector2i(3840, 2160)]:
		if root.size != pixels:
			root.size = pixels
			UiScale.apply(root)
		for frame in range(6): await process_frame
		var bottom: float = home._hangar_panel.get_global_rect().end.y
		var paint_top: float = home._livery_row.get_global_rect().position.y
		_check("%s Hangar fills the space above the paint selector" % pixels,
			home.is_hangar_shown() and is_equal_approx(paint_top - bottom, 16.0))
		_check("%s Hangar shows multiple complete vehicle rows" % pixels,
			home._hangar_scroll.size.y >= 2.0 * home._catalog_buttons[0].size.y)
	home.free()

func _check_clock_focus(script: Script) -> void:
	root.size = Vector2i(1280, 720)
	UiScale.apply(root)
	UiTheme.text_scale = 2.0
	var home: Control = script.new()
	home.theme = UiTheme.build()
	root.add_child(home)
	home.focus_time_of_day.call_deferred()
	for frame in 8: await process_frame
	_check("the focused clock stays in view after 200% layout settles", home.time_button.has_focus()
		and home._scroll.get_global_rect().encloses(home.time_button.get_global_rect()))
	home.free()
	UiTheme.text_scale = 1.0


func _check_layout(home: Control, label: String) -> void:
	var sidebar: Control = home.get_node("HomeRail")
	var button: Button = home.start_button
	var card: Control = home.find_child("PreparedFlight", true, false)
	_check(label + " compact rail remains bounded", sidebar.size.x <= 304.0)
	_check(label + " button stays inside its card", button.global_position.x >= card.global_position.x and button.global_position.x + button.size.x <= card.global_position.x + card.size.x)
	_check(label + " full button height fits its content", button.size.y >= button.get_combined_minimum_size().y - 0.5)

func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)
