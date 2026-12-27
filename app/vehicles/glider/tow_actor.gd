## SG-07. Private fixed-wing evaluator for a detached stage. No tree membership,
## independent steps, observers or pilot. The joint frame owns every evolving value.
extends RefCounted

const Flight := preload("res://sim/flight_session.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Rotor := preload("res://physics/rotor_coupling.gd")
const Prop := preload("res://physics/propulsion.gd")
const Sim := preload("res://sim/simulation.gd")

var evaluator := Flight.new()
var data: Dictionary
var initial: Dictionary
var inverse: PackedFloat64Array
var controls: PackedFloat64Array
var rotor := -1
var powered := false
var native := false
var source := ""
var path := ""


func prepare(file: String, speed: float, drive: bool, weather: Dictionary, use_native: bool) -> String:
	path = file
	powered = drive
	var f := evaluator
	f.input_enabled = false
	f.soft_hull_contacts = file.ends_with("/glider_trainer.json")
	if use_native and not f.setup_stage_backend("native"): return "Cannot select native flight stages."
	if not f.setup_weather(weather): return f.weather_error
	f.setup(path)
	if not f.is_flyable(): return "Tow aircraft unavailable. " + f.start_error + f.pause_reason
	f.set_start_altitude(40.0)
	var trim := f.trim_at(speed, "level" if drive else "glide")
	if not trim.ok: return trim.message
	f.reset()
	if not f.is_flyable() or f.engine_running != drive: return "Tow trim refused. " + f.start_error
	var s := f.sim
	native = f.stage_backend_identity().backend == "native"
	source = FileAccess.get_sha256(path)
	data = f.aircraft.model
	inverse = RB.inertia_inverse(data.inertia)
	controls = s.inputs.duplicate()
	initial = {body = s.state.duplicate(), aux = s.aux.duplicate(), extra = s.continuous.duplicate()}
	if not f.is_unpowered():
		if not Prop.is_electric(data.propulsion) or not s.model.stage.is_valid(): return "Expected electric RK stage."
		rotor = f._rotor_index()
		if drive != (data.propulsion.battery.kind == "fixed_voltage"): return "Unsupported tow supply."
		if not drive and initial.extra[rotor] != 0.0: return "Park the glider shaft before towing."
	return ""


func close() -> void:
	if is_instance_valid(evaluator): evaluator.free()


## Only this off-tree workspace is written. Rebuild from the detached sample
## even after restore or a rejected stage. Weather has no per-actor RNG.
func sample(body: PackedFloat64Array, extra: PackedFloat64Array, aux: PackedFloat64Array,
		command: PackedFloat64Array, clock: Dictionary) -> PackedFloat64Array:
	var s := evaluator.sim
	s.state = body.duplicate()
	s.tick = clock.tick
	s.continuous = extra.duplicate()
	s.inputs = command.duplicate()
	s.aux = aux.duplicate()
	return evaluator._pre_step(s.aux, s.inputs, clock.dt)


func stage(body: PackedFloat64Array, extra: PackedFloat64Array, aux: PackedFloat64Array,
		command: PackedFloat64Array, at: float, sample_time: float, load: PackedFloat64Array) -> Dictionary:
	if not Sim.state_is_valid(body): return {}
	var f := evaluator
	var s := f.sim
	s.inputs = command
	s.aux = aux
	if native and not f._native_stage.tick_context(f, aux, command, sample_time): return {}
	var result: Dictionary
	if rotor < 0:
		result = {loads = s.model.loads.call(body, at), derivative = PackedFloat64Array(),
			rotor_momentum = M.v3(0, 0, 0)}
	else:
		# A stopped tug or a moving glider shaft needs a different event policy.
		if (powered and extra[rotor] <= 0.0) or (not powered and extra[rotor] != 0.0): return {}
		result = s.model.stage.call(body, extra, at)
		if result.is_empty() or result.derivative.size() != extra.size(): return {}
		var prop: Dictionary = data.propulsion
		var axis := Prop.axis(prop)
		if powered:
			# For a spinning fixed-axis rotor the simultaneous solve is linear in
			# added external moment. Include both axial reaction and the RPM delta.
			var delta := Rotor.response(M.v3(0, 0, 0), load.slice(3), data.inertia, inverse,
				axis, prop.rotor_inertia, 0.0, 0.0)
			if not delta.ok: return {}
			result.derivative[rotor] += delta.spin_acceleration * 60.0 / TAU
			for i in 3: result.loads[3+i] += delta.reaction[i]
		elif result.derivative[rotor] != 0.0:
			return {}
	if result.loads.size() != 6: return {}
	for i in 6: result.loads[i] += load[i]
	if rotor >= 0 and not powered:
		var w := body.slice(10)
		var accel := RB.inertia_mul(inverse, M.sub(result.loads.slice(3), M.cross(w, RB.inertia_mul(data.inertia, w))))
		var prop: Dictionary = data.propulsion
		var limit: float = 60.0 * prop.motor.no_load_current_a / (TAU * prop.motor.kv_rpm_per_volt)
		if absf(prop.rotor_inertia * M.dot(Prop.axis(prop), accel)) > limit: return {}
	return result
