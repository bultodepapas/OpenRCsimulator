## A compact RC garage and readable driving HUD. No simulation authority.
extends CanvasLayer

const UiTheme = preload("res://ui/ui_theme.gd")
const Plot = preload("res://vehicles/ground/telemetry_plot.gd")
const Prompts = preload("res://ui/controller_prompts.gd")
signal action_requested(action: String)
signal mode_selected(index: int)
signal experiment_requested(knobs: Dictionary)
signal spawn_selected(id: String)
signal controller_selected(device_id: int)

var menu_visible := true
var vehicle_name := "Bisonte MT8"
var nitro := false
var crawler := false
var has_shell := true
var has_lights := true
var fuel_status: Label
var fuel_gauge: ProgressBar
var engine_start_button: Button
var engine_stop_button: Button
var refuel_button: Button
var panel: PanelContainer
var status: Label
var telemetry: Label
var condition_status: Label
var headlights_button: Button
var auxiliary_button: Button
var neon_button: Button
var _last_lights_state := -1
var toast: Label
var resume_button: Button
var home_button: Button
var controller_choice: OptionButton
var input_status: Label
var control_hint: Label
var _controller_ids: Array[int] = []
var _using_gamepad := false
var _menu_button: Button
var record_button: Button
var checkpoint_notice: Label
var menu_scroll: ScrollContainer
var checkpoint_review_button: Button
var restore_button: Button
var checkpoint_review: VBoxContainer
var checkpoint_details: Label
var close_checkpoint_button: Button
var lab_result: Label
var modes: OptionButton
var locations: OptionButton
var restart_at_button: Button
var keep_run_button: Button
var spawn_proposal: VBoxContainer
var spawn_notice: Label
var camera_button: Button
var camera_status: Label
var overview_button: Button
var _camera_mode := 0
var _accepted_spawn := "start"
var _pending_spawn := ""
var airfield := false
var track_available := false
var lake_available := false
var spawn_ids: Array = []
var lab: VBoxContainer
var gauges: Label
var sliders := {}
var root_control: Control
var plot: Control
var _es := false

func words(english: String, spanish: String) -> String:
	return spanish if _es else english

