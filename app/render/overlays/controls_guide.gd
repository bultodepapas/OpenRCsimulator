# HUD-11-R2: read-only, profile-aware controls reference. Uses the existing keyboard
# table and effective controller bindings, including remaps and AUX reservations.
extends "res://render/overlays/overlay_frame.gd"

const Reference := preload("res://ui/controls_reference.gd")
const Keys := preload("res://ui/key_labels.gd")
const Actions := preload("res://input/controller_actions.gd")
const Prompts := preload("res://ui/controller_prompts.gd")
const Profiles := preload("res://input/controller_profile.gd")
const ARROWS := { KEY_LEFT: "←", KEY_RIGHT: "→", KEY_UP: "↑", KEY_DOWN: "↓" }
const TOY_KEYS := {"toy_release": KEY_I, "toy_bomb": KEY_X, "toy_rocket": KEY_M}
const QUICK_KEYS := {"pause": KEY_ESCAPE, "restart_flight": KEY_R, "camera_cycle": KEY_C}
const SHORTCUT_KEYS := {
	"trim_left": KEY_BRACKETLEFT, "trim_right": KEY_BRACKETRIGHT,
	"trim_up": KEY_PAGEUP, "trim_down": KEY_PAGEDOWN,
	"trim_yaw_left": KEY_COMMA, "trim_yaw_right": KEY_PERIOD,
	"overlay_preset": KEY_F2, "view_reset": KEY_BACKSPACE,
	"camera_pilot": KEY_1, "camera_chase": KEY_2, "camera_orbit": KEY_5,
	"camera_zoom_in": KEY_EQUAL, "camera_zoom_out": KEY_MINUS, "camera_auto_zoom": KEY_Z,
	"lights_cycle": KEY_L,
}
const EQUIPMENT := {
	"gear": ["gear_toggle", "Landing gear"],
	"smoke": ["smoke_toggle", "Smoke"],
	"flaps": ["flaps_cycle", "Flaps"],
	"toy_release": ["toy_release", "Toy parachutes"],
	"toy_bomb": ["toy_bomb", "Drop toy bomb"],
	"toy_rocket": ["toy_rocket", "Launch toy rocket"],
}
const CHANNELS := { roll = "Roll", pitch = "Pitch", yaw = "Rudder", throttle = "Throttle" }

var keyboard_button: Button
var controller_button: Button
var source_label: Label
var keyboard_legend: Label
var scroll: ScrollContainer
var rows: VBoxContainer
var _context := {}
var _show_controller := false
var _equipment_state := {}
var _equipment_labels := {}


func _init() -> void:
	super("controls", tr("Control guide"))
	custom_minimum_size.x = 288
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	body.add_child(tabs)
	keyboard_button = _tab(tr("Keyboard"), tabs, false)
	controller_button = _tab(tr("Controller"), tabs, true)
	source_label = text_label("", 12, UiTheme.TEXT_2)
	source_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var source := HBoxContainer.new()
	body.add_child(source)
	source_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source.add_child(source_label)
	keyboard_legend = text_label(tr("Keyboard"), 12, UiTheme.FOCUS)
	source.add_child(keyboard_legend)
	scroll = ScrollContainer.new()
	scroll.name = "Commands"
	scroll.custom_minimum_size = Vector2(272, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP # reading the list must not zoom the camera
	scroll.focus_mode = Control.FOCUS_NONE
	scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_NONE
	body.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.mouse_filter = Control.MOUSE_FILTER_PASS
	rows.add_theme_constant_override("separation", 5)
	scroll.add_child(rows)
	var footer := text_label("F1  ·  " + tr("Control guide: show / hide"), 12, UiTheme.TEXT_2)
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(footer)
	refresh({})
	_rebuild()


func _tab(caption: String, parent: HBoxContainer, controller: bool) -> Button:
	var button := Button.new()
	button.text = caption
	button.toggle_mode = true
	button.theme_type_variation = "HomeTab"
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 13)
	button.custom_minimum_size.y = 26
	button.pressed.connect(func() -> void:
		_show_controller = controller
		_rebuild())
	parent.add_child(button)
	return button


