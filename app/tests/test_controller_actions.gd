extends SceneTree

const Profile := preload("res://input/controller_profile.gd")
const Radio := preload("res://input/rc_input.gd")
const ControllerActions := preload("res://input/controller_actions.gd")

var failures := 0


func _initialize() -> void:
	var defaults := ControllerActions.default_bindings()
	var default_report := ControllerActions.validate(defaults)
	_check("default semantic actions have recovery and no overlapping conflicts", default_report.ok and default_report.issues.is_empty())
	var other_pad := _button_event(2, JOY_BUTTON_A, true)
	var selected_pad := _button_event(7, JOY_BUTTON_A, true)
	var release := _button_event(7, JOY_BUTTON_A, false)
	_check("same button on another device is ignored", ControllerActions.resolve_event(other_pad, defaults, 7, "menu").is_empty())
	_check("selected-device A resolves to menu accept", ControllerActions.resolve_event(selected_pad, defaults, 7, "menu") == PackedStringArray(["accept"]))
	_check("button release produces no semantic action", ControllerActions.resolve_event(release, defaults, 7, "menu").is_empty())
	_check("menu navigation is not routed as flight trim", ControllerActions.resolve_event(_button_event(7, JOY_BUTTON_DPAD_UP, true), defaults, 7, "flight").has("trim_up"))
	_check("menu navigation resolves only in menu context", ControllerActions.resolve_event(_button_event(7, JOY_BUTTON_DPAD_UP, true), defaults, 7, "menu").has("navigate_up"))
	_check("axis threshold resolves matching sign on selected device", ControllerActions.resolve_event(_axis_event(7, JOY_AXIS_LEFT_X, -0.8), {"trim_left": {"type": "axis", "axis": JOY_AXIS_LEFT_X, "sign": -1, "threshold": 0.65}}, 7, "flight").has("trim_left"))
	_check("axis value below threshold does not resolve", ControllerActions.resolve_event(_axis_event(7, JOY_AXIS_LEFT_X, -0.2), {"trim_left": {"type": "axis", "axis": JOY_AXIS_LEFT_X, "sign": -1, "threshold": 0.65}}, 7, "flight").is_empty())
	var key_bindings := defaults.duplicate(true)
	key_bindings["accept"] = {"type": "key", "physical_keycode": KEY_Q, "keycode": KEY_Q}
	var key := InputEventKey.new()
	key.physical_keycode = KEY_Q
	key.keycode = KEY_Q
	key.pressed = true
	_check("keyboard remap resolves without a gamepad id", ControllerActions.resolve_event(key, key_bindings, -1, "menu").has("accept"))
	key.pressed = false
	_check("keyboard release produces no semantic action", ControllerActions.resolve_event(key, key_bindings, -1, "menu").is_empty())
	var conflict := defaults.duplicate(true)
	conflict["pause"] = conflict["back"].duplicate(true)
	var conflict_report := ControllerActions.validate(conflict)
	_check("duplicate back/pause recovery binding is rejected", not conflict_report.ok)
	_check("action conflict identifies both remap rows", _has_issue(conflict_report, "binding_conflict", ["actions.back", "actions.pause"]))
	_check("action conflict keeps its established error text", conflict_report.errors == ["Binding conflict: back and pause"])
	var missing_recovery := defaults.duplicate(true)
	missing_recovery["back"] = {"type": "unbound"}
	var recovery_report := ControllerActions.validate(missing_recovery)
	_check("missing recovery has a field diagnostic", _has_issue(recovery_report, "recovery_binding_missing", ["actions.back"]))
	var malformed := defaults.duplicate(true)
	malformed["mystery_action"] = {"type": "button", "button": JOY_BUTTON_A}
	malformed["accept"] = {"type": "button", "button": JOY_BUTTON_MAX}
	var malformed_report := ControllerActions.validate(malformed)
	_check("unknown action has a field diagnostic", _has_issue(malformed_report, "action_unknown", ["actions.mystery_action"]))
	_check("malformed binding has a field diagnostic", _has_issue(malformed_report, "binding_invalid", ["actions.accept"]))
	var invalid_range := defaults.duplicate(true)
	invalid_range["accept"] = {"type": "button", "button": JOY_BUTTON_MAX}
	_check("the sentinel button index is rejected", not ControllerActions.validate(invalid_range).ok)
	_firework_bindings()
	TranslationServer.set_locale("es")
	_check("semantic action labels translate to Spanish", TranslationServer.translate("Navigate up") == "Navegar arriba")
	_check("controller binding labels translate to Spanish", ControllerActions.binding_text({"type": "button", "button": JOY_BUTTON_BACK}) == "Atrás / Compartir")
	_check("pause recovery notice translates to Spanish", TranslationServer.translate("Release the controls to neutral before continuing; use Controls to select a disconnected device.") == "Suelta los controles y déjalos en posición neutra antes de continuar; usa Controles para seleccionar un dispositivo desconectado.")
	_check("controller form and axis controls are translated", TranslationServer.translate("Name") == "Nombre" and TranslationServer.translate("Unknown joystick") == "Palanca de mando desconocida" and TranslationServer.translate("Channel") == "Canal" and TranslationServer.translate("Source axis") == "Eje de origen" and TranslationServer.translate("Deadzone") == "Zona muerta" and TranslationServer.translate("Expo") == "Exponencial" and TranslationServer.translate("Invert") == "Invertir")
	_check("rate and absolute throttle presets are distinguished in Spanish", TranslationServer.translate("Mode 2 · rate throttle") == "Modo 2 · acelerador incremental" and TranslationServer.translate("Trigger throttle") == "Acelerador absoluto en gatillo")
	_check("radio recovery, profile type and safety prompts translate", TranslationServer.translate("Calibrate selected radio") == "Calibrar la radio seleccionada" and TranslationServer.translate("Profile type") == "Tipo de perfil" and TranslationServer.translate("Device selection changed; refresh and choose connected controllers.") == "La selección de controles cambió; actualiza la lista y elige controles conectados." and TranslationServer.translate("Checking controller input. If it does not respond, open Controls.") == "Comprobando el mando. Si no responde, abre Controles." and TranslationServer.translate("CONTROLLER LOST · select controls to continue") == "CONTROL DESCONECTADO · selecciona controles para continuar")
	var safety_translations := {
		"Choose a stick-rate or calibrated radio profile for helicopter collective.": "Para el paso colectivo del helicóptero, elige un perfil de palanca incremental o de emisora calibrada.",
		"Center the sticks and release the triggers before resuming.": "Centra las palancas y suelta los gatillos antes de continuar.",
		"Controller unavailable. Select a connected device or keyboard in Controls.": "Controlador no disponible. Elige un dispositivo conectado o el teclado en Controles.",
		"Move each mapped control once, release sticks and triggers, then wait for neutral. Continue is an explicit action.": "Mueve una vez cada control asignado, suelta las palancas y los gatillos y espera el neutro. Debes elegir Continuar explícitamente.",
		"Lower the throttle to arm. If the mapping is wrong, open Controls and calibrate the selected radio.": "Baja el acelerador para armar. Si la asignación no es correcta, abre Controles y calibra la radio seleccionada.",
	}
	var safety_translations_ok := true
	for source in safety_translations:
		safety_translations_ok = safety_translations_ok and TranslationServer.translate(source) == safety_translations[source]
	_check("controller setup and arming prompts translate", safety_translations_ok)
	TranslationServer.set_locale("en")
	print("all controller action checks passed" if failures == 0 else "%d controller action checks failed" % failures)
	quit(1 if failures > 0 else 0)


