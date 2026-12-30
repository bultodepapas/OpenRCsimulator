## Installed A-10. Exercise the public flight session and the shared turbine model at sea level.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const GroundStart := preload("res://physics/ground_start.gd")
const Turbine := preload("res://physics/turbine.gd")
const ID := "a10-thunderbolt"
var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL A-10 ", label)


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	var flight := Flight.new()
	flight.input_enabled = false
	flight.setup(Catalog.data_for(ID), ID)
	root.add_child(flight)
	_check(flight.is_flyable(), "full-fuel trim " + str(flight.start_error))
	if flight.is_flyable():
		var model: Dictionary = flight.aircraft.model
		_check(flight.liquid_fuel_is_active() and flight.turbine_is_continuous(), "finite fuel and continuous spool")
		_check(flight.gear_is_retractable() and flight.wheel_count() == 3 and flight.flaps_available(), "retracts, wheels and flaps")
		_bench(model.propulsion)
		flight.start_choice = Flight.START_HALF_POWER
		flight.reset()
		_check(flight.is_flyable() and absf(flight.sim.inputs[3] - 0.5) < 1e-6, "Home half-power air start")
		flight.start_choice = Flight.START_AIRBORNE
		_fuel(flight)
		_runway(flight)
	flight.free()
	print("A-10 flight %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _bench(prop: Dictionary) -> void:
	var max_rpm := Turbine.steady_rpm(1.0, prop)
	var force := Turbine.thrust(max_rpm, 0.0, prop, 1.225)
	var at_speed := Turbine.thrust(max_rpm, 35.0, prop, 1.225)
	var loads := Turbine.loads(PackedFloat64Array([0.0, 0.0, 0.0]), max_rpm, prop, 1.225)
	_check(max_rpm == 154000.0 and Turbine.steady_rpm(0.0, prop) == 44000.0, "per-shaft RPM")
	_check(absf(force - 184.0) < 0.01 and at_speed < force and at_speed > 140.0, "installed pair and ram drag")
	_check(absf(Turbine.fuel_flow(max_rpm, prop) - 0.0104) < 1e-8, "two rated fuel flows")
	_check(loads[4] < 0.0 and absf(loads[5]) < 1e-9, "high thrust line pitches down without static yaw")
	print("A-10 installed %.2f N static, %.2f N at 35 m/s, static pitch moment %.2f Nm" % [force, at_speed, loads[4]])


func _fuel(flight: Node) -> void:
	var full: Dictionary = flight.mass_properties()
	_check(absf(full.mass_kg - 27.9814) < 0.001 and absf(full.volume_ml - 8000) < 0.01, "full pair of tanks")
	_check(flight.set_fuel_start_fill(0.5), "half fuel selected")
	flight.reset()
	var half: Dictionary = flight.mass_properties()
	_check(flight.is_flyable() and absf(half.mass_kg - 24.7407) < 0.001, "half-fuel trim")
	_check(full.cg_body_m[0] > half.cg_body_m[0] and full.inertia[1] > half.inertia[1], "forward tank fill moves the CG and changes inertia")
	flight.sim.inputs[4] = 1.0
	for tick in 120:
		flight.sim.step()
	var after: Dictionary = flight.mass_properties()
	_check(flight.sim.fault_reason.is_empty() and after.mass_kg < half.mass_kg and after.mass_kg > half.mass_kg - 0.006,
		"accepted steps burn fuel at the installed rate")
	_check(flight.gear_state().status == "extending", "gear travels in flight")


func _runway(flight: Node) -> void:
	var loaded := FieldLoader.load_from()
	var field_ok: bool = loaded.ok and flight.set_field(loaded.field)
	_check(field_ok, "field")
	if not field_ok:
		return
	var spot := GroundStart.threshold(loaded.field)
	_check(flight.set_fuel_start_fill(1.0), "full fuel selected")
	var ready: bool = spot.ok and flight.reset_on_runway(spot.north, spot.east, spot.heading)
	_check(ready, "runway start " + str(flight.start_error))
	if not ready:
		return
	_check(flight.gear_state().status == "down" and flight.sim.aux[0] == 44000, "idle and gear down")
	var initial: float = flight.mass_properties().mass_kg
	flight.sim.inputs[3] = 1.0
	flight.sim.inputs[flight.flap_input_index()] = 0.5
	for tick in 240:
		flight.sim.step()
	var rpm: float = flight.sim.aux[0]
	_check(rpm > 44000 and rpm < 154000, "one second into spool-up")
	_check(absf(flight.flap_angle_deg() - 20) < 0.01, "takeoff flaps")
	_check(flight.sim.tick == 240 and flight.sim.fault_reason.is_empty() and flight.mass_properties().mass_kg < initial,
		"runway roll advances at 240 Hz and burns fuel")
	print("A-10 runway RPM at 1 s %.0f, flaps %.1f°, mass %.4f kg" % [rpm, flight.flap_angle_deg(), initial])
