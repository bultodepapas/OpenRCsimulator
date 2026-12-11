## Disposable-copy probe. The companion Python driver provides the counter and switch.
extends SceneTree

const Sim := preload("res://sim/simulation.gd")
const Session := preload("res://sim/multirotor/session.gd")
const Fixtures := preload("res://tests/mr_fixtures.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var script: Script = Sim
	var mode := OS.get_cmdline_user_args()[0]
	var rows: Array = []
	var reference := ""
	var pairs := 12 if mode == "switch" else 1
	for pair in pairs:
		var order := [false, true] if pair % 2 == 0 else [true, false]
		if mode != "switch":
			order = [false]
		for candidate: bool in order:
			if mode == "switch":
				script.set("audit_candidate", candidate)
				if script.get("audit_candidate") != candidate:
					quit(1)
					return
			if not _leaf_checks():
				push_error("Leaf comparison control failed")
				quit(1)
				return
			var row := _flight(mode)
			if row.is_empty() or (reference != "" and row.digest != reference):
				push_error("Flight failed or fingerprint changed")
				quit(1)
				return
			reference = row.digest
			row.candidate = candidate
			row.pair = pair
			rows.append(row)
	print("FPV_RESULT ", JSON.stringify(rows))
	quit(0)


func _leaf_checks() -> bool:
	var cases := [
		[true, 1], [0, 0], [true, false], [0.0, -0.0], [1, 2], ["a", "b"],
		[PackedFloat64Array([0.0]), PackedFloat64Array([-0.0])],
		[PackedFloat64Array([NAN]), PackedFloat64Array([NAN])],
		[PackedFloat64Array([0.0]), PackedFloat64Array([1.0e-100])],
		[PackedInt32Array([0, 1]), PackedInt32Array([0, 2])],
		[PackedInt64Array([1]), PackedInt64Array([1])],
		[PackedFloat64Array(), PackedFloat64Array([1.0])],
		[PackedFloat64Array([1.0]), PackedInt64Array([1])],
	]
	for row: Array in cases:
		if Sim._guard_values_equal(row[0], row[1]) != (var_to_bytes(row[0]) == var_to_bytes(row[1])):
			return false
	return true


func _flight(mode: String) -> Dictionary:
	var script: Script = Sim
	var s := Session.new()
	root.add_child(s)
	if Engine.physics_ticks_per_second != 240 or not s.prepare({}, {prepared_data = Fixtures.electric()}) or not s.resume():
		return {}
	var off := Fixtures.pilot(0.0, 0.0, 0.0, 0.0, 0)
	var arm := Fixtures.pilot(0.0, 0.0, 0.0, 0.0, 1)
	var climb := Fixtures.pilot(0.0, 0.0, 0.0, 0.62, 1)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var histogram := {}
	if mode == "payload":
		script.set("audit_bytes", {})
	var elapsed := 0
	for i in 482:
		var pilot := off if i == 0 else (arm if i == 1 else climb)
		if mode in ["count", "payload"]:
			script.set("audit_serializations", 0)
			script.set("audit_stages", 0)
		var start := Time.get_ticks_usec()
		var ok := s.tick_once(pilot)
		var duration := Time.get_ticks_usec() - start
		if not ok or s.sim.tick != i + 1 or not s.sim.fault_reason.is_empty() or not s.crash.is_empty():
			return {}
		if i >= 122:
			elapsed += duration
		if mode in ["count", "payload"]:
			var key := "%d/%d" % [script.get("audit_stages"), script.get("audit_serializations")]
			histogram[key] = int(histogram.get(key, 0)) + 1
		digest.update(var_to_bytes([s.sim.tick, s.frame(), s.sim.previous, s.sim.inputs, s.sim.last_loads,
			s.sim.last_events, s.crash, s.sim.fault_reason, s.sim.paused]))
	var height: float = -s.sim.state[2]
	s.free()
	if height <= 4.0:
		return {}
	var row := {digest = digest.finish().hex_encode(), height_m = height, histogram = histogram, elapsed_us = elapsed}
	if mode == "payload":
		row.payload = script.get("audit_bytes")
	return row
