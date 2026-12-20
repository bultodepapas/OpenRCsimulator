# UI-04b: Help and about, from Home and from the pause menu, with real key events. Key labels follow the keyboard
# layout (an injected AZERTY / Russian mapping; headless itself has no layout and must give QWERTY names without
# an engine ERROR, which test.sh would catch).
# Run: godot --headless --path . --audio-driver Dummy --script res://tests/test_ui_help.gd
extends SceneTree

const UiDriver := preload("res://tests/ui_driver.gd")
const KeyLabels := preload("res://ui/key_labels.gd")
const KeyCap := preload("res://ui/key_cap.gd")
const Reference := preload("res://ui/controls_reference.gd")
const HelpScreen := preload("res://ui/help_screen.gd")
const Preferences := preload("res://app_state/preferences.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const UiInput := preload("res://ui/ui_input.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
var _prefs := "user://test_ui_help_settings_%d.cfg" % OS.get_process_id()

var _failures := 0
var ui: RefCounted


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	ui = UiDriver.new(self)
	_run.call_deferred()


func _caps_text(n: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for cap in [n] + n.find_children("*", "PanelContainer", true, false):
		if cap is PanelContainer and cap.theme_type_variation == "KeyCap":
			var l: Array = cap.find_children("*", "Label", true, false)
			out.append(l[0].text if not l.is_empty() else "<drawn>")
	return out


func _label_texts(n: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for label in n.find_children("*", "Label", true, false):
		out.append(label.text)
	return out


func _check_gamepad_scrolling() -> void:
	root.size = Vector2i(1920, 1080)
	for locale: String in ["en", "es"]:
		TranslationServer.set_locale(locale)
		for scale: float in [1.0, 2.0]:
			UiTheme.text_scale = scale
			UiInput.set_gamepad(UiDriver.FAKE_DEVICE, {navigate_down = {type = "button", button = JOY_BUTTON_Y}})
			var help := HelpScreen.new()
			root.add_child(help)
			help.set_process(false)
			await ui.settle()
			if scale < 1.5:
				# UI-40h: at normal text size every Help page fits 1080p, so there is nothing to scroll.
				var tall := PackedStringArray()
				for id: String in ["flight", "aircraft", "radio", "about"]:
					help.show_page(id)
					await ui.settle()
					var page_bar := help._help_scroll.get_v_scroll_bar()
					if page_bar.max_value - page_bar.page > 0.0:
						tall.append(id)
				_check("%s 100%% every Help page fits 1080p without scrolling" % locale, tall.is_empty(), str(tall))
				help.free()
				await process_frame
				continue
			help._help_scroll.grab_focus()
			await ui.settle()
			var bar := help._help_scroll.get_v_scroll_bar()
			var foreign := InputEventJoypadMotion.new()
			foreign.device = UiDriver.FAKE_DEVICE + 1
			foreign.axis = JOY_AXIS_LEFT_Y
			foreign.axis_value = 1.0
			Input.parse_input_event(foreign)
			await ui.settle()
			_check("%s %.0f%% foreign radio cannot scroll Help" % [locale, scale * 100.0], bar.value == 0.0)
			var press := InputEventJoypadButton.new()
			press.device = UiDriver.FAKE_DEVICE
			press.button_index = JOY_BUTTON_Y
			press.pressed = true
			Input.parse_input_event(press)
			await ui.settle()
			_check("%s %.0f%% remapped pad scrolls while reading stays focused" % [locale, scale * 100.0],
				bar.value > 0.0 and help._help_scroll.has_focus())
			for repeat: int in 100:
				help._process(0.1)
			_check("%s %.0f%% held pad reaches the final Help section" % [locale, scale * 100.0], bar.value == bar.max_value - bar.page)
			press.pressed = false
			Input.parse_input_event(press)
			await ui.settle()
			help._process(0.5)
			_check("Help release stops repeated scrolling", help._scroll_direction == 0)
			await ui.tap(KEY_HOME)
			_check("keyboard Home remains available in Help", bar.value == 0.0)
			await ui.tap(KEY_END)
			_check("keyboard End remains available in Help", bar.value == bar.max_value - bar.page)
			await ui.joy_axis(JOY_AXIS_LEFT_Y, -1.0)
			for repeat: int in 100:
				help._process(0.1)
			_check("selected stick reaches the beginning of Help", bar.value == 0.0)
			await ui.joy_axis(JOY_AXIS_LEFT_Y, 0.0)
			await ui.joy_axis(JOY_AXIS_LEFT_X, 1.0)
			_check("selected pad has a direct route from reading to Close", help.close_button.has_focus())
			await ui.joy_axis(JOY_AXIS_LEFT_X, 0.0)
			help._help_scroll.grab_focus()
			await ui.joy_axis(JOY_AXIS_LEFT_Y, -1.0)
			_check("%s %.0f%% Up at the top of a Help page returns to its tab" % [locale, scale * 100.0],
				ui.focus_name() == "FlightTab", ui.focus_name())
			await ui.joy_axis(JOY_AXIS_LEFT_Y, 0.0)
			help.free()
			await process_frame
	UiInput.isolate_joypads()
	UiTheme.text_scale = 1.0
	TranslationServer.set_locale("en")
	root.size = Vector2i(1280, 720)


func _run() -> void:
	root.size = Vector2i(1280, 720) # headless Window otherwise defaults to 64×64
	await process_frame
	# Key labels: the layout's printed character for a physical key, never stored state.
	var azerty := func(k: Key) -> Key: return { KEY_A: KEY_Q, KEY_Q: KEY_A, KEY_W: KEY_Z, KEY_Z: KEY_W }.get(k, k)
	var russian := func(k: Key) -> Key: return { KEY_A: 0x424 as Key, KEY_W: 0x426 as Key }.get(k, k)
	_check("headless (no layout): QWERTY names", [KeyLabels.label(KEY_A), KeyLabels.label(KEY_W), KeyLabels.label(KEY_F3)] == ["A", "W", "F3"])
	_check("AZERTY: physical A, W, Z print Q, Z, W", [KeyLabels.label(KEY_A, azerty), KeyLabels.label(KEY_W, azerty), KeyLabels.label(KEY_Z, azerty)] == ["Q", "Z", "W"])
	_check("Russian: physical A, W print Ф, Ц", [KeyLabels.label(KEY_A, russian), KeyLabels.label(KEY_W, russian)] == ["Ф", "Ц"])
	var arrow_cap := KeyCap.for_key(KEY_LEFT)
	_check("named keys get names, arrows are drawn", KeyLabels.label(KEY_ESCAPE) == "Esc" and _caps_text(arrow_cap) == PackedStringArray(["<drawn>"]))
	arrow_cap.free()
	TranslationServer.set_locale("es")
	_check("named keys are translated", KeyLabels.label(KEY_ENTER) == "Intro" and KeyLabels.label(KEY_UP) == "Flecha arriba")
	TranslationServer.set_locale("en")
	await _check_gamepad_scrolling()

	# Help from Home.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_prefs))
	var app: Node = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = _prefs
	root.add_child(app)
	await ui.settle()
	await ui.tap(KEY_DOWN) # Workshop
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_RIGHT)
	_check("Home: Help reachable by keyboard", ui.focus_name() == "Help", ui.focus_name())
	await ui.tap(KEY_ENTER)
	var help: CanvasLayer = app.help
	_check("Enter opens Help, focus on Close", help != null and ui.focus_name() == "Close", ui.focus_name())
	var keys := 0
	for table in [Reference.SHORTCUTS, Reference.FLIGHT]:
		for row in table:
			keys += row[0].size()
	_check("Help shows every key of the shared table (%d)" % keys, _caps_text(help).size() == keys, str(_caps_text(help)))
	var engine_version := Engine.get_version_info()
	var engine_label := "Godot %d.%d" % [engine_version.major, engine_version.minor]
	_check("about: development build, Godot, licence", "development build" in help.about_label.text and engine_label in help.about_label.text
		and "MIT" in help.about_label.text, help.about_label.text)
	_check("about credits the Twin Porter artist", "PC-6 Twin Porter 3D model: Luis Fernando Corado Granadillo (guaro3d)" in help.about_label.text)
	_check("Help documents gear AUX and the optional gear action",
		help.radio_help_label.text.contains("gear AUX") and help.radio_help_label.text.contains("Toggle landing gear"), help.radio_help_label.text)
	var scroll: ScrollContainer = help.find_children("*", "ScrollContainer", true, false)[0]
	_check("Help scrolls to keyboard focus", scroll.follow_focus)
	# Wrapped columns settle after their bounded parent assigns its final width.
	for frame in 4: await process_frame
	_check("English Help keeps its body and Close inside the real viewport",
		scroll.size.y >= 100 and root.get_visible_rect().encloses(scroll.get_global_rect())
		and root.get_visible_rect().encloses(help.close_button.get_global_rect()))
	# UI-40h: one page per task; every key sits on exactly one page (the count above includes hidden pages).
	_check("Help opens on the Flight page", help.current_page() == "flight" and help._pages[0].is_visible_in_tree()
		and not help.about_label.is_visible_in_tree())
	_check("Help sorts keys by task: Flight has Esc, Aircraft the gear, Radio the calibration, About the recording",
		_caps_text(help._pages[0]).has("Esc") and _caps_text(help._pages[1]).has("G")
		and _caps_text(help._pages[2]).has("K") and _caps_text(help._pages[3]).has("T")
		and not _caps_text(help._pages[0]).has("G") and not _caps_text(help._pages[0]).has("T"))
	await ui.tap(KEY_DOWN)
	_check("Down from Close reaches the Help tabs", ui.focus_name().ends_with("Tab"), ui.focus_name())
	for step in 4:
		if ui.focus_name() == "AboutTab":
			break
		await ui.tap(KEY_RIGHT)
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("keyboard opens the About page", help.current_page() == "about" and help.about_label.is_visible_in_tree(),
		help.current_page())
	await ui.tap(KEY_DOWN)
	_check("Down from the tabs reaches the page", scroll.has_focus(), ui.focus_name())
	await ui.tap(KEY_END)
	_check("English Help About is inside the reading area", scroll.get_global_rect().grow(1).encloses(help.about_label.get_global_rect()))
	await ui.tap(KEY_HOME)
	await ui.tap(KEY_UP)
	_check("Up at the top returns to the About tab", ui.focus_name() == "AboutTab", ui.focus_name())
	await ui.tap(KEY_ESCAPE)
	_check("Esc closes Help, focus back on Help", app.help == null and ui.focus_name() == "Help", ui.focus_name())
	_check("Esc in Help did not start or quit anything", app.flight == null and app.home != null)

	# Help in Spanish: every translatable text has a translation.
	TranslationServer.set_locale("es")
	app.open_help(null)
	await ui.settle()
	var untranslated := PackedStringArray()
	for c in app.help.find_children("*", "", true, false):
		if (c is Label or c is Button) and c.can_auto_translate() and c.text != "" and c.atr(c.text) == c.text and c.text != "RADIO":
			untranslated.append(c.text)
	_check("Help: every text translated to Spanish", untranslated.is_empty(), str(untranslated))
	_check("about in Spanish", "versión de desarrollo" in app.help.about_label.text, app.help.about_label.text)
	_check("Spanish Help documents gear AUX and the optional gear action",
		app.help.radio_help_label.text.contains("AUX") and app.help.radio_help_label.text.contains("Alternar tren de aterrizaje"), app.help.radio_help_label.text)
	var es_scroll: ScrollContainer = app.help.find_children("*", "ScrollContainer", true, false)[0]
	var es_page: Control = es_scroll.get_child(0)
	for frame in 4: await process_frame
	_check("Spanish Help content fits horizontally", es_page.size.x <= es_scroll.size.x + 1)
	app.help.show_page("about")
	await ui.settle()
	es_scroll.grab_focus()
	await ui.tap(KEY_HOME)
	_check("Spanish Help keyboard scrolling reaches the complete About credit", es_scroll.get_global_rect().grow(1).encloses(app.help.about_label.get_global_rect()))
	await ui.tap(KEY_END)
	var es_bar := es_scroll.get_v_scroll_bar()
	_check("Spanish Help keyboard scrolling reaches the end of About", absf(es_bar.value - (es_bar.max_value - es_bar.page)) < 1.0)
	app.close_help()
	TranslationServer.set_locale("en")
	await ui.settle()

	# A selected research helicopter gets its own axes and handled shortcut set.
	app.set_aircraft("xcell-60-research")
	app.open_help(null)
	await ui.settle()
	var rotorcraft_help: CanvasLayer = app.help
	var rotorcraft_caps := _caps_text(rotorcraft_help)
	var rotorcraft_labels := _label_texts(rotorcraft_help)
	var rotorcraft_scroll: ScrollContainer = rotorcraft_help.find_children("*", "ScrollContainer", true, false)[0]
	var rotorcraft_page: Control = rotorcraft_scroll.get_child(0)
	for frame in 4: await process_frame
	var rotorcraft_key_count := 0
	for table in [Reference.shortcut_table(Reference.ROTORCRAFT), Reference.flight_table(Reference.ROTORCRAFT)]:
		for row in table:
			rotorcraft_key_count += row[0].size()
	var rotorcraft_copy := "\n".join(rotorcraft_labels)
	_check("rotorcraft Help receives its explicit vehicle context", rotorcraft_help._vehicle_type == Reference.ROTORCRAFT)
	_check("rotorcraft Help keeps arm, hold, trainer and flight mode on its Aircraft page",
		rotorcraft_help._page_ids == PackedStringArray(["flight", "aircraft", "radio", "about"])
		and Array(_caps_text(rotorcraft_help._pages[1])) == ["I", "G", "H", "B"], str(_caps_text(rotorcraft_help._pages[1])))
	_check("rotorcraft Help shows every key in its own tables", rotorcraft_caps.size() == rotorcraft_key_count,
		"%d caps for %d listed keys" % [rotorcraft_caps.size(), rotorcraft_key_count])
	_check("rotorcraft Help keeps the reference horizontally contained at 720p", rotorcraft_page.size.x <= rotorcraft_scroll.size.x + 1
		and rotorcraft_scroll.size.y >= 100 and root.get_visible_rect().encloses(rotorcraft_scroll.get_global_rect()))
	_check("rotorcraft Help names cyclic, yaw and collective", rotorcraft_labels.has("Cyclic roll")
		and rotorcraft_labels.has("Cyclic pitch") and rotorcraft_labels.has("Yaw") and rotorcraft_labels.has("Collective"))
	_check("rotorcraft Help explains idle-up curves, trainer and zero-drive",
		rotorcraft_labels.has("Flight mode: normal / idle-up curves")
		and rotorcraft_labels.has("Trainer mode") and rotorcraft_labels.has("Zero-drive hold"))
	_check("rotorcraft Help does not show airplane trim, smoke, reload or engine-fuel shortcuts",
		not rotorcraft_copy.to_lower().contains("trim") and not rotorcraft_copy.to_lower().contains("smoke")
		and not rotorcraft_caps.has("F5") and not rotorcraft_caps.has("F6") and not rotorcraft_caps.has("F7")
		and not rotorcraft_caps.has("F8") and not rotorcraft_caps.has("F9"))
	_check("rotorcraft Help describes available weather and collective radio input",
		rotorcraft_help.field_conditions_label.text.contains("ground pad or practice hover")
		and rotorcraft_help.radio_help_label.text.contains("lower collective to arm the input")
		and rotorcraft_help.radio_help_label.text.contains("displayed start pitch")
		and rotorcraft_help.radio_help_label.text.contains("Assign Helicopter arm, hold and flight mode")
		and not rotorcraft_help.radio_help_label.text.contains("engine starts"))
	app.close_help()
	# The shell retains the helicopter for the next flight, while Home selects another activity.
	for choice: Array in [["openrc-fpv5-x1", "multirotor", "Arm or disarm: E"], ["mt8-bisonte", "ground", "forward / reverse"],
			["monster-car-2", "ground", "No reverse"], ["rc-blimp-5m", "airship", "vector thrust"]]:
		app.home.set_activity(choice[0])
		app.open_help(null)
		_check("Help describes the selected " + choice[0], app.home.aircraft_id == "xcell-60-research"
			and app.help._vehicle_type == choice[1] and str(app.help._controls_label.text).contains(choice[2])
			and not app.help._page_ids.has("aircraft") and not app.help._page_ids.has("radio"))
		app.close_help()
		_check("Imported runway refuses " + choice[0], not app.home.supports_imported_runway())
	app.home._open_landscape_import()
	var importer: Window = app.home._landscape_import
	importer._selection = {installed = true}
	importer._preview = {id = "fixture", calibration = {version = 1}}
	importer._set_busy(false)
	var attempts := [0]
	importer.flight_requested.connect(func(_id: String) -> void: attempts[0] += 1)
	importer._fly_selected()
	_check("calibrated preview explains the activity restriction and retains the dialog", importer.visible and importer._fly.disabled
		and importer._status.text.contains("Choose an airplane") and attempts[0] == 0)
	importer.hide()
	app.set_aircraft(Catalog.DEFAULT_ID)
	await ui.settle()

	# Help from the pause menu: keys swallowed, Esc closes Help only.
	app.start_flight()
	await create_timer(0.3).timeout
	var session: Node = app.flight.session
	app.open_pause()
	await ui.settle()
	for _step in 12: # Pause actions can vary by active vehicle and enabled airplane modules.
		if ui.focus_name() == "Help":
			break
		await ui.tap(KEY_DOWN)
	_check("pause: Help reachable", ui.focus_name() == "Help", ui.focus_name())
	await ui.tap(KEY_ENTER)
	var tick: int = session.sim.tick
	await ui.tap(KEY_R)
	await ui.tap(KEY_T)
	_check("Help over the pause menu swallows flight keys", app.help != null and session.sim.tick == tick and not app.flight.recorder.recording)
	await ui.tap(KEY_ESCAPE)
	_check("Esc closes Help, the pause menu stays", app.help == null and app.pause_menu != null and ui.focus_name() == "Help", ui.focus_name())
	await ui.tap(KEY_ESCAPE)
	_check("Esc again continues the flight", app.pause_menu == null and not session.sim.paused)

	await ui.close_app(app)

	# First-flight hint: once, three items, no keyboard focus, only flown time counts, remembered.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_prefs))
	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = _prefs
	root.add_child(app)
	await ui.settle()
	await ui.tap(KEY_ENTER) # Fly
	await ui.settle()
	var hints: Array = app.flight.find_children("FirstFlightHint", "", true, false)
	_check("first flight: the hint shows, three items", hints.size() == 1 and _caps_text(hints[0]).size() == 4 + 2 + 1, str(_caps_text(hints[0]) if not hints.is_empty() else []))
	var hint: CanvasLayer = hints[0]
	_check("the hint takes no keyboard focus", root.gui_get_focus_owner() == null)
	var ev := InputEventKey.new()
	ev.keycode = KEY_RIGHT
	ev.physical_keycode = KEY_RIGHT
	ev.pressed = true
	Input.parse_input_event(ev)
	await create_timer(0.3).timeout
	_check("flight keys fly under the hint", app.flight.session.raw.roll == 1.0)
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	app.open_pause()
	# Allow half a second from this checkpoint, independent of renderer/test load.
	hint.duration_s = float(hint.get("_flown")) + 0.5
	await create_timer(1.0).timeout
	_check("paused flight hides its tutorial without consuming it", not hint.visible and not app.preferences.first_flight_hint_seen)
	app.continue_flight()
	await ui.settle()
	_check("Resume restores the remaining tutorial", hint.visible)
	await create_timer(0.8).timeout
	_check("after 0.5 s flown it goes and is remembered", not hint.visible and app.preferences.first_flight_hint_seen)
	_check("the flag is not written during the flight", not Preferences.load_from(_prefs).first_flight_hint_seen)
	app.open_pause()
	_check("the next Pause saves the flag", Preferences.load_from(_prefs).first_flight_hint_seen)
	await ui.settle()
	app.end_flight()
	await ui.settle()
	await ui.tap(KEY_ENTER) # Fly again
	await ui.settle()
	_check("next flight: no hint", app.flight.find_children("FirstFlightHint", "", true, false).is_empty())
	app.open_pause()
	app.open_help()
	app.help.find_child("ShowHintAgain", true, false).pressed.emit()
	_check("Show again restores this keyboard tutorial", app.flight.get_node_or_null("FirstFlightHint") != null
		and Preferences.load_from(_prefs).first_flight_hints == {"airplane/keyboard": false})
	app.close_help()
	app.end_flight()
	await ui.settle()
	app.set_aircraft("xcell-60-research")
	app.start_flight()
	await ui.settle()
	var helicopter_hint: Node = app.flight.get_node_or_null("FirstFlightHint")
	_check("the helicopter keeps separate tutorial progress", helicopter_hint != null)
	if helicopter_hint != null:
		helicopter_hint.finish()
	app.open_pause()
	_check("dismissal persists only for the flown family and source", Preferences.load_from(_prefs).first_flight_hints == {
		"airplane/keyboard": false, "rotorcraft/keyboard": true})
	await ui.close_app(app)
	var direct: Node = load("res://app_root.tscn").instantiate()
	direct.user_args = PackedStringArray(["--quick-flight"])
	direct.preferences_path = "user://test_ui_help_never_written.cfg"
	root.add_child(direct)
	await ui.settle()
	_check("direct route: no hint, no settings", direct.flight.find_children("FirstFlightHint", "", true, false).is_empty()
		and not FileAccess.file_exists("user://test_ui_help_never_written.cfg"))
	await ui.close_app(direct)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_prefs))
	print("all UI help checks passed" if _failures == 0 else "%d failed" % _failures)
	quit(1 if _failures > 0 else 0)