func refresh(context: Dictionary) -> void:
	var stable := context.duplicate()
	_equipment_state = stable.get("equipment_state", {})
	stable.erase("equipment_state")
	if stable == _context:
		_update_equipment_state()
		return
	var source_changed: bool = stable.get("connected", false) != _context.get("connected", false) \
		or stable.get("device_name", "") != _context.get("device_name", "") \
		or stable.get("device_info", {}) != _context.get("device_info", {})
	_context = stable.duplicate(true)
	if source_changed:
		_show_controller = bool(context.get("connected", false))
	_rebuild()


func _rebuild() -> void:
	_equipment_labels.clear()
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	keyboard_button.set_pressed_no_signal(not _show_controller)
	controller_button.set_pressed_no_signal(_show_controller)
	controller_button.disabled = not bool(_context.get("connected", false))
	var profile: Dictionary = _context.get("profile", {})
	var family := Prompts.resolve_family(profile.get("presentation", {}).get("glyph_family", "auto"), _context.get("device_info", {}))
	keyboard_legend.visible = _show_controller and profile.get("configured", true)
	controller_button.text = tr("Radio") if profile.get("kind") == "radio" and not controller_button.disabled else tr("Controller")
	if not controller_button.disabled and profile.get("kind") == "gamepad":
		controller_button.text = {"playstation": "PlayStation", "xbox": "Xbox", "nintendo": "Nintendo"}.get(family, tr("Controller"))
	scroll.scroll_vertical = 0
	if _show_controller:
		_controller_rows()
	else:
		_keyboard_rows()
	_update_equipment_state()


func _keyboard_rows() -> void:
	source_label.text = tr("Keyboard shortcuts remain available.") if _context.get("connected", false) else tr("Active input · Keyboard")
	source_label.tooltip_text = source_label.text
	if _context.get("connected", false):
		_note(tr("Flight axes use the selected controller."))
	else:
		_section(tr("Flight"))
		for row: Array in Reference.FLIGHT:
			_row(tr(row[1]), key_text(row[0]))
		_note(tr("↓ pulls the nose up. W adds power; S reduces it."))
	_section(tr("Shortcuts"))
	var connected := bool(_context.get("connected", false))
	var aux: Dictionary = _context.get("profile", {}).get("aux", {}) if connected else {}
	var capabilities: Dictionary = _context.get("capabilities", {})
	if capabilities.get("rates", true) and not _has_aux(aux, "rates") and not (connected and Profiles.rates_owner(_context.get("profile", {})) == "transmitter"):
		var label := _row(tr("Dual rates and expo"), Keys.label(KEY_N))
		_equipment_labels.rates = {label = label, caption = tr("Dual rates and expo")}
	if _context.has("capabilities"):
		for action_id in TOY_KEYS:
			if _context.capabilities.get(action_id, false):
				_row(tr(Actions.action_definition(action_id).label), key_text([TOY_KEYS[action_id]]))
	# Recovery and camera first, then every other shared shortcut, including future additions.
	var priority := [KEY_ESCAPE, KEY_R, KEY_C, KEY_Z, KEY_H, KEY_G, KEY_F, KEY_6]
	for preferred: bool in [true, false]:
		for row: Array in Reference.SHORTCUTS:
			var key: int = row[0][0]
			if priority.has(key) != preferred:
				continue
			if key in [KEY_K, KEY_ENTER] and _context.has("capabilities") and (not connected or _context.get("profile", {}).get("kind") != "radio"):
				continue
			if key == KEY_N:
				continue
			if key == KEY_H and (connected or not capabilities.get("smoke", true)):
				continue
			if key == KEY_F and (_has_aux(aux, "flaps") or not capabilities.get("flaps", true)):
				continue
			if key == KEY_G and (_has_aux(aux, "gear") or not capabilities.get("gear", true)):
				_row(tr("Wheel brake (hold)"), Keys.label(KEY_B))
				continue
			if _context.has("capabilities") and row[0][0] in TOY_KEYS.values():
				continue # The shared reference groups both fireworks, but a plane may carry only one.
			if row[0][0] == KEY_6 and _context.has("capabilities") \
					and not (_context.capabilities.get("toy_bomb", false) or _context.capabilities.get("toy_rocket", false)):
				continue
			_row(tr(row[1]), key_text(row[0]))


