extends "reference.gd"

## Capture a single unbroken session. Only the resulting commands go to C++.
const CircuitPilot := preload("../../performance/godtest/pilot.gd")
const Math3 := preload("res://physics/math3d.gd")
var minimum_margin := INF
var closest_tick := -1


func _sample(flight, output: FileAccess, runway: Dictionary) -> bool:
	var state: PackedFloat64Array = flight.sim.state
	var gear: PackedFloat64Array = flight.gear_compressions(state)
	# Guidance observes every fourth tick. Check the full gear footprint
	# at every supported endpoint, including the last tick of the rollout.
	if gear.size() == 3 and maxf(gear[0], maxf(gear[1], gear[2])) > 0.0:
		var contacts: Array = flight.current_landing_gear(state).get("contacts", [])
		if contacts.size() != 3:
			return false
		for contact: Dictionary in contacts:
			var offset := Math3.q_rotate(state.slice(6, 10), contact.position)
			var margin := minf(runway.length_east_west * 0.5 - absf(state[1] + offset[1] - runway.center_east),
					runway.width_north_south * 0.5 - absf(state[0] + offset[0] - runway.center_north))
			if not is_finite(margin) or margin < 0.0:
				printerr("gear outside Club at ", flight.sim.tick, " by ", -margin)
				return false
			if margin < minimum_margin:
				minimum_margin = margin
				closest_tick = flight.sim.tick
	return gear.size() == 3 and _record(flight, output) and output.store_buffer(gear.to_byte_array())


func _run(flight, output: FileAccess, scenario: String) -> bool:
	if scenario not in ["departure", "circuit"]:
		return false
	flight.input_enabled = true
	flight.trim_throttle = Flight.CRUISE_TRIM_THROTTLE
	flight.soft_hull_contacts = true
	flight.crash_auto_restart = false
	flight.rate_profile = "full"
	if not flight.setup_stage_backend("native"):
		return false
	flight.setup()
	var club: Dictionary = Field.load_from().field
	if not flight.set_field(club):
		return false
	flight.start_choice = Flight.START_RUNWAY
	flight.reset()
	if not flight.runway_start_outcome.get("ok", false) or flight.sim.tick != 0 \
			or flight.stage_backend_identity().get("backend") != "native" or flight.rates_active() \
			or not flight.engine_running:
		return false
	var driver := CircuitPilot.new()
	if not driver.configure(flight, club, {}, {aircraft = CircuitPilot.STIK}).ok \
			or not _sample(flight, output, driver.runway):
		return false
	flight.read_raw = driver.read_raw
	var kernel: Object = flight._native_stage._native
	var initial_answers: int = kernel.tick_stats().answers
	var phases := ["takeoff"]
	if scenario == "circuit":
		phases.append_array(["runway_circuit", "recover", "approach", "landing", "stop"])
	for phase: String in phases:
		if not driver.begin_phase(phase).ok:
			return false
		# Continue west on downwind before turning onto the existing approach.
		# A direct turn from the orbit reaches the gate facing away from Club.
		var downwind := phase == "recover"
		if phase == "landing":
			# Reduce the descent power so the idle rollout fits Club without brakes.
			driver.base_throttle = 0.25
		if downwind:
			driver.target_heading = -PI / 2.0
			driver.target_agl = 18.0
			driver.target_speed = 16.0
		# The orbit and return leave a long aligned final. Keep the level
		# approach active until the descent can reach the strip.
		while true:
			var east: float = flight.sim.state[1] - driver.runway.center_east
			if downwind:
				if east <= -460.0:
					break
			elif driver.done and (phase != "approach" or east >= -192.0):
				break
			var tick: int = flight.sim.tick
			if tick >= 60000 or tick - driver.phase_tick >= 24000:
				printerr("phase timeout ", phase, " at ", tick, " ", flight.sim.state)
				return false
			flight._physics_process(flight.sim.dt())
			var c: Dictionary = flight.commands
			var axes := PackedFloat64Array([c.roll, c.pitch, c.yaw, c.throttle])
			flight.sim.step()
			if driver.failed or driver.last_tick != tick or flight.sim.tick != tick + 1 \
					or kernel.tick_stats().answers != initial_answers + tick + 1 \
					or not flight.prop_strike.is_empty() or not flight.sim.fault_reason.is_empty() \
					or not output.store_buffer(axes.to_byte_array()) or not _sample(flight, output, driver.runway):
				printerr("failed ", phase, " tick ", tick, " ", driver.reason, flight.sim.fault_reason, flight.crash)
				return false
		print("Club ", phase, " tick ", flight.sim.tick, " NED ", flight.sim.state.slice(0, 3))
		if phase == "runway_circuit":
			print(driver.runway_circuit.receipt())
	print("Minimum supported runway margin ", minimum_margin, " at tick ", closest_tick)
	if scenario == "departure":
		return true
	print("Club touchdown ", driver.touchdown_data, " minimum runway margin ", driver.minimum_runway_margin)
	return driver.touchdown and driver.minimum_runway_margin >= 0 and driver.runway_circuit.complete
