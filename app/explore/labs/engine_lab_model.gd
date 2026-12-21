## XPL-06 / XPL-07: the engine lab's bench model of the GP123 twin and its WJ-71 carburettor.
## Geometry and timing come from the pack's measured `labs[engine].data` (research/exploration/engine/engine_lab.py):
## crank radius, rod, turning direction, bore, chamber volume, port windows, magnet trigger and the file's reed law.
## Everything else here (engine speed from throttle, pressures, flows, mixture, CDI delay) is an illustrative
## mean-value bench: plausible, internally consistent and labelled Illustrative in the UI and in
## docs/research/exploration/engine-lab.md. Angles are degrees after top dead centre (ATDC) in the true rotation.
## This is presentation over measured data, so it stays GDScript; nothing here feeds the flight simulation.
extends RefCounted

const STEPS := 360 # table resolution: 1 degree
const AMBIENT := 1.0 # bar
const IDLE_RPM := 1500.0 # GP manual p.2 speed range lower end
const FULL_RPM := 7300.0 # GP manual p.5 ground-running limit with the recommended propellers
const SPARK_SHOW := 8.0 # degrees of crank the spark stays drawn in slow motion (Illustrative)
const BURN := 55.0 # combustion duration, degrees (Illustrative, Wiebe a = 5, m = 2)
const CRANKCASE_RATIO := 1.35 # crankcase compression ratio (Illustrative; not published)
const ADVANCE_LOW := 10.0 # RCEXL A-02 data sheet: 10 deg BTDC below 2000 rpm
const ADVANCE_LOW_RPM := 2000.0
const ADVANCE_HIGH_RPM := 4000.0 # 28-30 deg above 4000 rpm; capped here at the measured magnet trigger
const OIL_RATIO := 40.0 # GP manual: 40:1 petrol to oil

var data: Dictionary = {}
var radius := 0.0185
var rod := 0.0645
var stroke := 0.037
var direction := -1
var tdc_value := 0.0
var bore := 0.0465
var area := 0.0
var chamber := 5.6e-6 # m^3
var crown_edge := 0.1
var crown_centre := 0.1014
var head := 0.105
var exhaust_top := 0.0779
var exhaust_bottom := 0.0631
var transfer_top := 0.0711
var transfer_bottom := 0.0621
var eo := 94.3
var ec := 265.7
var to := 118.4
var tc := 241.6
var trigger := 332.0 # crank angle ATDC at which the magnet passes the Hall sensor (measured)
var file_spark := 332.0 # crank angle ATDC of the file's own spark driver
var trapped_ratio := 7.6
var geometric_ratio := 11.9
var venturi := 0.01845
var throttle_bore := 0.0215
var ok := false


func _init(lab_data: Dictionary = {}) -> void:
	data = lab_data
	if data.is_empty():
		return
	var crank: Dictionary = data.get("crank", {})
	radius = float(crank.get("radius", radius))
	rod = float(crank.get("rod", rod))
	stroke = float(crank.get("stroke", 2.0 * radius))
	direction = int(crank.get("direction", -1))
	tdc_value = float(crank.get("tdc_value", 0.0))
	var cylinders: Array = data.get("cylinders", [])
	if not cylinders.is_empty():
		var cylinder: Dictionary = cylinders[0]
		bore = float(cylinder.get("bore", bore))
		chamber = float(cylinder.get("chamber_cc", 5.6)) * 1e-6
		crown_edge = float(cylinder.get("crown_edge_tdc", crown_edge))
		crown_centre = float(cylinder.get("crown_centre_tdc", crown_centre))
		trapped_ratio = float(cylinder.get("trapped_compression_ratio", trapped_ratio))
		geometric_ratio = float(cylinder.get("geometric_compression_ratio", geometric_ratio))
		for port: Dictionary in cylinder.get("ports", []):
			if port.kind == "exhaust":
				exhaust_top = float(port.top)
				exhaust_bottom = float(port.bottom)
				eo = float(port.opens_atdc)
				ec = float(port.closes_atdc)
			else:
				transfer_top = float(port.top)
				transfer_bottom = float(port.bottom)
				to = float(port.opens_atdc)
				tc = float(port.closes_atdc)
	area = PI * bore * bore / 4.0
	head = crown_centre + chamber / area
	trigger = theta_from_value(float(data.get("trigger", {}).get("value", 28.0)))
	file_spark = theta_from_value(float(crank.get("spark_value", 28.0)))
	var carb: Dictionary = data.get("carburettor", {})
	if carb.get("venturi") is Dictionary:
		venturi = float(carb.venturi.diameter)
	ok = not cylinders.is_empty()


