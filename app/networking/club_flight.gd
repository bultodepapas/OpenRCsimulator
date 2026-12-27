## MP-PUB-02b. One staged Club flight. Its owner supplies a fresh transport
## only after the pilot chooses to join. Stop it before releasing the scene.
extends Node

signal finished(reason: String)
signal end_cancelled

const Main := preload("res://main.gd")
const Club := preload("res://landscapes/club_field/landscape.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Flight := preload("res://sim/flight_session.gd")
const PilotReadiness := preload("res://networking/pilot_readiness.gd")
const Overlay := preload("res://ui/multiplayer/club_overlay.gd")
const Observer := preload("res://networking/flight_observer.gd")
const Replica := preload("res://render/multiplayer/replica.gd")
const Pits := preload("res://scenery/club_pits.gd")
const Track := preload("res://scenery/rc_track_option.gd")
const MAX_PEERS := 3
const MANIFEST := "30adaf155c45f43d365dab20e9fcf61ecca4f0be8eac28a168818af3def4a12e"

var _pilot_input: PilotReadiness
var _overlay: Overlay
var _device := -1
var _runway := false
var _preparing := true
var _pending_loss := ""
var _stage := 0
var _cancelled := false
var _deciding := false
var _finished := false
var _previous_stock := false
var _previous_track := ""
var _pilot := 0
var _main: Main
var _flight: Flight
var _client: RefCounted
var _observer: Observer
var _peers: Dictionary[int, Replica] = {}
var _standby: Replica
var _deadline := 0
var _admitted_at := -1
# The paired flight diagnostics follow the first remote pilot.
var _peer: int:
	get:
		return 0 if _peers.is_empty() else _peers.keys()[0]
var _plane: Replica:
	get:
		return _standby if _peers.is_empty() else _peers[_peer]
var _peer_active: bool:
	get:
		return not _peers.is_empty() and _plane.latest_status() == "active"
var _started_at := -1


## Only the source runner supplies this path. Never load code from an invitation.
static func load_client(build_dir: String) -> bool:
	var descriptor := build_dir.path_join("codec.gdextension")
	return FileAccess.file_exists(descriptor) and not ClassDB.class_exists("OpenRCClubClient") \
		and GDExtensionManager.load_extension(descriptor) == GDExtensionManager.LOAD_STATUS_OK \
		and ClassDB.class_exists("OpenRCClubClient")


func start(client: RefCounted, runway: bool, device: int) -> void:
	assert(is_inside_tree() and client != null and not _main and not _finished)
	_client = client
	_device = device
	_runway = runway
	_overlay = Overlay.new()
	add_child(_overlay)
	_overlay.end_requested.connect(request_end)
	_overlay.restart_requested.connect(_restart)
	_overlay.cancel_requested.connect(_cancel)
	_overlay.leave_requested.connect(_leave)
	_overlay.resume_requested.connect(_request_resume)
	_overlay.input_requested.connect(_recover_input)
	_status("Connecting to Club field")
	_previous_stock = Pits.stock_inventory
	Pits.stock_inventory = true
	_previous_track = Track.preference()
	_deadline = Time.get_ticks_usec() + 155_000_000
	Track.set_preference("off")
	_main = Main.new()
	_main.interactive_start = true
	_main.external_controller_selection = true
	_main.remember_lighting_selection = false
	_main.aircraft_id = Catalog.DEFAULT_ID
	_main.landscape_id = Club.ID
	_main.start_choice = Flight.START_RUNWAY if _runway else Flight.START_AIRBORNE
	_main.user_args = PackedStringArray(["--soundscape=off", "--rt=off", "--smoke=off",
		"--accident-report=off", "--autozoom=0", "--failures=0"])
	if OS.get_name() == "macOS":
		_main.user_args.append("--physics-backend=gdscript_reference")
	_main.startup_checkpoint = _checkpoint
	_main.startup_cancel_requested = func() -> bool: return _cancelled
	add_child(_main)
	if not _main.startup_complete:
		await _main.startup_finished
	if _cancelled:
		_finish()
		return
	_flight = _main.session
	if not _main.startup_error.is_empty() or not _flight or not _flight.is_flyable():
		_fail("Club launch refused. " + _main.startup_error)
		return
	var manifest := _manifest()
	if manifest != MANIFEST:
		_fail("Club configuration mismatch. Use the same simulator build and stock Club field and Ugly Stik files.")
		return
	# The local pilot owns the online hold. Even a verified relay can
	# neither release the pilot's other holds nor authorize a resume.
	_flight.hold("online")
	_main.process_mode = Node.PROCESS_MODE_INHERIT
	_flight.crash_auto_restart = false
	_pilot_input = _make_pilot_input()
	_main.add_child(_pilot_input)
	_configure_input()
	if not _pilot_input.configure(_flight, _device, _main.controller_capabilities()):
		_fail(_pilot_input.reason)
		return
	_pilot_input.devices_changed.connect(_refresh_inputs, CONNECT_DEFERRED)
	_pilot_input.action_requested.connect(_controller_action)
	_flight.release("loading")
	_main.set_process_unhandled_input(false)
	_flight.sim.paused_changed.connect(_local_pause_changed, CONNECT_DEFERRED)
	_main.pause_requested.connect(_pause)
	_main.restart_requested.connect(_restart)
	if not _prepare_replica():
		_fail("Stock replica refused")
		return
	_overlay.stage("Finishing flight")
	if DisplayServer.get_name() != "headless":
		for frame in 3:
			await RenderingServer.frame_post_draw
			if _cancelled:
				_finish()
				return
	_preparing = false
	if not _pending_loss.is_empty():
		_connection_lost(_pending_loss)
		return
	_overlay.stage("Waiting for room admission")
	_deadline = Time.get_ticks_usec() + 15_000_000


func _make_pilot_input() -> PilotReadiness:
	return PilotReadiness.new()


func _configure_input() -> void:
	# The optional check flight supplies its own deterministic stick input.
	pass


func _prepare_replica() -> bool:
	_standby = Replica.new()
	_main.add_child(_standby)
	return _standby.configure(Catalog.DEFAULT_ID, _flight.aircraft.model.cg_le)


func _checkpoint(label: String) -> bool:
	if _cancelled:
		return false
	_overlay.stage(label)
	var stage := Overlay.Loading.STAGES.find(label) + 1
	if stage > _stage:
		_stage = stage
		if _client:
			_client.progress(stage)
	# Give the existing Cancel button and Escape a turn during staging.
	await get_tree().process_frame
	return not _cancelled


func _cancel() -> void:
	if _cancelled or _started_at >= 0:
		return
	_cancelled = true
	_overlay.loading.set_cancelling()
	_stop()
	if not _preparing:
		_finish()


func _leave() -> void:
	if _started_at >= 0 and _client:
		_go_offline()


func _request_resume() -> void:
	if not _deciding and _started_at >= 0 and _flight.sim.paused:
		_resume_local()


func _controller_action(action: String) -> void:
	if _deciding or _finished or _started_at < 0:
		return
	if action == "pause":
		if _flight.sim.paused:
			_request_resume()
		else:
			_pause()
	elif action == "restart_flight":
		if not _overlay._menu.visible:
			_restart()
	elif not _flight.sim.paused and action in PilotReadiness.FLIGHT_ACTIONS:
		_main.controller_action(action)


func _resume_local() -> void:
	if not _pilot_input.try_resume():
		_status(_pilot_input.reason)
		if _pilot_input.needs_selection():
			_refresh_inputs()
			_overlay.show_pause(_client != null)
	else:
		_overlay.hide_pause()
		_status("")


func _refresh_inputs() -> void:
	if _finished or not _pilot_input or not _pilot_input.needs_selection():
		return
	_overlay.set_recovery(true, _pilot_input.recovery_devices())
	if _started_at >= 0 and not _deciding:
		_status("Controller lost   ·   Esc to choose controls")


func _recover_input(device: int, generation: int) -> void:
	if _finished or _deciding or _started_at < 0 or not _pilot_input.needs_selection():
		return
	if not _pilot_input.recover(device, generation):
		_status(_pilot_input.reason)
		return
	_device = device
	_overlay.set_recovery(false, [])
	_overlay.hide_pause()
	_status("Check sticks and throttle   ·   P to resume" if _device >= 0 else "Keyboard selected   ·   P to resume")


## Hash the actual staged install. Observer.attach independently compares the
## installed runway, lake, collision inventory and aircraft with local stock.
func _manifest() -> String:
	if Engine.physics_ticks_per_second != 240 or Engine.time_scale != 1.0 \
			or _flight.start_choice != (Flight.START_RUNWAY if _runway else Flight.START_AIRBORNE) or _flight.sim.tick != 0 \
			or not _flight.sim.paused or not _flight.holds.has("loading") \
			or not _flight.weather_is_calm() or _flight.weather_configuration() != Flight.WeatherConfig.defaults() \
			or _main.lighting_config != Main.LightingConfig.defaults() or not _main.livery.is_empty() \
			or not _main.workshop_trial.is_empty() or not _main.donor_visual.is_empty() \
			or _main.failure_config.probability_percent != 0 or _main.out_of_trim_config.enabled \
			or _main.companion_status().active != 0 or not _flight.rc_track_context().is_empty():
		return ""
	var world := _flight.collision_world()
	var fields := ["openrc-club/3", _main.landscape_id, _flight.ground_field_id,
		FileAccess.get_sha256(_main.field_path), _flight.lake_context().identity, room_geometry(world), _flight.aircraft.model.id,
		_flight.aircraft.input_identity.sha256, _main._airplane.model_manifest_sha256,
		"stock:airborne+runway:calm:day:240:solo:no-track"]
	var digest := "\n".join(fields).sha256_text()
	print("MP-PUB manifest=", digest, " world=", world.identity, " backend=", _flight.stage_backend_status().identity)
	return digest


## The local replay identity includes platform-dependent libm results.
## Round only derived values for admission. Preserve all proxy fields, their
## order by id, and the exact session identity used by the observer and log.
static func room_geometry(world: Dictionary) -> String:
	var parts: Array = ["club-geometry/2", world.format, world.cell_size_m]
	for proxy: Dictionary in world.proxies:
		# Dot assignments can create StringName keys. Their internal ordering
		# depends on which scenes have loaded before this flight.
		var row := {}
		for key: Variant in proxy:
			row[String(key)] = proxy[key]
		for key: String in ["sin_heading", "cos_heading", "bounds_north_min", "bounds_north_max",
				"bounds_east_min", "bounds_east_max", "bounds_down_min", "bounds_down_max"]:
			row[key] = roundi(row[key] * 1.0e9)
		row.sort()
		parts.append(row)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes(parts))
	return hash.finish().hex_encode()


