## FWU-03. Short free response from negative incidence in still air.
## Integrate the aerodynamic work and inertial impulses alongside the body.
## The test holds mass fixed and excludes propulsion, terrain and wake lag.
extends SceneTree

const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const Data := preload("res://physics/aircraft_data.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const RK := preload("res://physics/integrator.gd")
const NEUTRAL := {elevator = 0.0, rudder = 0.0, aileron_left = 0.0, aileron_right = 0.0}
const G := 9.80665
const RHO := 1.225
const CASES := {"stik-glow-61fx-2t": -11.0, "jensen-das-ugly-stik-60": -11.0,
	"guaro3d-twin-porter": -11.0, "turbo-lumber-evolution": -13.25, "big-gasser-123": -11.0}


func _initialize() -> void:
	var failures := 0
	for id: String in CASES:
		var data := Data.load_file(Catalog.data_for(id, "ideal"))
		if not data.ok or not _case(id, data.model, deg_to_rad(CASES[id])):
			failures += 1
			printerr("FAIL ", id)
	print("FWU-03 negative incidence: %d cases, %d failed" % [CASES.size(), failures])
	quit(1 if failures else 0)


# NED linear momentum, angular momentum about the mass centre and total mechanical energy.
func _budget(s: PackedFloat64Array, model: Dictionary) -> PackedFloat64Array:
	var q := s.slice(RB.ATT, RB.RATE)
	var v := s.slice(RB.VEL, RB.ATT)
	var omega := s.slice(RB.RATE, RB.SIZE)
	var h := RB.inertia_mul(model.inertia, omega)
	var result := M.scale(M.q_rotate(q, v), model.mass_kg)
	result.append_array(M.q_rotate(q, h))
	result.append(model.mass_kg * (0.5 * M.dot(v, v) - G * s[2]) + 0.5 * M.dot(omega, h))
	return result


func _stage(s: PackedFloat64Array, model: Dictionary, inverse: PackedFloat64Array) -> PackedFloat64Array:
	var body := s.slice(0, RB.SIZE)
	var air := Air.compute(body, M.v3(0, 0, 0), RHO)
	var loads := Aero.loads(body, air, NEUTRAL, model, RHO)
	var force := loads.slice(0, 3)
	var moment := loads.slice(3, 6)
	var rate := RB.derivative(body, model.mass_kg, model.inertia, inverse, force, moment, G)
	var q := body.slice(RB.ATT, RB.RATE)
	rate.append_array(M.add(M.q_rotate(q, force), M.v3(0, 0, G * model.mass_kg)))
	rate.append_array(M.q_rotate(q, moment))
	rate.append(M.dot(force, air.v_air) + M.dot(moment, body.slice(RB.RATE)))
	return rate


func _case(id: String, model: Dictionary, alpha: float) -> bool:
	var zero := M.v3(0, 0, 0)
	var start := RB.make_state(M.v3(0, 0, -100), M.v3(20*cos(alpha), 0, 20*sin(alpha)), M.q_identity(), zero)
	var initial := _budget(start, model)
	start.resize(RB.SIZE + initial.size())
	var derivative := _stage.bind(model, RB.inertia_inverse(model.inertia))
	var pitch_rates := PackedFloat64Array()
	var valid := true
	for hz: int in [240, 480, 960]:
		var s := start.duplicate()
		for step in range(roundi(0.05 * hz)): # common endpoint at 50 ms
			s = RK.rk4_step(s, 1.0 / hz, derivative)
		var final := _budget(s, model)
		var error := PackedFloat64Array()
		for i in initial.size():
			error.append(final[i] - initial[i] - s[RB.SIZE + i])
		var dp := M.norm(error.slice(0, 3))
		var dh := M.norm(error.slice(3, 6))
		var de := absf(error[6])
		pitch_rates.append(s[RB.RATE + 1])
		print("%s %d Hz q=%.10f rad/s, work=%.6f J, errors %s Ns, %s Nms, %s J" %
			[id, hz, pitch_rates[-1], s[-1], String.num_scientific(dp), String.num_scientific(dh), String.num_scientific(de)])
		valid = valid and s[-1] < 0.0 and dp < 1e-6 and dh < 1e-7 and de < 1e-5
	var coarse := absf(pitch_rates[1] - pitch_rates[0])
	var fine := absf(pitch_rates[2] - pitch_rates[1])
	return valid and fine < maxf(coarse, 1e-10) and fine < 1e-4
