## Impulso XL installed data and powered flight through the public fixed-wing session.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const Data := preload("res://physics/aircraft_data.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const Flight := preload("res://sim/flight_session.gd")
const Body := preload("res://physics/rigid_body.gd")
const ID := "impulso-xl"
const RHO := 1.225
var failures := 0
var checks := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_check(Catalog.is_player_selectable(ID) and Catalog.can_fly(ID) and Roster.ids().count(ID) == 1
		and Roster.step("extra-300-electric", 1) == ID, "single flyable Home choice")
	_check(Catalog.default_battery_mode(ID) == "pack", "finite pack by default")
	var ideal := Data.load_file(Catalog.data_for(ID, "ideal"))
	var pack := Data.load_file(Catalog.data_for(ID, "pack"))
	_check(ideal.ok and pack.ok, "both installations load")
	if ideal.ok and pack.ok:
		_installations(ideal.model, pack.model)
		_static_bench(ideal.model.propulsion, pack.model)
		_flight()
	print("Impulso XL physics %d checks, %d failed" % [checks, failures])
	quit(int(failures > 0))


func _installations(ideal: Dictionary, pack: Dictionary) -> void:
	_check(pack.id == ID and ideal.id == ID and pack.cg_le == ideal.cg_le
		and pack.mass_kg == ideal.mass_kg and pack.inertia == ideal.inertia, "identical airframe and balance")
	_check(absf(pack.mass_kg - 2.08) < 1e-8 and absf(pack.cg_le[0] - 0.15) < 1e-8
		and absf(pack.cg_le[1]) < 1e-8 and absf(pack.cg_le[2] + 0.005) < 1e-8, "loaded 6S balance")
	var loading: float = pack.mass_kg * 10.0 / pack.reference.S
	_check(absf(pack.reference.b - 1.5) < 1e-9 and loading > 30 and loading < 31, "light wing loading in g/dm²")
	var battery: Dictionary = pack.propulsion.battery
	_check(battery.kind == "pack_ecm" and battery.series == 6 and battery.parallel == 1
		and battery.rated_capacity_ah == 2.6 and battery.mass_kg == 0.372
		and battery.mount_inventory_id == "item_battery_main", "one 372 g pack in the inventory")
	var throws: Dictionary = pack.controls.throw_deg
	var low: Dictionary = pack.controls.rates.normal
	_check(throws.aileron == 45 and throws.elevator == 55 and throws.rudder == 50
		and absf(low.elevator * throws.elevator - 12.0) < 1e-8 and low.aileron_expo > 0,
		"normal and full travel remain distinct")
	_check(pack.landing_gear.contacts.size() == 3 and pack.landing_gear.substeps == 3,
		"two mains and tailwheel with contact refinement")


func _static_bench(ideal: Dictionary, model: Dictionary) -> void:
	# Reproduce the 16×7 manufacturer datum with a fixed terminal voltage.
	# Keep this calibration separate from the pack's coupled operating point.
	var prop := ideal.duplicate(true)
	prop.battery.voltage_v = 23.16
	var rpm := Propulsion.steady_rpm(1.0, 0.0, prop, RHO)
	var point := Propulsion.electric_source_state(rpm, 1.0, prop)
	var air := PackedFloat64Array([0.0, 0.0, 0.0])
	var tq := Propulsion.thrust_torque(air, rpm, prop, RHO)
	_check(absf(rpm - 8055.0) < 1 and absf(point.motor_current_a - 45.0) < 0.1
		and absf(tq[0] - 5.443 * 9.80665) < 0.1, "VOX static calibration")
	_check(tq[1] > 0 and absf(tq[1] - point.shaft_torque_nm) < 0.001, "steady shaft torque closes")
	var loaded: Dictionary = model.propulsion
	var full := Propulsion.steady_rpm(1.0, 0.0, loaded, RHO)
	var ratio: float = Propulsion.thrust_torque(air, full, loaded, RHO)[0] / (model.mass_kg * 9.80665)
	_check(ratio > 2.3 and ratio < 2.8, "rested pack static thrust margin")
	print("Impulso XL bench %.1f rpm, %.2f A, %.2f N, pack T/W %.3f" % [rpm, point.motor_current_a, tq[0], ratio])


func _flight() -> void:
	var flight := Flight.new()
	flight.input_enabled = false
	flight.setup(Catalog.data_for(ID, Catalog.default_battery_mode(ID)), ID)
	flight.start_choice = Flight.START_AIRBORNE
	flight.reset()
	_check(flight.is_flyable() and flight.battery_is_pack() and flight.wheel_count() == 3,
		"finite session trims with three spinning wheel states")
	if not flight.is_flyable():
		flight.free()
		return
	var start := flight.electrical_state()
	_check(start.esc_detected_cells == 6 and absf(start.esc_cutoff_voltage_v - 19.2) < 1e-8
		and start.esc_state == "normal", "6S supervisor at start")
	flight.sim.inputs[3] = 1.0
	for tick in 120:
		flight.sim.step()
	var power := flight.electrical_state()
	_check(power.pack_current_a > 15.0 and power.bus_voltage_v < power.ocv_v
		and power.soc < start.soc and power.pack_heat_j > 0.0 and power.terminal_energy_j > 0.0,
		"loaded pack sags, heats and supplies energy")
	_check(absf(power.remaining_charge_c + power.consumed_charge_c - start.remaining_charge_c) < 1e-7,
		"charge budget closes")
	flight.sim.inputs[3] = 0.0
	flight.sim.inputs[0] = 1.0
	for tick in 60:
		flight.sim.step()
	var idle := flight.electrical_state()
	_check(idle.bus_voltage_v > power.bus_voltage_v and absf(idle.pack_current_a - 0.35) < 1e-8,
		"unloaded pack recovers while radio and auxiliaries stay powered")
	_check(flight.sim.tick == 180 and flight.sim.fault_reason.is_empty()
		and flight.sim.state[Body.RATE] > deg_to_rad(180), "rapid positive roll with finite state")
	flight.free()
