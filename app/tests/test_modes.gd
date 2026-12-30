# D8a: flight modes of the simulated equations (physics/flight_modes.gd) at 10, 15 and 25 m/s. Regression bands (± 3 %
# around the 2026-10-05 software references, except the documented R02/D11g values below) plus mode-structure sanity.
# A deliberate change to the aero (e.g. a Clp sign flip) moves the modes out of their bands. D11g: the Stik's modes carry
# the tail's downwash lag as a ninth state; its linear model must predict the nonlinear flight (time-domain check).
# Run: godot --headless --path . --script res://tests/test_modes.gd
extends SceneTree

const AircraftData := preload("res://physics/aircraft_data.gd")
const FlightModes := preload("res://physics/flight_modes.gd")
const L := preload("res://physics/linearize.gd")
const Scenarios := preload("res://sim/scenarios.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")

## V → [short period Hz, ζ; phugoid Hz, ζ; roll τ s; dutch roll Hz, ζ; spiral eigenvalue 1/s], initially recorded 2026-10-06 after D9-R/D1-R1; see flight-repair-implementation.md.
## 10 m/s re-recorded 2026-10-07 by D11d: it trims at α 12.2°, in the local strip model, where the wing's induced-flow
## map removed the strip-theory over-damping (roll τ 0.048 → 0.092 s) and the lift-slope bump that had masked the
## local tail's weak pitch damping (short period ζ 0.61 → 0.47, E0a2) and fin yaw damping (spiral 0.34 → 0.59, D11f).
## 10 m/s re-recorded again by E0a2a the same day: pitch rate now acts on the free tail slope (Cmq ×0.28 → ×0.64 of
## the oracle), short period ζ 0.47 → 0.52 and 0.90 → 0.99 Hz; roll, dutch roll and spiral nearly unchanged.
## All re-recorded by D11g (2026-10-07): the oracle's Cmq/CLq/Cnr are the Stik's own (−7.476/2.951/−0.1319 for the
## borrowed −13.57/6.16/−0.1833) and the modes carry the downwash lag (ninth value: its real root, 1/s). 10 m/s: the lag
## state alone (ζ 0.52 → 0.60). 15/25 m/s: short period ζ 0.74/0.75 → 0.78/0.81, phugoid ζ 0.26/0.74 → 0.21/0.64,
## dutch roll ζ 0.29/0.28 → 0.24/0.23, spiral +0.034/−0.0002 → +0.086/+0.032 1/s (Cnr). Report: D11g.
## All re-recorded by D6e-R1 (2026-10-13): the borrowed derivatives now place the Stik's neutral point on its own planform
## (static margin at the CG 18.9 % → 6.9 %, ARP-referred D11g rates, local tail incidence). Less pitch stiffness with the
## same damping: short period 1.43/2.30 → 1.18/1.87 Hz at 15/25 m/s and just overdamped (ζ 1.04/1.11, two real roots);
## phugoid ζ 0.21/0.64 → 0.30/0.90; 10 m/s short period ζ 0.60 → 0.81. Report: climb-trim root-cause review.
## R02 (2026-10-14): the dimensional section-plane wake source and m/s tail-lag state intentionally change three
## previous modal references. Only 10 m/s phugoid ζ (0.06879382), 10 m/s spiral λ (0.48693354 1/s), and 15 m/s
## phugoid ζ (0.28653927) are updated; all other old bands remain within the existing ±3% tolerance. Targets were
## cross-checked with a manually composed Air/Aero/Propulsion/RigidBody Jacobian and SciPy eigenvalues at trim;
## step-size and source identity are recorded in docs/research/physics-audit-2026-10-14/remediation/R02-modes/README.md.
## R11/D11g (2026-10-14): re-derived Cmq/CLq/Cnr move the 25 m/s spiral root to 0.02881546 1/s.
## Only that center changes; the independent manual Jacobian / SciPy calculation at three steps and the failed
## old-band control are retained in remediation/R11/d11g-root-integration. The 3% tolerance is unchanged.
## D10-R2 (2026-10-18): Cnβ gains the fin's high-wing sidewash efficiency and the fuselage term (body_cn_beta −0.0532,
## Cnb 0.1274 → 0.0742). Only the nine lateral centers move: dutch roll 0.569/0.745/1.193 → 0.447/0.530/0.822 Hz,
## ζ 0.303/0.249/0.234 → 0.366/0.326/0.328, spiral 0.487/0.077/0.029 → 0.423/−0.050/−0.054 1/s (stable at 15/25 m/s);
## every other center stays within 3%. Report: docs/research/flight-dynamics/stik-lateral-directional-2026-10-18.
## D10-R5 (2026-10-19): the local law gains the wing-body dihedral couple (wing_body_cl_beta −0.0537). The 10 m/s trim
## is partly in the local regime, so only its three lateral centers move: dutch roll 0.447 → 0.515 Hz, ζ 0.366 → 0.302,
## spiral 0.423 → 0.244 1/s; 15 and 25 m/s are bit-identical. Report: docs/research/flight-dynamics/stik-roll-sideslip-2026-10-19.
## Release-baseline refresh (2026-10-19): accepted FUEL-05f empty-tank balance/inventory geometry and the 62190e6ba
## D11g derivative re-derivation change the Stik's mass properties and mode centers. Current centers were independently
## checked against a manual Air/Aero/Propulsion/RigidBody Jacobian and SciPy eigenvalues at three central-difference
## steps; see the D10-R5 report follow-up. The ±3% regression tolerance is unchanged.
## FWU-38 step 2 (2026-12-17): the local map's rolling response follows the 48-strip map, so the 10 m/s trim (partly in
## the local regime) rolls less damped. Only its lateral centers move, from the same tree before the change: roll τ
## 0.07194 → 0.08318 s (recorded 0.07259273), dutch roll 0.5287 → 0.5439 Hz (recorded 0.53017550), spiral 0.2567 →
## 0.2699 1/s (recorded 0.25744320). 15 and 25 m/s move below 1e-7 relative. Report:
## docs/research/fixed-wing-unification/FWU-38-step2-antisymmetric-map.md.
## FWU-37/FWU-34 Stik family promotion (2026-12-17): body side force, propeller normal force and P-factor, and the
## swirl-free tail wake. The wake at trim thrust raises the dutch roll 17-20 % and the short period 7-8 %; the spiral is
## near neutral at 15 m/s (-0.0388 -> -0.0031 1/s) and stays stable at 25 m/s. D10-R2's criteria still hold
## (test_rudder_authority). Old -> new per value: docs/research/fixed-wing-unification/FWU-stik-family-promotion.md.
## FWU-39/33 Stik round 2 (2026-12-17): the fleet rule's Clb, Clp, Clr, CYp, CYr, D11g's Cnr -0.1376 and CLq 2.358, split
## camber 0.5 (candidate GD). As the study predicted, the spiral becomes stable at 15 m/s (-0.0031 -> -0.0330 1/s) and
## more stable at 25 m/s, and the 25 m/s dutch roll ζ rises 4 %; other centers move below 3 %. D10-R2 still holds.
## Old -> new per value: docs/research/fixed-wing-unification/FWU-stik-round2-landing.md.
## 2026-12-30: the reference Stik got the corrected propeller blade, with less side force at the nose. Only the spiral left
## its band: -0.0330 -> -0.0285 1/s at 15 m/s and -0.0494 -> -0.0463 at 25 m/s. It stays stable.
const BANDS := {
	10.0: [0.97545319, 0.78506936, 0.16825316, 0.06876633, 0.08311647, 0.67047979, 0.31901031, 0.25387418, -10.96238399],
	15.0: [1.42053787, 0.93447148, 0.11103637, 0.21316569, 0.05209733, 0.63407076, 0.32550531, -0.02852728, -14.85523438],
	25.0: [2.30897449, 0.97630046, 0.07086776, 0.62421594, 0.03097625, 0.96133707, 0.32685296, -0.04631503, -24.14897072],
}
const TOL := 0.03
## Short-period damping floor per speed (default 0.5). D11d had to pin 10 m/s at 0.45 (ζ 0.47 with the tail's Cmq at
## 0.28× the oracle); E0a2a's free tail slope brought it back to 0.52, so no speed needs an exception now.
const SHORT_PERIOD_ZETA_FLOOR := {}
## Short-period damping ceiling. D6e-R1's near-neutral margin leaves 15 and 25 m/s just overdamped (ζ 1.04/1.11,
## reported by flight_modes' D8a-R2 branch); the ceiling still catches a damping or stiffness blow-up.
const SHORT_PERIOD_ZETA_CEILING := 1.25

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _near(label: String, got: float, want: float) -> void:
	_check(label, absf(got - want) <= TOL * absf(want), "%.4f vs %.4f" % [got, want])