func _process(delta: float) -> void:
	if not _client:
		return
	var state: Dictionary = _client.poll()
	var now := Time.get_ticks_usec()
	if not state.error.is_empty():
		_connection_lost(state.error)
		return
	if _deadline > 0 and now >= _deadline:
		_connection_lost("Timed out waiting for clock, admission, peer or final hold")
		return
	if _preparing:
		return
	if not _observer and state.synced:
		_observer = Observer.new(Callable(_client, "elapsed_usec"))
		if not _observer.attach(_flight):
			_fail("Held observation refused")
			return
	if state.admitted and _admitted_at < 0:
		_admitted_at = now
		_admitted(state.subject)
		if _finished:
			return
	for row: Dictionary in state.rows:
		if not _receive(row, now, state.now_usec):
			_connection_lost("The other airplane sent an invalid update.")
			return
	if not _peers.is_empty() and _admitted_at >= 0:
		_present(state, delta)
	if _admitted_at >= 0:
		_advance(now, state.confirmed_hold_tick)
	if _client and _observer:
		_publish()


func _admitted(subject: int) -> void:
	_pilot = subject
	_deadline = 0


func _advance(now: int, _confirmed_hold_tick: int) -> void:
	if _started_at < 0:
		_finish_loading()
		_started_at = now
		_status("P to fly   ·   Esc for menu   ·   R to restart")


