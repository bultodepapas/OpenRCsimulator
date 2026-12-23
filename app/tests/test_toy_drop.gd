## TPD-10. The toys follow a stock native flight over the default Club, circuit included, without changing a byte of it.
## Run: godot --headless --path app --script res://tests/test_toy_drop.gd
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Drop := preload("res://accessories/parachute/toy_drop.gd")
const Law := preload("res://accessories/parachute/toy_parachute.gd")
const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const Landscapes := preload("res://landscapes/catalog.gd")
const ToyLog := preload("res://accessories/parachute/toy_log.gd")
const Log := preload("res://sim/flight_log.gd")
const Reader := preload("res://tools/flight_log_cli.gd")
const RB := preload("res://physics/rigid_body.gd")

const STIK := "jensen-das-ugly-stik-60"
const FLEET := [STIK, "p51d-mustang-120", "sebart-avanti-s-a200-p100rx"]

var _checks := 0
var _failures := 0
var _field: Dictionary
var _lake: Dictionary
var _track: Dictionary
var _world: Dictionary
var _seen: Array[Dictionary] = []


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	_track = Track.load_default().track
	_world = CollisionSetup.build(_field, _track).world
	# --part=<airplane id>|state|log|fields|companions runs one part, so that a host can run them side by side.
	var part := ""
	for argument: String in OS.get_cmdline_user_args():
		part = argument.trim_prefix("--part=") if argument.begins_with("--part=") else part
	for id: String in FLEET:
		if part in ["", id]:
			_untouched(id)
	if part in ["", "state"]:
		_restart_weather_and_restore()
		_ground_crash_and_fault()
	if part in ["", "log"]:
		_log_and_replay()
	if part in ["", "fields"]:
		_other_fields()
	if part in ["", "companions"]:
		_with_companions()
	print("Toy drop: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _session(id: String, weather: Dictionary = {}, start := Flight.START_AIRBORNE) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.experimental_native_macos = true
	s.setup_stage_backend("native" if NativeStage.library_status(true).ok else "gdscript_reference")
	s.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
	var ready: bool = s.set_field(_field) and s.set_lake_context(_lake) and s.set_collision_world(_world) and s.set_rc_track(_track)
	if not weather.is_empty():
		ready = s.setup_weather(weather) and ready
	s.start_choice = start
	s.reset()
	_check("%s starts" % id, ready and s.is_flyable() and not s.sim.paused, s.pause_reason)
	s.read_raw = func() -> Dictionary:
		return {roll = 0.05 if s.sim.tick % 120 < 60 else -0.05, pitch = 0.02, yaw = 0.0, throttle = 0.1 if start == Flight.START_AIRBORNE else -1.0}
	return s


func _load(count := 4, batch := true) -> Dictionary:
	return {count = count, batch = batch}


func _drop(session: Node, load_config: Dictionary) -> RefCounted:
	var drop := Drop.new()
	_seen.clear()
	drop.happened.connect(func(kind: String, detail: Dictionary) -> void: _seen.append(detail.merged({kind = kind})))
	var reason := drop.install(session, load_config)
	_check("pod fitted", reason.is_empty(), reason)
	return drop


func _step(s: Node) -> void:
	s._physics_process(1.0 / 240.0)
	if not s.sim.paused:
		s.sim._physics_process(1.0 / 240.0)


func _ticks_of(kind: String) -> Array:
	return _seen.filter(func(e: Dictionary) -> bool: return e.kind == kind).map(func(e: Dictionary) -> int: return e.tick)


## Byte-identical physics with and without toys through a full drop; the airplane stays on its own backend.
func _untouched(id: String) -> void:
	var plain := _session(id)
	var equipped := _session(id)
	var drop := _drop(equipped, _load())
	var backend: String = plain.stage_backend_identity().get("backend", "")
	for tick in 480:
		_step(plain)
		_step(equipped)
		if equipped.sim.tick == 100:
			drop.request() # accepted before the next step: tick 100
		if tick % 80 == 79:
			_check("%s physics is untouched at %d" % [id, tick], var_to_bytes(plain.sim.checkpoint()) == var_to_bytes(equipped.sim.checkpoint()))
	_check("%s release trace" % id, _ticks_of("press") == [100] and _ticks_of("release") == [148, 208, 268, 328], _seen)
	if NativeStage.library_status(true).ok:
		_check("%s flies on the native stage" % id, backend == "native", plain.stage_backend_identity())
	_check("%s keeps its backend" % id, equipped.stage_backend_identity().get("backend", "") == backend and equipped.crash.is_empty(), backend)
	_check("%s flew without a toy fault" % id, drop.fault.is_empty() and drop.remaining() == 0, drop.fault)
	print("%s: airplane %s, toys %s" % [id, backend, drop.backend])
	plain.free()
	equipped.free()


func _restart_weather_and_restore() -> void:
	var gusty: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/gusty_crosswind_final_v1.json"))
	var s := _session(STIK)
	var drop := _drop(s, _load(3, false))
	_check("weather can change before the flight", s.setup_weather(gusty), s.weather_error)
	s.reset()
	for tick in 300:
		_step(s)
		if s.sim.tick == 20:
			drop.request()
	_check("and toys still drop", drop.fault.is_empty() and drop.remaining() == 2, [drop.fault, _seen])
	var saved: Dictionary = s.checkpoint()
	var toys: PackedByteArray = drop.snapshot()
	for tick in 200:
		_step(s)
	var end: PackedByteArray = drop.snapshot()
	_check("session restores", s.restore_checkpoint(saved))
	_check("toys restore with it", drop.restore(toys) and drop.snapshot() == toys)
	s.sim.set_paused(false)
	for tick in 200:
		_step(s)
	_check("and end in the same bytes", drop.snapshot() == end, [drop.fault, s.sim.tick])
	_check("a damaged copy is refused with a full pod", not drop.restore(toys.slice(8)) and drop.remaining() == 3 and drop.fault.is_empty())
	_check("session restores again without toys", s.restore_checkpoint(saved))
	s.sim.set_paused(false)
	_step(s)
	_check("a restore without toys starts with a full pod", drop.remaining() == 3 and drop.fault.is_empty(), drop.fault)
	drop.request()
	_step(s)
	s.sim.set_paused(true)
	s.sim.set_paused(false)
	for tick in 60:
		_step(s)
	_check("a pause continues the batch", drop.remaining() == 2, [drop.remaining(), drop.busy()])
	s.reset()
	_check("a restart refills the pod", drop.remaining() == 3 and drop.current_tick() == 0 and not drop.busy())
	s.free()


func _ground_crash_and_fault() -> void:
	var s := _session(STIK, {}, Flight.START_RUNWAY)
	var drop := _drop(s, _load())
	drop.request()
	for tick in 4:
		_step(s)
	_check("nothing leaves on the ground", _ticks_of("denied").size() == 1 and drop.remaining() == 4 and drop.denied(), _seen)
	s.free()
	# Dive into the field with the hatch opening: the toys that are out stay out, none leaves at or after the crash.
	s = _session(STIK)
	var diving: PackedFloat64Array = s.sim.state.duplicate()
	diving[RB.POS + 2] = -12.0
	var level := diving.duplicate()
	drop = _drop(s, _load())
	_check("placed low", s.sim.reset(level))
	s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = -1.0, yaw = 0.0, throttle = 1.0}
	drop.request()
	for tick in 1200:
		if not s.crash.is_empty():
			break
		_step(s)
	var last: int = s.sim.tick
	var out := _ticks_of("release")
	_check("it crashed after a drop", not s.crash.is_empty() and out.size() > 0 and out.max() < last, [out, last])
	var kept: PackedByteArray = drop.snapshot()
	var high: PackedFloat64Array = drop.poses()
	var later: PackedFloat64Array = drop.poses(0.1)
	for i in 20:
		later = drop.poses(0.1 * i)
	_check("the display copy keeps falling", later[0] > high[0] and drop.snapshot() == kept and drop.poses(0.0)[0] == high[0], [high[0], later[0]])
	s.free()
	s = _session(STIK)
	drop = _drop(s, _load())
	for tick in 10:
		_step(s)
	drop._law.advance(11, PackedFloat64Array()) # a law that lost count
	_step(s)
	_step(s)
	_check("a toy fault leaves the flight running", not drop.fault.is_empty() and s.sim.fault_reason.is_empty() and s.sim.tick == 12, [drop.fault, s.sim.tick])
	s.free()


