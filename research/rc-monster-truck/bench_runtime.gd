## Run with the editor or exported runtime; res:// loads the corresponding packaged solver/data.
## The 500 us plan gate and 4166.67 us real-time ceiling remain separate from correctness.
extends SceneTree
const Session = preload("res://sim/ground_vehicle/session.gd")
const Kernel = preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const NEUTRAL := {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var vehicle_id := "mt8-bisonte"
	var require_native := false
	var seen := {}
	for argument in OS.get_cmdline_user_args():
		var key := "vehicle" if argument.begins_with("--vehicle=") else argument
		if seen.has(key) or (key != "vehicle" and key != "--require-native"):
			print(JSON.stringify({"error": "Unknown or repeated benchmark option: " + argument}))
			quit(1)
			return
		seen[key] = true
		if key == "vehicle":
			vehicle_id = argument.trim_prefix("--vehicle=")
		else:
			require_native = true
	var report := measure(vehicle_id, require_native)
	print(JSON.stringify(report, "\t", true, true))
	quit(1 if report.has("error") else 0)

static func measure(vehicle_id: String = "mt8-bisonte", require_native: bool = false) -> Dictionary:
	if vehicle_id not in ["mt8-bisonte", "monster-car-2"]:
		return {"error": "Unknown ground vehicle id: " + vehicle_id}
	var body_backend := Kernel.backend_identity()
	if require_native and body_backend.get("backend") != Kernel.BACKEND_NATIVE:
		return {"error": "Native ground evaluator required; install verified artifacts using research/rc-monster-truck/native/README.md",
			"vehicle_id": vehicle_id, "body_backend_identity": body_backend}
	var results := []
	var solver_identity := {}
	for record in [false, true]:
		var session := Session.new()
		if not session.prepare_default({}, vehicle_id):
			var error := session.load_error
			session.free()
			return {"error": error}
		if not session.tick_once(NEUTRAL) or not session.resume():
			var error := session.fault_reason
			session.free()
			return {"error": "Session did not arm and resume: " + error}
		var durations := PackedFloat64Array()
		var controls := NEUTRAL.duplicate()
		controls.throttle = 0.4
		controls.steering = 0.12
		if record and not session.start_recording():
			session.free()
			return {"error": "Session did not start recording"}
		for i in 300:
			if i == 210:
				controls.throttle = 0.0
				controls.brake = 1.0
			var before := Time.get_ticks_usec()
			var ok := session.tick_once(controls)
			var elapsed := float(Time.get_ticks_usec() - before)
			if not ok:
				var error := session.fault_reason
				session.free()
				return {"error": error}
			if i >= 60: durations.append(elapsed)
		if record and (not session.recording or session._recording_sample_count() != 301):
			session.free()
			return {"error": "Recording did not retain the initial sample and all 300 accepted ticks"}
		var mean := 0.0
		for value in durations: mean += value / float(durations.size())
		durations.sort()
		var checkpoint := session.checkpoint()
		if checkpoint.is_empty() or session.tick != 300:
			session.free()
			return {"error": "Benchmark did not complete 300 accepted ticks"}
		solver_identity = checkpoint.solver_identity
		results.append({"recording": record, "samples": durations.size(), "mean_us": mean,
			"recorded_samples": session._recording_sample_count(),
			"median_us": durations[120], "p95_us": durations[228], "maximum_us": durations[-1],
			"plan_500us_mean_gate": mean <= 500.0,
			"realtime_mean_gate": mean < 1000000.0 / 240.0,
			"realtime_p95_gate": durations[228] < 1000000.0 / 240.0,
			"identities": session.identities_snapshot()})
		session.free()
	return {"format": "openrc-rcv-cost", "engine": Engine.get_version_info().string,
		"debug_build": OS.is_debug_build(), "vehicle_id": vehicle_id,
		"solver": str(solver_identity.solver_version),
		"backend_identity": solver_identity.backend_identity,
		"body_backend_identity": body_backend,
		"processor": OS.get_processor_name(), "logical_processors": OS.get_processor_count(),
		"scope": "Synthetic practice-course Session.tick_once, 60 warmup + 240 measured ticks; drive/steer then brake; no rendering or scene listeners",
		"results": results}