func _present(state: Dictionary, delta: float) -> void:
	var changed := false
	for subject: int in _peers:
		var plane := _peers[subject]
		var was_stale := plane.stale
		plane.present(state.now_usec, delta)
		changed = changed or was_stale != plane.stale
		# The room shares a launch point. Hide each overlap independently.
		var mesh: Node3D = plane.view.root
		mesh.visible = mesh.global_position.distance_squared_to(_main._airplane.root.global_position) > 2.25
		if plane.pilot_label:
			plane.pilot_label.visible = mesh.visible and not plane.stale
			plane.pilot_label.global_position = mesh.global_position + Vector3.UP
	if changed:
		_refresh_traffic()


func _publish() -> void:
	while true:
		var row := _observer.take()
		if not _observer.failure.is_empty():
			_connection_lost(_observer.failure)
			return
		if row.is_empty():
			return
		if not _client.submit(row):
			_connection_lost("Client refused local " + row.status + " at tick " + str(row.tick))
			return


func _receive(row: Dictionary, _now: int, room_usec: int) -> bool:
	var subject: int = row.subject
	var plane := _peers.get(subject) as Replica
	if row.status == "removed":
		if not plane or not row.baseline:
			return false
		plane.hide()
		plane.queue_free()
		_peers.erase(subject)
		_refresh_traffic()
		return true
	if not plane:
		if not row.baseline or subject <= 0 or _peers.size() >= MAX_PEERS:
			return false
		if not _standby and not _prepare_replica():
			return false
		plane = _standby
		_standby = null
		_peers[subject] = plane
		plane.identify(subject)
	if not row.baseline:
		return plane.push(row)
	if not plane.baseline(row, room_usec):
		return false
	if _started_at >= 0:
		_refresh_traffic()
	return true


