## MP-PUB-01b. Local Club flight with an independent recorded formation pass.
## Run from a source checkout. No multiplayer code is loaded by normal startup.
extends SceneTree

const Main := preload("res://main.gd")
const Flight := preload("res://sim/flight_session.gd")
const Club := preload("res://landscapes/club_field/landscape.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Replica := preload("res://render/multiplayer/replica.gd")
const TAPE := "res://../research/multiplayer-public-beta/club-pass.txt"
const ROWS := 81

var _main: Main
var _planes: Array[Replica] = []
var _tape: Array[Dictionary] = []
var _start := -1
var _next := 0
var _epoch := 0
var _check := false
var _frames := false
var _report_ok := false
var _peak_in_frame := 0
var _capture := false
var _saved := false
var _start_tick := 0
var _continuous := true


func _initialize() -> void:
	_launch.call_deferred()


func _launch() -> void:
	var count := 1
	for arg in OS.get_cmdline_user_args():
		if arg == "--check":
			_check = true
		elif arg == "--capture":
			_capture = true
			_check = true
		elif arg == "--frames":
			_frames = true
			_check = true
		elif arg in ["--copies=0", "--copies=1", "--copies=7", "--copies=15", "--copies=31"]:
			count = arg.get_slice("=", 1).to_int()
		else:
			printerr("Expected --copies=0|1|7|15|31, --check, --capture or --frames")
			quit(1)
			return
	if _capture and (_frames or DisplayServer.get_name() == "headless"):
		printerr("Capture needs a rendered run separate from frame measurement")
		quit(1)
		return
	if not _load_tape():
		printerr("Cannot read Club pass")
		quit(1)
		return
	_main = Main.new()
	_main.aircraft_id = Catalog.DEFAULT_ID
	_main.landscape_id = Club.ID
	_main.user_args = PackedStringArray(["--quick-flight", "--start=airborne", "--smoke=off", "--autozoom=0"])
	if _frames:
		var path := ProjectSettings.globalize_path("res://../tmp/mp-pass-%d-%d-%d.json" % [
			count, OS.get_process_id(), Time.get_ticks_usec()])
		_main.frametimes_auto_quit = false
		_main.frametimes_route = "mp-club-pass-%d" % count
		_main.frame_time_report_written.connect(func(code: int) -> void: _report_ok = code == OK)
		_main.user_args.append_array(PackedStringArray(["--frametimes=" + path, "--warmup=1", "--t=3"]))
	root.add_child(_main)
	if not _main.startup_complete:
		await _main.startup_finished
	if not _main.startup_error.is_empty() or not _main.session or not _main.session.is_flyable() \
			or _main.session.ground_field_id != Club.RUNWAY_FIELD_ID or not _main.session.weather_is_calm() \
			or not _main.session.rc_track_context().is_empty():
		printerr("Pass needs calm Club field with the RC circuit off. ", _main.startup_error)
		quit(1)
		return
	if _check:
		_main.session.input_enabled = false
	for index in count:
		var plane := Replica.new()
		if not plane.configure(Catalog.DEFAULT_ID, _main.session.aircraft.model.cg_le):
			plane.free()
			quit(1)
			return
		# Space copies in rows. The recorded pass itself remains in field NED.
		plane.position = Vector3(3 * ((index + 5) % 8 - 3), 2 + 3 * floori(index / 8.0), -4)
		_main.add_child(plane)
		_planes.append(plane)
	# Cold shader compilation can outlast the entire pass. Start the tape
	# only once the field has actually been drawn.
	if DisplayServer.get_name() != "headless":
		for frame in 3:
			await RenderingServer.frame_post_draw
	_main.session.resetting.connect(_restart, CONNECT_DEFERRED)
	_restart()


func _load_tape() -> bool:
	var file := FileAccess.open(TAPE, FileAccess.READ)
	if not file or file.get_length() > 32 * 1024:
		return false
	for index in ROWS:
		var fields := file.get_line().split(" ")
		if fields.size() != 13 or fields[0] != str(index * 12):
			return false
		var values := PackedFloat64Array()
		for field in fields:
			if not field.is_valid_float():
				return false
			values.append(field.to_float())
		var surfaces := {}
		for role in 4:
			surfaces[Replica.ROLES[role]] = values[9 + role]
		_tape.append({tick = index * 12, position = values.slice(1, 4), attitude = values.slice(4, 8),
			rpm = values[8], surfaces = surfaces, status = "active"})
	return file.get_position() == file.get_length()


func _restart() -> void:
	if _main.session.last_transition().get("kind") != Flight.TRANSITION_START \
			or not _main.session.sim.fault_reason.is_empty():
		_start = -1
		for plane in _planes:
			plane.hide()
		if _check:
			quit(1)
		return
	_start = Time.get_ticks_usec()
	_start_tick = _main.session.sim.tick
	_epoch += 1
	_next = 0
	_peak_in_frame = 0


func _process(delta: float) -> bool:
	if _start < 0:
		return false
	var now := Time.get_ticks_usec()
	if _frames and (_main.session.sim.paused or not root.has_focus()):
		_continuous = false
	# Replay the fixture's scripted 50 ms schedule, independent of local ticks.
	while _next < ROWS and now >= _start + _next * 50_000:
		var pose := _tape[_next]
		pose.epoch = _epoch
		pose.capture_usec = _start + _next * 50_000
		for plane in _planes:
			var accepted := plane.baseline(pose) if _next == 0 else plane.push(pose)
			if not accepted:
				printerr("Rejected Club pose ", _next)
				quit(1)
				return false
		_next += 1
	var in_frame := 0
	var camera := root.get_camera_3d()
	for plane in _planes:
		plane.present(now, delta)
		if _check and camera and plane.visible and camera.is_position_in_frustum(plane.view.root.global_position):
			in_frame += 1
	_peak_in_frame = maxi(_peak_in_frame, in_frame)
	if _capture and not _saved and now - _start >= 2_000_000:
		var path := ProjectSettings.globalize_path("res://../tmp/mp-club-%d-%d.png" % [
			_planes.size(), OS.get_process_id()])
		var image := root.get_texture().get_image()
		if image == null or image.is_empty() or image.save_png(path) != OK:
			printerr("Could not capture Club pass")
			quit(1)
			return false
		_saved = true
		print("MP-PUB capture ", path, " pixels=", image.get_size(),
			" renderer=", RenderingServer.get_current_rendering_method(),
			" device=", RenderingServer.get_video_adapter_name())
	if now - _start >= 5_000_000:
		_start = -1
		if _check:
			var valid: bool = _next == ROWS and _main.session.sim.tick > 0 and _main.session.sim.fault_reason.is_empty() \
				and _peak_in_frame == _planes.size() and (not _frames or (
					_report_ok and _continuous and _main.session.sim.tick > _start_tick))
			for plane in _planes:
				valid = valid and plane.stale and not plane.visible
			print("MP-PUB Club pass copies=", _planes.size(), " samples=", _next,
				" peak_in_frustum=", _peak_in_frame, " local_ticks=", _main.session.sim.tick,
				" tick_delta=", _main.session.sim.tick - _start_tick, " paused=", _main.session.sim.paused,
				" backend=", _main.session.stage_backend_status().identity.backend, " ok=", valid)
			quit(0 if valid else 1)
	return false
