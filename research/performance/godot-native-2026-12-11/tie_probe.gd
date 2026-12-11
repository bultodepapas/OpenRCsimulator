## NK-6d. Historical witness of the difference between locator and report time.
## Unit-slope time surfaces eliminate integration error and survive either projection.
extends SceneTree

const Step := preload("res://physics/resource_event_step.gd")
const BASE := 0.5
const ULP := 1.0 / 9007199254740992.0  # 2^-53 seconds at BASE.


func _initialize() -> void:
	var cases := 0
	var outside := 0
	for gap: int in [0, 2048, 6755, 9007, 9008]:
		for prefer_b: bool in [false, true]:
			var forward := _run(gap, prefer_b, false)
			var reverse := _run(gap, prefer_b, true)
			var expected := 1 if gap in [6755, 9007] else 0
			if forward.is_empty() or forward != reverse or forward.exceedances != expected:
				print("TIE_INVALID ", gap, " ", prefer_b, " ", forward, " ", reverse)
				quit(1)
				return
			cases += 2
			outside += 2 * int(forward.exceedances)
			print("TIE_PAIR ", JSON.stringify(forward, "", true, true))
	# Pin the historical counterexample. Revisit this check if the report contract changes.
	if cases != 20 or outside != 8:
		print("TIE_CHANGED ", cases, " ", outside)
		quit(1)
		return
	print("TIE_DONE cases=20 reports=40 outside_width=8")
	quit(0)


func _run(gap: int, prefer_b: bool, reverse: bool) -> Dictionary:
	var roots := {"A": BASE, "B": BASE + gap * ULP}
	var a := _event("A", 13, roots.A, 20 if prefer_b else 10)
	var b := _event("B", 14, roots.B, 10 if prefer_b else 20)
	var state := PackedFloat64Array()
	state.resize(15)
	state[6] = 1.0
	var result := Step.advance(state, 0.0, 1.0, _still, PackedFloat64Array(), [b, a] if reverse else [a, b])
	if not result.ok or result.events.size() != 2 or result.state[13] != 1.0 or result.state[14] != 1.0:
		print("TIE_REJECTED ", result)
		return {}
	var tied := gap * ULP <= Step.TIME_TOL
	var winner := "B" if prefer_b and tied else "A"
	var rows := []
	var outside := 0
	for i: int in 2:
		var report: Dictionary = result.events[i]
		var expected_id := winner if i == 0 else ("B" if winner == "A" else "A")
		var target: float = roots[expected_id]
		var at: float = report.time_s
		var width: float = report.time_error_bound_s
		var residual: float = report.surface_residual
		if report.id != expected_id or report.surface_unit != "s" or not is_finite(width) \
				or width < 0.0 or width > Step.TIME_TOL or at != (roots[winner] if tied else target) \
				or residual != target - at or absf(residual) > Step.SURFACE_TOL:
			print("TIE_REPORT ", report, " ", expected_id, " ", (at - BASE) / ULP)
			return {}
		if absf(at - target) > width:
			outside += 1
		rows.append([report.id, (at - BASE) / ULP, (at - target) / ULP, width / ULP])
	return {gap_ulp = gap, prefer_b = prefer_b, reports = rows, exceedances = outside}


func _event(id: String, slot: int, target: float, priority: int) -> Dictionary:
	return {id = id, type = "time_boundary", sense = "falling", surface_unit = "s", priority = priority,
		enabled = func(state: PackedFloat64Array, _at: float) -> bool: return state[slot] == 0.0,
		surface = func(_state: PackedFloat64Array, at: float) -> float: return target - at,
		transition = func(state: PackedFloat64Array, _at: float) -> Dictionary:
			state[slot] += 1.0
			return {ok = true, state = state}}


func _still(state: PackedFloat64Array, _at: float) -> PackedFloat64Array:
	var rate := PackedFloat64Array()
	rate.resize(state.size())
	return rate