func _finish_loading() -> void:
	_flight.release("online")
	_main.set_process_unhandled_input(true)
	_overlay.finish_loading()


func _local_pause_changed(paused: bool) -> void:
	# Focus loss and controller failure can pause independently of Escape.
	# Read crash and hold state only after the transition has completed.
	if not paused or _finished or _started_at < 0 or not _flight.sim.paused or _deciding:
		return
	if not _flight.crash.is_empty():
		_status("Crashed   ·   R to restart   ·   Esc for menu")
	elif not _flight.start_error.is_empty():
		_status("Restart refused   ·   Check the flight configuration")
	elif _device >= 0 and not _flight.radio.connected:
		_refresh_inputs()
	elif not get_window().has_focus():
		_status("Flight paused   ·   Return to this window and press P to resume")


## A peer update must never replace a local controller or resume warning.
func _refresh_traffic() -> void:
	var traffic := "Flying solo"
	var delayed := false
	var labels := PackedStringArray()
	for subject: int in _peers:
		var plane := _peers[subject]
		var status := plane.latest_status()
		if status == "active":
			status = "delayed" if plane.stale else "flying"
			delayed = delayed or plane.stale
		labels.append("#%d %s" % [subject, status])
	if not labels.is_empty():
		traffic = "   ·   ".join(labels)
	_overlay.update_traffic(_pilot, _client != null, traffic, delayed)


func _status(message: String) -> void:
	if not _overlay:
		return
	_refresh_traffic()
	if message.is_empty() and _client:
		message = "Esc to pause   ·   F8 to leave"
		if _flight and _flight.sim.paused:
			message = "P to fly   ·   Esc for menu   ·   R to restart"
	if message.is_empty() and not _client:
		message = "Press P to resume after a pause"
	if _device >= 0:
		message += "   ·   " + tr("Controller %d") % _device
	get_window().title = "OpenRC   ·   " + message
	_overlay.update_hint(message)


func _connection_lost(reason: String) -> void:
	if _preparing:
		_pending_loss = reason
		_stop()
		return
	print("MP-PUB offline: ", reason)
	_go_offline()
	_status(reason + "   ·   P to continue locally")


func _go_offline() -> void:
	_overlay.hide_pause()
	_flight.hold("trial_loss")
	_stop()
	for subject: int in _peers:
		_peers[subject].hide()
		_peers[subject].queue_free()
	_peers.clear()
	if _standby:
		_standby.queue_free()
		_standby = null
	if _started_at < 0:
		_finish_loading()
		_started_at = Time.get_ticks_usec()
	_status("P to continue locally")
	_flight.release("trial_loss") # Remain paused. The pilot chooses whether to resume.


func request_end() -> void:
	if _deciding:
		# Closing the window during a restart prompt cannot silently change
		# that decision into a request to quit the launcher.
		end_cancelled.emit()
		return
	if _finished:
		return
	if _started_at < 0:
		_cancel()
	else:
		_resolve_trace(true)


func _restart() -> void:
	if _started_at >= 0:
		_resolve_trace(false)


func _resolve_trace(closing: bool) -> void:
	if _deciding:
		return
	_deciding = true
	_flight.hold("trial_decision")
	_overlay.resolve_trace(_main.recorder, func(proceed: bool) -> void:
		_deciding = false
		if proceed and closing:
			_finish()
			return
		if proceed:
			_overlay.hide_pause()
			_flight.reset()
		_flight.release("trial_decision")
		if not proceed:
			end_cancelled.emit()
			_status("Flight paused   ·   P to resume")
		elif not _flight.start_error.is_empty():
			_status("Restart refused   ·   Check the flight configuration")
		else:
			_status("P to fly the restarted airplane")
	)


func _pause() -> void:
	if _started_at < 0 or _deciding:
		return
	_flight.hold("trial")
	_flight.release("trial") # Stays paused until an explicit local P.
	_status("P to resume   ·   R to restart")
	_refresh_inputs()
	_overlay.show_pause(_client != null)


func _fail(reason: String) -> void:
	_finish(reason)


func _finish(reason := "") -> void:
	if _finished:
		return
	_finished = true
	process_mode = Node.PROCESS_MODE_DISABLED
	_stop()
	finished.emit(reason)


func _stop() -> void:
	if _observer:
		_observer.detach()
		_observer = null
	if _client:
		_client.stop()
		_client = null


func _exit_tree() -> void:
	_stop()
	if not _previous_track.is_empty():
		Track.set_preference(_previous_track)
		Pits.stock_inventory = _previous_stock
