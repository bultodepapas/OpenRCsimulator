## RCB-02..06. Known hydrostatic loads, drive limits, numerical refinement and backend parity.
extends SceneTree

const Boat := preload("res://physics/boat/model.gd")
const Design := preload("res://data/boats/sport_460.gd")
const Lake := preload("res://physics/lake_surface.gd")
const Session := preload("res://sim/boat/session.gd")
var failures := 0


func _check(ok: bool, label: String) -> void:
	print("ok  " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _hydrostatics() -> void:
	var data := Design.DATA.duplicate(true)
	data.ix.value = 0.9
	_check(not Design.valid(data), "reject impossible principal moments")
	data = Design.DATA.duplicate(true)
	data.mass.unit = "g"
	_check(not Design.valid(data), "reject invalid mass unit")
	_check(not Boat.build({}).ok, "reject missing lake")
	# One rectangular prism at x=0.1 m. 50 cm³ submerged with no velocity.
	var body := PackedFloat64Array([0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	var plane := PackedFloat64Array([0, 0, 0, 1, 0, 0, 1, 0])
	var prism := PackedFloat64Array([0.1, 0, 0.005, -0.015, 0.01])
	var force := 998.0 * 9.80665 * 0.00005
	var load := Boat.hull_loads(body, plane, prism)
	_check(absf(load[2] + force) < 1e-12 and absf(load[4] - 0.1 * force) < 1e-12,
			"Archimedes displacement and offset pitch moment")
	plane[0] = 1.0
	_check(absf(Boat.hull_loads(body, plane, prism)[2] + 4.0 * force) < 1e-12,
			"sealed volume saturates below the surface")
	plane[0] = -1.0
	body[3] = 6.0
	_check(Boat.hull_loads(body, plane, prism) == PackedFloat64Array([0, 0, 0, 0, 0, 0]),
			"dry hull loses all water loads")


## Hold the CG at the free surface and compare mirrored static heel cases.
## This checks symmetry and longitudinal refinement, not roll stability at sea.
func _heel() -> void:
	var body := PackedFloat64Array([0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	var cells := Boat.stations()
	var finer := Boat.stations(64)
	var peak := 0.0
	var symmetric := true
	for degrees in [0, 15, 45, 80, 89, 90, 91, 100, 135, 180]:
		var angle := deg_to_rad(degrees)
		var y := sin(angle)
		var z := cos(angle)
		var plane := PackedFloat64Array([0, 0, y, z, 0, y, z, 0])
		var load := Boat.hull_loads(body, plane, cells)
		var fine := Boat.hull_loads(body, plane, finer)
		plane[2] = -y
		plane[5] = -y
		var other := Boat.hull_loads(body, plane, cells)
		symmetric = symmetric and absf(load[3] + other[3]) < 1e-10 and absf(load[2] - other[2]) < 1e-10
		peak = maxf(peak, absf(load[3] - fine[3]))
	_check(symmetric and peak < 0.01, "heel sweep 0-180 degrees, peak 16/64 station roll difference %.7f Nm" % peak)


func _prop_disc() -> void:
	var plane := PackedFloat64Array([-0.046, 0, 0, 1, 0, 0, 1, 0])
	_check(Boat.prop_immersion(plane) == 0.5, "prop centre at surface")
	plane[0] += 0.007
	# Independently integrate strip widths over a unit disc cut halfway up.
	var submerged := 0.0
	for i in 3000:
		var z := -1.0 + (i + 0.5) / 2000.0
		submerged += 2.0 * sqrt(1.0 - z*z) / 2000.0
	var fraction := Boat.prop_immersion(plane)
	_check(absf(fraction - submerged / PI) < 0.00001, "partial disc area from strip quadrature")
	plane[0] -= 0.014
	_check(absf(Boat.prop_immersion(plane) + fraction - 1.0) < 1e-12, "wet and dry segments complement")
	plane[0] = 0.007
	plane[2] = 1.0
	plane[3] = 0.0
	_check(absf(Boat.prop_immersion(plane) - fraction) < 1e-12, "roll preserves swept area")
	plane[2] = 0.0
	plane[1] = 1.0
	_check(Boat.prop_immersion(plane) == 0.0, "horizontal disc above water")
	plane[0] = 0.181
	_check(Boat.prop_immersion(plane) == 1.0, "horizontal disc below water")


## Cancel the pitch-induced local flow using an equal translation at the
## CG. The prop and rudder should see exactly the original advance.
func _appendage_flow() -> void:
	var s := Session.new()
	if not s.prepare(false, false):
		_check(false, "load appendage test lake")
		s.free()
		return
	var body := PackedFloat64Array([90, 125, s.lake.water_level_down_m, 4, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	var drive := PackedFloat64Array([1700, 0.12, 1, 0])
	var command := {aux = PackedFloat64Array([0.8, 0])}
	var empty := PackedFloat64Array()
	var base := Boat._stage(body, drive, 0.0, command, s.lake, empty, Boat.hull_loads)
	for part in [Boat.Impact.HULL, Boat.Impact.PROP, Boat.Impact.RUDDER]:
		var damaged := Boat.Impact.initial()
		damaged[0] = 0.8
		damaged[part] = 0.75
		var worn := Boat._stage(body, drive, 0.0, {aux = damaged}, s.lake, empty, Boat.hull_loads)
		if part == Boat.Impact.RUDDER:
			_check(absf(worn.loads[1]) < absf(base.loads[1]), "bent rudder loses authority")
		else:
			_check(worn.loads[0] < base.loads[0], "loss of forward force on damaged part %d" % part)
	body[11] = 2.0
	var pitch := Boat._stage(body, drive, 0.0, command, s.lake, empty, Boat.hull_loads)
	body[3] -= 0.092
	var match_flow := Boat._stage(body, drive, 0.0, command, s.lake, empty, Boat.hull_loads)
	_check(pitch.loads[0] < base.loads[0] and absf(match_flow.loads[0] - base.loads[0]) < 1e-10
			and absf(match_flow.loads[1] - base.loads[1]) < 1e-10, "pitch changes advance at the shaft and rudder")
	# A tilted hull translating with the water sees the same relative
	# inflow as a still lake. Keep the entire disc and rudder underwater.
	var lake := s.lake.duplicate(true)
	lake.waves = [{amplitude_m = 0.03, wavelength_m = 10.0, heading_rad = 0.0,
			period_s = 2.0, phase_rad = 0.0}]
	body[2] += 0.12
	body[3] = 4.0
	body[11] = 0.0
	body[6] = sqrt(0.95)
	body[7] = 0.2
	body[8] = 0.1
	var calm := Boat._stage(body, drive, 0.0, command, s.lake, empty, Boat.hull_loads)
	var plane := Boat.water_plane(body, 0.0, lake)
	for i in 3:
		body[3 + i] += plane[4 + i] * plane[7]
	var moving := Boat._stage(body, drive, 0.0, command, lake, empty, Boat.hull_loads)
	_check(absf(plane[7]) > 0.08 and absf(moving.loads[0] - calm.loads[0]) < 1e-10
			and absf(moving.loads[1] - calm.loads[1]) < 1e-10, "common water velocity cancels at both appendages")
	s.free()


func _drive() -> void:
	var c := PackedFloat64Array([1600.0, 0.0, 1.0, 0.0])
	var wet := Boat.drive(c, 1.0)
	var dry := Boat.drive(c, 1.0, 0.0)
	_check(wet.thrust > 0.0 and dry.thrust == 0.0 and dry.acceleration > wet.acceleration,
			"exposed propeller unloads the shaft")
	_check(wet.current > 0.0 and wet.voltage < Boat.drive(c, 0.0).voltage,
			"battery terminal voltage falls under load")
	c[2] = 0.0
	var empty := Boat.drive(c, 1.0)
	_check(empty.current == 0.0 and empty.acceleration < 0.0,
			"flat pack cannot power a spinning propeller")


func _heave(pieces: int) -> float:
	var s := Session.new()
	if not s.prepare(false, false):
		s.free()
		return NAN
	s.sim.model.substeps = func(_b, _c, _t): return pieces
	var body := s.sim.state.duplicate()
	body[2] += 0.001
	var ok := s.sim.reset(body)
	for i in 20:
		ok = ok and s.tick_once(0.0, 0.0)
	var down := s.sim.state[2] if ok else NAN
	s.free()
	return down


func _trajectory() -> void:
	var a := Session.new()
	var b := Session.new()
	if not a.prepare(true, false) or not b.prepare(true, true):
		_check(false, "initialise wave comparison")
		a.free()
		b.free()
		return
	for speed: float in [0.0, 0.001, 0.3, 5.0, 10.0]:
		var dt := 1.0 / 240.0
		var step := Boat.Impact.slide(speed, -speed, -0.3, dt)
		var match_step := true
		if b.native != null:
			var native: PackedFloat64Array = b.native.slide(speed, -speed, -0.3, dt)
			for j in step.size():
				match_step = match_step and absf(step[j] - native[j]) < 1e-12
		_check(match_step and step[2] >= 0 and step[2] <= speed and step[3] == -step[2]
				and step[0] >= 0 and step[0] <= speed * dt, "dissipative slide at %.3f m/s per axis" % speed)
	var plane := Boat.water_plane(a.sim.state, 0.0, a.lake)
	var delta := 0.0001
	var velocity := (Lake.water_height_down(a.lake, 90.0, 125.0, delta)
			- Lake.water_height_down(a.lake, 90.0, 125.0)) / delta
	_check(absf(velocity - plane[7]) < 0.0001, "analytic vertical velocity matches lake displacement rate")
	var ok := a.arm(0.0, 0.0) and b.arm(0.0, 0.0)
	var peak := 0.0
	for i in 480:
		var steer := -0.45 if i > 240 else 0.0
		if not a.tick_once(1.0, steer) or not b.tick_once(1.0, steer):
			ok = false
			break
		for j in 13:
			peak = maxf(peak, absf(a.sim.state[j] - b.sim.state[j]))
		for j in 4:
			peak = maxf(peak, absf(a.sim.continuous[j] - b.sim.continuous[j]))
		ok = ok and a.sim.modes == b.sim.modes
	_check(ok and a.sim.state[3] > 3.0 and a.sim.state[12] < -0.1 and a.sim.continuous[2] < 1.0,
			"powered port turn on Club waves, charge consumed")
	var label := "native/reference" if b.native != null else "reference repeat only (native unavailable)"
	_check(ok and peak < 1e-8, "%s trajectory peak difference %.12f" % [label, peak])
	a.free()
	b.free()


func _initialize() -> void:
	_hydrostatics()
	_heel()
	_prop_disc()
	_appendage_flow()
	_drive()
	var coarse := _heave(1)
	var medium := _heave(2)
	var fine := _heave(4)
	_check(absf(medium - fine) < absf(coarse - medium) and absf(coarse - fine) < 1e-6,
			"calm heave converges at 1, 2 and 4 substeps per tick")
	_trajectory()
	print("boat dynamics failures: ", failures)
	quit(1 if failures else 0)
