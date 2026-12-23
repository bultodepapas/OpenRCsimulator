## TPD-18. Realism: the pod and the toys still aboard weigh, resist and pull on the airplane. Off, nothing changes.
## Run: godot --headless --path app --script res://tests/test_toy_realism.gd [-- --require-native] [--part=<name>]
extends "res://tests/test_toy_drop.gd"

const Visual := preload("res://app_state/visual_checkpoint.gd")
const M := preload("res://physics/math3d.gd")
## One airplane per power family of the native stage.
const FAMILIES := {glow = "stik-glow-61fx-2t", gasoline = "p51d-mustang-120", electric = "turbo-lumber-evolution",
	turbine = "sebart-avanti-s-a200-p100rx"}


func _run() -> void:
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	_track = Track.load_default().track
	_world = CollisionSetup.build(_field, _track).world
	var part := ""
	var need_native := OS.get_environment("OPENRC_REQUIRE_NATIVE") == "1"
	for argument: String in OS.get_cmdline_user_args():
		part = argument.trim_prefix("--part=") if argument.begins_with("--part=") else part
		need_native = need_native or argument == "--require-native"
	if part in ["", "input"]:
		_off_costs_nothing()
		_the_input()
	for family: String in FAMILIES:
		if part in ["", family]:
			_native_matches(family, need_native)
	if part in ["", "mass"]:
		_like_a_heavier_airplane()
		_lighter_after_each_release()
	if part in ["", "start"]:
		_no_jolt()
	if part in ["", "state"]:
		_restore_mid_drop()
		_recording_mid_flight()
	print("Toy realism: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _load(count := 4, batch := true) -> Dictionary:
	return {count = count, batch = batch, realism = true}


## `_session` with a chosen backend, an optional airplane of one's own and the load in its start.
func _flight(id: String, backend: String, start := Flight.START_AIRBORNE, load_config := {}, data := {}) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.experimental_native_macos = true
	s.setup_stage_backend(backend if NativeStage.library_status(true).ok else "gdscript_reference")
	s.setup("synthetic://heavier" if not data.is_empty() else Catalog.data_for(id, Catalog.default_battery_mode(id)), id, data)
	var ready: bool = s.set_field(_field) and s.set_lake_context(_lake) and s.set_collision_world(_world) and s.set_rc_track(_track)
	s.start_choice = start
	if not load_config.is_empty():
		var reason := Drop.prepare_start(s, load_config)
		_check("the start takes the load", reason.is_empty(), reason)
	s.reset()
	_check("%s starts" % id, ready and s.is_flyable() and not s.sim.paused, s.pause_reason)
	s.read_raw = func() -> Dictionary:
		return {roll = 0.05 if s.sim.tick % 120 < 60 else -0.05, pitch = 0.02, yaw = 0.0, throttle = 0.1 if start == Flight.START_AIRBORNE else -1.0}
	return s


func _off_costs_nothing() -> void:
	var plain := _session(STIK)
	var asked := _session(STIK)
	var none := PackedFloat64Array()
	_check("clearing an unset load is accepted", asked.set_carried_load(none, none) and asked.set_start_load(0.0))
	asked.reset()
	var drop := _drop(asked, {count = 4, batch = true, realism = false})
	for tick in 400:
		if tick == 60:
			drop.request()
		_step(plain)
		_step(asked)
	_check("Realism off changes no byte", var_to_bytes(plain.sim.checkpoint()) == var_to_bytes(asked.sim.checkpoint())
		and var_to_bytes(plain.checkpoint()) == var_to_bytes(asked.checkpoint()) and drop.remaining() == 0)
	_check("nor the checkpoint's shape", not asked.checkpoint().has("carried_load"))
	plain.free()
	asked.free()


func _the_input() -> void:
	var s := _session(STIK)
	var force := PackedFloat64Array([1.0, 2.0, 3.0])
	var arm := PackedFloat64Array([-0.1, 0.0, 0.2])
	var none := PackedFloat64Array()
	var before := var_to_bytes(s.checkpoint())
	for bad: Array in [[force, none], [none, arm], [PackedFloat64Array([1.0, 2.0]), arm], [PackedFloat64Array([NAN, 0.0, 0.0]), arm],
			[force, PackedFloat64Array([INF, 0.0, 0.0])], [PackedFloat64Array([1, 2, 3, 4]), PackedFloat64Array([1, 2])]]:
		_check("a malformed load is refused", not s.set_carried_load(bad[0], bad[1]), bad)
	_check("and changes nothing", var_to_bytes(s.checkpoint()) == before)
	_check("negative and unplaced masses are refused", not s.set_start_load(-1.0, arm) and not s.set_start_load(0.2) and not s.set_start_load(NAN, arm))
	_check("a load is held", s.set_carried_load(force, arm))
	var loads: PackedFloat64Array = s._carried_body_loads(s.sim.state)
	var body := M.q_rotate(M.q_conj(s.sim.state.slice(RB.ATT, RB.ATT + 4)), force)
	_check("force in the body and its moment", loads.slice(0, 3) == body and loads.slice(3) == M.cross(arm, body), loads)
	_step(s)
	_check("and held after the tick", s._carried_load.slice(0, 3) == force)
	var saved: Dictionary = s.checkpoint()
	_check("its checkpoint names it", str(saved).contains("checkpoint v17") and saved.has("carried_load"), saved.format)
	_check("which the visual checkpoint reads", Visual._physics_tick(saved).get("ok", false), Visual._physics_tick(saved))
	for edit: Array in [["carried_load", PackedFloat64Array([1.0])], ["carried_load", none], ["carried_load", PackedFloat64Array([NAN, 0, 0, 0, 0, 0])], ["carried_physics_format", Flight.CARRIED_CHECKPOINT_FORMAT]]:
		var changed := saved.duplicate(true)
		changed[edit[0]] = edit[1]
		_check("a changed carried checkpoint is refused", not s.restore_checkpoint(changed) and not Visual._physics_tick(changed).get("ok", false), edit)
	_check("a reset clears it", s.reset() == null and s._carried_load.is_empty() and not s.checkpoint().has("carried_load"))
	_check("the load restores", s.restore_checkpoint(saved) and s._carried_load.slice(0, 3) == force)
	s.free()


## Whole flights with a full batch, native stage and native toys against both references, to the bit.
func _native_matches(family: String, need_native: bool) -> void:
	if not NativeStage.library_status(true).ok:
		print("TPD_SKIP no native library for %s" % family)
		_check("native library present", not need_native, NativeStage.library_status(true))
		return
	var native := _flight(FAMILIES[family], "native", Flight.START_AIRBORNE, _load())
	var slow := _flight(FAMILIES[family], "gdscript_reference", Flight.START_AIRBORNE, _load())
	var fast_drop := _drop(native, _load())
	var slow_drop := Drop.new()
	_check("reference toys fitted", slow_drop.install(slow, _load(), 1.0, true).is_empty())
	_check("%s starts alike" % family, native.sim.state == slow.sim.state)
	var same := true
	for tick in 500:
		if native.sim.tick == 60:
			fast_drop.request()
			slow_drop.request()
		_step(native)
		_step(slow)
		same = same and native.sim.state.to_byte_array() == slow.sim.state.to_byte_array() \
			and native.sim.aux.to_byte_array() == slow.sim.aux.to_byte_array() and native._carried_load == slow._carried_load \
			and fast_drop.snapshot() == slow_drop.snapshot()
		if not same:
			break
	_check("%s native and reference agree" % family, same and native.sim.tick == slow.sim.tick and native.sim.tick > 300, [native.sim.tick, slow.sim.tick])
	_check("%s flew the native stage with every toy out" % family, native.stage_backend_identity().get("backend") == "native"
		and slow.stage_backend_identity().get("backend") != "native" and fast_drop.remaining() == 0 and fast_drop.fault.is_empty()
		and native.crash.is_empty(), [native.stage_backend_identity(), slow.stage_backend_identity(), native.stage_backend_error, fast_drop.fault, fast_drop.remaining(), native.crash])
	print("%s: airplane %s, toys %s, %d ticks" % [family, native.stage_backend_identity().get("backend"), fast_drop.backend, native.sim.tick])
	native.free()
	slow.free()


## The same airplane with `extra` kilograms in its body, against one that carries them as a held load at its centre.
func _like_a_heavier_airplane() -> void:
	var extra := Law.POD_MASS_KG + 4.0 * Law.MASS_KG
	for start: String in [Flight.START_AIRBORNE, Flight.START_RUNWAY]:
		var pair: Array[Node] = [_session(STIK, {}, start), _session(STIK, {}, start)]
		var heavy: Dictionary = pair[0].aircraft.duplicate(true)
		heavy.model.mass_kg += extra
		pair[0].free()
		pair[0] = _flight(STIK, "native", start, {}, heavy)
		_check("a mass for the start", pair[1].set_start_load(extra, PackedFloat64Array([0.0, 0.0, 0.0])))
		pair[1].reset()
		_check("%s starts in the heavier airplane's equilibrium" % start, range(13).all(func(i: int) -> bool: return absf(pair[0].sim.state[i] - pair[1].sim.state[i]) < 5.0e-5), [pair[0].sim.state, pair[1].sim.state])
		var law := Law.new()
		var none := PackedFloat64Array()
		var reason := law.configure({start_tick = 0, diameters = PackedFloat64Array([0.55, 0.55, 0.55, 0.55]), release_all = false, carried = true,
			pod_scale = 0.5, surfaces = none, lake = {}, track = {}, solids = none}, pair[1].environment.weather)
		_check("carried law", reason.is_empty(), reason)
		pair[1].sim.before_step.connect(func(tick: int) -> void:
			var s: PackedFloat64Array = pair[1].sim.state
			var seat := s.slice(0, 3)
			seat.append_array(M.q_rotate(s.slice(6, 10), s.slice(3, 6)))
			var force: PackedFloat64Array = law.carried_load(tick, seat, none)
			var push := 0.5 * 1.225 * Law.POD_CDA * 0.25 * M.norm(seat.slice(3)) # without the pod's drag: only the mass is compared
			for axis in 3:
				force[axis] += push * seat[3 + axis]
			pair[1].set_carried_load(force, PackedFloat64Array([0.0, 0.0, 0.0]))
			law.advance(tick + 1, none))
		var from: PackedFloat64Array = pair[0].sim.state.duplicate()
		if start == Flight.START_RUNWAY:
			from[RB.POS + 2] -= 0.05 # a bump: dropped on its wheels
		var peaks := [0.0, 0.0]
		var ends := []
		for k in 2:
			var s := pair[k]
			_check("same start", s.sim.reset(from))
			s.read_raw = func() -> Dictionary: # pull gently, then let go
				return {roll = 0.0, pitch = 0.25 if start == Flight.START_AIRBORNE and s.sim.tick in range(60, 180) else 0.0, yaw = 0.0,
					throttle = 0.2 if start == Flight.START_AIRBORNE else -1.0}
			var last := _down_speed(s)
			for tick in 360:
				_step(s)
				var now := _down_speed(s)
				peaks[k] = maxf(peaks[k], absf(now - last) * 240.0 if start == Flight.START_AIRBORNE else now)
				last = now
			ends.append(s.sim.state)
		var moved: float = maxf(absf(ends[0][2] - from[2]), 0.05)
		print("%s: peak %.4f / %.4f, height %.4f / %.4f, speed %.3f / %.3f" % [start, peaks[0], peaks[1], ends[0][2], ends[1][2], ends[0][3], ends[1][3]])
		_check("%s peak like the heavier airplane" % start, absf(peaks[1] / peaks[0] - 1.0) < 0.02, peaks)
		_check("%s end like the heavier airplane" % start, absf(ends[1][2] - ends[0][2]) < 0.02 * moved and absf(ends[1][3] - ends[0][3]) < 0.02 * maxf(absf(ends[0][3]), 1.0), [ends[0].slice(0, 6), ends[1].slice(0, 6)])
		for s: Node in pair:
			s.free()


static func _down_speed(s: Node) -> float:
	return M.q_rotate(s.sim.state.slice(6, 10), s.sim.state.slice(3, 6))[2]


func _lighter_after_each_release() -> void:
	var s := _flight(STIK, "native", Flight.START_AIRBORNE, _load(4, false))
	var drop := _drop(s, _load(4, false))
	var light := _flight(STIK, "native", Flight.START_AIRBORNE, _load(4, false))
	var kept := _drop(light, _load(4, false))
	var weights := [drop._law.carried_mass()]
	for shot in 4:
		drop.request()
		for tick in 110:
			_step(s)
			_step(light)
			if shot == 0 and tick == 52: # 5 ticks after the first toy left
				var rise: float = (_down_speed(light) - _down_speed(s)) * 48.0
				_check("the airplane rises when a toy leaves", rise > 0.05 and rise < 0.3, rise)
		weights.append(drop._law.carried_mass())
	_check("one toy less each time", range(5).all(func(i: int) -> bool: return absf(weights[i] - 0.06 - 0.05 * (4 - i)) < 1.0e-12), weights)
	_check("and only when asked", drop.remaining() == 0 and kept.remaining() == 4)
	drop.uninstall()
	drop.uninstall()
	_check("removing the pod clears the load", s._carried_load.is_empty() and s._start_load.is_empty())
	s.free()
	light.free()


## The first second: as still as without the pod on the wheels. In the air only its drag, which the start leaves out, shows.
func _no_jolt() -> void:
	for id: String in [STIK, FAMILIES.gasoline, FAMILIES.electric, FAMILIES.turbine]:
		for start: String in [Flight.START_RUNWAY, Flight.START_AIRBORNE]:
			var move := []
			for equipped: bool in [false, true]:
				var s := _flight(id, "native", start, _load() if equipped else {})
				var drop: RefCounted = _drop(s, _load()) if equipped else null
				s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = -1.0 if start == Flight.START_RUNWAY else 0.0}
				var trimmed: Variant = s.start.get("inputs", null)
				if start == Flight.START_AIRBORNE and trimmed is Dictionary:
					s.read_raw = func() -> Dictionary: return trimmed
				var from: PackedFloat64Array = s.sim.state.duplicate()
				var last := _down_speed(s)
				var shake := 0.0
				var turn := 0.0
				for tick in 240:
					_step(s)
					var now := _down_speed(s)
					shake = maxf(shake, absf(now - last) * 240.0)
					turn = maxf(turn, absf(s.sim.state[11]))
					last = now
				move.append([absf(s.sim.state[2] - from[2]), shake, turn])
				_check("%s flies on" % id, s.crash.is_empty() and s.sim.tick == 240 and (drop == null or drop.fault.is_empty()), s.crash)
				s.free()
			print("%s %s: height m, vertical m/s2, pitch rad/s %s with %s" % [id, start, move[0], move[1]])
			_check("%s %s starts without a jolt" % [id, start], move[1][0] < move[0][0] + 0.1 and move[1][1] < move[0][1] + 0.3
				and move[1][2] < move[0][2] + 0.03, move)


