## GTP-03: estimated Twin Porter admission and equal-drive algebra, not physical validation.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const AircraftData := preload("res://physics/aircraft_data.gd")
const Electric := preload("res://physics/electric_motor.gd")
const Supply := preload("res://physics/electric_supply.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const Aero := preload("res://physics/aero.gd")
const RB := preload("res://physics/rigid_body.gd")

const ID := "guaro3d-twin-porter"
const PACK_ID := "lipo-4s1p-3200-30c-class"
var checks := 0
var failures := 0


func check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label, " ", detail)


func near(label: String, actual: float, expected: float, tolerance := 1e-10) -> void:
	check(label, is_finite(actual) and absf(actual - expected) <= tolerance * maxf(1.0, absf(expected)),
		"actual=%s expected=%s" % [actual, expected])


func _initialize() -> void:
	var models := {}
	check("catalog exposes the experimental aircraft", Catalog.can_fly(ID)
		and Catalog.entry(ID).get("status") == Catalog.EXPERIMENTAL)
	for mode: String in ["ideal", "pack"]:
		var path: String = Catalog.data_for(ID, mode)
		check(mode + " has a source path", not path.is_empty())
		var loaded: Dictionary = AircraftData.load_file(path)
		check(mode + " passes real file admission", loaded.get("ok", false), str(loaded.get("errors", [])))
		if not loaded.get("ok", false):
			continue
		var model: Dictionary = loaded.model
		models[mode] = model
		_check_model(mode, model)
		_check_rate_reference(mode, model)
	if models.has("ideal") and models.has("pack"):
		var ideal: Dictionary = models.ideal
		var finite: Dictionary = models.pack
		check("battery variants keep the same geometry, mass and carrier inertia",
			ideal.reference == finite.reference and ideal.mass_kg == finite.mass_kg
			and ideal.inertia == finite.inertia and ideal.cg_le == finite.cg_le)
		check("battery variants keep the same equivalent motor and propeller",
			ideal.propulsion.motor == finite.propulsion.motor and ideal.propulsion.ct == finite.propulsion.ct
			and ideal.propulsion.cp == finite.propulsion.cp and ideal.propulsion.diameter == finite.propulsion.diameter
			and ideal.propulsion.rotor_inertia == finite.propulsion.rotor_inertia)
		check("ideal and finite modes have distinct admitted sources",
			ideal.propulsion.battery.get("kind") == "fixed_voltage"
			and finite.propulsion.battery.get("kind") == "pack_ecm")
		var battery: Dictionary = finite.propulsion.battery
		check("one 4S 3200 mAh class pack is installed", battery.get("pack_id") == PACK_ID
			and battery.get("series") == 4 and battery.get("parallel") == 1
			and battery.get("mount_inventory_id") == "item_battery_main")
		near("pack mass in admitted model", float(battery.mass_kg), 0.33)
		near("pack capacity", float(battery.rated_capacity_ah), 3.2)
		near("one pack and one auxiliary draw", float(battery.auxiliary_current_a), 0.2)
		_check_candidate_propeller(ideal.propulsion)
	_hand_oracle()
	print("GTP_PHYSICS_%s: %d checks, %d failed" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)


