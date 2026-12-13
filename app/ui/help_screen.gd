# Help and about (MENU-PLAN §3/§7, step UI-04b). Opened from Home or from the pause menu; Esc or Close returns the
# focus to the button that opened it. Every key comes from ui/controls_reference.gd (the table the consistency test
# checks against the code) and is named as the player's keyboard layout prints it. The about block shows the build
# identity of UI-04a. While open it swallows every key the GUI leaves (like the pause menu). English source strings.
extends CanvasLayer

const MenuInput := preload("res://ui/ui_input.gd")

const Screen := preload("res://ui/screen.gd")
const Widgets := preload("res://ui/widgets.gd")
const KeyCap := preload("res://ui/key_cap.gd")
const Reference := preload("res://ui/controls_reference.gd")
const BuildInfo := preload("res://app_state/build_info.gd")

signal closed
signal show_hint_again

const LAYER := 11 # above the pause menu
const REPOSITORY := "github.com/bultodepapas/OpenRCsimulator"

var close_button: Button
var about_label: Label
var field_conditions_label: Label
var radio_help_label: Label
var _controls_text := Callable()
var _controls_label: Label
var _vehicle_type := Reference.AIRPLANE
var _help_panel: PanelContainer
var _help_columns: BoxContainer
var _help_scroll: ScrollContainer
var _key_tables: Array[GridContainer] = []
## UI-40h: one page per task, chosen with the same tabs as Settings.
var _tabs: Array[Button] = []
var _pages: Array[VBoxContainer] = []
var _page_ids: PackedStringArray = []
var _tab_grid: GridContainer

## UI-40h: which page lists a shortcut row, by the row's first key. Rows not named here stay on the Flight page,
## so a new shortcut can never disappear from Help.
const AIRCRAFT_PAGE_KEYS := [KEY_BRACKETLEFT, KEY_PAGEUP, KEY_COMMA, KEY_G, KEY_F, KEY_O, KEY_U, KEY_N, KEY_H, KEY_J,
	KEY_F6, KEY_I, KEY_B]
const RADIO_PAGE_KEYS := [KEY_K, KEY_ENTER]


