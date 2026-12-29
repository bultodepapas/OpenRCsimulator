## RCB-04. Isolate the two drives from contact, steering and lake forces.
extends SceneTree

const Drive := preload("res://physics/boat/manta_drive.gd")
const Design := preload("res://data/boats/manta_720.gd")
var failures := 0


func _check(ok: bool, label: String) -> void:
	print("ok  " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _electric(spec: Dictionary) -> void:
	var c := Drive.initial(spec)
	var off := Drive.sample(c, 1.0, false, 1.0, 0.0, spec)
	_check(off.mount == 0.0 and off.current > 0.0 and off.derivative[2] < 0.0,
			"receiver drains connected pack while motor is disarmed")
	c[0] = 800.0
	var on := Drive.sample(c, 1.0, true, 1.0, 0.0, spec)
	var friction := 0.0000026 * c[0]
	var amps := (float(on.mount) + friction) * TAU * Drive.KV / 60.0
	var useful := float(on.mount) * c[0]
	var dissipated := amps * amps * (Drive.WINDING_R + Drive.ESC_R) + friction * c[0]
	var bus := float(on.voltage) * (float(on.current) - float(off.current))
	_check(absf(amps - Drive.CURRENT_LIMIT) < 1e-9 and absf(useful + dissipated - bus) < 1e-8 \
			and on.voltage < off.voltage, "ESC limit balances shaft power, losses and sagged bus power")
	var light := Drive.sample(c, 1.0, true, 1.0, 0.0, Design.configuration(Design.ELECTRIC, 1))
	_check(light.derivative[2] < on.derivative[2] and light.voltage < on.voltage,
			"light pack drains a larger fraction and sags more")
	c[2] = 0.03
	_check(Drive.sample(c, 1.0, true, 1.0, 0.0, spec).mount < on.mount, "reserve reduces drive")
	c[2] = 1.0
	for index in [Drive.MOTOR, Drive.ESC, Drive.PACK]:
		c[index] = 110.0
		var stopped := Drive.sample(c, 1.0, true, 1.0, 0.0, spec)
		_check(stopped.mount <= 0.0 and stopped.derated and stopped.derivative[index] < 0.0,
				"hot component %d removes motor power and cools" % index)
		c[index] = Drive.AMBIENT


func _nitro(spec: Dictionary) -> void:
	var c := Drive.initial(spec)
	c[Drive.CRANK] = 400.0
	var idle := Drive.sample(c, 0.0, true, 1.0, 0.0, spec)
	_check(idle.fuel_ml_s > 0.0 and idle.shaft_nm == 0.0 and absf(idle.derivative[Drive.CRANK]) < 1e-9,
			"idle burns fuel below engagement with stationary propeller")
	c[Drive.CRANK] = 1500.0
	for speed: float in [1100.0, 1750.0]:
		c[0] = speed
		var free := Drive.sample(c, 0.0, false, 0.0, 0.0, spec)
		var spin_power := Drive.SHAFT_INERTIA * speed * float(free.derivative[0]) \
				+ Drive.ENGINE_INERTIA * c[Drive.CRANK] * float(free.derivative[Drive.CRANK])
		var spin_torque := Drive.SHAFT_INERTIA * float(free.derivative[0]) \
				+ Drive.ENGINE_INERTIA * float(free.derivative[Drive.CRANK])
		_check(free.fuel_ml_s == 0.0 and spin_power < 0.0 and absf(spin_torque - free.mount) < 1e-12,
				"dry unpowered clutch dissipates energy and balances angular momentum at %.0f rad/s" % speed)
	c.resize(11)
	c[2] = 0.01
	var wet := Drive.sample(c, 1.0, true, 1.0, 0.0, spec)
	c[9] = -0.034
	var dry := Drive.sample(c, 1.0, true, 1.0, 0.0, spec)
	_check(wet.running and not dry.running and dry.fuel_ml_s == 0.0 and dry.derivative.size() == 11,
			"near-empty pickup loses flow during lateral fuel displacement")


func _add(c: PackedFloat64Array, rate: PackedFloat64Array, dt: float) -> PackedFloat64Array:
	var out := c.duplicate()
	for i in c.size():
		out[i] += rate[i] * dt
	return out


func _spin_up(spec: Dictionary, hz: int) -> PackedFloat64Array:
	var c := Drive.initial(spec)
	var dt := 1.0 / hz
	for tick in hz:
		var a: PackedFloat64Array = Drive.sample(c, 1.0, true, 1.0, 0.0, spec).derivative
		var b: PackedFloat64Array = Drive.sample(_add(c, a, dt / 2), 1.0, true, 1.0, 0.0, spec).derivative
		var mid: PackedFloat64Array = Drive.sample(_add(c, b, dt / 2), 1.0, true, 1.0, 0.0, spec).derivative
		var end: PackedFloat64Array = Drive.sample(_add(c, mid, dt), 1.0, true, 1.0, 0.0, spec).derivative
		for i in c.size():
			c[i] += dt / 6.0 * (a[i] + 2.0 * (b[i] + mid[i]) + end[i])
		if not Drive.valid(c, spec):
			_check(false, "invalid state after tick %d at %d Hz" % [tick, hz])
			break
	return c


func _initialize() -> void:
	var electric := Design.configuration(Design.ELECTRIC)
	var nitro := Design.configuration(Design.NITRO)
	var steady := Drive.initial(nitro)
	steady[2] = 0.5
	steady[Drive.USAGE] = 0.001 * (1.0 - exp(-1.0))
	_check(absf(Drive.remaining_s(steady, 5.0) - 500.0) < 1e-9, "constant burn estimate removes startup bias")
	_electric(electric)
	_nitro(nitro)
	for spec: Dictionary in [electric, nitro]:
		var c := _spin_up(spec, 240)
		var fine := _spin_up(spec, 480)
		var finer := _spin_up(spec, 960)
		var pull := Drive.sample(c, 1.0, true, 1.0, 0.0, spec)
		_check(pull.thrust > 6.0 and pull.thrust < 18.0 and c[2] < 1.0 and Drive.remaining_s(c, 1.0) > 0.0,
				"%s one-second static pull %.4f N" % [spec.id, pull.thrust])
		_check(absf(c[0] - finer[0]) < 0.15 and absf(fine[0] - finer[0]) < 0.15 \
				and absf(c[2] - finer[2]) < 1e-6, "240, 480 and 960 Hz agree at one second")
		c[Drive.MOTOR] = 74.0
		var cooled := Drive.sample(c, 1.0, true, 1.0, 8.0, spec)
		var raised := Drive.sample(c, 1.0, true, 0.0, 8.0, spec)
		_check(cooled.derivative[Drive.MOTOR] < raised.derivative[Drive.MOTOR] and raised.thrust == 0.0,
				"dry drive loses water cooling and thrust")
		c[2] = 0.0
		var empty := Drive.sample(c, 1.0, true, 1.0, 0.0, spec)
		_check(empty.derivative[2] == 0.0 and not empty.running and empty.mount <= 0.0,
				"empty source cannot accelerate the coupled rotors or debit more resource")
		c[2] = -0.1
		_check(not Drive.valid(c, spec), "negative resource cannot commit")
	print("Manta drive failures: ", failures)
	quit(1 if failures else 0)