func _restore_mid_drop() -> void:
	var s := _flight(STIK, "native", Flight.START_AIRBORNE, _load())
	var drop := _drop(s, _load())
	drop.request()
	for tick in 170:
		_step(s)
	var saved: Dictionary = s.checkpoint()
	var toys: PackedByteArray = drop.snapshot()
	_check("saved with toys aboard and out", drop.remaining() == 1 and saved.has("carried_load"))
	var ends := []
	for again in 2: # both after a restore, because the throttle stick eases in when a flight resumes
		for tick in 50:
			_step(s)
		_check("restores", s.restore_checkpoint(saved) and drop.restore(toys) and drop.snapshot() == toys)
		s.sim.set_paused(false)
		for tick in 200:
			_step(s)
		ends.append([var_to_bytes(s.checkpoint()), drop.snapshot()])
	_check("the same bytes after a restore", ends[0] == ends[1] and drop.remaining() == 0 and drop.fault.is_empty(), drop.fault)
	s.free()


## A log begun with toys already out repeats the airplane that the rest still pull on.
func _recording_mid_flight() -> void:
	var gusty: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/gusty_crosswind_final_v1.json"))
	var s := _session(STIK, gusty)
	var drop := _drop(s, _load())
	var log := Log.new(s)
	var recorder := ToyLog.Recorder.new(log, drop, s)
	for tick in 700:
		if s.sim.tick == 20:
			drop.request()
		elif s.sim.tick == 150:
			_check("recording starts with toys out", log.start("user://toy-realism-%d.orfl" % Time.get_ticks_usec()) == OK and drop.remaining() in [2, 3], log.failure)
		_step(s)
	_check("recording ends", log.stop() == OK and s.crash.is_empty() and drop.fault.is_empty(), [log.failure, s.crash, drop.fault])
	var checked: Dictionary = Reader.inspect(log.path)
	_check("the log is valid", checked.ok, checked.get("error"))
	checked.path = log.path
	if checked.ok:
		var good := _replay(checked, checked.events)
		_check("replay repeats the airplane and the toys", good.error.is_empty() and good.toys.error.is_empty() and good.toys.needed()
			and good.bytes == drop.snapshot(), [good.error, good.toys.report()])
		var bare := _replay(checked, [])
		_check("without the toys the airplane differs", not bare.error.is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(log.path))
	recorder = null
	s.free()
