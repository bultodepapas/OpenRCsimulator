## Use AppRoot with its normal Home, controller router and Club launcher.
extends "home_runner.gd"

const Preferences := preload("res://app_state/preferences.gd")
const Pits := preload("res://scenery/club_pits.gd")
const Track := preload("res://scenery/rc_track_option.gd")


# Use the real T shortcut and CSV writer. Redirect only the destination
# into this check's temporary directory. A regular file blocks the save.
class TrialRecorder extends "res://sim/recorder.gd":
	var directory := ""
	var published := ""

	func _save_automatic() -> Dictionary:
		var result := ManualTraceSave.save(trace, "trace", directory)
		published = result.path
		return result


func _blocked_trace(pilot: Launcher.ClubFlight) -> TrialRecorder:
	var session := pilot._flight
	var recorder := TrialRecorder.new(session.sim, session.electrical_state, session.mass_properties)
	recorder.directory = work.path_join("home.cfg")
	pilot._main.recorder = recorder
	_key(KEY_T)
	return recorder


func _check_restart(launcher: Launcher) -> bool:
	var pilot := launcher.flight
	var menu := pilot._overlay
	var recorder: TrialRecorder = pilot._main.recorder
	var tick: int = pilot._flight.sim.tick
	var rows: int = recorder.trace.row_count()
	var expected: String = recorder.trace.to_csv()
	menu.restart_button.pressed.emit()
	var prompt := menu._decision
	if rows < 2 or not prompt or not pilot._deciding or not recorder.has_unsaved_recording():
		return false
	app.quit_app()
	pilot._request_resume()
	prompt.custom_action.emit(&"retry")
	await _settle()
	if launcher.closing_application() or prompt != menu._decision or not prompt.visible or not pilot._client \
			or not pilot._flight.sim.paused or pilot._flight.sim.tick != tick or recorder.trace.row_count() != rows:
		return false
	prompt.confirmed.emit() # Stay
	if pilot._deciding or not recorder.has_unsaved_recording() or pilot._flight.sim.tick != tick:
		return false
	menu.restart_button.pressed.emit()
	if not menu._decision:
		return false
	prompt.custom_action.emit(&"discard") # Stale callback from the first dialog
	if not recorder.has_unsaved_recording():
		return false
	recorder.directory = work.path_join("saved")
	menu._decision.custom_action.emit(&"retry")
	return not pilot._deciding and not recorder.has_unsaved_recording() and recorder.trace.row_count() == rows \
		and not expected.is_empty() and FileAccess.get_file_as_string(recorder.published) == expected


func _check_exit(launcher: Launcher) -> bool:
	var pilot := launcher.flight
	var menu := pilot._overlay
	var recorder: TrialRecorder = pilot._main.recorder
	var generation := recorder.recording_generation
	recorder.directory = work.path_join("home.cfg")
	_key(KEY_T)
	if not recorder.recording or recorder.recording_generation != generation + 1:
		return false
	app.quit_app()
	if not menu._decision or not launcher.closing_application() or not pilot._deciding:
		return false
	menu._decision.canceled.emit()
	if launcher.closing_application() or pilot._deciding or not recorder.has_unsaved_recording() \
			or not pilot._flight.sim.paused or not pilot._client:
		return false
	menu.end_button.pressed.emit()
	if not menu._decision:
		return false
	menu._decision.custom_action.emit(&"discard")
	return pilot._finished and not launcher.closing_application() and not recorder.has_unsaved_recording() \
		and recorder.trace.row_count() == 0 and recorder.published.is_empty()


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _settle() -> void:
	for frame in 5:
		await process_frame


func _fail(message: String) -> void:
	printerr(message)
	quit(1)


func _open() -> Launcher:
	app.home.online_button.pressed.emit()
	while app.online == null and app._home_preparation_route_pending:
		await process_frame
	await _settle()
	return app.online


func _returned(old: WeakRef) -> bool:
	while app.online or app.home_build_pending:
		await process_frame
	await _settle()
	return not old.get_ref() and app.screens.is_top("home") and app.home.online_button.is_visible_in_tree()