func _check_model(mode: String, model: Dictionary) -> void:
	check(mode + " source identity", model.get("id") == ID)
	# Independent sizing bounds and lift equation using the stated assumed CLmax=1.2.
	# This is an estimated power-off sizing speed, not an observed stall.
	var mass: float = model.mass_kg
	var area: float = model.reference.S
	var span: float = model.reference.b
	check(mode + " finite sizing values", is_finite(mass) and is_finite(area) and is_finite(span)
		and mass > 1.6 and mass < 2.5 and area > 0.30 and area < 0.34 and span > 1.5 and span < 1.7)
	near(mode + " assumed sizing CLmax", float(model.envelope.CL_max), 1.2)
	if mass > 0.0 and area > 0.0:
		var estimated_vs := sqrt(2.0 * mass * 9.80665 / (1.225 * area * float(model.envelope.CL_max)))
		near(mode + " estimated sizing stall speed m/s", estimated_vs, 9.24, 0.005)
	var prop: Dictionary = model.propulsion
	check(mode + " has a centerline electric equivalent", prop.get("kind") == "electric_prop"
		and absf(float(prop.offset[1])) < 1e-12)
	near(mode + " equivalent Kv is unchanged", float(prop.motor.kv_rpm_per_volt), 610.0)
	near(mode + " parallel winding resistance", float(prop.motor.resistance_ohm), 0.144 / 2.0)
	near(mode + " summed no-load current", float(prop.motor.no_load_current_a), 2.0 * 0.792)
	near(mode + " each prop diameter", float(prop.diameter), 0.31)
	near(mode + " two assumed rotor inertias", float(prop.rotor_inertia),
		2.0 * (0.018 * 0.31 * 0.31 / 12.0 + 0.000008))
	# Compare the admitted source against two motors at its actual common bus
	# voltage. The pack supplies its auxiliary load once, not once per motor.
	var source: Dictionary = Propulsion.electric_source_state(5000.0, 0.85, prop)
	check(mode + " equivalent source operates", source.get("ok", false)
		and source.get("mode") == "drive", str(source))
	if source.get("ok", false):
		var single_motor := {kv_rpm_per_volt = 610.0, resistance_ohm = 0.144, no_load_current_a = 0.792}
		var single: Dictionary = Electric.evaluate(5000.0, 0.85, float(source.bus_voltage_v), single_motor)
		check(mode + " single motor at common bus operates", single.get("ok", false), str(single))
		if single.get("ok", false):
			near(mode + " two-motor winding current", float(source.motor_current_a), 2.0 * float(single.motor_current_a))
			near(mode + " two-motor shaft torque", float(source.shaft_torque_nm), 2.0 * float(single.shaft_torque_nm))
			if mode == "pack":
				near(mode + " one shared pack current", float(source.pack_current_a),
					2.0 * float(single.battery_current_a) + 0.2)
			else:
				near(mode + " ideal-bus current", float(source.battery_current_a),
					2.0 * float(single.battery_current_a))
	# Subtract the equivalent spin inertia along its shaft and apply Sylvester's
	# criterion independently of AircraftData's projected-inverse admission test.
	var j: PackedFloat64Array = model.inertia
	var axis: PackedFloat64Array = prop.axis
	var rotor: float = prop.rotor_inertia
	var carrier := PackedFloat64Array([
		j[0] - rotor * axis[0] * axis[0], j[1] - rotor * axis[1] * axis[1],
		j[2] - rotor * axis[2] * axis[2], j[3] - rotor * axis[0] * axis[1],
		j[4] - rotor * axis[0] * axis[2], j[5] - rotor * axis[1] * axis[2]])
	check(mode + " locked carrier inertia remains positive definite", _positive_definite(carrier), str(carrier))


func _check_rate_reference(mode: String, model: Dictionary) -> void:
	# The source builds pitch/yaw rate damping with CG-to-tail arms. The runtime
	# consumes ARP moments and transfers the rate-force wrench to the CG once.
	var ref: Dictionary = model.reference
	var tail: Dictionary = model.surfaces.horizontal
	var fin: Dictionary = model.surfaces.vertical
	var cg: PackedFloat64Array = model.cg_le
	var h_arm: float = float(tail.position[0]) - cg[0]
	var v_arm: float = float(fin.position[0]) - cg[0]
	var tail_share: float = 2.0 * float(tail.free_slope) * float(tail.area) / float(ref.S)
	var expected_cmq_cg: float = -tail_share * pow(h_arm / float(ref.c), 2)
	var fin_share: float = -float(fin.lift_slope) * float(fin.area) / float(ref.S)
	var expected_cnr_cg: float = 2.0 * fin_share * pow(v_arm / float(ref.b), 2) - 0.03
	var air := {alpha = 0.0, beta = 0.0, V = 13.0, qbar = 0.5 * 1.225 * 13.0 * 13.0,
		v_air = PackedFloat64Array([13.0, 0.0, 0.0])}
	var surfaces := {elevator = 0.0, aileron_left = 0.0, aileron_right = 0.0, rudder = 0.0}
	var state := PackedFloat64Array()
	state.resize(RB.RATE + 3)
	var rate := 0.1
	var k := 0.25 * 1.225 * 13.0
	state[RB.RATE + 1] = rate
	var pitch_plus: PackedFloat64Array = Aero._global_loads(state, air, surfaces, model, 1.225)
	state[RB.RATE + 1] = -rate
	var pitch_minus: PackedFloat64Array = Aero._global_loads(state, air, surfaces, model, 1.225)
	var cmq_cg: float = (pitch_plus[4] - pitch_minus[4]) / (2.0 * rate * k * float(ref.S) * pow(float(ref.c), 2))
	near(mode + " pitch-rate wrench uses the CG buildup once", cmq_cg, expected_cmq_cg, 1e-8)
	state[RB.RATE + 1] = 0.0
	state[RB.RATE + 2] = rate
	var yaw_plus: PackedFloat64Array = Aero._global_loads(state, air, surfaces, model, 1.225)
	state[RB.RATE + 2] = -rate
	var yaw_minus: PackedFloat64Array = Aero._global_loads(state, air, surfaces, model, 1.225)
	var cnr_cg: float = (yaw_plus[5] - yaw_minus[5]) / (2.0 * rate * k * float(ref.S) * pow(float(ref.b), 2))
	near(mode + " yaw-rate wrench uses the CG buildup once", cnr_cg, expected_cnr_cg, 1e-8)