func _initialize() -> void:
	# Known answer for the eigenvalue machinery: (x+1)(x+2)(x²+2x+5) → −1, −2, −1 ± 2i.
	var ev := L.classify(L.eigenvalues([
		PackedFloat64Array([0, 1, 0, 0]), PackedFloat64Array([0, 0, 1, 0]),
		PackedFloat64Array([0, 0, 0, 1]), PackedFloat64Array([-10, -19, -13, -5])]))
	_check("eigenvalues of a known companion matrix", ev.real.size() == 2 and absf(ev.real[0] + 2.0) < 1e-9 and absf(ev.real[1] + 1.0) < 1e-9
		and absf(ev.oscillatory[0].wn - sqrt(5.0)) < 1e-9 and absf(ev.oscillatory[0].zeta - 1.0 / sqrt(5.0)) < 1e-9, str(ev))
	# D11g: the 5×5 longitudinal block with the lag. (x+3)(x²+2x+5)(x²+x+1) → −3, −1 ± 2i, −0.5 ± 0.866i.
	var ev5 := L.classify(L.eigenvalues([
		PackedFloat64Array([0, 1, 0, 0, 0]), PackedFloat64Array([0, 0, 1, 0, 0]), PackedFloat64Array([0, 0, 0, 1, 0]),
		PackedFloat64Array([0, 0, 0, 0, 1]), PackedFloat64Array([-15, -26, -31, -17, -6])]))
	_check("eigenvalues of a known 5×5 companion matrix", ev5.real.size() == 1 and absf(ev5.real[0] + 3.0) < 1e-9
		and ev5.oscillatory.size() == 2 and absf(ev5.oscillatory[0].wn - sqrt(5.0)) < 1e-9 and absf(ev5.oscillatory[1].wn - 1.0) < 1e-9
		and absf(ev5.oscillatory[1].zeta - 0.5) < 1e-9, str(ev5))

	var model: Dictionary = AircraftData.load_file(Scenarios.AIRCRAFT).model
	for V in BANDS:
		var b: Array = BANDS[V]
		var r := FlightModes.analyze(model, V)
		_check("%.0f m/s: modes found" % V, r.ok, r.get("message", ""))
		if not r.ok:
			continue
		_near("%.0f m/s short period Hz" % V, r.short_period.f_hz, b[0])
		_near("%.0f m/s short period ζ" % V, r.short_period.zeta, b[1])
		_near("%.0f m/s phugoid Hz" % V, r.phugoid.f_hz, b[2])
		_near("%.0f m/s phugoid ζ" % V, r.phugoid.zeta, b[3])
		_near("%.0f m/s roll τ" % V, r.roll_tau, b[4])
		_near("%.0f m/s dutch roll Hz" % V, r.dutch_roll.f_hz, b[5])
		_near("%.0f m/s dutch roll ζ" % V, r.dutch_roll.zeta, b[6])
		_near("%.0f m/s signed spiral eigenvalue" % V, -1.0 / r.spiral_tau, b[7])
		_near("%.0f m/s downwash lag root" % V, r.downwash_lag_root, b[8])
		var lag_rate: float = V / float(model.surfaces.horizontal.downwash_lag_length)
		_check("%.0f m/s: the lag root is real and near −V/l = %.1f (coupled with the short period: 0.7–1.0×)" % [V, -lag_rate],
			r.downwash_lag_root < -0.7 * lag_rate and r.downwash_lag_root > -lag_rate, "%.2f" % r.downwash_lag_root)
		_check("%.0f m/s: oscillatory modes and roll subsidence are damped" % V, r.short_period.zeta > 0 and r.phugoid.zeta > 0 and r.roll_tau > 0 and r.dutch_roll.zeta > 0)
		var floor: float = SHORT_PERIOD_ZETA_FLOOR.get(V, 0.5)
		_check("%.0f m/s: short period well damped (%.2f–%.2f), faster than the dutch roll" % [V, floor, SHORT_PERIOD_ZETA_CEILING],
			r.short_period.zeta > floor and r.short_period.zeta < SHORT_PERIOD_ZETA_CEILING and r.short_period.f_hz > r.dutch_roll.f_hz)

	_time_domain(model)
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