## TPD-15. A log started in mid-air, with toys already out, repeats the toys to the bit.
func _log_and_replay() -> void:
	var gusty: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/gusty_crosswind_final_v1.json"))
	var s := _session(STIK, gusty)
	var drop := _drop(s, _load(4, true))
	var log := Log.new(s)
	var recorder := ToyLog.Recorder.new(log, drop, s)
	for tick in 1100:
		if s.sim.tick == 20:
			drop.request()
		elif s.sim.tick == 150:
			var path := "user://toy-log-%d.orfl" % Time.get_ticks_usec()
			_check("recording starts in mid-air", log.start(path) == OK and drop.remaining() < 4, log.failure)
		_step(s)
	_check("nothing went wrong while recording", s.crash.is_empty() and drop.fault.is_empty(), [s.crash, drop.fault])
	_check("recording ends", log.stop() == OK, log.failure)
	var last: PackedByteArray = drop.snapshot()
	var checked: Dictionary = Reader.inspect(log.path)
	_check("the log is valid", checked.ok, checked.get("error"))
	checked.path = log.path
	if checked.ok:
		var kinds: Array = checked.events.map(func(e: Dictionary) -> String: return e.kind)
		_check("it holds the toys' start, releases and digests", kinds.count("toy_config") == 1 and kinds.count("toy_release") == 2 \
			and kinds.count("toy_digest") >= 3 and not "toy_press" in kinds, kinds)
		var good := _replay(checked, checked.events)
		_check("replay repeats the airplane and the toys", good.error.is_empty() and good.toys.error.is_empty() \
			and good.toys.compared >= 5 and good.bytes == last, [good.error, good.toys.report()])
		var changed: Array = checked.events.duplicate(true)
		for event: Dictionary in changed:
			if event.kind == "toy_release":
				var detail: Dictionary = Marshalls.base64_to_variant(event.detail)
				detail.outlet[0] += 0.001
				event.detail = Marshalls.variant_to_base64(detail)
				break
		var moved := _replay(checked, changed)
		_check("a toy difference is reported apart from the airplane", moved.error.is_empty() and moved.toys.error.contains("differ"), moved.toys.error)
		var torn: RefCounted = ToyLog.Replay.new([{tick = 1, kind = "toy_config", detail = "not a record"}], 0)
		_check("a damaged event is refused", not torn.error.is_empty())
		_check("a log without toys loads nothing", not ToyLog.Replay.new([{tick = 1, kind = "marker", detail = ""}], 0).present())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(log.path))
	recorder = null
	s.free()


