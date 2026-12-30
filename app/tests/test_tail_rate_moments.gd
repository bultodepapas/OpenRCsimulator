## BG-05e. In attached axial flight the tail rate force acts through the
## tail's own arm about the CG. The fin also has a residual body yaw term.
## FWU-39: the Turbo Lumber builds Cmq and Cnr about the CG and transfers them to
## its reference point; its residual yaw damping is the wing profile term -CD0/3.
## FWU-48: the wing's share turns with the wind, so it is checked in stability axes.
extends SceneTree

const Data := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const RB := preload("res://physics/rigid_body.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const WingRates := preload("res://tests/wing_rate_terms.gd")
const RHO := 1.225
const RATE := 0.1
## Speed whose lift each generator used for the wing's yaw terms. The others use the start speed.
const REFERENCE_SPEED := {"extra_300_electric": 14.0, "guaro3d_twin_porter": 14.0}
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
	var tails := 0
	for entry in Catalog.airplane_flyable_entries():
		var data := Data.load_file(entry.data)
		if not data.ok:
			failures += 1
			printerr(entry.id, " ", data.errors)
			continue
		if data.model.surfaces.has("tailless"):
			continue
		_check_arms(entry.id, data.model)
		_check_transfer(entry.id, data.model)
		tails += 1
	print("Tail rate moments: ", tails, " conventional installations, ", failures, " failed")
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
		var moment_ok := true
		if yaw:
			# The Turbo Lumber has only the wing's profile drag; the others share an estimated -0.03 between wing and fuselage.
			var lumber := file.contains("turbo_lumber")
			var wing_cnr: float = -float(model.aero.CD0) / (3. if lumber else 4.)
			var at: float = REFERENCE_SPEED.get(file.get_file().trim_suffix("_pack"), model.start_speed)
			var wing := WingRates.in_stability_axes(model, at, 0. if lumber else -.03 - wing_cnr)
			moment_ok = absf(wing.cnr - wing_cnr) < 1.e-9 and absf(wing.clr - wing.cl / 4.) < 1.e-9
			if not moment_ok:
				printerr(file, " wing Cnr=", wing.cnr, " expected ", wing_cnr, " Clr=", wing.clr, " expected ", wing.cl / 4.)
		else:
			moment_ok = absf(delta_m + expected*arm) < 1.e-9
		if not (absf(delta_f - (expected if yaw else -expected)) < 1.e-9 and moment_ok):
			failures += 1
			printerr(file, " yaw=", yaw, " V=", speed, " F=", delta_f, " M=", delta_m)


## FWU-39. At a given point, translation alone must reproduce the load due to
## translation plus rotation. Use the geometry directly, independent of Cnr.
func _check_arms(id: String, model: Dictionary) -> void:
	var zero := PackedFloat64Array([0., 0., 0.])
	var d := {elevator = 0., rudder = 0.}
	for name in ["horizontal", "vertical"]:
		var tail: Dictionary = model.surfaces[name]
		var x: float = model.cg_le[0] - tail.position[0]
		var y: float = tail.position[1] - model.cg_le[1]
		var z: float = model.cg_le[2] - tail.position[2]
		for beta in [-0.2, 0., 0.2]:
			var v := PackedFloat64Array([model.start_speed * cos(beta), model.start_speed * sin(beta), 1.])
			for roll in [-1.5, 1.5]:
				var rates := PackedFloat64Array([roll, 0., 0.])
				var local := PackedFloat64Array([v[0], v[1] - roll*z, v[2] + roll*y])
				var load_at_tail := Aero.tail_surface_load(local, zero, d, model, name, tail.area, zero, zero, RHO)
				var actual := Aero.tail_surface_load(v, rates, d, model, name, tail.area, zero, zero, RHO)
				var fx := load_at_tail[0]
				var fy := load_at_tail[1]
				var fz := load_at_tail[2]
				var expected := PackedFloat64Array([fx, fy, fz, y*fz-z*fy, z*fx-x*fz, x*fy-y*fx])
				for i in 6:
					if not is_finite(actual[i]) or not is_finite(expected[i]) or absf(actual[i] - expected[i]) > 1.e-10:
						failures += 1
						printerr(id, " ", name, " roll=", roll, " beta=", beta, " component=", i)


## The published attached rates live at the ARP. Isolate each by reversing
## the body rate, then transfer the wind-axis side force to the CG once.
func _check_transfer(id: String, m: Dictionary) -> void:
	var ref: Dictionary = m.reference
	var speed: float = m.start_speed
	var arm_x: float = m.cg_le[0] - ref.arp_le[0]
	var arm_y: float = ref.arp_le[1] - m.cg_le[1]
	var arm_z: float = m.cg_le[2] - ref.arp_le[2]
	var scale: float = 0.25 * RHO * speed * ref.S * ref.b * RATE
	var d := {aileron_left = 0., aileron_right = 0., elevator = 0., rudder = 0.}
	for beta: float in [-0.01, 0.0, 0.01]:
		var v := PackedFloat64Array([speed*cos(beta), speed*sin(beta), 0.0])
		var air := {alpha = 0., beta = beta, V = speed, qbar = 0.5*RHO*speed*speed, v_air = v}
		var state := PackedFloat64Array([0, 0, -100, v[0], v[1], 0, 1, 0, 0, 0, 0, 0, 0])
		for axis in [0, 2]:
			var suffix := "p" if axis == 0 else "r"
			state[RB.RATE + axis] = RATE
			var plus := Aero.loads(state, air, d, m, RHO)
			state[RB.RATE + axis] = -RATE
			var minus := Aero.loads(state, air, d, m, RHO)
			state[RB.RATE + axis] = 0.0
			var side: float = scale * m.aero["CY" + suffix]
			var fx := -side * sin(beta)
			var fy := side * cos(beta)
			var mx: float = scale * ref.b * m.aero["Cl" + suffix] - arm_z * fy
			var mz: float = scale * ref.b * m.aero["Cn" + suffix] + arm_x * fy - arm_y * fx
			var expected := PackedFloat64Array([fx, fy, 0, mx, arm_z * fx, mz])
			for i in 6:
				var error := 0.5 * (plus[i] - minus[i]) - expected[i]
				if not is_finite(error) or absf(error) > 1e-9:
					failures += 1
					printerr(id, " ", suffix, " beta=", beta, " component=", i, " error=", error)
