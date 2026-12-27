# Starting conditions for the simulation. 64-bit floats only (guarded).
# Mass and inertia come from the aircraft data file (ROADMAP D1, app/data/aircraft/).
extends RefCounted

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Trim := preload("res://physics/trim.gd")
const Wind := preload("res://physics/wind_config.gd")

const AIRCRAFT := "res://data/aircraft/jensen_ugly_stik_60.json"

## SG-05. One estimated throw on the flat training field. The helper grips below the CG,
## eight metres north of the pilot. Body pitch (7°) and ground path (3°) are independent.
## This is a ground velocity. The normal force evaluation subtracts wind at each stage.
const TRAINER_THROW := "glider_trainer_estimated_release_v1"


static func trainer_throw(model: Dictionary, weather: Dictionary) -> Dictionary:
	if model.get("id") != "glider_trainer" or not Trim.Propulsion.is_absent(model.propulsion) \
			or not model.has("intended_hull_support") or model.glide_speed != 10.0:
		return {ok = false, message = "No release profile for this glider."}
	if weather.format != Wind.FORMAT or weather.speed_mps > 1.5 \
			or weather.gust_mps != 0.0 or weather.gust_up_mps != 0.0:
		return {ok = false, message = "Trainer throw requires steady wind up to 1.5 m/s."}
	var state := Trim.state_for(10.5, deg_to_rad(4.0), deg_to_rad(3.0), PI / 2.0, M.v3(8.0, 0.0, -1.7))
	var attitude := state.slice(RB.ATT, RB.ATT + 4)
	var hull: PackedFloat64Array = model.crash_hull
	for i in range(0, hull.size(), 3):
		var point := M.q_rotate(attitude, hull.slice(i, i + 3))
		if state[RB.POS + 2] + point[2] >= 0.0:
			return {ok = false, message = "Trainer release intersects the ground."}
	return {ok = true, state = state}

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