func _init(return_focus: Control = null, vehicle_type: String = Reference.AIRPLANE, controls_text := Callable()) -> void:
	name = "Help"
	layer = LAYER
	_vehicle_type = vehicle_type
	_controls_text = controls_text
	var aircraft := vehicle_type in [Reference.AIRPLANE, Reference.ROTORCRAFT]
	var screen := Screen.mount(self)
	screen.return_focus = return_focus
	screen.close_requested.connect(close)
	screen.dim(0.55)
	var center: CenterContainer = screen.center(24.0)
	var panel := PanelContainer.new()
	_help_panel = panel
	panel.theme_type_variation = "Sidebar"
	center.add_child(panel)
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 16)
	panel.add_child(shell)
	var scroll := ScrollContainer.new()
	_help_scroll = scroll
	scroll.follow_focus = true # keyboard focus must reach what scaling pushes out of view (research 11)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.focus_mode = Control.FOCUS_ALL
	scroll.gui_input.connect(_scroll_input)
	shell.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 1)
	scroll.add_child(page)

	var header := HBoxContainer.new()
	var title := _text("Help", "TitleLabel", true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	# A full-width header line leaves room for the vehicle's startup/radio instructions.
	
	close_button = Button.new()
	close_button.name = "Close"
	close_button.text = "Close"
	close_button.custom_minimum_size.x = 120
	close_button.pressed.connect(close)
	header.add_child(close_button)
	shell.add_child(header)
	shell.move_child(header, 0)
	# UI-40h: Help by task. Each shortcut row sits on exactly one page.
	var tab_row := GridContainer.new()
	_tab_grid = tab_row
	tab_row.name = "HelpTabs"
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 8)
	shell.add_child(tab_row)
	shell.move_child(tab_row, 1)
	var tab_group := ButtonGroup.new()
	var shortcuts: Array = Reference.shortcut_table(_vehicle_type) if aircraft else []
	var developer_rows: Array = shortcuts.filter(_is_developer_row)
	var aircraft_rows: Array = shortcuts.filter(func(row: Array) -> bool: return _row_on(row, AIRCRAFT_PAGE_KEYS))
	var radio_rows: Array = shortcuts.filter(func(row: Array) -> bool: return _row_on(row, RADIO_PAGE_KEYS))
	var flight_rows: Array = shortcuts.filter(func(row: Array) -> bool:
		return not developer_rows.has(row) and not aircraft_rows.has(row) and not radio_rows.has(row))

	# Flight: the sticks, recovery, camera and overlays, plus where to set up the next flight.
	var flight_page := _add_page(page, tab_row, tab_group, "flight", "Flight")
	if aircraft:
		flight_page.add_child(_text("Keys are shown as your keyboard layout prints them.", "SecondaryLabel", true))
		var columns := BoxContainer.new()
		_help_columns = columns
		columns.add_theme_constant_override("separation", 48)
		flight_page.add_child(columns)
		var left := _column(columns)
		left.add_child(_text("WHILE FLYING", "SectionLabel"))
		left.add_child(_key_table(flight_rows))
		var right := _column(columns)
		right.add_theme_constant_override("separation", 5)
		right.add_child(_text("STICKS", "SectionLabel")) # UI-36 (UI-30 SC-4): not to be confused with WHILE FLYING
		right.add_child(_key_table(Reference.flight_table(_vehicle_type)))
		right.add_child(_text("RIGHT NOW", "SectionLabel"))
		field_conditions_label = _text("Choose a runway or airborne start on Home. Configure wind, gusts, turbulence and field air density before flying. Flight models are experimental.", "SecondaryLabel", true)
		field_conditions_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_update_field_conditions_text()
		right.add_child(field_conditions_label)
	else:
		_add_controls_text(flight_page)

	# Aircraft: trims, gear, flaps, canopy, rates, smoke and engine controls; a helicopter's arm, hold and modes.
	if not aircraft_rows.is_empty():
		var aircraft_page := _add_page(page, tab_row, tab_group, "aircraft", "Aircraft")
		aircraft_page.add_child(_text("AIRCRAFT", "SectionLabel"))
		aircraft_page.add_child(_key_table(aircraft_rows, 4, 300))

	# Radio: calibration keys and the transmitter setup.
	if aircraft:
		var radio_page := _add_page(page, tab_row, tab_group, "radio", "Radio")
		radio_page.add_child(_text("RADIO", "SectionLabel"))
		if not radio_rows.is_empty():
			radio_page.add_child(_key_table(radio_rows))
		radio_help_label = _text("", "SecondaryLabel", true)
		radio_help_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_update_radio_help_text()
		radio_page.add_child(radio_help_label)
		_add_controls_text(radio_page)

		var replay_hint := Widgets.button("Show first-flight hints again", "QuietButton", "ShowHintAgain")
		replay_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		replay_hint.pressed.connect(func() -> void:
			show_hint_again.emit()
			replay_hint.disabled = true
			close_button.grab_focus())
		radio_page.add_child(replay_hint)

	# About: version and licence, flight companions, then recording and developer tools.
	var about_page := _add_page(page, tab_row, tab_group, "about", "About")
	about_page.add_child(_text("ABOUT", "SectionLabel"))
	about_label = _text("", "SecondaryLabel", true)
	about_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # built with tr()
	about_label.custom_minimum_size.x = 0
	about_page.add_child(about_label)
	if _vehicle_type == Reference.AIRPLANE:
		about_page.add_child(_text("FLIGHT COMPANIONS", "SectionLabel"))
		about_page.add_child(_text("Club field offers 1–3 experimental Ugly Stik companions flying circuits. They are Off by default; start with one. Open Flight companions under Home → More flight details or in the pause menu.", "SecondaryLabel", true))
		about_page.add_child(_text("Apply changes sound and labels immediately. Flight settings take effect after Restart flight. Remove companions now clears the current roster; disable companions and Apply to keep them off after restarting. Aircraft-to-aircraft contact is disabled.", "SecondaryLabel", true))
	if not developer_rows.is_empty():
		# UI-36 (UI-30 SC-4): recording and data-reload keys are tools, listed after what a pilot needs.
		about_page.add_child(_text("RECORDING AND DEVELOPER", "SectionLabel"))
		about_page.add_child(_key_table(developer_rows))
	show_page("flight")
	screen.resized.connect(_resize_help)
	screen.theme_changed.connect(_resize_help)


func _add_controls_text(page: Control) -> void:
	if not _controls_text.is_valid():
		return
	_controls_label = _text("", "SecondaryLabel", true)
	_controls_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	page.add_child(_controls_label)
	_refresh_controls_text()


func _refresh_controls_text() -> void:
	if _controls_label != null:
		_controls_label.text = str(_controls_text.call())
		_controls_label.visible = not _controls_label.text.is_empty()


func _ready() -> void:
	about_label.text = about_text(BuildInfo.current())
	_resize_help()
	_focus_close.call_deferred()


func _focus_close() -> void:
	if close_button.is_visible_in_tree():
		close_button.grab_focus()