func _replay(checked: Dictionary, events: Array) -> Dictionary:
	var toys: RefCounted = ToyLog.Replay.new(events, 0)
	var prepared: Dictionary = Reader.prepare_replay(checked.header, "", OS.get_name() == "macOS")
	if not prepared.ok:
		return {error = prepared.error, toys = toys, bytes = PackedByteArray()}
	var flight: Node = prepared.flight
	var observer: RefCounted = Log.new(flight)
	var error := ""
	var file := FileAccess.open(checked.path, FileAccess.READ)
	file.seek(8)
	Log.read_packet(file)
	var first := true
	while error.is_empty() and file.get_position() < file.get_length():
		var packet: Dictionary = Log.read_packet(file)
		if packet.value.kind == "footer":
			break
		for row: Dictionary in packet.value.rows:
			if not first:
				if row.has("flap_mix_owner"):
					flight.call("restore_input_mix_owner", row.flap_mix_owner)
				for key: String in row.intervention:
					flight.sim.set(key, row.intervention[key].duplicate())
				flight.sim.inputs = row.inputs.duplicate()
				flight.sim.step()
			first = false
			if flight.sim.tick != row.tick or flight.sim.state.to_byte_array() != row.state.to_byte_array():
				error = "airplane differs at %d" % row.tick
				break
			toys.at(flight, row.tick)
	var bytes: PackedByteArray = toys._drop.snapshot() if toys._drop != null else PackedByteArray()
	flight.free()
	return {error = error, toys = toys, bytes = bytes}


