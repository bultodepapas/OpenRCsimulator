extends SceneTree

## Independent passive oracle. No state or calibration is sent to the candidate.
const Flight := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Approach := preload("res://scenarios/runway_approach.gd")
const Pilot := preload("res://sim/landing_maneuver.gd")
const Card := preload("res://tests/crosswind_landing_card.gd")
const EXERCISE := "res://data/scenarios/traveling_crosswind_final_v1.json"
const FieldView := preload("res://render/field.gd")
const Windsock := preload("res://render/windsock.gd")
var mast := PackedFloat64Array()


func _record(flight, output: FileAccess) -> bool:
	var state: Dictionary = flight.sim.checkpoint()
	for field in ["inputs", "previous", "state", "aux", "continuous", "last_loads"]:
		if not output.store_buffer(state[field].to_byte_array()):
			return false
	var d: Dictionary = flight.surface_angles_deg()
	return output.store_buffer(PackedFloat64Array([d.aileron_right, d.aileron_left,
		d.elevator, d.rudder]).to_byte_array())


func _runway(flight, output: FileAccess, scenario: String, kernel: Object, answers: int, heading: float) -> bool:
	if not flight.airframe_surfaces.is_empty() or not flight.ground_surfaces.is_empty() or not flight._lake.is_empty() \
			or not flight._rc_track.is_empty() or not flight._collision_world.is_empty():
		return false
	flight.crash_auto_restart = false
	for i in 5400:
		var state: PackedFloat64Array = flight.sim.state
		var relative_x := cos(heading / 2.0) * state[7] + sin(heading / 2.0) * state[8]
		var roll := clampf(-1.5 * relative_x - 0.05 * state[10], -1.0, 1.0)
		var pilot := {roll = roll, pitch = 0.0, yaw = 0.0, throttle = 0.0}
		if scenario == "hard":
			pilot.pitch = -0.05
		elif scenario == "dive":
			pilot = {roll = 0.0, pitch = -0.29, yaw = 0.0, throttle = 0.3}
		elif scenario == "flare":
			pilot.pitch = 0.14 if i >= 4580 and i < 4820 else 0.0
		elif scenario not in ["glide", "east", "west"]:
			return false
		if not output.store_buffer(PackedFloat64Array([pilot.roll, pilot.pitch, pilot.yaw, pilot.throttle]).to_byte_array()) \
				or not flight.prepare_external_tick(pilot).get("ok", false):
			return false
		if not flight.step_external_tick():
			if flight.crash.is_empty() or flight.sim.tick != i or kernel.tick_stats().answers != answers + i:
				return false
			var impact = flight.crash.impact
			print(scenario, " terminal ", impact.trigger, " tick ", impact.tick)
			return impact.tick == i and output.store_line(impact.trigger) and output.store_buffer(
				PackedFloat64Array([impact.point_index, flight.crash.speed, flight.crash.sink]).to_byte_array())
		if flight.sim.tick != i + 1 or kernel.tick_stats().answers != answers + i + 1 \
				or not flight.sim.fault_reason.is_empty() or not _record(flight, output):
			return false
		var travel: PackedFloat64Array = flight.gear_compressions(flight.sim.state)
		if travel.size() != 3 or not output.store_buffer(travel.to_byte_array()):
			return false
		if flight.soft_hull_contacts and not output.store_64(flight.prop_strike.get("tick", 0)):
			return false
	return scenario in ["glide", "east", "west", "flare"]


func _final_samples(flight, output: FileAccess) -> bool:
	var sites := [flight.sim.state.slice(0, 3), mast]
	for site: PackedFloat64Array in sites:
		var wind: PackedFloat64Array = flight._weather.sample_world(site, flight.sim.time())
		if wind.size() != 3 or not is_finite(wind[0]) or wind[1] != 0 or wind[2] != 0 or not output.store_double(wind[0]):
			return false
	return true


