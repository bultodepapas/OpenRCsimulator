## NK-10: in a tiny project holding only asset-free preload closures of app scripts (pristine or instrumented),
## compile the listed scripts and step the real Simulation for 480 ticks with a stepped observer. test_instrument.py
## runs it on both copies and requires the same fingerprint, and in the instrumented copy the ledger counts.
## User arguments: --scripts=res://a.gd,res://b.gd
extends SceneTree

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Sim := preload("res://sim/simulation.gd")
const TICKS := 480


func _initialize() -> void:
	var compiled := {}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scripts="):
			for path: String in arg.trim_prefix("--scripts=").split(",", false):
				var script: Script = load(path)
				compiled[path] = script != null and script.can_instantiate()
	var ledger: Script = load("res://__ledger/ledger_runtime.gd") \
		if ResourceLoader.exists("res://__ledger/ledger_runtime.gd") else null
	var sim: Node = Sim.new()
	root.add_child(sim)
	var observed: Array[int] = [0]
	sim.stepped.connect(func(_tick: int, _t: float, _s: PackedFloat64Array, _l: PackedFloat64Array,
			_i: PackedFloat64Array, _a: PackedFloat64Array) -> void: observed[0] += 1)
	sim.reset(RB.make_state(M.v3(0, 0, -20), M.v3(15, 0, 0), M.q_identity(), M.v3(0.5, 0.2, 0.1)))
	if ledger != null:
		ledger.call("reset")
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for index in TICKS:
		sim.step()
		digest.update(var_to_bytes([sim.tick, sim.state, sim.previous, sim.aux, sim.continuous, sim.last_loads,
			sim.modes]))
	var out := {fingerprint = digest.finish().hex_encode(), tick = sim.tick, fault = sim.fault_reason,
		observed = observed[0], compiled = compiled}
	if ledger != null:
		out.ledger = ledger.call("report")
	print("APP_SUBSET " + JSON.stringify(out))
	sim.free()
	quit(0)