func _controller_rows() -> void:
	var profile: Dictionary = _context.get("profile", {})
	var gamepad: bool = profile.get("kind", "radio") == "gamepad"
	var family := str(profile.get("presentation", {}).get("glyph_family", "auto"))
	var info: Dictionary = _context.get("device_info", {})
	source_label.text = str(_context.get("device_name", tr("Controller")))
	source_label.tooltip_text = source_label.text
	if not profile.get("configured", true):
		_note(tr("Configure the selected controller before flying."))
		if profile.get("kind") == "radio":
			_row(tr("Calibrate the radio"), Keys.label(KEY_K))
		_row(tr("Pause"), Keys.label(KEY_ESCAPE))
		return
	var bindings := Actions.effective_bindings(profile, _context.get("capabilities", {}))
	if _context.get("capabilities", {}).get("rates", false):
		_rates_row(profile, bindings, family, info)
	_equipment_rows(profile, bindings, gamepad, family, info)
	_section(tr("Shortcuts"))
	for action_id: String in QUICK_KEYS:
		var binding: Dictionary = bindings.get(action_id, {})
		var prompt := Prompts.prompt(binding, family, info, profile)
		var assigned: bool = binding.get("type", "unbound") != "unbound" and binding.get("physical_keycode") != QUICK_KEYS[action_id]
		var caption := tr(Actions.action_definition(action_id).label)
		if action_id == "camera_cycle" and not assigned:
			caption = tr("Camera")
		_row(caption, prompt.text if assigned else "",
			prompt.texture_path, Keys.label(QUICK_KEYS[action_id]))
	if _context.get("capabilities", {}).get("toy_release", false) and bindings.overlay_preset.type == "unbound":
		_row(tr("Cycle flight overlays"), "", "", Keys.label(KEY_F2))
	if _context.get("capabilities", {}).get("toy_rocket", false) or _context.get("capabilities", {}).get("toy_bomb", false):
		_row(tr("Follow firework / return"), "", "", Keys.label(KEY_6))
	_section(tr("Flight"))
	for channel: String in CHANNELS:
		_row(tr(CHANNELS[channel]), axis_text(profile.get(channel, {}), gamepad, family, info))
	if profile.get("throttle_mode", "") == "stick_rate":
		_note(tr("Throttle holds when you release the stick."))
	elif profile.get("throttle_mode", "") == "trigger_absolute":
		_note(tr("Release the trigger for idle throttle."))
	if not _context.get("capabilities", {}).get("rates", false):
		_rates_row(profile, bindings, family, info)
	_section(tr("Shortcuts"))
	for action: Dictionary in Actions.ACTIONS:
		var action_id := str(action.id)
		if action_id in QUICK_KEYS or action.context == "menu" or action_id.begins_with("helicopter_") or action_id == "rates_toggle":
			continue
		if _context.has("capabilities") and (action_id in Actions.TOY_ACTIONS or action_id in ["gear_toggle", "smoke_toggle", "flaps_cycle"]):
			continue # already shown with availability in the aircraft section
		var binding: Dictionary = bindings.get(action_id, {})
		if binding.get("type", "unbound") == "unbound":
			continue
		var prompt := Prompts.prompt(binding, family, info, profile)
		if not gamepad and binding.get("type", "") == "button":
			prompt = { text = tr("Button %d") % int(binding.button), texture_path = "" }
		var key := Keys.label(SHORTCUT_KEYS[action_id]) if action_id in SHORTCUT_KEYS else ""
		_row(tr(action.label), prompt.text, prompt.texture_path, key)
	for channel: String in ["smoke", "flaps", "gear", "rates", "toy_release", "toy_bomb", "toy_rocket"]:
		if _context.has("capabilities"):
			continue
		var binding: Dictionary = profile.get("aux", {}).get(channel, {})
		if binding.get("type", "") not in ["axis", "button", "switch"]:
			continue
		var prompt := Prompts.prompt(binding, family if gamepad else "generic", info, profile)
		if binding.type == "axis":
			prompt.text = tr("Axis %d") % int(binding.axis)
		elif binding.type == "button" and not gamepad:
			prompt.text = tr("Button %d") % int(binding.button)
		var caption: String = EQUIPMENT[channel][1] if channel in Actions.TOY_ACTIONS else \
			{smoke = "Smoke AUX", flaps = "Flaps", gear = "Gear request", rates = "Dual-rate switch"}[channel]
		_row(tr(caption), prompt.text)
	var missing := PackedStringArray()
	for channel: String in ["gear", "smoke", "flaps"]:
		if _context.has("capabilities") and not _context.capabilities.get(channel, false):
			missing.append(tr(EQUIPMENT[channel][1]))
	if not missing.is_empty():
		_note(tr("Not available") + "  ·  " + " · ".join(missing))
	_note(tr("Aircraft capabilities determine which auxiliary controls are available."))