func _ready() -> void:
	_es = TranslationServer.get_locale().begins_with("es")
	root_control = Control.new()
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.theme = UiTheme.build()
	add_child(root_control)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 24)
	root_control.add_child(margin)
	var top := HBoxContainer.new()
	margin.add_child(top)
	status = _label(vehicle_name.to_upper(), 24)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(status)
	# The way out sits beside the garage button, so nobody has to find it below the scrolled utilities.
	home_button = _button(words("Return to Home", "Volver al inicio"), "home")
	home_button.name = "ReturnToHome"
	home_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	top.add_child(home_button)
	_menu_button = _button(words("Garage · Esc", "Garaje · Esc"), "menu")
	_menu_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	top.add_child(_menu_button)
	var foot := VBoxContainer.new()
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_left = 24
	foot.offset_right = -24
	foot.offset_top = -160
	root_control.add_child(foot)
	telemetry = _label("0.0 km/h", 28)
	foot.add_child(telemetry)
	condition_status = _label("", 14)
	condition_status.visible = false
	foot.add_child(condition_status)
	toast = _label(words("Release controls, then select Drive.", "Suelta los controles y pulsa Conducir."), 16)
	foot.add_child(toast)
	control_hint = _label("", 14)
	control_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(control_hint)
	panel = PanelContainer.new()
	panel.theme_type_variation = "Sidebar"
	var panel_style: StyleBoxFlat = root_control.theme.get_stylebox("panel", "Sidebar").duplicate()
	panel_style.content_margin_left = 18
	panel_style.content_margin_right = 18
	panel_style.content_margin_top = 18
	panel_style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", panel_style)
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = -358
	panel.offset_top = 78
	panel.offset_bottom = -178
	panel.offset_right = -20
	root_control.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	panel.add_child(layout)
	# Device, readiness and Drive remain visible while garage utilities scroll.
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	layout.add_child(header)
	var scroll := ScrollContainer.new()
	menu_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	layout.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)
	header.add_child(_label(vehicle_name, 28))
	var description := words("1:8 · Electric 4WD · Experimental", "1:8 · Eléctrico 4×4 · Experimental")
	if nitro:
		description = words("1:8 · Nitro 4WD · Experimental", "1:8 · Nitro 4×4 · Experimental")
	elif crawler:
		description = words("1:10 · Electric 4WD crawler · Experimental", "1:10 · Crawler eléctrico 4×4 · Experimental")
	header.add_child(_label(description, 14))
	if nitro:
		fuel_status = _label("", 15)
		fuel_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(fuel_status)
		fuel_gauge = ProgressBar.new()
		fuel_gauge.custom_minimum_size.y = 8
		fuel_gauge.show_percentage = false
		column.add_child(fuel_gauge)
		var engine_row := HBoxContainer.new()
		engine_start_button = _button(words("Start engine", "Arrancar"), "engine_start")
		engine_stop_button = _button(words("Stop engine", "Apagar"), "engine_stop")
		engine_row.add_child(engine_start_button)
		engine_row.add_child(engine_stop_button)
		column.add_child(engine_row)
		refuel_button = _button(words("Refuel nitro tank", "Repostar combustible nitro"), "refuel")
		column.add_child(refuel_button)
		var nitro_hint := _label(words("Stop the vehicle for engine service. Switch off before refuelling. No reverse gear.", "Detén el carro para atender el motor. Apágalo antes de repostar. Sin reversa."), 14)
		nitro_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(nitro_hint)
	if airfield:
		column.add_child(_label(words("Airfield · Shared runway", "Aeródromo · Pista de aviones"), 14))
	if track_available:
		var directions := _label(words("Figure-eight dirt circuit north of the runway. Follow the access lane or choose a circuit start below.", "Circuito de tierra en ocho al norte de la pista. Sigue el camino de acceso o elige una entrada abajo."), 14)
		directions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(directions)
	header.add_child(_label(words("Driving controls", "Controles del carro"), 15))
	controller_choice = OptionButton.new()
	controller_choice.fit_to_longest_item = false
	controller_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controller_choice.item_selected.connect(func(index: int): controller_selected.emit(_controller_ids[index]))
	header.add_child(controller_choice)
	input_status = _label("", 14)
	input_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(input_status)
	resume_button = _button(words("DRIVE · Enter", "CONDUCIR · Enter"), "resume")
	resume_button.theme_type_variation = "PrimaryButton"
	header.add_child(resume_button)
	modes = OptionButton.new()
	modes.fit_to_longest_item = false
	modes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modes.add_item(words("Free drive", "Conducción libre"), 0)
	if not airfield:
		modes.add_item(words("Jump practice", "Práctica de saltos"), 1)
	modes.add_item(words("Physics lab", "Laboratorio de física"), 2)
	modes.item_selected.connect(func(index: int): mode_selected.emit(modes.get_item_id(index)))
	column.add_child(modes)
	locations = OptionButton.new()
	locations.fit_to_longest_item = false
	locations.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	locations.name = "GroundStartChoice"
	locations.accessibility_name = tr("Start location")
	spawn_ids = ["start", "runway_end"] if airfield else ["start", "jump_start", "bump_lane", "grass", "gravel", "slippery"]
	var location_titles := [words("Runway center", "Centro de pista"), words("Runway end", "Extremo de pista")] if airfield else [words("Start line", "Salida"), words("Jump approach", "Entrada al salto"), words("Bump lane", "Carril de baches"), words("Grass", "Césped"), words("Gravel", "Grava"), words("Low-grip pad", "Pista deslizante")]
	if track_available:
		spawn_ids.append_array(["track_start", "track_technical", "track_rollers"])
		location_titles.append_array([words("Circuit · Ramps", "Circuito · Rampas"), words("Circuit · Infield", "Circuito · Interior"), words("Circuit · Bridge", "Circuito · Puente")])
	if lake_available:
		spawn_ids.append("lake_shore")
		location_titles.append(words("Lake · Shallow shore", "Lago · Orilla poco profunda"))
	for title in location_titles:
		locations.add_item(title)
	locations.item_selected.connect(func(index: int): spawn_selected.emit(spawn_ids[index]))
	column.add_child(locations)
	spawn_proposal = VBoxContainer.new()
	spawn_proposal.name = "PendingGroundStart"
	spawn_proposal.visible = false
	column.add_child(spawn_proposal)
	spawn_notice = _label("", 14)
	spawn_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spawn_proposal.add_child(spawn_notice)
	restart_at_button = _button("", "restart_at_spawn")
	restart_at_button.name = "RestartAtGroundStart"
	restart_at_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spawn_proposal.add_child(restart_at_button)
	keep_run_button = _button(tr("Keep current run"), "cancel_spawn")
	keep_run_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keep_run_button.name = "KeepCurrentGroundRun"
	spawn_proposal.add_child(keep_run_button)
	var row := HBoxContainer.new()
	row.add_child(_button(words("Reset", "Reiniciar"), "reset"))
	row.add_child(_button(words("Recover · R", "Recuperar · R"), "recover"))
	column.add_child(row)
	camera_button = _button("", "camera")
	camera_button.name = "GroundCamera"
	camera_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(camera_button)
	camera_status = _label("", 14)
	camera_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(camera_status)
	if track_available:
		overview_button = _button("", "track_view")
		overview_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(overview_button)
	update_camera(0)
	var toggles := HBoxContainer.new()
	if has_shell:
		toggles.add_child(_button(words("Body", "Carrocería"), "body"))
	toggles.add_child(_button(words("Contacts", "Contactos"), "contacts"))
	toggles.add_child(_button(words("Sound", "Sonido"), "sound"))
	column.add_child(toggles)
	column.add_child(_button(words("Clean vehicle", "Limpiar carro"), "clean"))
	if has_lights:
		headlights_button = _button(words("Headlights on · L", "Faros encendidos · L"), "lights")
		column.add_child(headlights_button)
	if nitro and has_lights:
		auxiliary_button = _button(words("Auxiliary lights off · K", "Exploradoras apagadas · K"), "aux_lights")
		column.add_child(auxiliary_button)
		neon_button = _button(words("Neon on · N", "Neón encendido · N"), "neon")
		column.add_child(neon_button)
	record_button = _button(words("Record telemetry", "Grabar telemetría"), "record")
	column.add_child(record_button)
	var saves := HBoxContainer.new()
	saves.add_child(_button(words("Save state", "Guardar estado"), "save"))
	restore_button = _button(words("Restore", "Restaurar"), "restore")
	restore_button.name = "RestoreGroundCheckpoint"
	saves.add_child(restore_button)
	column.add_child(saves)
	checkpoint_notice = _label("", int(round(15.0 * UiTheme.text_scale)))
	checkpoint_notice.name = "GroundCheckpointNotice"
	checkpoint_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	checkpoint_notice.visible = false
	column.add_child(checkpoint_notice)
	checkpoint_review_button = _button(tr("Review saved setup"), "review_checkpoint")
	checkpoint_review_button.name = "ReviewGroundCheckpoint"
	checkpoint_review_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	checkpoint_review_button.add_theme_font_size_override("font_size", int(round(15.0 * UiTheme.text_scale)))
	column.add_child(checkpoint_review_button)
	checkpoint_review = VBoxContainer.new()
	checkpoint_review.name = "GroundCheckpointReview"
	checkpoint_review.visible = false
	column.add_child(checkpoint_review)
	checkpoint_details = _label("", int(round(15.0 * UiTheme.text_scale)))
	checkpoint_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	close_checkpoint_button = _button(tr("Close review"), "close_checkpoint_review")
	close_checkpoint_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	close_checkpoint_button.add_theme_font_size_override("font_size", int(round(15.0 * UiTheme.text_scale)))
	checkpoint_review.add_child(close_checkpoint_button)
	checkpoint_review.add_child(checkpoint_details)
	lab = VBoxContainer.new()
	lab.visible = false
	column.add_child(lab)
	lab.add_child(_label(words("Reset applies the experiment", "El experimento reinicia la sesión"), 15))
	_slider("gravity_scale", words("Gravity", "Gravedad"), 0.0, 2.0, 1.0)
	_slider("grip_scale", words("Grip", "Agarre"), 0.15, 2.0, 1.0)
	_slider("spring_scale", words("Springs", "Resortes"), 0.5, 2.0, 1.0)
	_slider("damper_scale", words("Damping", "Amortiguación"), 0.25, 2.0, 1.0)
	_slider("ballast_kg", words("Ballast · kg", "Lastre · kg"), 0.0, 1.5, 0.0)
	_slider("ballast_height_m", words("Ballast height · m", "Altura del lastre · m"), 0.03, 0.35, 0.15)
	var apply := _button(words("Apply experiment", "Aplicar experimento"), "")
	apply.pressed.connect(func():
		var knobs := {}
		for key in sliders:
			knobs[key] = sliders[key].value
		experiment_requested.emit(knobs))
	lab.add_child(apply)
	lab_result = _label("", int(round(15.0 * UiTheme.text_scale)))
	lab_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab_result.visible = false
	lab.add_child(lab_result)
	# Experiments belong next to the mode and reset controls, ahead of utilities.
	column.move_child(lab, row.get_index() + 1)
	var qualification := _label(words("Estimated physics parameters. Record runs to compare experiments.", "Parámetros físicos estimados. Graba las pruebas para comparar experimentos."), 14)
	qualification.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(qualification)
	gauges = _label("", 15)
	gauges.position = Vector2(24, 80)
	root_control.add_child(gauges)
	plot = Plot.new()
	plot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	plot.position = Vector2(24, -300 if nitro else -250)
	plot.size = Vector2(300, 120)
	plot.visible = false
	root_control.add_child(plot)
	set_controllers([], -1, false)
	_focus_resume.call_deferred()