## Crank angle after TDC (true rotation) for the pack's crank mechanism value, and back.
func theta_from_value(value: float) -> float:
	return fposmod(float(direction) * (value - tdc_value), 360.0)


func value_from_theta(theta: float) -> float:
	return fposmod(tdc_value + float(direction) * theta, 360.0)


## Exact slider-crank: piston travel from TDC, metres.
func travel(theta: float) -> float:
	var t := deg_to_rad(theta)
	var s := radius * sin(t)
	return radius * (1.0 - cos(t)) + rod - sqrt(rod * rod - s * s)


## Axial position of the crown edge (distance from the crank axis), metres.
func crown_u(theta: float) -> float:
	return crown_edge - travel(theta)


## Gudgeon pin and crank pin positions for the schematic: [pin axial, crank pin lateral, crank pin axial].
func linkage(theta: float) -> Array:
	var t := deg_to_rad(theta)
	var pin := radius * cos(t) + sqrt(rod * rod - pow(radius * sin(t), 2.0))
	return [pin, radius * sin(t), radius * cos(t)]


## Fraction of a port window uncovered by the piston (0 closed .. 1 fully open).
func port_open(theta: float, top: float, bottom: float) -> float:
	return clampf((top - crown_u(theta)) / maxf(top - bottom, 1e-6), 0.0, 1.0)


func exhaust_open(theta: float) -> float:
	return port_open(theta, exhaust_top, exhaust_bottom)


func transfer_open(theta: float) -> float:
	return port_open(theta, transfer_top, transfer_bottom)


## Both the installed and standalone engines use the file's crank angle, in degrees.
static func reed_weight(crank: float, throttle: float) -> float:
	return (0.3 + 0.7 * throttle) * maxf(0.0, sin(deg_to_rad(crank)))


func reed_lift(theta: float, throttle: float) -> float:
	return 0.22 * reed_open(theta, throttle)


func reed_open(theta: float, throttle: float) -> float:
	return reed_weight(value_from_theta(theta), throttle)


## Cylinder volume above the crown, m^3.
func volume(theta: float) -> float:
	return chamber + area * travel(theta)


## Ignition advance (degrees BTDC) from engine speed: a typical RC CDI curve, capped at the measured trigger.
func advance(rpm: float) -> float:
	var full := 360.0 - trigger
	if rpm <= ADVANCE_LOW_RPM:
		return minf(ADVANCE_LOW, full)
	if rpm >= ADVANCE_HIGH_RPM:
		return full
	return lerpf(minf(ADVANCE_LOW, full), full, (rpm - ADVANCE_LOW_RPM) / (ADVANCE_HIGH_RPM - ADVANCE_LOW_RPM))


static func wiebe(theta: float, start: float, duration: float) -> float:
	var x := fposmod(theta - start, 360.0)
	if x > 180.0:
		return 0.0
	if x >= duration:
		return 1.0
	return 1.0 - exp(-5.0 * pow(x / duration, 3.0))


## Shortest signed difference a - b in degrees (-180..180).
static func angle_delta(a: float, b: float) -> float:
	return fposmod(a - b + 180.0, 360.0) - 180.0