func _final(flight, output: FileAccess, east: bool) -> bool:
	var field: Dictionary = Field.load_from().field
	for cue: Dictionary in field.flight_cues:
		if cue.type == "windsock" and cue.id == "windsock":
			var sock := Windsock.build(cue)
			var observe := func(site: PackedFloat64Array, time_s: float) -> PackedFloat64Array:
				mast = site.duplicate()
				return flight._weather.sample_world(site, time_s)
			FieldView._cue_wind(sock, 0.0, [], observe, {})
			sock.free()
	if mast.size() != 3:
		return false
	if not flight.set_field(field) or not Approach.configure(flight, field, east).is_empty():
		return false
	var card := Card.new(east)
	card.trim_beta = flight.start.beta
	var pilot := Pilot.new(flight.start.state[0], east, flight.start.throttle, flight.start.pitch_command)
	flight.crash_auto_restart = false
	flight.reset()
	if flight.stage_backend_identity().backend != "native" or not flight.is_flyable() \
			or flight.sim.tick != 0 or not _record(flight, output) or not _final_samples(flight, output):
		return false
	var kernel: Object = flight._native_stage._native
	var answers: int = kernel.tick_stats().answers
	var first := -1
	for i in 3300:
		var travel: PackedFloat64Array = flight.gear_compressions(flight.sim.state)
		if travel.size() != 3:
			return false
		var clearance := -maxf(travel[0], maxf(travel[1], travel[2]))
		if first < 0 and clearance < 0:
			first = i
		var c := card.commands(flight, pilot, clearance)
		if not output.store_buffer(PackedFloat64Array([c.roll, c.pitch, c.yaw, c.throttle]).to_byte_array()) \
				or not flight.prepare_external_tick(c).get("ok", false) or not flight.step_external_tick() \
				or flight.sim.tick != i + 1 or kernel.tick_stats().answers != answers + i + 1 \
				or not flight.prop_strike.is_empty() or not flight.sim.fault_reason.is_empty() or not _record(flight, output):
			printerr("failed final tick ", i, " ", flight.sim.fault_reason)
			return false
		if not output.store_buffer(flight.gear_compressions(flight.sim.state).to_byte_array()) \
				or not _final_samples(flight, output):
			return false
	print("native final east=", east, " first compression=", first, " tick=", flight.sim.tick)
	return first > 0


func _keyboard(flight, output: FileAccess, east: bool) -> bool:
	var field: Dictionary = Field.load_from().field
	if not flight.set_field(field) or not Approach.configure(flight, field, east).is_empty():
		return false
	flight.input_enabled = true
	flight.rate_profile = "sport"
	flight.crash_auto_restart = false
	flight.reset()
	if not flight.is_flyable() or flight.external_driver_enabled or flight.radio.connected \
			or flight.effective_rate_profile() != "sport" or not _record(flight, output):
		return false
	var kernel: Object = flight._native_stage._native
	var answers: int = kernel.tick_stats().answers
	var codes := [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_A, KEY_D, KEY_S, KEY_W]
	var previous := 0
	var checkpoint := {}
	for ordinal in 1420:
		var i := ordinal if ordinal < 720 else ordinal - 700
		if ordinal == 20:
			checkpoint = flight.checkpoint()
		if ordinal == 720:
			flight.reset()
			if not flight.restore_checkpoint(checkpoint) or not flight.sim.paused \
					or not flight.hand_control_to_pilot() or not _record(flight, output):
				return false
			flight.resume()
			if flight.sim.paused:
				return false
			if flight.stage_backend_identity().get("backend") != "native":
				return false
			kernel = flight._native_stage._native
			answers = kernel.tick_stats().answers - 20
		# Short reversals, simultaneous opposites, throttle release and both limits.
		var mask := 64 if i < 96 else (128 if i < 600 else 0)
		if i < 240:
			mask |= [0, 2, 1, 3, 8, 4, 12, 32, 16, 48][(i / 12) % 10]
		if i == 602:
			mask = 255
		for j in 8:
			if (mask ^ previous) & (1 << j):
				var key := InputEventKey.new()
				key.keycode = codes[j]
				key.physical_keycode = codes[j]
				key.pressed = bool(mask & (1 << j))
				Input.parse_input_event(key)
		Input.flush_buffered_events()
		previous = mask
		flight._physics_process(flight.sim.dt())
		flight.sim.step()
		output.store_8(mask)
		if flight.sim.tick != i+1 or kernel.tick_stats().answers != answers+i+1 or not _record(flight, output):
			printerr("manual flight stopped at ", i, " ", flight.sim.fault_reason, " current=", flight.sim.tick, " answers=", kernel.tick_stats().answers, " base=", answers)
			return false
	print("native keyboard sport east=", east, " tick=", flight.sim.tick, " including 700 after handback")
	return true