static func keyboard_help(nitro_engine: bool) -> String:
	if nitro_engine:
		return TranslationServer.translate("W / ↑: accelerate · A/D / ←/→: steer · Space / S / ↓: brake · No reverse\nC: camera · R: recover · Esc: garage · Enter: continue")
	return TranslationServer.translate("W/S or ↑/↓: forward / reverse · A/D or ←/→: steer · Space: brake\nC: camera · R: recover · Esc: garage · Enter: continue")


static func controls_help(nitro_engine: bool, current: Dictionary, lights := true) -> String:
	if current.is_empty():
		return keyboard_help(nitro_engine)
	var text: String
	var family := Prompts.resolve_family("auto", current)
	var rt := "R2" if family == "playstation" else ("ZR" if family == "nintendo" else "RT")
	var lt := "L2" if family == "playstation" else ("ZL" if family == "nintendo" else "LT")
	var reverse := _button_name(JOY_BUTTON_B, current)
	var camera_button := _button_name(JOY_BUTTON_X, current)
	var recover_button := _button_name(JOY_BUTTON_Y, current)
	var start := _button_name(JOY_BUTTON_START, current)
	if not nitro_engine:
		text = TranslationServer.translate("Left stick: steer · %s: accelerate · %s: brake · Hold %s + %s: reverse\n%s: camera · %s: recover · %s: garage / continue") % [rt, lt, reverse, rt, camera_button, recover_button, start]
	else:
		text = TranslationServer.translate("Left stick: steer · %s: accelerate · %s: brake · No reverse\n%s: camera · %s: recover · %s: garage / continue") % [rt, lt, camera_button, recover_button, start]
	if not lights:
		return text + TranslationServer.translate("\n%s: restart") % _button_name(JOY_BUTTON_BACK, current)
	text += TranslationServer.translate("\n%s: restart · %s: headlights") % [_button_name(JOY_BUTTON_BACK, current), _button_name(JOY_BUTTON_LEFT_SHOULDER, current)]
	if nitro_engine:
		text += TranslationServer.translate(" · %s: auxiliary lights") % _button_name(JOY_BUTTON_RIGHT_SHOULDER, current)
	return text


