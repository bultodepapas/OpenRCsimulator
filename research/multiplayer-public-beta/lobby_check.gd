## Exercise the real launcher and UI with a private relay. Only keyboard focus
## is synthetic. No scripted flight driver or direct transport setup here.
extends "online_runner.gd"

const Track := preload("res://scenery/rc_track_option.gd")


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _returned(old: WeakRef) -> bool:
	while launcher.flight != null:
		await process_frame
	return not old.get_ref() and launcher.lobby.visible and launcher.lobby.message_label.text.is_empty() \
		and Track.preference() == "on"


func _layout() -> bool:
	var lobby := launcher.lobby
	for resolution in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = resolution
		for frame in 4:
			await process_frame
		var bounds := root.get_visible_rect()
		if not bounds.encloses(lobby._panel.get_global_rect()) or not bounds.encloses(lobby.join_button.get_global_rect()) \
				or lobby._scroll.get_h_scroll_bar().max_value > lobby._scroll.size.x + 1.0:
			printerr("Club form overflow ", bounds, " ", lobby._panel.get_global_rect(), " ", lobby._scroll.size)
			return false
		print("MP-PUB lobby bounds ", bounds.size, " panel ", lobby._panel.size)
	root.size = Vector2i(1920, 1080)
	return true


func _resources() -> Array:
	return [get_node_count(), Node.get_orphan_node_ids().size(), Input.joy_connection_changed.get_connections().size()]


func _launch() -> void:
	Track.set_preference("on")
	super._launch()
	await process_frame
	var lobby := launcher.lobby
	if launcher.flight or not lobby.visible or not lobby.join_button.disabled:
		_finish("The launcher did not wait for a selection.")
		return
	for action in InputMap.get_actions():
		if String(action).begins_with("ui_"):
			for event in InputMap.action_get_events(action):
				if event is InputEventJoypadButton or event is InputEventJoypadMotion:
					_finish("A flight device can still activate the launcher UI.")
					return
	lobby._picked(work.path_join("missing"))
	lobby.join_button.pressed.emit()
	if launcher.flight or not lobby.visible or lobby.message_label.text.is_empty():
		_finish("Invalid invitation accepted.")
		return
	if not await _layout():
		_finish("Club controls do not fit.")
		return
	var churn := OS.get_environment("OPENRC_MP_CHECK") == "churn"
	lobby._picked(work.path_join("pilot2" if churn else "pilot1"))
	lobby.join_button.pressed.emit()
	if not launcher.flight or lobby.visible:
		_finish("Could not start staging.")
		return
	var old: WeakRef = weakref(launcher.flight)
	launcher.flight._overlay.loading.cancel_button.pressed.emit()
	if not await _returned(old):
		_finish("Cancel retained flight state.")
		return
	var previous := 0
	var cycles := 50 if OS.get_environment("OPENRC_MP_CHECK") == "cycles" else 2
	var baseline: Array = []
	var joins: Array[int] = []
	var outside_loading: Array[int] = []
	for index in cycles:
		var choice := index % 2
		await create_timer(0.6).timeout
		lobby.start_option.select(choice)
		var clicked := Time.get_ticks_usec()
		lobby.join_button.pressed.emit()
		var pilot := launcher.flight
		if not pilot:
			_finish("Could not join Club field.")
			return
		old = weakref(pilot)
		# Exclude only time directly observed inside Main's staged load.
		# Keep setup, validation and partial frames on the admission side.
		var first_loading := Time.get_ticks_usec()
		var last_loading := first_loading
		while is_instance_valid(pilot) and pilot._started_at < 0:
			if not pilot._main.startup_complete:
				last_loading = Time.get_ticks_usec()
			await process_frame
		if not is_instance_valid(pilot) or not pilot._client or pilot._pilot <= previous \
				or not pilot._flight.sim.paused or pilot._flight.sim.tick != 0 or pilot._runway != (choice == 1):
			_finish("Expected a fresh, held admission.")
			return
		previous = pilot._pilot
		if churn and (pilot._peer != 1 or not pilot._peer_active or not pilot._plane):
			_finish("Late join missed the active pilot.")
			return
		joins.append(pilot._started_at - clicked)
		outside_loading.append(joins[-1] - (last_loading - first_loading))
		var retired := [weakref(pilot._observer), weakref(pilot._client), weakref(pilot._plane),
			weakref(pilot._main), weakref(pilot._pilot_input)]
		pilot._pilot_input.focus_probe = func() -> bool: return true
		_key(KEY_P)
		await create_timer(0.2).timeout
		if index == 0:
			pilot._pilot_input.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			await process_frame
			pilot._pilot_input.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
			if not pilot._flight.sim.paused:
				_finish("Window focus return resumed flight.")
				return
			_key(KEY_P)
			if pilot._flight.sim.paused:
				_finish("Explicit resume failed after focus return.")
				return
		_key(KEY_ESCAPE)
		var menu := pilot._overlay
		var sim := pilot._flight.sim
		if sim.tick < 1 or not sim.paused or not menu.resume_button.is_visible_in_tree():
			_finish("Escape did not pause an active flight.")
			return
		menu.restart_button.pressed.emit()
		if not sim.paused or sim.tick != 0 or menu.resume_button.is_visible_in_tree():
			_finish("Restart did not replace the flight held.")
			return
		_key(KEY_ESCAPE)
		menu.resume_button.pressed.emit()
		await create_timer(0.2).timeout
		if sim.paused or sim.tick < 1 or not pilot._client:
			_finish("Resume failed.")
			return
		_key(KEY_ESCAPE)
		if choice == 1:
			menu.leave_button.pressed.emit()
			if pilot._client or pilot._plane or pilot._observer or not sim.paused:
				_finish("Leave did not release the room.")
				return
			_key(KEY_P)
			if sim.paused:
				_finish("Could not continue locally.")
				return
			_key(KEY_ESCAPE)
			if menu.leave_button.visible:
				_finish("Offline flight still offers to leave.")
				return
		menu.end_button.pressed.emit()
		if not await _returned(old):
			_finish("End retained the flight or modified preferences.")
			return
		await process_frame
		for ref: WeakRef in retired:
			if ref.get_ref():
				_finish("A retired Club object survived.")
				return
		var resources := _resources()
		if index == 0:
			baseline = resources
		if baseline != resources:
			_finish("Node, orphan or subscription counts changed from %s to %s." % [baseline, resources])
			return
		print("MP-PUB returned cycle=", index + 1, " runway=", choice,
			" join_to_held_ms=", joins[-1] / 1000.0, " outside_scene_load_ms=", outside_loading[-1] / 1000.0)
	var first := joins[0]
	joins.sort()
	outside_loading.sort()
	var p95 := ceili(0.95 * joins.size()) - 1
	print("MP-PUB join to held first_ms=", first / 1000.0, " p95_ms=", joins[p95] / 1000.0,
		" outside_scene_load_p95_ms=", outside_loading[p95] / 1000.0)
	print("MP-PUB lobby ok=true cycles=", cycles, " last_subject=", previous, " resources=", baseline)
	lobby.exit_button.pressed.emit()