## The operating point for the controls: engine speed, spark, carburettor and per-degree tables.
## throttle, choke: 0..1 as the pack's mechanisms; high, low: needle turns open (manual start: 1.5 and 2).
func operate(throttle: float, choke: float, high := 1.5, low := 2.0) -> Dictionary:
	var op := {}
	var plate := 8.0 + 82.0 * throttle # the file's throttle driver
	var choke_angle := 90.0 - 85.0 * choke # the file's choke driver
	var opening := 1.0 - cos(deg_to_rad(plate)) # butterfly open area over the bore (Illustrative)
	var idle_opening := 1.0 - cos(deg_to_rad(8.0))
	var load := clampf((opening - idle_opening) / (1.0 - idle_opening), 0.0, 1.0)
	var choke_block := clampf(1.0 - (1.0 - cos(deg_to_rad(choke_angle))), 0.0, 1.0) # 0 open .. ~1 closed
	op.throttle = throttle
	op.choke = choke
	op.plate_deg = plate
	op.choke_deg = choke_angle
	op.load = load
	op.rpm = lerpf(IDLE_RPM, FULL_RPM, sqrt(load)) * (1.0 - 0.35 * choke * choke)
	op.advance = advance(op.rpm)
	op.fire = fposmod(360.0 - op.advance, 360.0)
	# Delivery ratio (fresh charge per cycle over the swept volume): Illustrative, rising with throttle.
	var ratio := (0.22 + 0.63 * pow(load, 0.7)) * (1.0 - 0.3 * choke_block)
	op.delivery_ratio = ratio
	var lambda := 0.35 + 3.0 * ratio / 0.85 # combustion pressure rise grows with the fresh charge trapped
	# Crankcase pressure over the measured geometry: compressed while the reed and transfers are shut, emptied
	# through the transfers, then drawn below the intake pressure as the pistons return and the reed opens.
	var intake := 1.0 - 0.30 * pow(1.0 - load, 2.0) - 0.2 * choke_block
	var swept := 2.0 * area * stroke
	var minimum := swept / (CRANKCASE_RATIO - 1.0)
	var p_tdc := intake - 0.03
	var dip := 0.10 + 0.10 * load
	var p_to := p_tdc * pow((minimum + swept) / (minimum + 2.0 * area * (stroke - travel(to))), 1.35)
	var p_bdc := AMBIENT + (p_to - AMBIENT) * exp(-(180.0 - to) / 9.0)
	var trapped_v := volume(ec)
	var p_cc := PackedFloat32Array()
	var p_cyl := PackedFloat32Array()
	var reed_flow := PackedFloat32Array()
	var transfer_flow := PackedFloat32Array()
	var exhaust_flow := PackedFloat32Array()
	for table: PackedFloat32Array in [p_cc, p_cyl, reed_flow, transfer_flow, exhaust_flow]:
		table.resize(STEPS)
	for i in STEPS:
		var theta := float(i)
		var crank := 0.0
		if theta <= to:
			crank = p_tdc * pow((minimum + swept) / (minimum + 2.0 * area * (stroke - travel(theta))), 1.35)
		elif theta <= 180.0:
			crank = AMBIENT + (p_to - AMBIENT) * exp(-(theta - to) / 9.0)
		else:
			var x := (theta - 180.0) / 180.0
			crank = lerpf(p_bdc, p_tdc, x) - dip * sin(PI * x)
		var cyl := _cylinder_pressure(theta, op.fire, trapped_v, lambda)
		p_cc[i] = crank
		p_cyl[i] = cyl
		reed_flow[i] = reed_open(theta, throttle) * (0.3 + 0.7 * load)
		transfer_flow[i] = transfer_open(theta) * sqrt(maxf(crank - cyl + 0.05, 0.0))
		exhaust_flow[i] = exhaust_open(theta) * (sqrt(maxf(cyl - AMBIENT, 0.0)) + 0.5 * transfer_flow[i])
	op.p_cc = p_cc
	op.p_cyl = p_cyl
	op.reed_flow = reed_flow
	op.transfer_flow = transfer_flow
	op.exhaust_flow = exhaust_flow
	op.peak_pressure = _peak(p_cyl)
	# Carburettor: the air through the venturi and its depression follow from the charge drawn (Bernoulli); the
	# fuel split between the idle and main circuits and the mixture are an Illustrative calibration: with the
	# manual's needle settings (H 1.5, L 2 turns) the mixture sits near 12.5:1, each needle scales its circuit,
	# and a closed choke multiplies the fuel drawn.
	var air: float = swept * ratio * float(op.rpm) / 60.0 # m^3/s
	var venturi_area := PI * venturi * venturi / 4.0
	var rho := 1.2
	op.air_flow = air
	op.venturi_speed = air / venturi_area
	op.venturi_dp = 0.5 * rho * pow(air / venturi_area, 2.0) / 1000.0 # kPa
	op.manifold_dp = 30.0 * pow(1.0 - load, 2.0) + float(op.venturi_dp) # kPa behind the plate (Illustrative)
	op.nozzle_dp = float(op.venturi_dp) + 18.0 * choke_block * choke_block # a closed choke pulls hard on the nozzle
	var main_share := smoothstep(0.04, 0.45, load)
	var target := 12.5 + 0.8 * sin(PI * load) # Illustrative: a touch leaner at part throttle
	var fuel_ratio := (1.0 - main_share) * (low / 2.0) + main_share * (high / 1.5)
	var enrich := 1.0 + 2.5 * choke_block * choke_block
	var petrol := rho * air / target * fuel_ratio * enrich
	var fuel := petrol * (OIL_RATIO + 1.0) / OIL_RATIO
	op.fuel_main = fuel * main_share # kg/s of fuel and oil
	op.fuel_idle = fuel * (1.0 - main_share)
	op.main_share = main_share
	op.afr = rho * air / maxf(petrol, 1e-12)
	op.circuit = "idle" if main_share < 0.05 else ("main" if main_share > 0.95 else "idle_main")
	return op