func _resize_help() -> void:
	if not is_inside_tree(): return
	var area: Vector2 = get_viewport().get_visible_rect().size
	_help_panel.custom_minimum_size = Vector2(minf(1200, area.x - 48), area.y - 48)
	var narrow := preload("res://ui/ui_theme.gd").text_scale > 1.25 or area.x < 1180
	if _help_columns != null:
		_help_columns.vertical = narrow
	# UI-40h: the tabs wrap to two rows where the columns stack, so long translations never push Close offscreen.
	_tab_grid.columns = 2 if narrow else _tabs.size()
	# The scroll viewport receives the space left by the header; a fixed minimum can push Close offscreen.
	for table in _key_tables:
		table.columns = 2 if narrow else int(table.get_meta("wide_columns"))
		for child in table.get_children():
			if child is Label:
				child.custom_minimum_size.x = 0 if narrow else float(table.get_meta("description_width"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_field_conditions_text()
		_update_radio_help_text()
		_refresh_controls_text()
		about_label.text = about_text(BuildInfo.current())


var _scroll_direction := 0
var _scroll_repeat_s := 0.0
var _scroll_source := ""
var _scroll_device := -1


func _process(delta: float) -> void:
	if not _help_scroll.has_focus() or not _help_scroll.is_visible_in_tree() or _scroll_device != MenuInput.selected_gamepad_id():
		_scroll_direction = 0
		return
	if _scroll_direction == 0:
		return
	_scroll_repeat_s -= minf(delta, 0.25)
	while _scroll_repeat_s <= 0.0:
		_help_scroll.get_v_scroll_bar().value += _scroll_direction * 40
		_scroll_repeat_s += 0.08


func _scroll_input(event: InputEvent) -> void:
	if MenuInput.is_selected_radio_action(event):
		if not event.is_pressed(): return
		if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
			close_button.grab_focus()
		elif event.is_action_pressed("ui_down"):
			_help_scroll.get_v_scroll_bar().value += 40
		elif event.is_action_pressed("ui_up"):
			_scroll_up()
		else: return
		_help_scroll.accept_event()
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if MenuInput.selected_gamepad_id() < 0 or event.device != MenuInput.selected_gamepad_id():
			return
		if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
			_scroll_direction = 0
			close_button.grab_focus()
			_help_scroll.accept_event()
			return
		var source := "%d:%s:%d" % [event.device, "button" if event is InputEventJoypadButton else "axis",
			event.button_index if event is InputEventJoypadButton else event.axis]
		var direction := 1 if event.is_action_pressed("ui_down") else (-1 if event.is_action_pressed("ui_up") else 0)
		if direction == 0:
			if source == _scroll_source:
				_scroll_direction = 0
			return
		if direction < 0 and _at_top():
			_scroll_direction = 0
			_focus_current_tab()
			_help_scroll.accept_event()
			return
		_scroll_direction = direction
		_scroll_device = event.device
		_scroll_source = source
		_scroll_repeat_s = 0.35
		_help_scroll.get_v_scroll_bar().value += direction * 40
		_help_scroll.accept_event()
		return
	if not event is InputEventKey or not event.pressed: return
	var bar := _help_scroll.get_v_scroll_bar()
	var page := maxf(48, _help_scroll.size.y * 0.8)
	match event.keycode:
		KEY_DOWN: bar.value += 40
		KEY_UP:
			if not (event.echo and _at_top()): # a held Up rests at the top; a new press reaches the tab
				_scroll_up()
		KEY_PAGEDOWN: bar.value += page
		KEY_PAGEUP: bar.value -= page
		KEY_HOME: bar.value = bar.min_value
		KEY_END: bar.value = bar.max_value
		_: return
	_help_scroll.accept_event()


## UI-40h: Up at the top of a page returns to its tab, so every page stays reachable without the mouse.
func _scroll_up() -> void:
	if _at_top():
		_focus_current_tab()
	else:
		_help_scroll.get_v_scroll_bar().value -= 40


func _at_top() -> bool:
	var bar := _help_scroll.get_v_scroll_bar()
	return bar.value <= bar.min_value


func _focus_current_tab() -> void:
	var index := _page_ids.find(current_page())
	if index >= 0:
		_tabs[index].grab_focus()


func _update_field_conditions_text() -> void:
	if field_conditions_label != null:
		if _vehicle_type == Reference.ROTORCRAFT:
			field_conditions_label.text = tr("Helicopter: ground pad or practice hover. On the pad, center controls at zero pitch, arm with B, release hold with H, wait for RPM, then raise collective. Steady wind and gusts are available; flight validation is pending.")
		else:
			field_conditions_label.text = tr("Choose a runway or airborne start on Home. Configure wind, gusts, turbulence and field air density before flying. Flight models are experimental.")


func _update_radio_help_text() -> void:
	if radio_help_label == null:
		return
	if _vehicle_type == Reference.ROTORCRAFT:
		radio_help_label.text = tr("USB radio: lower collective to arm the input, then match the displayed start pitch before motor arming. Gamepads retain the start collective. Assign Helicopter arm, hold and flight mode in Controls. Throttle cut latches hold; releasing it never starts the rotor. K calibrates.")
	else:
		# UI-15-ETX-02: Classic, as the calibration and Setup assistant checklists say (audit D6-ETX-00 A10).
		radio_help_label.text = tr("USB radio (EdgeTX): select USB Joystick (Classic) in Model setup and turn RF off. Suggested layout: AETR on CH1-CH4, landing gear CH5 (SD), flaps CH6 (SA), restart CH9 (SH), smoke CH10 (SE); dual rates, expo and throttle cut stay on the radio. Lower throttle to arm; unplugging pauses. K: calibrate. Controls → Set up this device checks each switch. F1 shows the control guide in flight. Without the switch check, assign gear AUX or Toggle landing gear in Controls.")


## Product, build identity (as exported, or "development"), engine and licence: what a bug report needs.
static func about_text(build: Dictionary) -> String:
	var lines := PackedStringArray()
	if build.source == "export":
		lines.append(TranslationServer.translate("OpenRC Simulator %s (build %s, commit %s%s, %s)") % [build.parsed.semver, build.describe,
			build.commit.substr(0, 12), TranslationServer.translate(", with local changes") if build.dirty else "", build.commit_date.substr(0, 10)])
	else:
		lines.append(TranslationServer.translate("OpenRC Simulator %s, development build (run from the source tree)") % build.version)
	lines.append("Godot %s · %s · %s · %s" % [build.godot, TranslationServer.translate("Code: MIT; assets: separate terms"),
		TranslationServer.translate("Ugly Stick designed by Phil Kraft · font Open Sans (SIL OFL)"), REPOSITORY])
	lines.append("PC-6 Twin Porter 3D model: Luis Fernando Corado Granadillo (guaro3d)")
	return "\n".join(lines)


func close() -> void:
	closed.emit()
	if is_inside_tree(): # standalone use; the stack restores managed focus after enabling the lower screen
		get_child(0).close()


func _key_table(rows: Array, columns := 2, description_width := 340) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.set_meta("wide_columns", columns)
	grid.set_meta("description_width", description_width)
	_key_tables.append(grid)
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 0) # compact rows keep the full reference visible at 720p
	for row in rows:
		var caps := HBoxContainer.new()
		caps.add_theme_constant_override("separation", 4)
		caps.size_flags_vertical = Control.SIZE_SHRINK_CENTER # keys keep their shape next to a wrapped line
		for key in row[0]:
			caps.add_child(KeyCap.for_key(key))
		grid.add_child(caps)
		var what := _text(row[1], "SecondaryLabel")
		what.custom_minimum_size.x = description_width
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		grid.add_child(what)
	return grid


## UI-40h: shows one Help page by id ("flight", "aircraft", "radio", "about"); unknown ids keep the current page.
func show_page(id: String) -> void:
	var index := _page_ids.find(id)
	if index < 0:
		return
	for page_index in _pages.size():
		_pages[page_index].visible = page_index == index
		_tabs[page_index].set_pressed_no_signal(page_index == index)
	if _help_scroll != null:
		_help_scroll.scroll_vertical = 0


func current_page() -> String:
	for index in _pages.size():
		if _pages[index].visible:
			return _page_ids[index]
	return ""


func _add_page(host: VBoxContainer, tab_row: GridContainer, group: ButtonGroup, id: String, caption: String) -> VBoxContainer:
	var tab := Widgets.button(caption, "HomeTab", caption.capitalize().replace(" ", "") + "Tab")
	tab.toggle_mode = true
	tab.button_group = group
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.pressed.connect(show_page.bind(id))
	tab_row.add_child(tab)
	var page := VBoxContainer.new()
	page.name = caption.capitalize().replace(" ", "") + "Page"
	page.add_theme_constant_override("separation", 8)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.add_child(page)
	_tabs.append(tab)
	_pages.append(page)
	_page_ids.append(id)
	return page


static func _row_on(row: Array, first_keys: Array) -> bool:
	return not row[0].is_empty() and row[0][0] in first_keys


## Trace recording, the flight log and the data reload serve evidence and development rather than flying.
static func _is_developer_row(row: Array) -> bool:
	return KEY_T in row[0] or KEY_F10 in row[0] or KEY_F5 in row[0]


static func _gap(height: int) -> Control:
	return Widgets.gap(height)


static func _column(parent: Control) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", 8)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)
	return c


static func _text(text: String, variation: String, wrap := false) -> Label:
	return Widgets.label(text, variation, wrap)