func _launch() -> void:
	var path := ProjectSettings.globalize_path(get_script().resource_path.get_base_dir()).path_join("home.cfg")
	var saved := Preferences.load_from(path)
	saved.first_flight_hint_seen = false
	saved.first_flight_hints = {}
	saved.companion_config.enabled = true
	saved.companion_config.seed = 42
	if Preferences.save_to(path, saved) != OK:
		_fail("Could not prepare offline preferences.")
		return
	super._launch()
	await _settle()
	if not app.home or not app.home.online_button or ClassDB.class_exists("OpenRCClubClient"):
		_fail("Expected Home without a loaded Club client.")
		return
	for resolution in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = resolution
		await _settle()
		var button: Button = app.home.online_button
		if not button.is_visible_in_tree() or not root.get_visible_rect().encloses(button.get_global_rect()):
			_fail("Online is outside Home at %s." % resolution)
			return
	app.home.set_activity("mt8-bisonte")
	app.home.online_button.pressed.emit()
	if app.online or not app.home.online_button.disabled:
		_fail("Online bypassed the vehicle guard.")
		return
	app.home.set_aircraft(app.home.aircraft_id)
	app.open_help()
	app.home.online_button.pressed.emit()
	if app.online or ClassDB.class_exists("OpenRCClubClient"):
		_fail("Online bypassed Help.")
		return
	app.close_help()
	await _settle()
	var preferences := app.preferences.duplicate(true)
	var settings := FileAccess.get_sha256(path)
	var controller := app.controllers
	var track := Track.preference()
	var launcher := await _open()
	if not launcher or launcher.flight or app.home or app.home_scene or not launcher.lobby.visible:
		_fail("Expected the invitation form before connecting.")
		return
	var old: WeakRef = weakref(launcher)
	launcher.lobby.exit_button.pressed.emit()
	if not await _returned(old):
		_fail("Back did not restore Home.")
		return
	var previous := 0
	var cycles := 50 if OS.get_environment("OPENRC_MP_CHECK") == "home-cycles" else 2
	var baseline: Array = []
	for index in cycles:
		launcher = await _open()
		if not launcher or not launcher.lobby.directory_edit.text.is_empty():
			_fail("A prior invitation was retained.")
			return
		old = weakref(launcher)
		var lobby := launcher.lobby
		lobby._picked(work.path_join("pilot1"))
		if index == 0:
			lobby.join_button.pressed.emit()
			launcher.flight._overlay.loading.cancel_button.pressed.emit()
			while launcher.flight:
				await process_frame
			if not lobby.visible or Track.preference() != track or Pits.stock_inventory:
				_fail("Cancel failed to return to the lobby.")
				return
		await create_timer(0.6).timeout
		lobby.start_option.select(index % 2)
		lobby.join_button.pressed.emit()
		var pilot := launcher.flight
		while is_instance_valid(pilot) and pilot._started_at < 0:
			await process_frame
		if not is_instance_valid(pilot) or not pilot._client or pilot._pilot <= previous \
				or not pilot._flight.sim.paused or pilot._flight.sim.tick != 0 or pilot._runway != (index % 2 == 1):
			_fail("Expected a fresh held admission. " + lobby.message_label.text)
			return
		previous = pilot._pilot
		var retired := [weakref(pilot), weakref(pilot._main), weakref(pilot._client),
			weakref(pilot._pilot_input), weakref(pilot._observer)]
		app.start_flight()
		pilot._pilot_input.focus_probe = func() -> bool: return true
		if index == 0 and not _blocked_trace(pilot).recording:
			_fail("T did not start a local trace.")
			return
		_key(KEY_P)
		await create_timer(0.2).timeout
		_key(KEY_ESCAPE)
		var menu := pilot._overlay
		if app.flight or not pilot._flight.sim.paused or pilot._flight.sim.tick < 1 or not menu.resume_button.is_visible_in_tree():
			_fail("Home intercepted the online flight controls.")
			return
		if index == 0:
			if not await _check_restart(launcher):
				_fail("A failed trace save did not preserve restart and retry choices.")
				return
		else:
			menu.restart_button.pressed.emit()
		if not pilot._flight.sim.paused or pilot._flight.sim.tick != 0:
			_fail("Restart did not return a held flight.")
			return
		_key(KEY_ESCAPE)
		if index % 2 == 1:
			menu.leave_button.pressed.emit()
			_key(KEY_P)
			if pilot._client or pilot._flight.sim.paused:
				_fail("Could not continue offline.")
				return
			_key(KEY_ESCAPE)
		if index == 0:
			if not _check_exit(launcher):
				_fail("A failed trace save did not preserve quit and discard choices.")
				return
			print("MP-PUB Home save recovery passed")
		else:
			menu.end_button.pressed.emit()
		if not await _returned(old) or app.preferences != preferences or app.controllers != controller or Track.preference() != track or Pits.stock_inventory:
			_fail("End did not restore Home and the offline selections.")
			return
		if FileAccess.get_sha256(path) != settings or app.home.companion_config != saved.companion_config:
			_fail("Online modified the saved preferences or companion roster.")
			return
		for ref: WeakRef in retired:
			if ref.get_ref():
				_fail("A retired flight object survived.")
				return
		var counts := [get_node_count(), Node.get_orphan_node_ids().size(), Input.joy_connection_changed.get_connections().size()]
		if index == 0:
			baseline = counts
		if counts != baseline:
			_fail("Home resources changed from %s to %s." % [baseline, counts])
			return
		print("MP-PUB Home return ", index + 1, " resources=", counts)
	await app.open_workshop(app.home.workshop_button)
	await _settle()
	if not app.screens.is_top("workshop"):
		_fail("Workshop did not open after Online.")
		return
	app.home.online_button.pressed.emit()
	await _settle()
	if app.online or not app.screens.is_top("workshop"):
		_fail("Online bypassed Workshop.")
		return
	app.close_workshop()
	await _settle()
	if not app.screens.is_top("home") or app.preferences != preferences:
		_fail("Workshop did not return to the same offline selections.")
		return
	app.home.fly_button.pressed.emit()
	await _settle()
	if not app.flight or app.online:
		_fail("Ordinary Fly did not start after Online.")
		return
	for frame in 180:
		if app.flight.companion_status().get("active", 0) == 1:
			break
		await process_frame
	if app.flight.companion_config != saved.companion_config or app.flight.companion_status().get("active", 0) != 1:
		_fail("Ordinary Fly did not restore the saved companion.")
		return
	if not app.flight.has_node("FirstFlightHint") or app.preferences.first_flight_hint_seen \
			or not app.preferences.first_flight_hints.is_empty():
		_fail("Online consumed the first offline flight hint.")
		return
	print("MP-PUB Home first flight hint preserved")
	app.end_flight()
	await _settle()
	if not app.home or app.flight:
		_fail("Could not end ordinary flight.")
		return
	print("MP-PUB home ok=true cycles=", cycles, " last_subject=", previous, " resources=", baseline)
	app.quit_app()