func _cylinder_pressure(theta: float, fire: float, trapped_v: float, lambda: float) -> float:
	var trap := 1.02
	if theta >= eo and theta <= ec:
		var at_eo := trap * pow(trapped_v / volume(eo), 1.3) * (1.0 + lambda * wiebe(eo, fire, BURN))
		return AMBIENT + (at_eo - AMBIENT) * exp(-(theta - eo) / 7.0)
	var motored := trap * pow(trapped_v / volume(theta), 1.3)
	return motored * (1.0 + lambda * wiebe(theta, fire, BURN))


static func _peak(values: PackedFloat32Array) -> float:
	var best := 0.0
	for v in values:
		best = maxf(best, v)
	return best


## A per-degree table value with linear interpolation.
static func sample(table: PackedFloat32Array, theta: float) -> float:
	if table.is_empty():
		return 0.0
	var x := fposmod(theta, 360.0)
	var i := int(floor(x)) % STEPS
	var j := (i + 1) % STEPS
	return lerpf(table[i], table[j], x - floor(x))


## The cumulative integral of a per-degree table, normalized to 1 over the cycle (flat if it never flows).
static func cumulative(table: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(STEPS + 1)
	var total := 0.0
	for i in STEPS:
		out[i] = total
		total += table[i]
	out[STEPS] = total
	for i in STEPS + 1:
		out[i] = out[i] / total if total > 0.0 else float(i) / STEPS
	return out


static func cumulative_at(table: PackedFloat32Array, theta: float) -> float:
	var x := clampf(theta, 0.0, 360.0)
	var i := mini(int(floor(x)), STEPS - 1)
	return lerpf(table[i], table[i + 1], x - i)


## Which part of the cycle the cylinders are in at theta: {id, title, crankcase}.
func phase(theta: float, op: Dictionary) -> Dictionary:
	var fire: float = op.fire
	var since_fire := fposmod(theta - fire, 360.0)
	if since_fire < SPARK_SHOW:
		return {"id": "ignition", "title": "Ignition"}
	if theta < eo and since_fire < 180.0:
		if theta < 25.0 or since_fire < BURN * 0.6:
			return {"id": "combustion", "title": "Combustion"}
		return {"id": "power", "title": "Power stroke"}
	if theta >= eo and theta < to:
		return {"id": "blowdown", "title": "Exhaust blowdown"}
	if theta >= to and theta < tc:
		return {"id": "scavenging", "title": "Transfer and scavenging"}
	if theta >= tc and theta < ec:
		return {"id": "trapping", "title": "Exhaust closing"}
	return {"id": "compression", "title": "Compression"}


## The CDI's state at theta: {id, title, charge 0..1}.
func cdi(theta: float, op: Dictionary) -> Dictionary:
	var fire: float = op.fire
	var since_fire := fposmod(theta - fire, 360.0)
	var to_trigger := fposmod(trigger - theta, 360.0)
	if since_fire < 4.0:
		return {"id": "firing", "title": "Firing", "charge": 1.0 - since_fire / 4.0}
	if since_fire < 60.0:
		return {"id": "charging", "title": "Recharging", "charge": clampf((since_fire - 4.0) / 56.0, 0.0, 1.0)}
	var since_trigger := fposmod(theta - trigger, 360.0)
	if since_trigger < fposmod(fire - trigger, 360.0) and fposmod(fire - trigger, 360.0) < 90.0 and since_trigger > 0.0:
		return {"id": "delay", "title": "Triggered: timing the spark", "charge": 1.0}
	if to_trigger < 25.0:
		return {"id": "approach", "title": "Magnet approaching the sensor", "charge": 1.0}
	return {"id": "ready", "title": "Charged and waiting", "charge": 1.0}
