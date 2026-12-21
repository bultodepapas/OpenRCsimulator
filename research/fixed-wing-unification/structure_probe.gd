## FWU-10/11. The standard cost probe plus accepted events at each boundary.
## Compare fingerprints only between runs of this probe with matching cases.
extends "../performance/session_probe.gd"

const Bench := preload("res://tests/bench_physics.gd")

var _stalled := false


func _parse_extra(name: String, value: String) -> bool:
	if name != "stalled-start" or value != "true":
		return false
	_stalled = true
	return true


func _prepare() -> bool:
	if not super._prepare():
		return false
	if _stalled:
		if _case != "trim" or _trim_profile != "reference":
			return _fail("stalled start requires the reference trim case")
		# Reuse the benchmark's 15-degree initial condition on both backends.
		var bench := Bench.new()
		var initial := bench._with_alpha(_session.sim.state, deg_to_rad(15.0))
		bench.free()
		_session.sim.state = initial
		_session.sim.previous = initial.duplicate()
		_case = "stalled_start"
	return true


func _hash_tick(digest: HashingContext) -> void:
	super._hash_tick(digest)
	digest.update(var_to_bytes(_session.sim.last_events))
