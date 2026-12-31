## RCB-04. Estimated Manta 720 drives, evaluated at each body stage.
## SI except RPM, temperature in Celsius, pack Ah and tank mL. All constants
## are synthetic design estimates. The caller owns the accepted empty boundary.
extends RefCounted

const M := preload("res://physics/math3d.gd")
const Motor := preload("res://physics/electric_motor.gd")
const Carb := preload("res://physics/glow/carburetor.gd")
const SHAFT_INERTIA := 0.000009
const ENGINE_INERTIA := 0.000015
const AMBIENT := 22.0
const MOTOR := 4
const ESC := 5
const PACK := 6
const CRANK := 7
const USAGE := 8
const FILTER_S := 5.0
const SIZE := 9

const KV := 1300.0
const WINDING_R := 0.070
const ESC_R := 0.005
const CURRENT_LIMIT := 26.0
const RPM := 60.0 / TAU


static func initial(spec: Dictionary) -> PackedFloat64Array:
	return PackedFloat64Array([0.0, 0.0, spec["fill"], 0.0, AMBIENT, AMBIENT, AMBIENT, 0.0, 0.0])


static func valid(c: PackedFloat64Array, spec: Dictionary) -> bool:
	# The hull can append two fuel-motion states, validated by its own law.
	if c.size() != SIZE and c.size() != SIZE + 2:
		return false
	for value in c:
		if not is_finite(value):
			return false
	for i in [MOTOR, ESC, PACK]:
		if c[i] < 0.0 or c[i] > 200.0:
			return false
	return c[0] >= 0.0 and c[0] <= 4000.0 and c[2] >= 0.0 and c[2] <= 1.0 and c[3] >= 0.0 \
			and c[CRANK] >= 0.0 and c[CRANK] <= 4000.0 and (spec.nitro or c[CRANK] == 0.0) \
			and c[USAGE] >= 0.0 and c[USAGE] <= 1.0


static func sample(c: PackedFloat64Array, throttle: float, armed: bool, immersion: float,
		advance: float, spec: Dictionary) -> Dictionary:
	var d := PackedFloat64Array()
	d.resize(c.size())
	var shaft := maxf(c[0], 0.0)
	var wet := clampf(immersion, 0.0, 1.0)
	var speed := maxf(0.0, advance)
	var cooling := wet * smoothstep(0.0, 6.0, speed)
	var power := clampf(throttle, 0.0, 1.0) if armed else 0.0
	var capacity: float = spec.capacity
	var source := _nitro(c, d, power, armed, cooling, capacity) if spec.nitro \
			else _electric(c, d, power, cooling, capacity)
	var diameter: float = spec.diameter
	var n := shaft / TAU
	var j := speed / maxf(0.001, n * diameter)
	var scale := 998.0 * wet * n * n * diameter * diameter * diameter * diameter
	# A common 44 mm propeller. Positive-drive branch only, no windmilling.
	var torque := scale * diameter * 0.00875 * maxf(0.18, 1.0 - 0.66 * j)
	d[0] = (float(source.shaft_nm) - torque) / SHAFT_INERTIA
	d[3] = shaft
	d[USAGE] = (-d[2] - c[USAGE]) / FILTER_S
	source.derivative = d
	source.thrust = scale * 0.044 * maxf(0.0, 1.0 - 0.8 * j)
	source.temp_c = c[MOTOR]
	source.esc_c = c[ESC]
	source.pack_c = c[PACK]
	return source


## Normalise the exponential average over the current run. The zero at
## launch is a filter initial condition, not a period of free cruising.
static func remaining_s(c: PackedFloat64Array, time_s: float) -> float:
	if time_s <= 0.0 or c[USAGE] <= 1e-6:
		return -1.0
	return maxf(c[2], 0.0) * (1.0 - M.exp_(-time_s / FILTER_S)) / c[USAGE]