func _positive_definite(j: PackedFloat64Array) -> bool:
	if j.size() != 6:
		return false
	for value: float in j:
		if not is_finite(value):
			return false
	var a := j[0]
	var b := j[1]
	var c := j[2]
	var xy := j[3]
	var xz := j[4]
	var yz := j[5]
	var minor := a * b - xy * xy
	var determinant := a * (b * c - yz * yz) - xy * (xy * c - xz * yz) \
		+ xz * (xy * yz - b * xz)
	return a > 0.0 and minor > 0.0 and is_finite(determinant) and determinant > 0.0


func _check_candidate_propeller(prop: Dictionary) -> void:
	# Independently transcribed selected single UIUC DA4052 donor knots. The
	# borrowed propeller is size-extrapolated; equality applies only within the
	# represented J interval, before the shared extrapolation floor is used.
	var donor := [
		[0.0, 0.147316, 0.083534],
		[0.310089, 0.110917, 0.070237],
		[(0.310089 + 0.404985) / 2.0, (0.110917 + 0.091981) / 2.0,
			(0.070237 + 0.064157) / 2.0],
		[0.598630, 0.044121, 0.041793],
		[0.753659, -0.004839, 0.010271],
	]
	var n := 100.0
	var rho := 1.225
	var diameter: float = prop.diameter
	var axis: PackedFloat64Array = prop.axis
	for row: Array in donor:
		var j: float = row[0]
		var ct: float = row[1]
		var cp: float = row[2]
		var speed := j * n * diameter
		var air := PackedFloat64Array([axis[0] * speed, axis[1] * speed, axis[2] * speed])
		var result: PackedFloat64Array = Propulsion.thrust_torque(air, n * 60.0, prop, rho)
		near("candidate advance ratio J=%s" % j, result[2], j)
		near("two donor thrusts J=%s" % j, result[0], 2.0 * ct * rho * n * n * pow(diameter, 4))
		near("two donor torques J=%s" % j, result[1], 2.0 * cp * rho * n * n * pow(diameter, 5) / TAU)


func _hand_oracle() -> void:
	# Synthetic algebra example, not a measurement or a parameter set for this aircraft.
	# Each motor: Kv=900 rpm/V, R=.1 ohm, I0=1 A; common OCV=16 V,
	# Rpack=.02 ohm, auxiliary=.5 A, RPM=6000 and duty=.5.
	var one := {kv_rpm_per_volt = 900.0, resistance_ohm = 0.1, no_load_current_a = 1.0}
	var two := {kv_rpm_per_volt = 900.0, resistance_ohm = 0.05, no_load_current_a = 2.0}
	var pack := {ocv_points = PackedFloat64Array([0.0, 16.0, 1.0, 16.0]), capacity_ah = 3.2,
		resistance_ohm = 0.02, auxiliary_current_a = 0.5}
	var aggregate: Dictionary = Supply.evaluate(6000.0, 0.5, 0.5, pack, two)
	check("synthetic shared-pack operating point admitted", aggregate.get("ok", false), str(aggregate))
	if not aggregate.get("ok", false):
		return
	near("synthetic shared-pack current", float(aggregate.pack_current_a), 12.5757575757576)
	near("synthetic common bus voltage", float(aggregate.bus_voltage_v), 15.7484848484848)
	near("synthetic total motor torque", float(aggregate.shaft_torque_nm), 0.235034875555910)
	near("synthetic pack terminal power", float(aggregate.pack_terminal_power_w), 198.049127640037)
	var single: Dictionary = Electric.evaluate(6000.0, 0.5, aggregate.bus_voltage_v, one)
	check("single motor at common bus admitted", single.get("ok", false), str(single))
	if single.get("ok", false):
		near("two motors share the same bus and add their current", float(aggregate.motor_bus_current_a),
			2.0 * float(single.battery_current_a))
		near("two motors add their torque", float(aggregate.shaft_torque_nm), 2.0 * float(single.shaft_torque_nm))
		near("only one auxiliary load reaches the pack", float(aggregate.pack_current_a),
			2.0 * float(single.battery_current_a) + 0.5)
	# Constant table at J=.4, still inside its interval. Both props are .28 m;
	# n=100/s, rho=1.225, each Ct=.12 and Cp=.05.
	var synthetic_prop := {diameter = 0.28, ct = PackedFloat64Array([0.0, 0.24, 1.0, 0.24]),
		cp = PackedFloat64Array([0.0, 0.10, 1.0, 0.10])}
	var force: PackedFloat64Array = Propulsion.thrust_torque(PackedFloat64Array([11.2, 0.0, 0.0]),
		6000.0, synthetic_prop, 1.225)
	near("synthetic advance ratio", force[2], 0.4)
	near("synthetic total propeller thrust N", force[0], 18.0708864)
	near("synthetic total propeller torque Nm", force[1], 0.335541604604746)
