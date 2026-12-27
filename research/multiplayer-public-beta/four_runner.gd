## MP-PUB-03. Each process owns its own normal flight, credentials and local
## keyboard. The only synchronization between pilots is the Club protocol.
extends SceneTree

const Launcher := preload("res://networking/club_launcher.gd")
const UiInput := preload("res://ui/ui_input.gd")

var launcher := Launcher.new()


func _initialize() -> void:
	UiInput.isolate_joypads()
	create_timer(200).timeout.connect(_fail.bind("Room deadline exceeded"))
	_run.call_deferred()


func _fail(reason: String) -> void:
	printerr("MP-PUB four pilots failed: ", reason)
	quit(1)


func _run() -> void:
	var work := ProjectSettings.globalize_path(get_script().resource_path.get_base_dir())
	if not Launcher.ClubFlight.load_client(work):
		_fail("Client unavailable")
		return
	root.add_child(launcher)
	launcher.launch(work, OS.get_environment("OPENRC_MP_INVITATION"))
	await process_frame
	launcher.lobby.join_button.pressed.emit()
	var flight := launcher.flight
	while is_instance_valid(flight) and flight._client and flight._started_at < 0:
		await process_frame
	if not is_instance_valid(flight) or not flight._client:
		_fail("Join refused: " + launcher.lobby.message_label.text)
		return
	flight._pilot_input.focus_probe = func() -> bool: return true
	var sim := flight._flight.sim
	var pilot := flight._pilot
	while flight._client and flight._peers.size() < 3:
		await process_frame
	if not flight._client or not sim.paused or sim.tick != 0:
		_fail("Did not reach four held starts")
		return
	# Separate identical start positions, using the relay-assigned subject.
	var start := Time.get_ticks_msec() + (pilot - 1) * 900
	var origins := {}
	var moved := {}
	var held := {}
	var started := false
	var paused := false
	while flight._client:
		if Time.get_ticks_msec() > start + 18000 or flight._peers.size() != 3:
			_fail("Pilot %d at tick %d, peers %s, moved %s, held %s" % [
				pilot, sim.tick, flight._peers.keys(), moved.keys(), held.keys()])
			return
		if not started and Time.get_ticks_msec() >= start:
			flight._request_resume()
			started = true
		if not paused and sim.tick >= 840:
			flight._pause()
			paused = true
		for subject: int in flight._peers:
			var plane := flight._peers[subject]
			if subject == pilot or plane.pilot_label.text != "#%d" % subject:
				_fail("Incorrect pilot label")
				return
			if plane.latest_status() == "held" and moved.has(subject):
				held[subject] = true
			if plane.latest_status() != "active" or plane.stale or not plane.pilot_label.is_visible_in_tree():
				continue
			var position: Vector3 = plane.view.root.global_position
			if not origins.has(subject):
				origins[subject] = position
			elif position.distance_to(origins[subject]) > 5.0:
				moved[subject] = true
		if paused and held.size() == 3:
			break
		await process_frame
	if not flight._client or not sim.paused or moved.size() != 3:
		_fail("Missing remote motion or pause")
		return
	# The last pilot leaves first. The others must remove exactly that
	# aircraft, retain the two survivors and still control their own flight.
	if pilot == 4:
		await create_timer(1.5).timeout
	else:
		while flight._client and flight._peers.has(4):
			await process_frame
		if not flight._client or flight._peers.size() != 2:
			_fail("Fourth pilot did not leave independently")
			return
		var survivors := flight._peers.duplicate()
		while flight._client and not flight._peers.has(5):
			await process_frame
		for subject: int in survivors:
			if flight._peers.get(subject) != survivors[subject]:
				_fail("A survivor was replaced during rejoin")
				return
		var returning := flight._peers.get(5) as Launcher.ClubFlight.Replica
		if not returning or flight._peers.size() != 3 or returning.pilot_label.text != "#5":
			_fail("Missing replacement aircraft")
			return
		var seen_flying := false
		while flight._client and flight._peers.has(5):
			if returning.latest_status() == "active" and returning.pilot_label.is_visible_in_tree():
				seen_flying = true
			if seen_flying and returning.latest_status() == "held":
				break
			await process_frame
		if not seen_flying or not flight._client or not flight._peers.has(5):
			_fail("Replacement motion or hold missing")
			return
		while flight._client and flight._peers.has(5):
			await process_frame
		if not flight._client or flight._peers.size() != 2:
			_fail("Replacement departure")
			return
		await create_timer(0.5).timeout
	flight._leave()
	if flight._client or not flight._peers.is_empty() or not sim.paused:
		_fail("Offline transition")
		return
	flight._request_resume()
	await create_timer(0.2).timeout
	if sim.paused or sim.tick <= 840:
		_fail("Local flight did not resume")
		return
	flight.request_end()
	while launcher.flight:
		await process_frame
	if not launcher.lobby.visible:
		_fail("Lobby did not return")
		return
	if pilot == 4:
		await create_timer(1.0).timeout
		launcher.lobby.join_button.pressed.emit()
		flight = launcher.flight
		while is_instance_valid(flight) and flight._client and flight._started_at < 0:
			await process_frame
		if not is_instance_valid(flight) or not flight._client or flight._pilot != 5 or flight._peers.size() != 3:
			_fail("Rejoin with the original invitation")
			return
		flight._pilot_input.focus_probe = func() -> bool: return true
		flight._request_resume()
		while flight._client and flight._flight.sim.tick < 360:
			await process_frame
		flight._pause()
		await create_timer(1.0).timeout
		if not flight._client or flight._peers.size() != 3:
			_fail("Lost a survivor on second flight")
			return
		flight.request_end()
		while launcher.flight:
			await process_frame
	print("MP-PUB four pilots PASS subject=", pilot, " moving=", moved.size(), " held=", held.size(), " rejoined=5")
	quit()