func _rates_row(profile: Dictionary, bindings: Dictionary, family: String, info: Dictionary) -> void:
	var caption := tr("Dual rates and expo")
	# D6-ETX-08: a radio's rates belong to the radio unless its profile asks OpenRC to simulate them.
	if Profiles.rates_owner(profile) == "transmitter":
		_row(caption + "\n" + tr("The radio sets its own rates."), "—")
		return
	if not bool(_context.get("capabilities", {}).get("rates", false)):
		_row(caption + "\n" + tr("This aircraft has no rate profile."), "—")
		return
	var rate_switch: Dictionary = profile.get("aux", {}).get("rates", {}) if profile.get("aux", {}) is Dictionary else {}
	if rate_switch.get("type", "") in ["axis", "button", "switch"]:
		var fallback := tr("Axis %d") % int(rate_switch.get("axis", -1)) if rate_switch.type == "axis" \
			else (tr("Button %d") % int(rate_switch.get("button", -1)) if rate_switch.type == "button" else tr("Switch"))
		caption = tr("Dual rates: normal / sport / full") + "\n" + tr("Simulated by OpenRC")
		var switch_label := _row(caption, radio_control_text(rate_switch, fallback))
		_equipment_labels.rates = {label = switch_label, caption = caption, switch_name = _switch_name(rate_switch, fallback)}
		return
	var binding: Dictionary = bindings.get("rates_toggle", {})
	var prompt := Prompts.prompt(binding, family, info, profile)
	if binding.get("type", "unbound") == "unbound":
		caption += "\n" + tr("Assign in Controls")
	var label := _row(caption, prompt.text, prompt.texture_path, Keys.label(KEY_N))
	_equipment_labels.rates = {label = label, caption = caption}


static func _has_aux(aux: Dictionary, channel: String) -> bool:
	return aux.get(channel, {}).get("type", "") in ["button", "axis", "switch"]