func set_controllers(devices: Array, selected: int, needs_selection: bool) -> void:
	controller_choice.clear()
	_controller_ids = [-1]
	controller_choice.add_item(words("Keyboard", "Teclado"))
	var current := {}
	for device: Dictionary in devices:
		if not device.get("connected", false) or not device.get("known", false) or device.get("kind", "") != "gamepad":
			continue
		_controller_ids.append(int(device.id))
		controller_choice.add_item(str(device.get("name", "Gamepad")))
		if int(device.id) == selected: current = device
	_using_gamepad = not current.is_empty()
	if needs_selection:
		controller_choice.add_item(words("Select controls…", "Elige los controles…"))
		_controller_ids.append(-2)
		controller_choice.set_item_disabled(controller_choice.item_count - 1, true)
		controller_choice.select(controller_choice.item_count - 1)
	else:
		controller_choice.select(maxi(0, _controller_ids.find(selected)))
	control_hint.text = controls_help(nitro, current, has_lights)
	if _using_gamepad:
		var start := _button_name(JOY_BUTTON_START, current)
		resume_button.text = words("DRIVE · ", "CONDUCIR · ") + start
		_menu_button.text = words("Garage · ", "Garaje · ") + start
	else:
		resume_button.text = words("DRIVE · Enter", "CONDUCIR · Enter")
		_menu_button.text = words("Garage · Esc", "Garaje · Esc")
	controller_choice.tooltip_text = words("This selection only controls the car. Aircraft settings are preserved.", "Esta selección controla solo el carro. Los ajustes de vuelo se conservan.")
	update_input_status(false, needs_selection, true)