static func _electric(c: PackedFloat64Array, d: PackedFloat64Array, power: float,
		cooling: float, capacity_ah: float) -> Dictionary:
	var soc := clampf(c[2], 0.0, 1.0)
	var rpm := maxf(c[0], 0.0) * RPM
	var aux := 0.12 + 0.12 * absf(c[1]) if soc > 0.0 else 0.0
	var ocv := 4.0 * (3.2 + 0.35 * smoothstep(0.0, 0.15, soc) + 0.65 * soc)
	var pack_r := 0.022 * 5.0 / capacity_ah
	var thermal := minf(1.0 - smoothstep(80.0, 105.0, c[MOTOR]), 1.0 - smoothstep(75.0, 95.0, c[ESC]))
	thermal = minf(thermal, 1.0 - smoothstep(52.0, 65.0, c[PACK]))
	var limit := thermal * smoothstep(0.0, 0.10, soc)
	var duty := 0.84 * power * limit
	# Shared EL2a resistance equation with a winding current ceiling. Solve
	# for the reduced duty at the ceiling so the bus also pays for ESC losses.
	var supply := ocv - aux * pack_r
	var resistance := WINDING_R + ESC_R
	var emf := rpm / KV
	var winding := maxf(0.0, (supply * duty - emf) / (resistance + pack_r * duty * duty))
	if winding > CURRENT_LIMIT:
		var required := emf + CURRENT_LIMIT * resistance
		duty = 2.0 * required / (supply + sqrt(supply * supply - 4.0 * pack_r * CURRENT_LIMIT * required))
		winding = CURRENT_LIMIT
	var current := aux + duty * winding
	var volts := ocv - current * pack_r if soc > 0.0 else 0.0
	var motor := Motor._evaluate_validated(rpm, duty, volts, KV, resistance, 0.0, duty > 0.0, true)
	var friction := 0.0000026 * maxf(0.0, c[0])
	var mount := float(motor.shaft_torque_nm) - friction
	d[2] = -current / (3600.0 * capacity_ah)
	d[MOTOR] = (winding * winding * WINDING_R + friction * c[0] \
			- (0.28 + 1.15 * cooling) * (c[MOTOR] - AMBIENT)) / 68.0
	d[ESC] = (winding * winding * ESC_R - (0.12 + 0.55 * cooling) * (c[ESC] - AMBIENT)) / 21.0
	d[PACK] = (current * current * pack_r - 0.22 * (c[PACK] - AMBIENT)) / (57.0 * capacity_ah)
	return {mount = mount, shaft_nm = mount, rpm = rpm, voltage = volts, current = current,
			fuel_ml_s = 0.0, running = winding > 0.0, derated = limit < 1.0}


static func _nitro(c: PackedFloat64Array, d: PackedFloat64Array, power: float,
		armed: bool, cooling: float, capacity_ml: float) -> Dictionary:
	var crank := maxf(c[CRANK], 0.0)
	var shaft := maxf(c[0], 0.0)
	# At less than 8% fill a transverse fuel shift can uncover the pickup.
	# Estimate a dry pickup at 32 mm offset below 2% fill. The next wet
	# stage restores flow under the same implicit starter convention.
	var feed := 1.0
	if c.size() == SIZE + 2:
		feed -= (1.0 - smoothstep(0.02, 0.08, c[2])) * smoothstep(0.020, 0.032, absf(c[9]))
	var firing := armed and c[2] > 0.0 and c[MOTOR] < 145.0 and feed > 0.0
	var warm := 0.78 + 0.22 * smoothstep(AMBIENT, 60.0, c[MOTOR])
	var limit := warm * (1.0 - smoothstep(115.0, 144.0, c[MOTOR]))
	# The starter is implicit in arming. Idle speed is below clutch engagement.
	var drag := 0.011 * smoothstep(0.0, 120.0, crank) + 0.000012 * crank
	var idle := clampf(0.0158 + (400.0 - crank) * 0.00018, 0.0, 0.070)
	var barrel := Carb.opening(power, 0.95, 0.75)
	var torque_curve := (0.112 + 0.056 * smoothstep(400.0, 1800.0, crank)) \
			* (1.0 - smoothstep(2100.0, 2950.0, crank))
	var combustion := feed * maxf(idle, limit * torque_curve * barrel) if firing else 0.0
	# Direct centrifugal clutch with bounded signed slip. Slip times torque
	# is nonnegative on both drive and overrun, dissipating energy as heat.
	var engagement := smoothstep(640.0, 1050.0, crank)
	var clutch := engagement * clampf(0.00075 * (crank - shaft), -0.19, 0.19)
	var bearing := 0.0000026 * shaft
	var work := combustion * crank
	var flow := 0.048 * feed + 0.00145 * work if firing else 0.0
	d[CRANK] = (combustion - drag - clutch) / ENGINE_INERTIA
	d[2] = -flow / capacity_ml
	var heating := (17.0 * feed if firing else 0.0) + 0.44 * work
	d[MOTOR] = (heating - (0.33 + 1.42 * cooling) * (c[MOTOR] - AMBIENT)) / 80.0
	return {mount = combustion - drag - bearing, shaft_nm = clutch - bearing, rpm = crank * RPM,
			voltage = 0.0, current = 0.0, fuel_ml_s = flow,
			running = firing and crank > 150.0, derated = limit < 1.0 or feed < 1.0}