func _firework_bindings() -> void:
	var pad := Profile.defaults()
	var transmitter := Profile.defaults("radio", "radio_custom")
	var defaults := ControllerActions.effective_bindings(pad)
	for action_id in ["toy_bomb", "toy_rocket"]:
		var axis := JOY_AXIS_TRIGGER_LEFT if action_id == "toy_bomb" else JOY_AXIS_TRIGGER_RIGHT
		var press := _axis_event(7, axis, 0.9)
		_check("%s uses a free trigger only in flight on the selected pad" % action_id,
			ControllerActions.resolve_event(press, defaults, 7, "flight") == PackedStringArray([action_id])
			and ControllerActions.resolve_event(press, defaults, 7, "menu").is_empty()
			and ControllerActions.resolve_event(press, defaults, 8, "flight").is_empty()
			and ControllerActions.resolve_event(_axis_event(7, axis, 0.4), defaults, 7, "flight").is_empty()
			and not transmitter.actions.has(action_id)
			and ControllerActions.effective_bindings(transmitter)[action_id].type == "unbound"
			and ControllerActions.effective_bindings(pad, {})[action_id].type == "unbound")
		_check("%s button and AUX both require their own load" % action_id,
			ControllerActions.action_applies(action_id, {action_id: true}) and ControllerActions.aux_applies(action_id, {action_id: true})
			and not ControllerActions.action_applies(action_id, {}) and not ControllerActions.aux_applies(action_id, {}))
	var trigger_pad := Profile.defaults("gamepad", "trigger_absolute")
	var trigger_map := ControllerActions.effective_bindings(trigger_pad)
	_check("trigger throttle never launches rockets", Profile.validate(trigger_pad).ok
		and trigger_map.toy_rocket.type == "unbound" and trigger_map.toy_bomb.axis == JOY_AXIS_TRIGGER_LEFT)
	var custom := Profile.defaults("gamepad", "mode1")
	custom.actions["camera_zoom_in"] = {"type": "axis", "axis": JOY_AXIS_TRIGGER_LEFT, "sign": -1}
	custom.aux["smoke"] = {"type": "axis", "axis": JOY_AXIS_TRIGGER_RIGHT, "off": 0.0, "on": 1.0, "invert": false}
	var reserved := ControllerActions.effective_bindings(custom)
	_check("AUX and existing axis actions reserve both trigger directions", Profile.validate(custom).ok
		and reserved.toy_bomb.type == "unbound" and reserved.toy_rocket.type == "unbound")
	custom.aux = {}
	custom.actions = {"toy_bomb": {"type": "unbound"}, "toy_rocket": {"type": "unbound"}}
	var cleared := ControllerActions.effective_bindings(custom)
	_check("clearing triggers persists", cleared.toy_bomb.type == "unbound" and cleared.toy_rocket.type == "unbound")
	pad.actions["toy_bomb"] = {"type": "button", "button": JOY_BUTTON_A}
	pad.actions["toy_rocket"] = {"type": "button", "button": JOY_BUTTON_B}
	var both := ControllerActions.effective_bindings(pad)
	var bomb := _button_event(7, JOY_BUTTON_A, true)
	var rocket := _button_event(7, JOY_BUTTON_B, true)
	_check("assigned buttons fire only their respective toy in flight", Profile.validate(pad).ok
		and ControllerActions.resolve_event(bomb, both, 7, "flight") == PackedStringArray(["toy_bomb"])
		and ControllerActions.resolve_event(rocket, both, 7, "flight") == PackedStringArray(["toy_rocket"])
		and ControllerActions.resolve_event(bomb, both, 7, "menu") == PackedStringArray(["accept"]))
	var rockets_only := ControllerActions.effective_bindings(pad, {flaps = true, gear = true, toy_rocket = true})
	var bombs_only := ControllerActions.effective_bindings(pad, {flaps = true, gear = true, toy_bomb = true})
	_check("an absent toy frees its button for the original equipment",
		ControllerActions.resolve_event(bomb, rockets_only, 7, "flight") == PackedStringArray(["flaps_cycle"])
		and ControllerActions.resolve_event(rocket, bombs_only, 7, "flight") == PackedStringArray(["gear_toggle"]))
	transmitter.aux = {
		"toy_bomb": {"type": "axis", "axis": 5, "off": -1.0, "on": 1.0, "invert": false},
		"toy_rocket": {"type": "button", "button": 9, "mode": "level"},
	}
	_check("a transmitter can carry both toy channels", Profile.validate(transmitter).ok)
	var conflicting := transmitter.duplicate(true)
	conflicting.actions["toy_bomb"] = {"type": "button", "button": 10}
	_check("a toy cannot have both a button action and an AUX", not Profile.validate(conflicting).ok)
	conflicting = transmitter.duplicate(true)
	conflicting.aux.toy_rocket = conflicting.aux.toy_bomb
	_check("one AUX cannot release both toys", not Profile.validate(conflicting).ok)
	var radio := Radio.new()
	radio.connect_device(7, {id = 7, name = "Test radio"}, transmitter)
	radio.on_motion(7, 5, 1.0)
	radio.on_button(7, 9, true)
	_check("switches held at connection must first return to off",
		not radio.auxiliary_request_valid("toy_bomb") and not radio.auxiliary_request_valid("toy_rocket"))
	radio.on_motion(7, 5, -1.0)
	radio.on_motion(7, 5, 1.0)
	_check("the bomb axis arms independently", radio.auxiliary_amount("toy_bomb") == 1.0 and radio.auxiliary_amount("toy_rocket") == 0.0)
	radio.on_motion(7, 5, -1.0)
	radio.on_button(7, 9, false)
	radio.on_button(7, 9, true)
	_check("the rocket button arms independently", radio.auxiliary_amount("toy_bomb") == 0.0 and radio.auxiliary_amount("toy_rocket") == 1.0)
	radio.set_auxiliary_enabled(false)
	radio.set_auxiliary_enabled(true)
	radio.on_motion(7, 5, 1.0)
	radio.on_button(7, 9, true)
	_check("resuming requires fresh off evidence on both toys",
		not radio.auxiliary_request_valid("toy_bomb") and not radio.auxiliary_request_valid("toy_rocket"))


func _check(label: String, condition: bool) -> void:
	if condition:
		print("ok   ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func _has_issue(report: Dictionary, code: String, expected_paths: Array[String]) -> bool:
	for issue in report.get("issues", []):
		if issue.get("code") == code and issue.get("paths", []) == expected_paths:
			return true
	return false


func _button_event(device_id: int, button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device_id
	event.button_index = button
	event.pressed = pressed
	return event


func _axis_event(device_id: int, axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.device = device_id
	event.axis = axis
	event.axis_value = value
	return event
