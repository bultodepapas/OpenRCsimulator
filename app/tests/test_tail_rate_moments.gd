## BG-05e. In attached axial flight the tail rate force acts through the
## tail's own arm about the CG. The fin also has a residual body yaw term.
## FWU-39: the Turbo Lumber builds Cmq and Cnr about the CG and transfers them to
## its reference point; its residual yaw damping is the wing profile term -CD0/3.
extends SceneTree

const Data := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const RB := preload("res://physics/rigid_body.gd")
const RHO := 1.225
const RATE := 0.1
var failures := 0


func _initialize() -> void:
	for file: String in ["big_gasser_123", "extra_300_electric", "battery/extra_300_electric_pack",
			"guaro3d_twin_porter", "battery/guaro3d_twin_porter_pack",
			"turbo_lumber_evolution", "battery/turbo_lumber_evolution_4s_pack"]:
		var data := Data.load_file("res://data/aircraft/" + file + ".json")
		if not data.ok:
			failures += 1
			printerr(file, " ", data.errors)
			continue
		for speed: float in [13., 22.]:
			_check(file, data.model, speed)
	print("Tail rate moments: ", failures, " failed")
	quit(1 if failures else 0)


func _check(file: String, model: Dictionary, speed: float) -> void:
	var state := PackedFloat64Array()
	state.resize(RB.SIZE)
	state[RB.VEL] = speed
	state[RB.ATT] = 1.
	var air := {alpha = 0., beta = 0., V = speed, qbar = .5*RHO*speed*speed, v_air = state.slice(RB.VEL, RB.ATT)}
	var neutral := {aileron_left = 0., aileron_right = 0., elevator = 0., rudder = 0.}
	for yaw in [false, true]:
		var tail: Dictionary = model.surfaces.vertical if yaw else model.surfaces.horizontal
		var arm: float = tail.position[0] - model.cg_le[0]
		var slope: float = tail.lift_slope if yaw else tail.free_slope
		# Signed half difference at +/- RATE removes steady lift and drag.
		var index := RB.RATE + (2 if yaw else 1)
		state[index] = RATE
		var plus := Aero.loads(state, air, neutral, model, RHO)
		state[index] = -RATE
		var minus := Aero.loads(state, air, neutral, model, RHO)
		state[index] = 0.
		var force := 1 if yaw else 2
		var moment := 5 if yaw else 4
		var delta_f := .5*(plus[force] - minus[force])
		var delta_m := .5*(plus[moment] - minus[moment])
		# Local incidence increment = rate * tail arm / airspeed.
		var expected: float = air.qbar * tail.area * slope * RATE * arm / speed
		var body_cnr: float = -float(model.aero.CD0) / 3. if file.contains("turbo_lumber") else -.03
		var body: float = body_cnr * air.qbar * model.reference.S * model.reference.b ** 2 * RATE / (2.*speed) if yaw else 0.
		if not (absf(delta_f - (expected if yaw else -expected)) < 1.e-9 and absf(delta_m - (body - expected*arm)) < 1.e-9):
			failures += 1
			printerr(file, " yaw=", yaw, " V=", speed, " F=", delta_f, " M=", delta_m, " expected M=", body - expected*arm)
