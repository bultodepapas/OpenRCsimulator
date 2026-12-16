# FWU-31: the Avanti S is the first airplane with a tabulated wing polar, hinged flaps and ground effect together.
# At each flap setting (up, the manual's start and landing angles) and a fixed approach state, the production loads
# must show the image-vortex law: lift at a fixed incidence rises as the wing descends to wheel height, the drag at
# the same lift falls, the reduced tail downwash pitches nose-down, every load stays finite through the stall, and the
# loads equal the no-ground loads byte for byte once the wing is above the fade height (two spans).
# Run: godot --headless --path . --script res://tests/test_avanti_ground_effect.gd
extends SceneTree

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Air := preload("res://physics/air_data.gd")
const Aero := preload("res://physics/aero.gd")
const AD := preload("res://physics/aircraft_data.gd")
const Flaps := preload("res://physics/flaps.gd")
const GroundEffect := preload("res://physics/ground_effect.gd")
const PATH := "res://data/aircraft/sebart_avanti_s_a200.json"
const RHO := 1.225
const SPEED := 22.0 # m/s, about 1.25 Vs clean: an approach speed
const ALPHA_DEG := 4.0
var ZERO_WIND := PackedFloat64Array([0.0, 0.0, 0.0])

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _initialize() -> void:
	var loaded := AD.load_file(PATH)
	_check("the Vantage Jet loads", loaded.ok, str(loaded.get("errors", [])))
	if not loaded.ok:
		quit(1)
		return
	var model: Dictionary = loaded.model
	_check("it declares a wing polar, flaps and ground effect", model.envelope.has("wing_polar") and Flaps.enabled(model)
		and GroundEffect.enabled(model), str(model.keys()))
	var flaps_deg := [0.0, float(model.flaps.max_angle_deg) * float(model.flaps.takeoff_fraction), float(model.flaps.max_angle_deg)]
	for flap: float in flaps_deg:
		_setting(model, flap)
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func _state(h: float, alpha: float) -> PackedFloat64Array:
	return RB.make_state(M.v3(0.0, 0.0, -h), M.v3(SPEED * M.cos_(alpha), 0.0, SPEED * M.sin_(alpha)),
		M.q_from_euler(0.0, alpha, 0.0), M.v3(0.0, 0.0, 0.0))


func _wind_axes(loads: PackedFloat64Array, alpha: float) -> Dictionary:
	var ca := M.cos_(alpha)
	var sa := M.sin_(alpha)
	return {L = -loads[2] * ca + loads[0] * sa, D = -loads[0] * ca - loads[2] * sa, My = loads[4]}


func _finite(loads: PackedFloat64Array) -> bool:
	for value in loads:
		if not is_finite(value):
			return false
	return loads.size() == 6