func _equipment_rows(profile: Dictionary, bindings: Dictionary, gamepad: bool, family: String, info: Dictionary) -> void:
	if not _context.has("capabilities"):
		return
	var capabilities: Dictionary = _context.capabilities
	var first := true
	for channel: String in EQUIPMENT:
		if not capabilities.get(channel, false):
			continue
		if first:
			_section(tr("This aircraft"))
			first = false
		var action_id: String = EQUIPMENT[channel][0]
		var caption := tr(EQUIPMENT[channel][1])
		var aux: Dictionary = profile.get("aux", {}).get(channel, {})
		var binding: Dictionary = aux if aux.get("type", "") in ["button", "axis", "switch"] else bindings.get(action_id, {})
		var prompt := Prompts.prompt(binding, family if gamepad else "generic", info, profile)
		if not aux.is_empty() and binding.get("type", "") == "axis":
			prompt.text = tr("Axis %d") % int(binding.axis)
		elif not gamepad and binding.get("type", "") == "button":
			prompt = {text = tr("Button %d") % int(binding.button), texture_path = ""}
		if binding.get("type") == "switch":
			# Keep the physical switch and its ordered button indices together on the small HUD.
			var buttons := PackedStringArray()
			for index in binding.get("buttons", []):
				buttons.append(str(index))
			if not buttons.is_empty():
				prompt.text = _switch_name(binding, tr("Switch")) + " · " + "/".join(buttons)
		if not aux.is_empty():
			prompt.text = radio_control_text(aux, str(prompt.text))
			if not prompt.text.is_empty() and aux.has("channel"):
				prompt.texture_path = ""
		# Smoke is keyboard-only when disconnected. A maintained gear/flap AUX owns its channel.
		var key := ""
		if channel in TOY_KEYS:
			key = Keys.label(TOY_KEYS[channel])
		elif channel in ["gear", "flaps"] and not _has_aux(profile.get("aux", {}), channel):
			key = Keys.label(KEY_G if channel == "gear" else KEY_F)
		if binding.get("type", "unbound") == "unbound":
			caption += "\n" + tr("Assign in Controls")
			prompt.text = "—"
		var label := _row(caption, prompt.text, prompt.texture_path, key)
		_equipment_labels[channel] = {label = label, caption = caption, switch_name = _switch_name(aux, prompt.text)}
	if str(profile.get("kind", "")) == "radio":
		# HUD-ETX-01: with a radio, these stay on the transmitter (EdgeTX Special Functions, Inputs, mixes).
		_row(tr("Throttle cut") + "\n" + tr("On your radio (special function)"), "—")
		if bool(capabilities.get("flaps", false)):
			var mix_owner := str(profile.get("flap_elevator_mix_owner", "simulator"))
			_row(tr("Flap → elevator mix") + "\n" + (tr("Applied by your radio") if mix_owner == "transmitter" else tr("Applied by OpenRC")), "—")


func _update_equipment_state() -> void:
	var names := {up = "Up", down = "Down", extending = "Extending", retracting = "Retracting", on = "On", off = "Off"}
	# HUD-ETX-03: a bound radio switch has no command until it is seen at OFF (fresh-OFF arming).
	var waiting: Variant = _equipment_state.get("waiting", {})
	for channel: String in _equipment_labels:
		var entry: Dictionary = _equipment_labels[channel]
		var state: Variant = _equipment_state.get(channel, "")
		var line := ""
		if channel == "rates":
			line = tr(str(state)) if not str(state).is_empty() else ""
		elif channel == "flaps" and state is Dictionary:
			line = tr("Requested %.0f%% · actual %.1f°") % [float(state.get("requested", 0.0)) * 100.0, float(state.get("angle_deg", 0.0))]
			if bool(state.get("moving", false)):
				line += " · " + tr("Moving")
			if bool(state.get("overspeed", false)):
				line += " · " + tr("Overspeed advisory")
		elif names.has(str(state)):
			line = tr(names[str(state)])
		if waiting is Dictionary and bool((waiting as Dictionary).get(channel, false)):
			var switch_name := str(entry.get("switch_name", ""))
			line += ("\n" if not line.is_empty() else "") + (tr("Move %s to OFF to take control") % switch_name \
				if not switch_name.is_empty() else tr("Move its switch to OFF to take control"))
		# One assignment: the label skips its layout only when the complete text is unchanged.
		entry.label.text = entry.caption + ("\n" + line if not line.is_empty() else "")


