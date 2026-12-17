# FWU-33: the BG-05d isolated tail normal-force scan (docs/research/big-gasser/2026-12-16-elevator.md) on one airplane's
# own free tail, to choose its aero.surfaces.horizontal.elevator_camber_fraction. Uses the runtime Aero.tail_lift and the
# runtime tail drag CD0 + k·CL² + CD90·sin²(e), with the loaded free slope, elevator τ, 12–24° style blend and CD90.
# Incidence is the geometric angle of the isolated tail to the free stream (no downwash, no wash); e = incidence + τδ,
# camber = f·τδ, CN = CL·cos(incidence) + CD·sin(incidence). For each fraction f = 0, 0.1, …, 1:
#   min dCN/dδ   central difference ±0.001 rad at δ = 0 over incidence 0…33° every 0.1° (small-signal authority);
#   peak gain    max over incidence −18…+20° of CN at δ = <peak_deg> minus the same max at δ = 0;
#   min over the up-throw   the same derivative at every up deflection to the airplane's throw (every 0.5°).
# The rule of the Big Gasser record: choose the first tenth whose small-signal minimum is positive.
# Run (repository root; reproduces the Gasser table with its own file and 30°):
#   godot --headless --path app --script "$PWD/research/fixed-wing-unification/tail_camber_scan.gd" -- res://data/aircraft/gp_extra_300s_60.json 23.921943
extends SceneTree
const AD := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")

var slope: float
var tau: float
var limit: float
var span: float
var cd90: float
var cd0: float
var kk: float


func _cn(inc: float, delta: float, f: float) -> float:
	var e := inc + tau * delta
	var cl := Aero.tail_lift(e, slope, limit, span, cd90, f * tau * delta)
	var cd := cd0 + kk * cl * cl + cd90 * pow(sin(e), 2)
	return cl * cos(inc) + cd * sin(inc)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("usage: tail_camber_scan.gd -- <aircraft json> <peak elevator deg>")
		quit(2)
		return
	var loaded: Dictionary = AD.load_file(args[0])
	if not loaded.ok or not loaded.model.surfaces.horizontal.has("free_slope"):
		printerr("aircraft does not load or has no free tail law: %s" % str(loaded.get("errors", [])))
		quit(1)
		return
	var peak_deg := float(args[1])
	var m: Dictionary = loaded.model
	slope = m.surfaces.horizontal.free_slope
	tau = m.surfaces.horizontal.elevator_tau
	limit = m.surfaces.tail_local_limit
	span = m.surfaces.tail_stall_end - limit
	cd90 = m.surfaces.tail_CD90
	cd0 = m.surfaces.tail_CD0
	kk = m.surfaces.tail_k
	var throw: float = m.controls.throw_rad.elevator
	print("TAIL %s free slope %.5f /rad, tau %.5f, blend %.1f-%.1f deg, CD90 %.3f, elevator throw %.2f deg" % [args[0].get_file(),
		slope, tau, rad_to_deg(limit), rad_to_deg(limit + span), cd90, rad_to_deg(throw)])
	var h := 0.001
	for fi in 11:
		var f := fi / 10.0
		var small := INF
		var small_at := 0.0
		for i in 331:
			var inc := deg_to_rad(i / 10.0)
			var der := (_cn(inc, h, f) - _cn(inc, -h, f)) / (2.0 * h)
			if der < small:
				small = der
				small_at = i / 10.0
		var neutral := -INF
		var deflected := -INF
		for i in range(-180, 201):
			var inc := deg_to_rad(i / 10.0)
			neutral = maxf(neutral, _cn(inc, 0.0, f))
			deflected = maxf(deflected, _cn(inc, deg_to_rad(peak_deg), f))
		var worst := INF
		var worst_at := ""
		for j in int(floor(rad_to_deg(throw) * 2.0)) + 1:
			var delta := -deg_to_rad(j * 0.5)
			for i in 331:
				var inc := deg_to_rad(i / 10.0)
				var der := (_cn(inc, delta + h, f) - _cn(inc, delta - h, f)) / (2.0 * h)
				if der < worst:
					worst = der
					worst_at = "incidence %.1f deg, elevator %.1f deg" % [i / 10.0, -j * 0.5]
		print("f %.1f | min dCN/d(delta) at 0: %+.3f /rad (incidence %.1f deg) | peak gain at %.1f deg: %.3f | min over the up-throw: %+.3f (%s)" % [
			f, small, small_at, peak_deg, deflected - neutral, worst, worst_at])
	quit(0)
