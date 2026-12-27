## SG-07/08 M2a. Independent GDScript pair on the framed sampled Simulation.
extends SceneTree

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const RK := preload("res://physics/integrator.gd")
const Sim := preload("res://sim/simulation.gd")
const VehicleModel := preload("res://sim/vehicle_model.gd")
const LAYOUT := "sg-tow-tg-13x2-v1"
const MAX_ID := 9007199254740991

var failures := 0
var worst := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		if failures < 5:
			printerr("FAIL ", message)
		failures += 1


func _hook(s: PackedFloat64Array, x: float) -> Dictionary:
	var arm := M.v3(x, 0.0, 0.0)
	var q := M.q_normalized(s.slice(6, 10))
	var velocity := M.add(s.slice(3, 6), M.cross(s.slice(10), arm))
	return {q = q, arm = arm, position = M.add(s.slice(0, 3), M.q_rotate(q, arm)),
		velocity = M.q_rotate(q, velocity)}


func _wrench(hook: Dictionary, force_ned: PackedFloat64Array) -> PackedFloat64Array:
	var force := M.q_rotate(M.q_conj(hook.q), force_ned)
	return force + M.cross(hook.arm, force)


func _line(t: PackedFloat64Array, g: PackedFloat64Array, attached: bool, offset: bool) -> Dictionary:
	var a := _hook(t, 0.2 if offset else 0.0)
	var b := _hook(g, 0.1 if offset else 0.0)
	var delta := M.sub(a.position, b.position)
	var length := M.norm(delta)
	var extension := length - 10.0
	var force := M.v3(0.0, 0.0, 0.0)
	var energy := 0.0
	if attached and extension > 0.0:
		var axis := M.scale(delta, 1.0 / length)
		var rate := M.dot(axis, M.sub(a.velocity, b.velocity))
		var tension := maxf(0.0, 100.0 * extension + (0.4 if offset else 0.0) * rate)
		force = M.scale(axis, tension)
		energy = 50.0 * extension * extension
	return {tug = _wrench(a, M.scale(force, -1.0)), glider = _wrench(b, force), energy = energy}


func _inertia(offset: bool, tug: bool) -> PackedFloat64Array:
	if not offset:
		return PackedFloat64Array([1, 1, 1, 0, 0, 0])
	return PackedFloat64Array([1, 1.3, 1.4, 0, 0, 0] if tug else [0.4, 0.5, 0.6, 0, 0, 0])


func _derivative(body: PackedFloat64Array, loads: PackedFloat64Array, offset: bool, tug: bool) -> PackedFloat64Array:
	var j := _inertia(offset, tug)
	return RB.derivative(body, 2.0 if offset and tug else 1.0, j, RB.inertia_inverse(j),
		loads.slice(0, 3), loads.slice(3), 0.0)


func _model(offset: bool, faults: Dictionary) -> VehicleModel:
	var vehicle := VehicleModel.new()
	vehicle.callback_protocol = VehicleModel.PROTOCOL_FRAMED_SAMPLED
	vehicle.state_layout_identity = LAYOUT
	vehicle.identity = {vehicle = "synthetic_pair", law = LAYOUT, hooks = int(offset)}
	vehicle.input_size = 2
	vehicle.aux_size = 1
	vehicle.modes_size = 3
	vehicle.continuous_size = 13
	vehicle.sample_tick = func(frame: Dictionary, input: PackedFloat64Array, clock: Dictionary) -> Variant:
		var modes: PackedInt64Array = frame.modes.duplicate()
		var aux: PackedFloat64Array = frame.aux.duplicate()
		var request := input[1]
		if input[0] != modes[0] or request != floorf(request) or request < 0 or request > MAX_ID \
				or (request > 0 and request < modes[1]):
			return null
		if request > modes[1]:
			modes[1] = int(request)
			if modes[2] < 0:
				modes[2] = clock.tick
				aux[0] = _line(frame.body, frame.continuous, true, offset).energy
		return {aux = aux, modes = modes}
	vehicle.stage_sampled = func(t: PackedFloat64Array, g: PackedFloat64Array, _time: float, ctx: Dictionary) -> Variant:
		if not Sim.state_is_valid(t) or not Sim.state_is_valid(g):
			return null
		var line := _line(t, g, ctx.modes[2] < 0, offset)
		var rate := _derivative(g, line.glider, offset, false)
		# Test instrumentation, independent of the physical state.
		if faults.has("stage"):
			faults.calls += 1
			if faults.stage == faults.calls:
				rate[6] = NAN
		return {loads = line.tug, derivative = rate, rotor_momentum = M.v3(0.0, 0.0, 0.0)}
	vehicle.endpoint_transition = func(_previous: Dictionary, candidate: Dictionary, _ctx: Dictionary) -> Variant:
		if not Sim.state_is_valid(candidate.continuous):
			return null
		candidate.continuous = RK.normalize_attitude(candidate.continuous)
		candidate.events = []
		return candidate
	vehicle.state_validator = func(frame: Dictionary, ctx: Dictionary) -> bool:
		if not Sim.state_is_valid(frame.continuous):
			return false
		var q: PackedFloat64Array = frame.continuous.slice(6, 10)
		var m: PackedInt64Array = frame.modes
		return absf(q[0]*q[0] + q[1]*q[1] + q[2]*q[2] + q[3]*q[3] - 1.0) < 1.0e-12 \
			and m[0] == 1 and m[1] >= 0 and m[1] <= MAX_ID and frame.aux[0] >= 0.0 \
			and ((m[1] == 0 and m[2] == -1 and frame.aux[0] == 0.0) or (m[1] > 0 and m[2] >= 0 and m[2] < ctx.tick))
	return vehicle