func _setting(model: Dictionary, flap_deg: float) -> void:
	var tag := "flap %.0f°" % flap_deg
	var d := {aileron_left = 0.0, aileron_right = 0.0, elevator = 0.0, rudder = 0.0, flap = deg_to_rad(flap_deg)}
	var alpha := deg_to_rad(ALPHA_DEG)
	var b: float = model.reference.b
	var S: float = model.reference.S
	var c: float = model.reference.c
	var wheel: float = model.landing_gear.contacts[0].position[2] # CG height on the uncompressed main wheels
	var arp_above_cg: float = float(model.reference.arp_le[2]) - float(model.cg_le[2])
	var high := _state(30.0, alpha)
	var air := Air.compute(high, ZERO_WIND, RHO) # velocities only: the same air at every height
	var free_loads := Aero.loads(high, air, d, model, RHO)
	var free: Dictionary = _wind_axes(free_loads, alpha)
	_check("%s: 30 m above the ground the loads equal the no-ground loads exactly" % tag,
		Aero.loads(high, air, d, model, RHO, NAN, 0.0).to_byte_array() == free_loads.to_byte_array())
	var reach: float = GroundEffect.reach(model)
	var at_reach := _state(reach, alpha)
	_check("%s: at the reach height (two spans plus the strip offsets, %.3f m) no factor applies and the loads are exact" % [tag, reach],
		GroundEffect.factors(at_reach, model, 0.0).is_empty()
		and Aero.loads(at_reach, air, d, model, RHO, NAN, 0.0).to_byte_array() == Aero.loads(at_reach, air, d, model, RHO).to_byte_array())
	var monotone := true
	var finite := true
	var previous: float = free.L
	var at_wheels := {}
	for h: float in [2.0 * b, 1.5 * b, b, 0.5 * b, 0.3 * b, 0.2 * b, wheel]:
		var s := _state(h, alpha)
		var loads := Aero.loads(s, air, d, model, RHO, NAN, 0.0)
		finite = finite and _finite(loads)
		var w: Dictionary = _wind_axes(loads, alpha)
		monotone = monotone and w.L >= previous - 1e-9
		previous = w.L
		var factors := GroundEffect.factors(s, model, 0.0)
		print("info %s CG %.3f m (ARP h/b %.3f): σ_mean %.4f σ_ε %.4f, L/L∞ %.4f, D/D∞ %.4f, ΔCm %+.4f"
			% [tag, h, (h + arp_above_cg) / b, factors[factors.size() - 2] if not factors.is_empty() else 1.0,
			factors[factors.size() - 1] if not factors.is_empty() else 1.0, w.L / free.L, w.D / free.D, (w.My - free.My) / (air.qbar * S * c)])
		if h == wheel:
			at_wheels = {L = w.L / free.L, dCm = (w.My - free.My) / (air.qbar * S * c), hb = (h + arp_above_cg) / b}
	_check("%s: fixed α %.0f°: lift rises monotonically as the wing descends" % [tag, ALPHA_DEG], monotone)
	_check("%s: at wheel height the wing gains 3–35 %% lift at the same α" % tag, at_wheels.L > 1.03 and at_wheels.L < 1.35,
		"L/L∞ %.4f at ARP h/b %.3f" % [at_wheels.L, at_wheels.hb])
	var elevator_deg: float = rad_to_deg(-float(at_wheels.dCm) / float(model.aero.Cmde))
	_check("%s: at wheel height the reduced tail downwash pitches nose-down, worth 0.5–8° of up-elevator" % tag,
		at_wheels.dCm < 0.0 and elevator_deg < -0.5 and elevator_deg > -8.0, "ΔCm %.4f = %.2f° elevator (+ = trailing edge down)" % [at_wheels.dCm, elevator_deg])
	# The same lift at wheel height needs less α, and then less drag: the induced drag falls.
	var lo: float = alpha - deg_to_rad(6.0)
	var hi: float = alpha
	var same := {}
	for i in 80:
		var a: float = 0.5 * (lo + hi)
		var s := _state(wheel, a)
		var sair := Air.compute(s, ZERO_WIND, RHO)
		var w: Dictionary = _wind_axes(Aero.loads(s, sair, d, model, RHO, NAN, 0.0), sair.alpha)
		if w.L > free.L:
			hi = a
		else:
			lo = a
		same = {L = w.L, D = w.D, alpha = a}
	var induced: float = float(model.aero.k_induced) * pow(free.L / (air.qbar * S), 2.0) * air.qbar * S
	_check("%s: at wheel height and the same lift the drag is lower" % tag,
		absf(same.L - free.L) < 1e-6 * free.L and same.D < free.D,
		"D/D∞ %.4f at α %.2f° instead of %.1f°; drag saved %.3f N = %.0f %% of the free-air k·CL² drag %.3f N"
		% [same.D / free.D, rad_to_deg(same.alpha), ALPHA_DEG, free.D - same.D, 100.0 * (free.D - same.D) / induced, induced])
	# Through the stall and both signs of α at wheel height: nothing may be non-finite.
	for alpha_deg in range(-12, 41, 2):
		var s := _state(wheel, deg_to_rad(alpha_deg))
		finite = finite and _finite(Aero.loads(s, Air.compute(s, ZERO_WIND, RHO), d, model, RHO, NAN, 0.0))
	_check("%s: every load is finite from two spans to the wheels and from −12° to 40° α at wheel height" % tag, finite)