static func _button_name(button: JoyButton, device: Dictionary) -> String:
	return str(Prompts.prompt({"type": "button", "button": button}, "auto", device).text)


func update_input_status(ready: bool, needs_selection: bool, focused: bool) -> void:
	if needs_selection:
		input_status.text = words("Controller disconnected. Choose a gamepad or Keyboard above.", "Mando desconectado. Elige un mando o Teclado arriba.")
	elif not focused:
		input_status.text = words("Return to this window to continue.", "Vuelve a esta ventana para continuar.")
	elif ready:
		input_status.text = words("Controls ready. Select Drive.", "Controles listos. Pulsa Conducir.")
	else:
		input_status.text = words("Release the stick, triggers and reverse button.", "Suelta la palanca, los gatillos y el botón de reversa.") if _using_gamepad else words("Release the driving keys.", "Suelta las teclas de conducción.")

func _label(text: String, size: int) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	result.add_theme_constant_override("shadow_offset_x", 1)
	result.add_theme_constant_override("shadow_offset_y", 2)
	return result

func _button(text: String, action: String) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 36
	button.add_theme_font_size_override("font_size", 15)
	if not action.is_empty():
		button.pressed.connect(func(): action_requested.emit(action))
	return button

func _slider(key: String, title: String, low: float, high: float, initial: float) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 32
	lab.add_child(row)
	var label := _label(title + "  %.2f" % initial, 14)
	label.custom_minimum_size.x = 172
	row.add_child(label)
	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.x = 88
	slider.tooltip_text = title
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.01
	slider.value = initial
	slider.value_changed.connect(func(value: float): label.text = title + "  %.2f" % value)
	row.add_child(slider)
	sliders[key] = slider

func set_menu(shown: bool) -> void:
	menu_visible = shown
	panel.visible = shown
	home_button.visible = shown
	if shown:
		_focus_resume.call_deferred()
	else:
		var focus := root_control.get_viewport().gui_get_focus_owner()
		if focus != null:
			focus.release_focus()


func _focus_resume() -> void:
	if not is_inside_tree() or not menu_visible or not is_instance_valid(resume_button) \
		or not resume_button.is_inside_tree() or not resume_button.is_visible_in_tree() \
		or resume_button.get_focus_mode_with_override() == Control.FOCUS_NONE:
		return
	var focus := root_control.get_viewport().gui_get_focus_owner()
	if is_instance_valid(focus) and focus.is_visible_in_tree(): return
	resume_button.grab_focus()

func select_spawn(id: String) -> void:
	var index := spawn_ids.find(id)
	if index >= 0: locations.select(index)