func _install(offset: bool, faults: Dictionary) -> Node:
	var sim: Node = Sim.new()
	root.add_child(sim)
	_check(sim.set_model(_model(offset, faults)), "installation")
	sim.mass = 2.0 if offset else 1.0
	sim.gravity = 0.0
	sim.inertia = _inertia(offset, true)
	var t := PackedFloat64Array([10.01, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	var g := PackedFloat64Array([0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	if offset:
		t[0] = 10.05
		t[6] = sqrt(0.5)
		t[9] = t[6]
		g[6] = t[6]
		g[9] = -g[6]
		t[10] = 0.2
		t[12] = 0.5
		g[10] = -0.4
		g[12] = -0.3
	var frame := {body = t, continuous = g, modes = PackedInt64Array([1, 0, -1]), aux = PackedFloat64Array([0])}
	var prepared: Dictionary = sim.prepare_reset_frame(frame, PackedFloat64Array([1, 0]))
	_check(prepared.ok and sim.commit_prepared_reset_frame(prepared), "reset " + str(prepared.get("message", "")))
	return sim


func _compare(actual: PackedFloat64Array, row: PackedFloat64Array, index: int) -> void:
	for i in actual.size():
		var error := absf(actual[i] - row[index + i])
		worst = maxf(worst, error)
		_check(error <= 1.0e-11 * (1.0 + absf(row[index + i])), "fixture %d tick %d column %d" % [row[0], row[1], index+i])


func _trajectory(file: FileAccess, fixture: int) -> void:
	var offset := fixture == 2
	var sim := _install(offset, {})
	for n in 48:
		var fields := file.get_csv_line()
		if fields.size() != 70:
			_check(false, "missing or malformed row")
			break
		var row := PackedFloat64Array()
		for field in fields:
			_check(field.is_valid_float(), "invalid numeric field")
			row.append(field.to_float())
		var release := 1 if fixture != 0 and n >= 16 else 0
		_check(row[0] == fixture and row[1] == n and row[2] == release, "tape order")
		var line := _line(sim.state, sim.continuous, release == 0, offset)
		_compare(line.tug + line.glider, row, 3)
		_compare(_derivative(sim.state, line.tug, offset, true), row, 15)
		_compare(_derivative(sim.continuous, line.glider, offset, false), row, 28)
		sim.inputs = PackedFloat64Array([1, release])
		sim.step()
		_check(sim.tick == n + 1, "step " + sim.fault_reason)
		_compare(sim.state + sim.continuous, row, 41)
		_compare(PackedFloat64Array([sim.modes[1], sim.modes[2], sim.aux[0]]), row, 67)
	sim.free()


func _rollback() -> void:
	var faults := {}
	var sim := _install(true, faults)
	sim.step()
	var saved: Dictionary = sim.checkpoint()
	var accepted := var_to_bytes([sim.state, sim.continuous, sim.aux, sim.modes, sim.tick])
	for scale in [0.0, 1.0e-14, 2.0, NAN]:
		var corrupt := saved.duplicate(true)
		for i in range(6, 10):
			corrupt.continuous[i] *= scale
		_check(not sim.restore_checkpoint(corrupt), "invalid secondary attitude")
		_check(accepted == var_to_bytes([sim.state, sim.continuous, sim.aux, sim.modes, sim.tick]), "atomic restore refusal")
	var replay := PackedByteArray()
	for phase in range(1, 5):
		faults.stage = phase
		faults.calls = 0
		sim.inputs = PackedFloat64Array([1, 7])
		sim.step()
		_check(sim.faulted and accepted == var_to_bytes([sim.state, sim.continuous, sim.aux, sim.modes, sim.tick]), "stage rollback")
		faults.clear()
		_check(sim.restore_checkpoint(saved), "restore after rejection")
		sim.inputs = PackedFloat64Array([1, 7])
		sim.step()
		_check(sim.tick == 2 and sim.modes == PackedInt64Array([1, 7, 1]) and sim.aux[0] > 0, "re-fed release")
		var result := var_to_bytes([sim.state, sim.continuous, sim.aux, sim.modes, sim.tick])
		if replay.is_empty():
			replay = result
		_check(result == replay, "deterministic retry")
		_check(sim.restore_checkpoint(saved), "rebase")
	sim.free()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not FileAccess.file_exists(args[0]):
		printerr("Expected one native pair CSV path")
		quit(1)
		return
	var file := FileAccess.open(args[0], FileAccess.READ)
	for fixture in 3:
		_trajectory(file, fixture)
	_check(file.get_position() == file.get_length(), "unexpected rows")
	_rollback()
	print(LAYOUT, " framed sampled reference, max absolute difference ", String.num_scientific(worst), ", failures ", failures)
	quit(int(failures != 0))
