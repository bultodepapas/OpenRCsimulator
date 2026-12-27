# Starting conditions for the simulation. 64-bit floats only (guarded).
# Mass and inertia come from the aircraft data file (ROADMAP D1, app/data/aircraft/).
extends RefCounted

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Trim := preload("res://physics/trim.gd")

const AIRCRAFT := "res://data/aircraft/jensen_ugly_stik_60.json"

## C6: thrown across the pilot's view. 60 m north, 40 m to the west, 30 m up, heading east at 15 m/s.
## With gravity only (no lift until Phase D) it is a ballistic arc: ~2.5 s to the ground.
static func throw_across_view() -> PackedFloat64Array:
	return RB.make_state(M.v3(60.0, -40.0, -30.0), M.v3(15.0, 0.0, 0.0), M.q_from_euler(PI / 2.0, 0.0, 0.0), M.v3(0.0, 0.0, 0.0))



## D4: trimmed power-off glide across the pilot's view (no engine until D5). Same place and heading as the throw.
## Returns the Trim result; its pitch_command is the elevator trim the pilot needs (like a radio trim tab).
static func trimmed_glide_across_view(model: Dictionary, g: float, throws: Dictionary, speed := 15.0, rho: float = 1.225, engine_charge_ratio: float = 1.0) -> Dictionary:
	var t := Trim.solve("glide", speed, model, g, throws, rho, engine_charge_ratio)
	if t.ok:
		# Keep the historical power-off scenario's launch bytes for powered aircraft.
		var beta: float = t.beta if Trim.Propulsion.is_absent(model.propulsion) else 0.0
		t.state = Trim.state_for(speed, t.alpha, t.gamma, PI / 2.0, M.v3(60.0, -40.0, -30.0), beta, float(t.get("bank", 0.0)))
	return t


## D5: trimmed LEVEL flight across the pilot's view with the engine running (throttle, elevator, aileron and rudder
## trims solved on six axes, like a well-trimmed real airplane). Same place and heading as the throw.
static func trimmed_level_across_view(model: Dictionary, g: float, throws: Dictionary, speed := 15.0, rho: float = 1.225, engine_charge_ratio: float = 1.0) -> Dictionary:
	var t := Trim.solve("level", speed, model, g, throws, rho, engine_charge_ratio)
	# X8-03: a rudderless trim carries its bank angle; wings-level trims have none.
	t.state = Trim.state_for(speed, t.alpha, t.gamma, PI / 2.0, M.v3(60.0, -40.0, -30.0), t.beta, float(t.get("bank", 0.0)))
	return t
