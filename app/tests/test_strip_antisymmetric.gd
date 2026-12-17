# FWU-38 step 2: the stored strip map E′ = E(a0)·P_S + (a0_A/a0)·E(a0_A)·P_A (AircraftData._induced_map) on the Stik,
# a tapered airplane (Extra 300S) and the tailless MoonRunner.
# 1. Symmetric invariance: E′ answers every mirror-symmetric angle distribution as E(a0) does, its row sums are
#    strip_row_sum, and CLα and CL0 are still reproduced.
# 2. The antisymmetric target: the stored map's wing Clp equals the 48-strips-per-side map's, and E′ answers every
#    antisymmetric distribution as (a0_A/a0)·E(a0_A).
# 3. Linearity: a general angle vector's response is the sum of its symmetric and antisymmetric parts' responses.
# Run: godot --headless --path . --script res://tests/test_strip_antisymmetric.gd
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const FILES := ["res://data/aircraft/jensen_ugly_stik_60.json", "res://data/aircraft/gp_extra_300s_60.json",
	"res://data/aircraft/moonrunner_x99.json"]
const TRIALS := 100

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3802
	for path in FILES:
		_aircraft(path, rng)
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func _aircraft(path: String, rng: RandomNumberGenerator) -> void:
	var id := path.get_file().get_basename()
	var r: Dictionary = AD.load_file(path)
	if not r.ok:
		_check("%s loads" % id, false, str(r.errors))
		return
	var m: Dictionary = r.model
	var env: Dictionary = m.envelope
	var ys: PackedFloat64Array = env.station_ys
	var n := ys.size()
	var span: float = m.reference.b
	var area: float = m.reference.S
	var chords: PackedFloat64Array = m.reference.chords
	var a0: float = env.strip_slope
	var stored: PackedFloat64Array = env.induced_map
	var k := AD.strip_influence(AD.station_edges(span, chords), ys, env.station_chords)
	var plain := AD.effective_angle_map(k, a0, n)
	var horizontal: Dictionary = m.surfaces.get("horizontal", {})
	var tail_share: float = 0.0 if horizontal.is_empty() else float(horizontal.area) / area * float(horizontal.lift_slope)
	var converged := AD.converged_roll_damping(span, area, chords, float(m.aero.CLa) - tail_share, a0)
	var a_anti := AD.antisymmetric_slope(k, ys, span, converged)
	var anti_map := AD.effective_angle_map(k, a_anti, n)
	_check("%s: mirror stations pair k with %d − k" % [id, n - 1], _mirrored(ys))
	# 1. Symmetric invariance.
	var row_error := 0.0
	var lift := 0.0
	for i in n:
		var row := 0.0
		for j in n:
			row += stored[i * n + j]
		row_error = maxf(row_error, absf(row - float(env.strip_row_sum[i])) / float(env.strip_row_sum[i]))
		lift += a0 * row / float(n)
	_check("%s: row sums equal strip_row_sum within 1e-14 relative" % id, row_error < 1e-14, String.num_scientific(row_error))
	_check("%s: local wing + tail CLα = aero.CLa" % id, absf(lift + tail_share - float(m.aero.CLa)) < 1e-9)
	var sym_error := 0.0
	var anti_error := 0.0
	var linear_error := 0.0
	for trial in TRIALS:
		var v := PackedFloat64Array()
		for i in n:
			v.append(rng.randf_range(-0.3, 0.3))
		var sym := PackedFloat64Array()
		var anti := PackedFloat64Array()
		for i in n:
			sym.append(0.5 * (v[i] + v[n - 1 - i]))
			anti.append(0.5 * (v[i] - v[n - 1 - i]))
		var whole := _apply(stored, v)
		var sym_response := _apply(stored, sym)
		var anti_response := _apply(stored, anti)
		var sym_plain := _apply(plain, sym)
		var anti_reference := _apply(anti_map, anti)
		for i in n:
			sym_error = maxf(sym_error, absf(sym_response[i] - sym_plain[i]) / maxf(1e-3, absf(sym_plain[i])))
			anti_error = maxf(anti_error, absf(a0 * anti_response[i] - a_anti * anti_reference[i]) / maxf(1e-3, absf(a_anti * anti_reference[i])))
			linear_error = maxf(linear_error, absf(whole[i] - sym_response[i] - anti_response[i]) / maxf(1e-3, absf(whole[i])))
	_check("%s: symmetric angles see E(a0) within 1e-12 (%d random vectors)" % [id, TRIALS], sym_error < 1e-12, String.num_scientific(sym_error))
	# 2. The antisymmetric target.
	var roll := AD.strip_roll_damping(stored, a0, ys, span)
	_check("%s: wing Clp %.4f (plain map %.4f) equals the 48-strip map's %.4f" % [id, roll, AD.strip_roll_damping(plain, a0, ys, span), converged],
		absf(roll - converged) < 1e-10)
	_check("%s: antisymmetric angles see a0_A·E(a0_A), a0_A %.4f < a0 %.4f" % [id, a_anti, a0], anti_error < 1e-12 and a_anti < a0, String.num_scientific(anti_error))
	# 3. Linearity.
	_check("%s: response = symmetric part's + antisymmetric part's within 1e-12" % id, linear_error < 1e-12, String.num_scientific(linear_error))


func _apply(e: PackedFloat64Array, v: PackedFloat64Array) -> PackedFloat64Array:
	var n := v.size()
	var out := PackedFloat64Array()
	for i in n:
		var sum := 0.0
		for k in n:
			sum += e[i * n + k] * v[k]
		out.append(sum)
	return out


func _mirrored(ys: PackedFloat64Array) -> bool:
	for k in ys.size():
		if ys[k] != -ys[ys.size() - 1 - k]:
			return false
	return true