func set_spawn_proposal(current: String, pending: String = "") -> void:
	_accepted_spawn = current
	_pending_spawn = pending
	var focused := root_control.get_viewport().gui_get_focus_owner()
	var hiding_focused_action := pending.is_empty() and is_instance_valid(focused) and spawn_proposal.is_ancestor_of(focused)
	spawn_proposal.visible = not pending.is_empty()
	if pending.is_empty():
		select_spawn(current)
	else:
		select_spawn(pending)
		var current_index := spawn_ids.find(current)
		var pending_index := spawn_ids.find(pending)
		spawn_notice.text = tr("Current start: %s. Restart ends this run; recordings are saved first.") % locations.get_item_text(current_index)
		restart_at_button.text = tr("Restart at %s") % locations.get_item_text(pending_index)
	if hiding_focused_action:
		locations.grab_focus()


func update_camera(selected: int) -> void:
	_camera_mode = selected
	var names := [tr("Chase"), tr("Pilot stand"), tr("Orbit"), tr("Circuit overview"), tr("FPV")]
	camera_button.text = tr("Camera: %s · C") % names[selected]
	camera_status.text = tr("Used when you select Drive.") if selected != 3 else tr("Overview is active in the garage and while driving.")
	if overview_button != null:
		overview_button.text = tr("Return to Chase") if selected == 3 else tr("Circuit overview")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		keep_run_button.text = tr("Keep current run")
		locations.accessibility_name = tr("Start location")
		set_spawn_proposal(_accepted_spawn, _pending_spawn)
		update_camera(_camera_mode)

func message(english: String, spanish: String) -> void:
	toast.text = words(english, spanish)

## Only values validated against the active vehicle and course are shown as saved settings.
func show_checkpoint_inspection(info: Dictionary, reveal: bool = false) -> void:
	match str(info.get("status", "unreadable")):
		"absent": checkpoint_notice.text = tr("No saved run was found.")
		"unreadable": checkpoint_notice.text = tr("The saved run could not be read. Existing files were kept.")
		"incompatible": checkpoint_notice.text = tr("The saved run needs a different vehicle, course, solver, or experiment. Review the saved setup.")
		"compatible": checkpoint_notice.text = tr("This saved run matches the current setup.")
		"refused": checkpoint_notice.text = tr("Restore was not completed.")
	checkpoint_notice.visible = true
	if not reveal and restore_button.has_focus(): _after_checkpoint_layout.call_deferred(_reveal_checkpoint_notice)
	if reveal or checkpoint_review.visible:
		checkpoint_review.visible = true
		var lines: Array[String] = []
		match str(info.get("source", "")):
			"memory": lines.append(tr("Source: saved state in memory"))
			"primary": lines.append(tr("Source: checkpoint file"))
			"backup": lines.append(tr("Source: recovery backup"))
		if info.get("validated", false):
			lines.append(tr("Vehicle: %s") % vehicle_name)
			lines.append(tr("Course: %s") % (tr("Airfield") if airfield else tr("Practice course")))
			var experiment: Dictionary = info.get("experiment", {})
			if experiment.is_empty():
				lines.append(tr("Default experiment"))
			else:
				lines.append_array(_experiment_lines(experiment))
			if info.get("status") == "incompatible":
				lines.append(tr("Adjust Physics lab to match, apply, then try Restore. Slider steps may limit exact matches."))
		else:
			lines.append(tr("Saved setup details could not be verified."))
		checkpoint_details.text = "\n".join(lines)
		if reveal:
			var focused := root_control.get_viewport().gui_get_focus_owner()
			if focused == checkpoint_review_button:
				close_checkpoint_button.grab_focus()
				focused = close_checkpoint_button
			_after_checkpoint_layout.call_deferred(_reveal_checkpoint_start.bind(focused))


func _after_checkpoint_layout(reveal: Callable) -> void:
	if is_inside_tree() and not get_tree().process_frame.is_connected(reveal):
		get_tree().process_frame.connect(reveal, CONNECT_ONE_SHOT)


func _reveal_checkpoint_notice() -> void:
	if not is_inside_tree() or not checkpoint_notice.visible or not restore_button.has_focus(): return
	var viewport_rect := menu_scroll.get_global_rect()
	var notice_rect := checkpoint_notice.get_global_rect()
	var visible_height := minf(notice_rect.size.y, viewport_rect.size.y)
	var hidden := notice_rect.position.y + visible_height - viewport_rect.end.y
	if hidden > 0.0: menu_scroll.scroll_vertical += int(ceil(hidden))


