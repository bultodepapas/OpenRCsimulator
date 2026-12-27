## MP-PUB-01a/b. Compare complete fixed-wing logs and exact replays while
## consuming detached samples on a deterministic 20 Hz presentation clock.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Log := preload("res://sim/flight_log.gd")
const Reader := preload("res://tools/flight_log_cli.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Club := preload("res://landscapes/club_field/landscape.gd")
const Fields := preload("res://data/field_loader.gd")
const Lake := preload("res://data/lake_loader.gd")
const Frames := preload("res://render/frames.gd")
const Observer := preload("res://networking/flight_observer.gd")
const Replica := preload("res://render/multiplayer/replica.gd")

var output := ""
var clock_usec := 0
var failed := 0
var checks := 0
var ticks := 240
var crowd := false
var field: Dictionary
var obstacles: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, ok: bool) -> bool:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", label)
	return ok


func _run() -> void:
	output = ProjectSettings.globalize_path("res://../tmp/mp-flight-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	field = Fields.load_from(Club.FIELD_PATH).field
	obstacles = Club.collision_world(field).world
	var backends := ["gdscript_reference"]
	var native := NativeStage.library_status()
	if native.ok:
		backends.append("native")
	else:
		print("MP-PUB native unavailable ", native.reason)
	var ids := [Catalog.DEFAULT_ID, "extra-300-electric"]
	crowd = "--crowd" in OS.get_cmdline_user_args()
	if "--club-pass" in OS.get_cmdline_user_args():
		ticks = 960
		backends = ["gdscript_reference"]
		ids = [Catalog.DEFAULT_ID]
	for backend: String in backends:
		for id: String in ids:
			var off := _record(id, backend, "off")
			for mode: String in (["crowd"] if crowd else ["idle", "replica"]):
				var seen := _record(id, backend, mode)
				check("identical accepted rows " + mode, not off.is_empty() and off == seen)
			print("MP-PUB ", id, " ", backend, " rows=", ticks + 1, " sha256=", off)
	print("MP-PUB replay: %d checks, %d failed, %s" % [checks, failed, output])
	quit(1 if failed else 0)


func _record(id: String, backend: String, mode: String) -> String:
	var flight := Flight.new()
	flight.input_enabled = false
	flight.setup_stage_backend(backend)
	flight.setup(Catalog.entry(id).data, id)
	flight.hold("loading")
	check("Club contacts", flight.set_field(field) and flight.set_lake_context(Lake.load_from().lake)
		and flight.set_collision_world(obstacles))
	flight.reset()
	var status := flight.stage_backend_status()
	if not check("actual backend " + str(status), flight.is_flyable() and status.identity.backend == backend):
		flight.free()
		return ""
	var stem := output.path_join(id + "-" + backend + "-" + mode)
	var observer: Observer
	var replica: Replica
	var others: Array[Replica] = []
	clock_usec = 0
	if mode != "off":
		observer = Observer.new(func() -> int: return clock_usec)
		check("held observation", observer.attach(flight) and observer.take().get("status") == "held")
	if mode in ["replica", "crowd"]:
		replica = Replica.new()
		check("model", replica.configure(id, flight.aircraft.model.cg_le))
		root.add_child(replica)
		if crowd:
			for i in 6:
				others.append(_add_remote(flight, i))
	flight.release("loading")
	flight.resume()
	var writer := Log.new(flight)
	if not check("start log " + stem, writer.start(stem + ".orfl") == OK):
		if replica: replica.free()
		for remote in others:
			remote.free()
		flight.free()
		return ""
	var tape := PackedStringArray()
	var helper: RefCounted = flight._native_stage
	var stats: Dictionary = helper.stage_stats() if helper else {}
	var covered := 0
	var truth: Array[PackedFloat64Array] = []
	var distances := PackedFloat64Array()
	var angles := PackedFloat64Array()
	var trim: PackedFloat64Array = flight.sim.inputs.duplicate()
	for tick in range(ticks + 1):
		# Synthetic observation times reproduce the same wall-clock schedule
		# on slow test machines. The production observer uses Time instead.
		clock_usec = roundi(tick * 1_000_000.0 / 240.0)
		if tick > 0:
			flight.sim.inputs[0] = trim[0] + (0.35 if tick <= 48 else (-0.35 if tick <= 96 else 0.0))
			flight.sim.inputs[1] = trim[1] + (0.025 if tick <= 72 else 0.0)
			flight.sim.inputs[2] = trim[2] + (0.015 if tick <= 72 else 0.0)
			flight.sim.step()
			if flight.sim.tick != tick or not flight.sim.fault_reason.is_empty() or not flight.crash.is_empty():
				check("healthy tick " + str(tick), false)
				break
			if helper:
				var after: Dictionary = helper.stage_stats()
				if helper.owns_stage(flight) and after.stage_calls - stats.stage_calls >= 4 and after.context_calls > stats.context_calls:
					covered += 1
				stats = after
		if observer:
			var sample := observer.take()
			if not sample.is_empty():
				tape.append(_line(sample))
				if replica:
					if crowd:
						_update_remotes(others, flight, sample)
					if tick == 0:
						check("active baseline", replica.baseline(sample))
					elif tick % 120 != 60: # One lost pose every half second.
						check("motion accepted", replica.push(sample))
		if replica and tick % 4 == 0:
			truth.append(flight.sim.state.duplicate())
			replica.present(clock_usec, 1.0 / 60)
			for remote in others:
				remote.present(clock_usec, 1.0 / 60)
			if clock_usec >= Replica.DELAY_USEC:
				var state := truth.pop_front() as PackedFloat64Array
				var expected := Frames.quat_to_render(state.slice(6, 10)).get_rotation_quaternion()
				var model: Node3D = replica.view.root
				var actual := model.transform * replica._cg_model
				distances.append(actual.distance_to(Frames.ned_to_render(Array(state.slice(0, 3)))))
				angles.append(rad_to_deg(expected.angle_to(model.basis.get_rotation_quaternion())))
	check("native coverage %d/%d" % [covered, ticks], covered == (ticks if backend == "native" else 0))
	check("complete log", writer.stop() == OK)
	if observer:
		check("20 Hz newest only", tape.size() == 1 + floori(ticks / 12.0) and observer.failure.is_empty())
		observer.detach()
	if replica:
		for remote in others:
			check("rejoined view stays live", remote.visible and not remote.stale)
			remote.free()
		check("replica presented", replica.visible and not replica.stale)
		if check("delayed truth bracket", not distances.is_empty()):
			distances.sort()
			angles.sort()
			var index := ceili(0.95 * distances.size()) - 1
			print("MP-PUB delayed truth ", id, " ", backend, " p95 m=", distances[index], " deg=", angles[index])
			check("delayed residuals", distances[index] <= 0.5 and angles[index] <= 2.0)
		replica.free()
		var file := FileAccess.open(stem + ".txt", FileAccess.WRITE)
		file.store_string("\n".join(tape) + "\n")
		file.close()
	flight.free()
	return verify_tape(stem + ".orfl", backend, ticks, check)


func _add_remote(flight: Flight, index: int) -> Replica:
	var remote := Replica.new()
	check("additional stock view", remote.configure(flight.aircraft.model.id, flight.aircraft.model.cg_le))
	remote.position.x = 3.0 * (index + 1)
	root.add_child(remote)
	return remote


## Six additional views follow the same tape. Each leaves once and rejoins
## with a fresh baseline. Old motion must not enter the new history.
func _update_remotes(others: Array[Replica], flight: Flight, sample: Dictionary) -> void:
	for i in others.size():
		var pose := sample.duplicate()
		var change := 36 + 24 * i
		if pose.tick >= change:
			pose.epoch += 1
		if pose.tick == change:
			others[i].free()
			others[i] = _add_remote(flight, i)
			check("motion refused before rejoin", not others[i].push(sample))
		if pose.tick == 0 or pose.tick == change:
			check("new remote baseline", others[i].baseline(pose))
		else:
			if pose.tick > change:
				check("old epoch refused", not others[i].push(sample))
			check("new remote motion", others[i].push(pose))


func _line(sample: Dictionary) -> String:
	var values := PackedStringArray([str(sample.tick)])
	for vector in [sample.position, sample.attitude]:
		for number: float in vector:
			values.append(String.num(number, 17))
	values.append(String.num(sample.rpm, 17))
	for role: String in Replica.ROLES:
		values.append(String.num(sample.surfaces[role], 17))
	return " ".join(values)


## The live trial also supplies a fresh offline flight with its own scripted
## stick reader. Drive it from tick zero without consulting accepted inputs.
static func verify_tape(path: String, backend: String, last_tick: int, report: Callable, solo: Flight = null) -> String:
	var independent := Log.new(solo) if solo else null
	if solo and not report.call("independent offline log", independent.start(path + ".solo.orfl") == OK):
		return ""
	var digest := _compare(path, backend, last_tick, report, solo, independent)
	if solo and not report.call("independent offline log complete", independent.stop() == OK and independent.rows_written == last_tick + 1):
		return ""
	return digest


static func _compare(path: String, backend: String, last_tick: int, report: Callable, solo: Flight, independent: Log) -> String:
	var checked := Reader.inspect(path)
	if not report.call("checksummed full tape " + path, checked.ok and checked.complete and checked.rows == last_tick + 1):
		return ""
	var replay := Reader.prepare_replay(checked.header)
	if not report.call("exact replay setup " + str(replay.get("error", "")), replay.ok):
		return ""
	var flight: Node = replay.flight
	report.call("same replay backend", replay.stage_backend.backend == backend)
	var reader := Log.new(flight)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	var file := FileAccess.open(path, FileAccess.READ)
	file.seek(Log.MAGIC.length())
	Log.read_packet(file)
	var count := 0
	while file.get_position() < file.get_length():
		var packet := Log.read_packet(file)
		if not packet.ok or packet.value.kind == "footer":
			break
		for row: Dictionary in packet.value.rows:
			if count > 0:
				if row.has("flap_mix_owner") and not flight.restore_input_mix_owner(row.flap_mix_owner):
					report.call("replay flap mix ownership at tick %d" % count, false)
					flight.free()
					return ""
				# FlightSession can stop the engine on a prop strike between accepted ticks.
				for key: String in row.intervention:
					flight.sim.set(key, row.intervention[key].duplicate())
				flight.sim.inputs = row.inputs.duplicate()
				flight.sim.step()
			var actual := reader._sample(row.intervention)
			var mismatch := Reader.disagreement(row, actual)
			if not mismatch.is_empty() or row.tick != count or actual.tick != count or not flight.sim.fault_reason.is_empty() \
					or ((not solo or count == 0) and not row.intervention.is_empty()):
				report.call("exact replay %d %s" % [count, mismatch], false)
				flight.free()
				return ""
			var encoded := var_to_bytes(row)
			if solo:
				if count > 0:
					solo._physics_process(solo.sim.dt())
					solo.sim._physics_process(solo.sim.dt())
				# Only the solo recorder's own before_step observer can supply these changes.
				var other := independent._sample(independent._pending)
				if var_to_bytes(other) != encoded:
					for key: String in row:
						if var_to_bytes(row[key]) != var_to_bytes(other.get(key)):
							report.call("offline stick comparison tick %d field %s" % [count, key], false)
					flight.free()
					return ""
			hash.update(encoded)
			count += 1
	file.close()
	flight.free()
	report.call("all rows replayed", count == last_tick + 1)
	return hash.finish().hex_encode()