## D11g: the real flight (FlightSession, RK4, lag advanced in _pre_step) from its 15 m/s trim, kicked in w by 0.6 m/s,
## against the linear 9-state model (full Jacobian with the lag) propagated with the same tick. Must agree within 3 % of
## the peak pitch-rate response over 1.5 s; the quasi-static 8-state model (no lag state) is reported for comparison.
func _time_domain(model: Dictionary) -> void:
	var session := FlightSession.new()
	session.setup()
	root.add_child(session)
	session.input_enabled = false
	var lag: int = session.downwash_index()
	var lagged := FlightModes.analyze(model, 15.0)
	var quasi_model := model.duplicate(true)
	quasi_model.surfaces.horizontal.erase("downwash_lag_length")
	var quasi := FlightModes.analyze(quasi_model, 15.0)
	var x_of := func(st: PackedFloat64Array, lag_cl: float) -> PackedFloat64Array:
		var e := M.q_to_euler(st.slice(RB.ATT, RB.ATT + 4))
		return PackedFloat64Array([st[RB.VEL], st[RB.VEL + 1], st[RB.VEL + 2], st[RB.RATE], st[RB.RATE + 1], st[RB.RATE + 2], e[2], e[1], lag_cl])
	var trim: PackedFloat64Array = x_of.call(session.sim.state, session.sim.aux[lag])
	var s: PackedFloat64Array = session.sim.state
	s[RB.VEL + 2] += 0.6
	session.sim.state = s
	var dt := 1.0 / 240.0
	var x9 := PackedFloat64Array()
	var start: PackedFloat64Array = x_of.call(session.sim.state, session.sim.aux[lag])
	for j in 9:
		x9.append(start[j] - trim[j])
	var x8 := x9.slice(0, 8)
	var worst := 0.0
	var worst_quasi := 0.0
	var peak := 0.0
	for i in 360:
		session.sim.step()
		x9 = _rk4(lagged.full_jacobian, x9, dt)
		x8 = _rk4(quasi.full_jacobian, x8, dt)
		var dq: float = session.sim.state[RB.RATE + 1] - trim[4]
		peak = maxf(peak, absf(dq))
		worst = maxf(worst, absf(x9[4] - dq))
		worst_quasi = maxf(worst_quasi, absf(x8[4] - dq))
	session.queue_free()
	print("info 15 m/s w-kick: peak q %.3f rad/s; linear error with the lag state %.2f %%, quasi-static %.1f %%"
		% [peak, 100.0 * worst / peak, 100.0 * worst_quasi / peak])
	_check("15 m/s: the linear model with the lag state predicts the flight's pitch response within 3 % of its peak",
		worst < 0.03 * peak, "%.2f %%" % (100.0 * worst / peak))


func _rk4(a: Array, x: PackedFloat64Array, dt: float) -> PackedFloat64Array:
	var k1 := _times(a, x)
	var k2 := _times(a, _plus(x, k1, 0.5 * dt))
	var k3 := _times(a, _plus(x, k2, 0.5 * dt))
	var k4 := _times(a, _plus(x, k3, dt))
	var out := x.duplicate()
	for j in x.size():
		out[j] += dt / 6.0 * (k1[j] + 2.0 * k2[j] + 2.0 * k3[j] + k4[j])
	return out


func _times(a: Array, x: PackedFloat64Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(x.size())
	for i in x.size():
		var row: PackedFloat64Array = a[i]
		var acc := 0.0
		for j in x.size():
			acc += row[j] * x[j]
		out[i] = acc
	return out


func _plus(x: PackedFloat64Array, k: PackedFloat64Array, h: float) -> PackedFloat64Array:
	var out := x.duplicate()
	for j in x.size():
		out[j] += h * k[j]
	return out
