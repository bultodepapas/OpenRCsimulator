# DR-04a (foundation slice): rung one of the drone plan's fidelity ladder (docs/plans/drone-racing.md §4.1):
# per-rotor quadratic thrust and torque calibrated at the static bench point, T = c_T·ω², Q = c_Q·ω², with the
# control literature's linear rotor drag F_h = −k_h·ω·V_p as the small-advance-ratio in-plane force. No inflow,
# vortex-ring, ground-effect or blade-element terms: those are DR-04 proper on the shared HELI-04 law.
# `quadratic-advance-v1` multiplies the same static thrust and torque by measured functions of the air speed through
# and across the disc (docs/research/drone-racing/propeller-advance-trial-2026-12-25.md). Both factors are exactly 1
# in still air, so the static bench point, hover and the actuator map keep their values.
# Frames: body FRD about the CG; every rotor's positive-thrust axis is a = [0, 0, −1] (up); `spin` is +1 for a
# rotor turning counter-clockwise viewed from above and its reaction torque on the body has the sign of −spin
# about a. 64-bit floats only.
extends RefCounted

const M := preload("res://physics/math3d.gd")

const LAW_STATIC := "quadratic-static-v1"
const LAW_ADVANCE := "quadratic-advance-v1"
## Layout of the prepared advance table (advance_table). An empty table is the static law.
const A_PER_SPEED := 0 # 2π/(D·J0): x = A_PER_SPEED·V/ω is the advance ratio over its zero-thrust value J0
const A_THRUST_SLOPE := 1
const A_THRUST_CROSS := 2
const A_TORQUE_SLOPE := 3
const A_TORQUE_CURVATURE := 4
const A_DESCENT_LOSS := 5
const A_HOVER_INFLOW := 6 # induced hover speed per shaft speed, sqrt(k_T/(2·ρ0·A)), m
## Largest arguments the tests cover. Faster air counts as the limit, so no factor is extrapolated.
const CLIMB_LIMIT := 1.1
const CROSS_LIMIT := 1.0
const DESCENT_LIMIT := 2.9
const OBLIQUE_LIMIT := 0.3
## Descent shape in units of the hover inflow speed: the loss is greatest at 1, then thrust grows with the slope
## DESCENT_GROWTH after a bend of width DESCENT_BEND; air that also crosses the disc removes the loss.
const DESCENT_GROWTH := 0.7
const DESCENT_BEND := 0.4
const OBLIQUE_GAIN := 0.28
const STANDARD_DENSITY := 1.225


## Table of the advance law for one rotor, or an empty array when `rotor_law` has no advance block (static law).
static func advance_table(rotor_law: Dictionary, diameter_m: float) -> PackedFloat64Array:
	var advance: Dictionary = rotor_law.get("advance", {})
	if advance.is_empty():
		return PackedFloat64Array()
	var area: float = 0.25 * PI * diameter_m * diameter_m
	return PackedFloat64Array([TAU / (diameter_m * float(advance.zero_thrust_advance)), advance.thrust_slope,
		advance.thrust_crossflow, advance.torque_slope, advance.torque_curvature, advance.descent_loss,
		sqrt(float(rotor_law.thrust_coefficient_n_s2) / (2.0 * STANDARD_DENSITY * area))])


## Thrust over static thrust at the same shaft speed. `axial` is the hub's speed through the air along the thrust
## axis (positive climbing), `cross` its speed across the disc (m/s), `omega` > 0.
static func thrust_factor(omega: float, axial: float, cross: float, table: PackedFloat64Array) -> float:
	var y: float = minf(table[A_PER_SPEED] * cross / omega, CROSS_LIMIT)
	var across: float = table[A_THRUST_CROSS] * y * y
	if axial >= 0.0:
		var x: float = minf(table[A_PER_SPEED] * axial / omega, CLIMB_LIMIT)
		var a: float = table[A_THRUST_SLOPE]
		return 1.0 - a * x - (1.0 - a) * x * x + across
	var inflow: float = table[A_HOVER_INFLOW] * omega
	var s: float = minf(-axial / inflow, DESCENT_LIMIT)
	var entry: float = minf(s, 1.0)
	var past: float = maxf(s - 1.0, 0.0)
	return 1.0 - table[A_DESCENT_LOSS] * entry * entry * (3.0 - 2.0 * entry) \
		+ DESCENT_GROWTH * past * past / (past + DESCENT_BEND) \
		+ minf(OBLIQUE_GAIN * s * cross / inflow, OBLIQUE_LIMIT) + across


## Torque over static torque at the same shaft speed; tests in descent stay within a tenth of the static value or so,
## and it is held there.
static func torque_factor(omega: float, axial: float, table: PackedFloat64Array) -> float:
	if axial <= 0.0:
		return 1.0
	var x: float = minf(table[A_PER_SPEED] * axial / omega, CLIMB_LIMIT)
	return 1.0 + table[A_TORQUE_SLOPE] * x + table[A_TORQUE_CURVATURE] * x * x


## Body loads of one rotor about the CG: {force: float64[3], moment: float64[3], thrust, torque}.
## `hub` is the hub position from the CG in FRD; `v_air` the CG air velocity in FRD; `rates` the body rates.
## `omega_dot` adds the inertial reaction of the rotor's own acceleration about the thrust axis (drone plan §4.6).
static func loads(omega: float, spin: float, hub: PackedFloat64Array, v_air: PackedFloat64Array,
		rates: PackedFloat64Array, omega_dot: float, rotor: Dictionary) -> Dictionary:
	var c_t: float = float(rotor.thrust_coefficient_n_s2)
	var c_q: float = float(rotor.torque_coefficient_n_m_s2)
	var k_h: float = float(rotor.rotor_drag_n_s2_per_m)
	var inertia: float = float(rotor.inertia_kg_m2)
	var thrust: float = c_t * omega * omega
	var torque: float = c_q * omega * omega
	# Air velocity at the hub: the CG air velocity plus the rotation sweep.
	var v_hub: PackedFloat64Array = M.velocity_at_point(v_air, rates, hub)
	var advance: PackedFloat64Array = rotor.get("advance", PackedFloat64Array())
	if not advance.is_empty() and omega > 0.0:
		thrust *= thrust_factor(omega, -v_hub[2], sqrt(v_hub[0] * v_hub[0] + v_hub[1] * v_hub[1]), advance)
		torque *= torque_factor(omega, -v_hub[2], advance)
	var force: PackedFloat64Array = M.v3(-k_h * omega * v_hub[0], -k_h * omega * v_hub[1], -thrust)
	var moment: PackedFloat64Array = M.cross(hub, force)
	# Reaction of the aerodynamic torque and of the rotor's inertial acceleration, both about a = [0, 0, −1].
	moment[2] += spin * torque + spin * inertia * omega_dot
	return {force = force, moment = moment, thrust = thrust, torque = torque}


## Hover rotor speed of n identical rotors carrying weight m·g: ω_h = sqrt(m·g / (n·c_T)).
static func hover_speed(mass_kg: float, gravity: float, rotor_count: int, rotor: Dictionary) -> float:
	return sqrt(mass_kg * gravity / (float(rotor_count) * float(rotor.thrust_coefficient_n_s2)))