## TPD-17f. The same drop over the other fields, flown until every toy has come to rest.
func _other_fields() -> void:
	for id: String in ["green_paradise", "kyoto_pontocho", "phoenix"]:
		# An imported Phoenix field is a photograph over a ground: it has no trees or roofs to land on.
		var picture := id == "phoenix"
		var loaded: Dictionary = FieldLoader.load_from("res://landscapes/phoenix/airfield-field.json" if picture else Landscapes.entry(id).field_path)
		var world: Dictionary = {ok = true, world = {}} if picture else Landscapes.collision_world(id, loaded.field)
		_check("%s loads" % id, loaded.ok and world.ok, [loaded.get("errors"), world.get("errors")])
		if not loaded.ok or not world.ok:
			continue
		var s: Node = Flight.new()
		s.crash_auto_restart = false
		s.soft_hull_contacts = true
		s.experimental_native_macos = true
		s.setup_stage_backend("native" if NativeStage.library_status(true).ok else "gdscript_reference")
		s.setup(Catalog.data_for(STIK, Catalog.default_battery_mode(STIK)), STIK)
		_check("%s accepts the flight" % id, s.set_field(loaded.field) and s.set_lake_context(_lake_of(id)) and (picture or s.set_collision_world(world.world)))
		s.start_choice = Flight.START_AIRBORNE
		s.reset()
		var drop := _drop(s, _load(4, true))
		s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.1, yaw = 0.0, throttle = 0.2}
		drop.request()
		for tick in 9600: # the lightest load needs about half a minute from this height
			if not s.crash.is_empty() or (tick % 240 == 239 and _all_down(drop.poses())):
				break
			_step(s)
		var rows: PackedFloat64Array = drop.poses()
		if not s.crash.is_empty(): # the display copy finishes the fall
			for i in 400:
				rows = drop.poses(0.1 * i)
		var ends := []
		for slot in 4:
			var at := Law.POSE_HEAD + Law.POSE_STRIDE * slot
			var where := rows.slice(at + 14, at + 17)
			var top: float = s.environment.ground(where[0], where[1])[0]
			ends.append([int(rows[at]), int(rows[at + 3]), -where[2] - top])
			_check("%s toy %d came to rest above the ground" % [id, slot + 1], int(rows[at]) >= Law.State.GROUND and -where[2] - top > -1.5, ends[-1])
		_check("%s without a toy fault" % id, drop.fault.is_empty(), drop.fault)
		print("%s: %s" % [id, ends])
		s.free()


## TPD-17g. Toys fall while two companions fly: neither the player nor the companions change by a bit.
func _with_companions() -> void:
	var Manager: GDScript = load("res://ai/companions/manager.gd") # loaded here only: the other parts do not need it
	load("res://ai/companions/profile_loader.gd").accept_current_solver_for_tests() # its pin has a test of its own
	var wanted: Dictionary = load("res://ai/companions/config.gd").defaults().merged({enabled = true, count = 2, seed = 101}, true)
	var flights := []
	for with_toys: bool in [false, true]:
		var s := _session(STIK)
		s.set_physics_process(false)
		s.sim.set_physics_process(false)
		root.add_child(s)
		s.set_physics_process(false)
		s.sim.set_physics_process(false)
		var manager: Node = Manager.new()
		var admitted: Dictionary = manager.configure(s, _field, "club_field", wanted, false, false)
		_check("two companions join", admitted.ok, admitted.errors)
		if not admitted.ok:
			manager.free()
			s.free()
			return
		flights.append({session = s, manager = manager, drop = _drop(s, _load()) if with_toys else null})
	for tick in 480:
		for flight: Dictionary in flights:
			_step(flight.session)
			if flight.drop != null and flight.session.sim.tick == 60:
				flight.drop.request()
	var bytes := flights.map(func(f: Dictionary) -> Array:
		return [var_to_bytes(f.session.sim.checkpoint())] + f.manager.agents.map(func(a: Node) -> PackedByteArray: return var_to_bytes(a.session.sim.checkpoint())))
	_check("companions really flew", flights[1].manager.accepted_ticks == 480, flights[1].manager.status())
	_check("four toys left with companions around", flights[1].drop.remaining() == 0 and flights[1].drop.fault.is_empty(), flights[1].drop.fault)
	_check("the player is untouched", bytes[0][0] == bytes[1][0])
	_check("the companions are untouched", bytes[0].slice(1) == bytes[1].slice(1) and bytes[0].size() == 3)
	for flight: Dictionary in flights:
		flight.manager.remove_now()
		flight.manager.free()
		flight.session.free()


func _all_down(rows: PackedFloat64Array) -> bool:
	for slot in 4:
		if int(rows[Law.POSE_HEAD + Law.POSE_STRIDE * slot]) < Law.State.GROUND:
			return false
	return true


func _lake_of(id: String) -> Dictionary:
	return LakeLoader.load_from(load("res://landscapes/kyoto_pontocho/river.gd").LAKE_PATH).lake if id == "kyoto_pontocho" else {}