func _section(caption: String) -> void:
	rows.add_child(text_label(caption.to_upper(), 11, UiTheme.FOCUS))


func _note(caption: String) -> void:
	var label := text_label(caption, 12, UiTheme.TEXT_2)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(label)


func _row(caption: String, binding: String, texture_path := "", keyboard := "") -> Label:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_theme_constant_override("separation", 8)
	rows.add_child(line)
	var label := text_label(caption, 13, UiTheme.TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_child(label)
	if not binding.is_empty():
		_keycap(line, binding, texture_path, false)
	if not keyboard.is_empty():
		_keycap(line, keyboard, "", true)
	line.tooltip_text = caption + (" · " + binding if not binding.is_empty() else "")
	if not keyboard.is_empty():
		line.tooltip_text += " · " + tr("Keyboard") + " " + keyboard
	return label


func _keycap(line: HBoxContainer, binding: String, texture_path: String, keyboard: bool) -> void:
	var keycap := PanelContainer.new()
	keycap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keycap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keycap.custom_minimum_size.x = (60 if binding.length() > 3 else 36) if keyboard else 106
	var style := StyleBoxFlat.new()
	style.bg_color = UiTheme.KEYCAP.bg
	style.border_color = UiTheme.FOCUS if keyboard else UiTheme.KEYCAP.edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 5
	style.content_margin_right = 5
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	keycap.add_theme_stylebox_override("panel", style)
	line.add_child(keycap)
	var content := HBoxContainer.new()
	keycap.add_child(content)
	if not texture_path.is_empty():
		var icon := TextureRect.new()
		icon.texture = load(texture_path)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(20, 20)
		content.add_child(icon)
	var value := text_label(binding, 12, UiTheme.TEXT)
	value.custom_minimum_size.x = 24 if keyboard else (76 if not texture_path.is_empty() else 94)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(value)
	if keyboard:
		value.add_theme_color_override("font_color", UiTheme.FOCUS)
		keycap.tooltip_text = tr("Keyboard") + " · " + binding


## HUD-ETX-01: a radio AUX binding as the pilot's radio names it: "CH5 · SD" from the binding's presentation
## metadata (D6-ETX-03), "SD · Axis 4" with a label only, else the given fallback ("Axis 4", "Button 1").
static func radio_control_text(binding: Dictionary, fallback: String) -> String:
	var label := str(binding.get("label", "")).strip_edges()
	if binding.has("channel") and typeof(binding.channel) == TYPE_INT:
		return "CH%d · %s" % [int(binding.channel), label] if not label.is_empty() else "CH%d" % int(binding.channel)
	if not label.is_empty() and str(binding.get("type", "")) != "switch":
		return "%s · %s" % [label, fallback]
	return fallback


static func _switch_name(binding: Dictionary, fallback: String) -> String:
	var label := str(binding.get("label", "")).strip_edges()
	return label if not label.is_empty() else fallback


static func key_text(keys: Array) -> String:
	var labels := PackedStringArray()
	for key: int in keys:
		labels.append(ARROWS.get(key, Keys.label(key)))
	return " / ".join(labels)


static func axis_text(channel: Dictionary, gamepad: bool, family: String, info: Dictionary) -> String:
	var axis := int(channel.get("axis", -1))
	var caption := TranslationServer.translate("Axis %d") % axis
	if gamepad:
		match axis:
			0: caption = TranslationServer.translate("Left stick ↔")
			1: caption = TranslationServer.translate("Left stick ↕")
			2: caption = TranslationServer.translate("Right stick ↔")
			3: caption = TranslationServer.translate("Right stick ↕")
			JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT:
				caption = Prompts.trigger_name(axis, Prompts.resolve_family(family, info))
	return caption