func _reveal_checkpoint_start(expected_focus: Control) -> void:
	if not is_inside_tree() or not checkpoint_review.visible \
			or root_control.get_viewport().gui_get_focus_owner() != expected_focus: return
	var viewport_rect := menu_scroll.get_global_rect()
	var review_rect := checkpoint_review.get_global_rect()
	var shift := 0.0
	if review_rect.size.y > viewport_rect.size.y:
		# A long review starts at the top; the remaining details and Close stay scrollable.
		shift = review_rect.position.y - viewport_rect.position.y
	elif review_rect.end.y > viewport_rect.end.y:
		shift = review_rect.end.y - viewport_rect.end.y
	elif review_rect.position.y < viewport_rect.position.y:
		shift = review_rect.position.y - viewport_rect.position.y
	if shift != 0.0: menu_scroll.scroll_vertical += int(ceil(shift))


func close_checkpoint_review() -> void:
	checkpoint_review.visible = false
	if checkpoint_review_button.is_visible_in_tree(): checkpoint_review_button.grab_focus()


func _experiment_lines(settings: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	lines.append(tr("Gravity %s · Grip %s") % [_exact_number(settings.gravity_scale), _exact_number(settings.grip_scale)])
	lines.append(tr("Springs %s · Damping %s") % [_exact_number(settings.spring_scale), _exact_number(settings.damper_scale)])
	lines.append(tr("Ballast %s kg · Height %s m") % [_exact_number(settings.ballast_kg), _exact_number(settings.ballast_height_m)])
	return lines


func _exact_number(value: Variant) -> String:
	return JSON.stringify(float(value), "", true, true)


func show_lab_result(settings: Dictionary = {}) -> void:
	lab_result.visible = true
	if settings.is_empty():
		lab_result.text = tr("Experiment was not applied.")
	else:
		var lines := _experiment_lines(settings)
		lines.push_front(tr("Experiment applied. Run restarted."))
		lab_result.text = "\n".join(lines)


func update_lights(enabled: bool, auxiliary: bool = false, neon: bool = true) -> void:
	if headlights_button == null: return
	var state := int(enabled) | (int(auxiliary) << 1) | (int(neon) << 2)
	if state == _last_lights_state: return
	_last_lights_state = state
	headlights_button.text = words("Headlights on · L", "Faros encendidos · L") if enabled else words("Headlights off · L", "Faros apagados · L")
	if auxiliary_button != null:
		auxiliary_button.text = words("Auxiliary lights on · K", "Exploradoras encendidas · K") if auxiliary else words("Auxiliary lights off · K", "Exploradoras apagadas · K")
	if neon_button != null:
		neon_button.text = words("Neon on · N", "Neón encendido · N") if neon else words("Neon off · N", "Neón apagado · N")


func _surface_title(surface: String) -> String:
	match surface:
		"asphalt": return words("Asphalt", "Asfalto")
		"grass": return words("Grass", "Césped")
		"gravel": return words("Gravel", "Grava")
		"slippery": return words("Low grip", "Poco agarre")
		"runway": return words("Runway", "Pista de aviones")
		"mown": return words("Mown grass", "Césped corto")
		"rough": return words("Rough grass", "Césped")
		"rc_dirt": return words("Dirt circuit", "Circuito de tierra")
		"mud": return words("Mud", "Barro")
	return surface


func update_snapshot(snapshot: Dictionary, paused: bool, time_s: float, recording: bool, diagnostic: bool) -> void:
	var speed := float(snapshot.get("speed_m_per_s", 0.0)) * 3.6
	status.text = vehicle_name.to_upper() + "  /  " + (words("PAUSED", "PAUSA") if paused else words("DRIVING", "CONDUCIENDO"))
	var surface := str(snapshot.get("surface_id", ""))
	var environment: Dictionary = snapshot.get("environment", {})
	var wet := float(environment.get("body_submersion", 0.0)) > 0.01
	for fraction in environment.get("wheel_submersion", []): wet = wet or float(fraction) > 0.01
	var surface_title: String = words("AIR", "AIRE") if snapshot.get("airborne", false) else _surface_title(surface)
	if wet:
		surface_title = words("Wading", "Vadeando") if float(environment.get("body_submersion", 0.0)) < 0.5 else words("Submerged · R: recover", "Sumergido · R: recuperar")
	var readout := "%.1f km/h  ·  %.1f s  ·  %s%s" % [speed, time_s, surface_title, "  ● REC" if recording else ""]
	if nitro:
		var powertrain: Dictionary = snapshot.get("nitro", {})
		var fuel := float(powertrain.get("fuel_kg", 0.0))
		var running := bool(powertrain.get("engine_running", false))
		var spinning := float(powertrain.get("engine_rpm", 0.0)) > 30.0 / PI
		var stationary := bool(snapshot.get("service_stationary", false))
		fuel_status.text = words("Nitro fuel · %.1f g · %.2f g/min", "Combustible nitro · %.1f g · %.2f g/min") % [
			fuel * 1000.0, float(powertrain.get("fuel_flow_kg_per_s", 0.0)) * 60000.0]
		fuel_gauge.value = 100.0 * float(powertrain.get("fuel_fraction", 0.0))
		engine_start_button.disabled = not paused or not stationary or spinning or fuel <= 0.0
		engine_stop_button.disabled = not paused or not stationary or not spinning
		refuel_button.disabled = not paused or not stationary or spinning
		var engagement := float(powertrain.get("clutch_engagement", 0.0))
		var clutch := words("Clutch open", "Embrague libre")
		if engagement > 0.01:
			clutch = words("Clutch %d%%", "Embrague %d%%") % roundi(engagement * 100.0)
		var engine_text := "%.0f RPM" % float(powertrain.get("engine_rpm", 0.0)) if running else words("Engine off", "Motor apagado")
		if fuel <= 0.0: engine_text = words("Tank empty", "Tanque vacío")
		readout += "\n%s  ·  %s %d%%  ·  %s" % [engine_text,
			words("Fuel", "Combustible"), roundi(100.0 * float(powertrain.get("fuel_fraction", 0.0))),
			clutch]
	telemetry.text = readout
	var damage: Dictionary = snapshot.get("damage", {})
	var stage := str(damage.get("stage", "intact"))
	condition_status.visible = stage != "intact"
	if condition_status.visible:
		var condition := words("SCUFFED", "ROZADURAS") if stage == "scuffed" else words("DAMAGED", "DAÑADO")
		if stage == "disabled": condition = words("DRIVE DISABLED", "PROPULSIÓN AVERIADA")
		condition_status.text = "%s · %s %d%% · %s" % [condition, words("Drive", "Propulsión"),
			roundi(float(damage.get("drive_scale",1.0))*100.0), words("R: recover + repair", "R: recuperar + reparar")]
		condition_status.modulate = Color(1.0,0.65,0.35) if stage != "scuffed" else Color(0.92,0.85,0.65)
	gauges.visible = diagnostic
	plot.visible = diagnostic
	plot.observe(roundi(time_s * 240.0), snapshot.get("suspension_travel_m", PackedFloat64Array()))
	if diagnostic:
		var loads = snapshot.get("wheel_load_n", [0, 0, 0, 0])
		var slips = snapshot.get("wheel_slip_ratio", [0, 0, 0, 0])
		var travels = snapshot.get("suspension_travel_m", [0,0,0,0])
		var text := words("WHEEL   LOAD N   SLIP   TRAVEL mm", "RUEDA   CARGA N  DESL.  RECORR. mm")
		for i in 4:
			text += "\n%s       %6.1f    %5.2f    %6.1f" % [["FL", "FR", "RL", "RR"][i], loads[i], slips[i], float(travels[i])*1000.0]
		if int(snapshot.get("wall_contact_count", 0)) > 0:
			text += "\n" + words("Wall contacts: %d · %.0f N", "Contactos con pared: %d · %.0f N") % [int(snapshot.wall_contact_count), float(snapshot.wall_normal_load_n)]
		if wet:
			text += "\n" + words("Water %.2f m · Buoyancy %.1f N · Drag %.0f W", "Agua %.2f m · Flotación %.1f N · Resistencia %.0f W") % [float(environment.get("water_depth_m", 0.0)), float(environment.get("buoyancy_n", 0.0)), -float(environment.get("drag_power_w", 0.0))]
		gauges.text = text
