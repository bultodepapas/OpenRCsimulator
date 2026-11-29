# NK-8c: the exhaust smoke's propeller wash for an accepted tick (v2 profiles). The native stage answers the slipstream
# speed for the endpoint it just published (FlightSession.published_endpoint_wash); otherwise reference_speed()
# evaluates it, and stays its specification. Read-only: nothing here reaches the simulation.
extends RefCounted

const Air := preload("res://physics/air_data.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const Slipstream := preload("res://physics/slipstream.gd")
const Frames := preload("res://render/frames.gd")
const RB := preload("res://physics/rigid_body.gd")

## The wash is clamped to this speed (m/s).
const MAX_WASH_MPS := 30.0


## Slipstream.wake(...).w for `state` at `time_s` and `rpm`: the native answer when the session publishes it, else
## reference_speed().
static func speed(session: Node, prop: Dictionary, state: PackedFloat64Array, rpm: float, time_s: float) -> float:
	var native: PackedFloat64Array = session.published_endpoint_wash(state, time_s, rpm) \
		if session.has_method(&"published_endpoint_wash") else PackedFloat64Array()
	if native.size() == 1:
		return native[0]
	return reference_speed(session, prop, state, rpm, time_s)


## The specification: datum air (no aerodynamic station receipts), the propeller's thrust and torque, the wake's w.
static func reference_speed(session: Node, prop: Dictionary, state: PackedFloat64Array, rpm: float, time_s: float) -> float:
	var air: Dictionary = Air.compute(state, session.wind_at(time_s, state), session.air_density(state))
	var rho: float = session.air_density(state)
	var output: PackedFloat64Array = Propulsion.thrust_torque(air.v_air, rpm, prop, rho)
	var flow: Dictionary = Slipstream.wake(air.v_air, output[0], output[1], prop, rho)
	return float(flow.w)


## The render-axes wash vector of speed `w` along the propeller axis of `state`'s attitude.
static func vector(prop: Dictionary, state: PackedFloat64Array, w: float) -> Vector3:
	var axis: PackedFloat64Array = Propulsion.axis(prop)
	var rotation := Frames.quat_to_render(state.slice(RB.ATT, RB.ATT + 4))
	return rotation * Vector3(-axis[1], axis[2], axis[0]) * clampf(w, 0.0, MAX_WASH_MPS)
