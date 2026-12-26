extends SceneTree

const Manager := preload("res://render/overlays/overlay_manager.gd")
const Faces := preload("res://render/overlays/transmitter_faces.gd")
const Flight := preload("res://sim/flight_session.gd")
const Main := preload("res://main.gd")
const Profile := preload("res://input/controller_profile.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", description)


func _run() -> void:
	TranslationServer.set_locale("en")
	var manager := Manager.new({preset = "off", radio_model = "radiomaster_pocket"})
	root.add_child(manager)
	var radio: Control = manager.frames.transmitter
	_check(not manager.needs_radio_controls() and radio.active_texture == null, "hidden at startup skips face loading and stick sampling")
	manager.set_overlay_visible("transmitter", true)
	await _settle(manager)
	_check(radio.radio_model == "radiomaster_pocket" and radio.active_texture != null, "reveal loads saved face")

	var observed := {}
	for id: String in Faces.IDS:
		_check(not observed.has(id) and Faces.geometry_valid(id), "valid unique geometry for " + id)
		observed[id] = true
		_check(Faces.thumbnail(id) != null and Faces.stick_cap(id) != null, "thumbnail and cap load for " + id)
		manager.set_radio_model(id)
		await _settle(manager)
		_check(radio.radio_model == id and radio.active_texture.resource_path == Faces.texture_path(id),
			"presented shell matches committed selection for " + id)

	manager.set_radio_model("radiolink_t16d")
	manager.set_radio_model("jeti_ds24_ii")
	manager.set_radio_model("radiomaster_pocket")
	manager.set_radio_page("flight")
	manager.set_units("si")
	await _settle(manager)
	_check(manager.settings.radio_model == "radiomaster_pocket" and manager.settings.radio_page == "flight",
		"latest face wins while unrelated preferences apply")
	var sample := {telemetry = {height_agl = 0.0, time_s = 10.0, vertical_speed = -0.8}, radio_status = "Keyboard"}
	manager.refresh_numbers(sample)
	_check(radio.screen_summary().contains("0.0 m"), "true zero AGL uses the chosen units")
	manager.set_units("auto")
	_check(radio.screen_summary().contains("0 ft"), "English uses imperial on the held sample")
	TranslationServer.set_locale("es")
	await process_frame
	_check(radio.screen_summary().contains("0.0 m"), "changing language updates automatic units without moving a stick")
	manager.set_units("si")
	TranslationServer.set_locale("en")
	await process_frame
	_check(radio.screen_summary().contains("0.0 m"), "an explicit unit selection survives the language change")
	manager.refresh_numbers({telemetry = {height_agl = NAN}})
	_check(radio.screen_summary().contains("Unavailable"), "invalid AGL clears the old reading")
	manager.set_radio_page("power")
	sample.battery = {ok = true, time_s = 10.0, bus_voltage_v = 15.2, pack_current_a = 3.0}
	manager.refresh_numbers(sample)
	_check(radio.screen_summary().contains("15.20 V"), "LCD receives the current O9 pack sensor on the same update")
	sample.erase("battery")
	sample.mass_sample = {ok = true, finite_fuel = true, volume_ml = 0.0}
	manager.refresh_numbers(sample)
	_check(radio.screen_summary().contains("0 mL"), "empty finite tank remains a valid zero")
	manager.reset_flight()
	_check(radio.screen_summary().contains("Unavailable"), "reset clears old pack and fuel readings before next sample")

	var flaps := {available = true, requested = 0.4, actual = 0.0}
	var equipment := {flaps = flaps, flap_detents = [0.0, 0.4, 1.0], waiting = {}}
	sample.control_guide = {equipment_state = equipment}
	manager.refresh_numbers(sample)
	_check(radio.screen_summary().contains("2/3"), "virtual switch follows requested middle detent ahead of its surface")
	equipment.waiting = {flaps = true}
	manager.refresh_numbers(sample)
	_check(not radio.screen_summary().contains("/3"), "waiting for OFF suppresses the virtual switch")
	_check(not radio.flap_gauge.visible, "a flap state without an angle draws no gauge")
	flaps.merge({angle_deg = 12.0, target_deg = 36.0})
	manager.refresh_numbers(sample)
	_check(radio.flap_gauge.visible and radio._flap_angle == 12.0 and radio._flap_target == 36.0,
		"the gauge shows the moving surface and where it is going")
	equipment.flaps = {available = false}
	manager.refresh_numbers(sample)
	_check(not radio.flap_gauge.visible, "an aircraft without flaps shows no gauge")
	equipment.flaps = flaps
	manager.refresh_numbers(sample)
	manager.refresh_numbers({})
	_check(radio.screen_summary().contains("Unavailable") and not radio.flap_gauge.visible, "empty snapshot invalidates the LCD and the gauge")
	_check_flap_source(manager)

	var active_id: String = manager.settings.radio_model
	manager.set_radio_model("not_a_model")
	manager.set_radio_page("not_a_page")
	_check(manager.settings.radio_model == active_id and manager.settings.radio_page == "power",
		"invalid live selections retain accepted values")
	manager.set_radio_model("jeti_ds24_ii")
	manager.queue_free()
	await create_timer(0.15).timeout
	print("transmitter faces: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _check_flap_source(manager: CanvasLayer) -> void:
	var session := Flight.new()
	session.setup("res://data/aircraft/sebart_avanti_s_a200.json")
	var flight := Main.new()
	flight.session = session
	flight._sync_radio_flap_detents()
	var stops: Array = flight._observed_flap_detents()
	_check(stops.size() == 3, "keyboard virtual flap detents available")
	var profile := Profile.defaults("radio", "radio_custom")
	profile.aux.flaps = {type = "axis", axis = 4, invert = false, off = -1.0, on = 1.0}
	var device := {known = false, name = "HUD switch fixture"}
	session.radio.connect_device(42, device, profile)
	session.sim.set_paused(false)
	session.radio.on_motion(42, 4, -1.0)
	_check(flight._observed_flap_detents() == stops, "fresh OFF identifies the bound switch")
	session.hold("pause_menu")
	_check(flight._observed_flap_detents().is_empty(), "pausing does not expose a retained switch target")
	session.controller_disconnected()
	_check(flight._observed_flap_detents().is_empty() and Manager.sticks(session).is_empty()
		and Manager.radio_status(session).begins_with("Disconnected"), "lost controller clears controls and switch")
	manager.set_stick_mode(1)
	manager.refresh_sticks(Manager.sticks(session))
	_check(manager.frames.transmitter.title_label.text.ends_with("M1"), "mode remains visible without controls")
	session.apply_controller_selection(42, device, profile)
	session.release("pause_menu")
	session.sim.set_paused(false)
	session.radio.on_motion(42, 4, 1.0)
	_check(flight._observed_flap_detents().is_empty(), "reconnecting at full does not identify a switch position")
	session.radio.on_motion(42, 4, -1.0)
	_check(flight._observed_flap_detents() == stops, "fresh OFF after reconnect restores the switch")
	session.apply_controller_selection(-1, {}, {})
	_check(flight._observed_flap_detents() == stops and Manager.radio_status(session).begins_with("Keyboard"),
		"explicit keyboard selection restores virtual controls")
	session.radio.connect_device(42, device, profile)
	session._on_joy_connection_changed(42, false)
	_check(flight._observed_flap_detents().is_empty() and Manager.radio_status(session).begins_with("Disconnected"),
		"direct flight holds source loss until the pilot resumes")
	session.resume()
	_check(flight._observed_flap_detents() == stops and Manager.radio_status(session).begins_with("Keyboard"),
		"resuming a direct flight displays its keyboard fallback")
	session.free()
	flight.free()


func _settle(manager: CanvasLayer) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while not manager._radio_loading.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(manager._radio_loading.is_empty(), "face request completes")