func _run(flight, output: FileAccess, scenario: String) -> bool:
	flight.input_enabled = false
	var keyboard := scenario in ["keyboard-east", "keyboard-west"]
	var approach := keyboard or scenario in ["final-east", "final-west"]
	if approach and not flight.setup_weather(JSON.parse_string(FileAccess.get_file_as_string(EXERCISE))):
		return false
	var soft := approach or scenario.begins_with("soft-")
	scenario = scenario.trim_prefix("soft-")
	flight.soft_hull_contacts = soft
	if not flight.setup_stage_backend("native"):
		return false
	flight.setup()
	if flight.stage_backend_identity().get("backend") != "native" or flight.soft_hull_contacts != soft:
		return false
	if keyboard:
		return _keyboard(flight, output, scenario == "keyboard-east")
	if not flight.configure_external_driver():
		return false
	if approach:
		return _final(flight, output, scenario == "final-east")
	var heading := PI / 2.0 if scenario == "east" else (-PI / 2.0 if scenario == "west" else 0.0)
	if not flight.external_spawn_airborne(0.0, 0.0, 45.0, heading) or not _record(flight, output):
		return false
	var kernel: Object = flight._native_stage._native
	var answers: int = kernel.tick_stats().answers
	if not scenario.is_empty():
		return _runway(flight, output, scenario, kernel, answers, heading)
	var checkpoint := {}
	for i in 960:
		var pilot := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = flight.start.throttle}
		if i >= 240:
			pilot = {roll = 0.13 * sin(i * 0.04), pitch = -0.08 * cos(i * 0.07),
				yaw = 0.11 * sin(i * 0.05), throttle = 0.4 + 0.23 * cos(i * 0.03)}
		if i == 480:
			checkpoint = flight.checkpoint()
		if i == 720:
			pilot = {roll = 1.0, pitch = 1.0, yaw = 1.0, throttle = 1.0}
		if not output.store_buffer(PackedFloat64Array([pilot.roll, pilot.pitch, pilot.yaw, pilot.throttle]).to_byte_array()):
			return false
		if not flight.prepare_external_tick(pilot).get("ok", false) or not flight.step_external_tick():
			return false
		var sim = flight.sim
		if sim.tick != i + 1 or kernel.tick_stats().answers != answers + sim.tick or not sim.fault_reason.is_empty():
			return false
		if not _record(flight, output):
			return false
	flight.reset()
	if flight.sim.tick != 0 or not _record(flight, output):
		return false
	if not flight.restore_checkpoint(checkpoint) or not flight.sim.paused or flight.sim.tick != 480:
		return false
	return _record(flight, output)


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	var args := OS.get_cmdline_user_args()
	var output := FileAccess.open(args[0], FileAccess.WRITE) if args.size() in [1, 2] else null
	var flight := Flight.new()
	var success := output != null and _run(flight, output, args[1] if args.size() == 2 else "")
	if output:
		output.close()
	flight.free()
	quit(0 if success else 1)
