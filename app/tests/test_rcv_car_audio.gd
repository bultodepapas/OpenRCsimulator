## Check the detached mix, independently of audio hardware and mixer latency.
extends SceneTree

const Neve := preload("res://vehicles/ground/neve_360_voice.gd")
const Electric := preload("res://audio/electric_car_voice.gd")
const Nitro := preload("res://audio/nitro_voice.gd")
const Player := preload("res://audio/car_audio.gd")
const Body := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")

var checks := 0
var failures := 0
var model: Dictionary


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL " + label)


func _rms(block: PackedVector2Array) -> float:
	var energy := 0.0
	for sample in block:
		if not sample.is_finite() or absf(sample.x) > Electric.MAX_OUTPUT_PEAK or sample.x != sample.y:
			return NAN
		energy += sample.x * sample.x
	return sqrt(energy / block.size())


func _state(spin: float) -> PackedFloat64Array:
	var state := PackedFloat64Array()
	state.resize(Body.STATE_SIZE)
	for i in 4:
		state[Body.WHEEL_SPIN + i] = spin
	return state


func _motor(spin: float, duty: float, brake := 0.0, scale := 1.0) -> float:
	var voice := Electric.new()
	voice.set_wheels(_state(spin), model)
	var torque := PackedFloat64Array([-brake, -brake, -brake, -brake])
	voice.observe({"wheel_brake_torque_n_m": torque, "damage": {"drive_scale": scale}},
		{"throttle": duty, "reverse": spin < 0.0}, false, true)
	voice.render(2048)
	_check("shaft follows wheel speed", absf(voice.shaft_hz - absf(spin) * 8.0 / TAU) < 0.01)
	return _rms(voice.render(2048))


func _amplitude(block: PackedVector2Array, hz: float) -> float:
	var real := 0.0
	var imaginary := 0.0
	for i in block.size():
		var angle := TAU * hz * i / Electric.RATE
		real += block[i].x * cos(angle)
		imaginary += block[i].x * sin(angle)
	return 2.0 * sqrt(real * real + imaginary * imaginary) / block.size()


func _steady_tracks(tracked: Dictionary, state: PackedFloat64Array, road: Dictionary, controls := {}) -> PackedVector2Array:
	var voice := Neve.new()
	voice.set_wheels(state, tracked)
	voice.observe(road, controls, false, true)
	voice.render(4096)
	return voice.render(3675)


func _check_track_cues(tracked: Dictionary) -> void:
	# Separate the left and right shoe rates (96 and 132 Hz) in the mono mix.
	var state := _state(8.0 * TAU)
	state[Body.WHEEL_SPIN + 1] = 11.0 * TAU
	state[Body.WHEEL_SPIN + 3] = 11.0 * TAU
	var road := {"wheel_in_contact": PackedByteArray([1, 1, 1, 1]),
		"wheel_load_n": PackedFloat64Array([8, 8, 8, 8])}
	var supported := _steady_tracks(tracked, state, road)
	road.wheel_load_n = PackedFloat64Array([0, 8, 0, 8])
	var lifted := _steady_tracks(tracked, state, road)
	_check("one free belt loses its low thud and exposes its spur mesh",
		_amplitude(lifted, 96.0) < 0.5 * _amplitude(supported, 96.0)
		and _amplitude(lifted, 576.0) > 1.5 * _amplitude(supported, 576.0)
		and _amplitude(lifted, 132.0) > 0.007 and _rms(lifted) > 0.0)

	# Isolate a single moving side to distinguish drag from service braking.
	state[Body.WHEEL_SPIN + 1] = 0.0
	state[Body.WHEEL_SPIN + 3] = 0.0
	var limit: float = tracked.brake_torque_per_wheel_nm
	var drag: float = limit * tracked.track_drag_brake_fraction
	var coast := _steady_tracks(tracked, state, {})
	var opposite := _steady_tracks(tracked, state, {"wheel_brake_torque_n_m": PackedFloat64Array([0, -limit, 0, -limit])})
	_check("torque on a stationary belt cannot excite the other motor", coast == opposite)
	var hold := _steady_tracks(tracked, state, {"wheel_brake_torque_n_m": PackedFloat64Array([-drag, 0, -drag, 0])})
	var brake := _steady_tracks(tracked, state, {"wheel_brake_torque_n_m": PackedFloat64Array([-limit, 0, -limit, 0])}, {"brake": 1.0})
	_check("low drag order yields to electrical braking at equal speed",
		_amplitude(hold, 192.0) > 0.006 and _amplitude(brake, 192.0) < 0.002
		and _amplitude(brake, 972.0) > 1.7 * _amplitude(hold, 972.0))
	road.wheel_load_n.fill(8.0)
	road.wheel_longitudinal_force_n = PackedFloat64Array([-2.5, 0, -2.5, 0])
	var overrun := _steady_tracks(tracked, state, road, {"throttle": 0.1})
	_check("back-driven belt sounds drag under partial throttle", _amplitude(overrun, 192.0) > 0.006)
	var parked := _steady_tracks(tracked, _state(0.0), road)
	road.wheel_slip_speed_m_per_s = PackedFloat64Array([0.25, 0, 0.25, 0])
	_check("parked drive is silent but a locked slide still scrubs", _rms(parked) == 0.0
		and _rms(_steady_tracks(tracked, _state(0.0), road)) > 0.0)
	state[Body.WHEEL_SPIN] *= 2.0
	state[Body.WHEEL_SPIN + 2] *= 2.0
	var fast := _steady_tracks(tracked, state, {})
	_check("5.2 kHz pinion rolls off while the motor fundamental remains",
		_amplitude(fast, 5184.0) < 0.7 * _amplitude(coast, 2592.0) and _amplitude(fast, 648.0) > 0.006)


func _check_tracks(tracked: Dictionary) -> void:
	# Eight sprocket turns per second, one side coasting in air. The window
	# spans whole numbers of shoe, gear and brushless motor cycles.
	var state := _state(0.0)
	state[Body.WHEEL_SPIN] = -8.0 * TAU
	state[Body.WHEEL_SPIN + 2] = -8.0 * TAU
	var twin := Neve.new()
	twin.set_wheels(state, tracked)
	twin.observe({}, {}, false, true)
	twin.render(4096)
	var coast := twin.render(3675)
	var next := twin.render(3675)
	for i in next.size():
		next[i] -= coast[i]
	_check("successive complete rotations vary the shoe strikes", _rms(next) > 0.0001)
	_check("12 shoes and 72 spur teeth per sprocket turn in reverse",
		_amplitude(coast, 96.0) > 0.008 and _amplitude(coast, 576.0) > 0.004)
	_check("fast pinion stays at 16 times the reduced motor rate", _amplitude(coast, 2592.0) > 0.003)
	var road := {"surface_id": "asphalt", "wheel_in_contact": PackedByteArray([1, 1, 1, 1]),
		"wheel_load_n": PackedFloat64Array([8, 8, 8, 8]),
		"wheel_longitudinal_force_n": PackedFloat64Array([-5, 5, -5, 5]),
		"wheel_slip_speed_m_per_s": PackedFloat64Array([0.25, 0, 0.25, 0])}
	state[Body.WHEEL_SPIN + 1] = 8.0 * TAU
	state[Body.WHEEL_SPIN + 3] = 8.0 * TAU
	state[Body.STEER] = -tracked.max_steer_angle_rad
	var original := var_to_bytes([road, state])
	var pivot := Neve.new()
	var replay := Neve.new()
	var turn := {"steering": -1.0}
	for voice in [pivot, replay]:
		voice.set_wheels(state, tracked)
		voice.observe(road, turn, false, true)
	var block := pivot.render(4096)
	var split := replay.render(753)
	split.append_array(replay.render(3343))
	_check("pivot mix is deterministic across generator refills and detached",
		block == split and original == var_to_bytes([road, state]) and _rms(block) > 0.0)
	_check("supported pivot scrub below car skid speed", pivot.last_skid_level > 0.0)
	var light := Neve.new()
	var unladen := road.duplicate(true)
	unladen.wheel_longitudinal_force_n.fill(0.0)
	light.set_wheels(state, tracked)
	light.observe(unladen, turn, false, true)
	_check("measured traction loads the motors at equal track speed", _rms(block) > 1.25 * _rms(light.render(4096)))
	replay.observe(road, {"steering": 0.0}, false, true)
	_check("released pivot winds down without commanded drive load",
		replay.shafts[0]._load == 0.0 and replay.shafts[1]._load == 0.0 and _rms(replay.render(512)) > 0.0)
	var soft := Neve.new()
	road.surface_id = "mud"
	soft.set_wheels(state, tracked)
	soft.observe(road, turn, false, true)
	_check("mud softens shoe strikes and scrub", _rms(soft.render(4096)) < _rms(block) and soft.last_skid_level < pivot.last_skid_level)
	road.wheel_load_n.fill(0.0)
	pivot.observe(road, {}, false, true)
	pivot.render(512)
	_check("unloaded tracks still turn without false ground scrub", _rms(pivot.render(512)) > 0.0 and pivot.last_skid_level == 0.0)
	pivot.observe(road, {}, true, true)
	_check("pause cuts both tracks and resonance", _rms(pivot.render(512)) == 0.0)
	pivot.set_wheels(_state(0.0), tracked)
	pivot.observe(road, {"throttle": 1.0}, false, true)
	_check("no rotation after pause stays silent even with command", _rms(pivot.render(512)) == 0.0)


func _check_track_stop(tracked: Dictionary) -> void:
	# Stop the right shaft while the left keeps spinning. After the fade,
	# the mixed block must match a voice that only ever ran the left shaft.
	var twin := Neve.new()
	var single := Neve.new()
	var left_only := _state(50.0)
	left_only[Body.WHEEL_SPIN + 1] = 0.0
	left_only[Body.WHEEL_SPIN + 3] = 0.0
	twin.set_wheels(_state(50.0), tracked)
	single.set_wheels(left_only, tracked)
	for voice in [twin, single]:
		voice.observe({}, {}, false, true)
		voice.render(2048)
		voice.set_wheels(left_only, tracked)
		voice.observe({}, {}, false, true)
		voice.render(2048)
	var left := twin.render(2048)
	_check("a stopped shaft leaves the other track intact", _rms(left) > 0.0 and left == single.render(2048))
	twin.set_wheels(_state(0.0), tracked)
	twin.observe({}, {}, false, true)
	_check("last shaft fades then stays silent across refills", _rms(twin.render(2048)) > 0.0
		and _rms(twin.render(2048)) == 0.0 and _rms(twin.render(753)) == 0.0)


func _initialize() -> void:
	_check("reserve one slow driver burst", Player.EngineAudio.refill_target(4096, 4096.0 / 44100.0, 0.016, Electric.RATE) == 2176)
	_check("normal driver and 60 Hz use short queue", Player.EngineAudio.refill_target(4096, 0.01, 0.016, Electric.RATE) == 772)
	var queued := 128
	for i in 4:
		var limit := Player.refill_limit(queued, 0.006, 0.086 - 0.006 * i)
		var frames := Player.bounded_refill_frames(4096, 4096 - queued, 2176, limit)
		_check("long driver burst split across fast draws", frames == 512)
		queued += frames
	_check("same full reserve before next mix", queued == 2176)
	_check("prime empty queue immediately", Player.refill_limit(0, 0.006, 0.09) >= 2176)
	_check("recover after slow frame", Player.refill_limit(128, 0.032, 0.06) >= 2048)
	_check("imminent mix takes priority", Player.refill_limit(128, 0.006, 0.01) >= 2048)
	model = Data.load_default().model
	_check("stationary motor is silent", _motor(0.0, 0.0) == 0.0)
	var coast := _motor(50.0, 0.0)
	_check("loaded drivetrain stands out above coasting gears", coast > 0.0 and _motor(50.0, 1.0) > coast * 1.5)
	_check("back EMF and damage reduce motor sound", _motor(50.0, 0.2) == coast and _motor(50.0, 1.0, 0.0, 0.0) == coast)
	_check("reverse has positive pitch and reduced torque", _motor(-50.0, 1.0) > coast and _motor(-50.0, 1.0) < _motor(50.0, 1.0))
	_check("brake torque colors lift-off", _motor(50.0, 0.0, model.brake_torque_per_wheel_nm) > coast)
	var pivot := Electric.new()
	var spins := _state(50.0)
	spins[Body.WHEEL_SPIN] = -50.0
	spins[Body.WHEEL_SPIN + 2] = -50.0
	pivot.set_wheels(spins, model)
	pivot.observe({}, {}, false, true)
	_check("opposing wheel rotation still drives gears", _rms(pivot.render(1024)) > 0.0)
	var twin := Neve.new()
	var tracked: Dictionary = Data.load_vehicle("neve-360").model
	_check_tracks(tracked)
	_check_track_cues(tracked)
	_check_track_stop(tracked)
	spins[Body.WHEEL_SPIN] = -25.0
	spins[Body.WHEEL_SPIN + 2] = -25.0
	twin.set_wheels(spins, tracked)
	twin.observe({}, {}, false, true)
	_check("tracks mix both motors", _rms(twin.render(2048)) > 0.0)
	_check("independent R4 shaft frequencies", absf(twin.shafts[0].shaft_hz - 25.0 * 20.25 / TAU) < 0.01
		and absf(twin.shafts[1].shaft_hz - 50.0 * 20.25 / TAU) < 0.01)
	var road := {"forward_speed_m_per_s": 7.0, "surface_id": "asphalt", "wheel_in_contact": PackedByteArray([1, 1, 1, 1]),
		"wheel_load_n": PackedFloat64Array([10, 10, 10, 10]), "wheel_slip_ratio": PackedFloat64Array([1, 1, 1, 1]),
		"wheel_slip_speed_m_per_s": PackedFloat64Array([0, 0, 0, 0])}
	var original := var_to_bytes(road)
	var stopped := Nitro.new()
	var rolling := Electric.new()
	stopped.observe(road, {}, false, true)
	rolling.observe(road, {}, false, true)
	var hard := stopped.render(2048)
	_check("same road with stopped engine or motor", _rms(hard) > 0.0 and hard == rolling.render(2048))
	_check("observation is detached and low slip speed overrides ratio", original == var_to_bytes(road) and stopped.last_skid_level == 0.0)
	road.surface_id = "runway"
	var turf := Nitro.new()
	turf.observe(road, {}, false, true)
	var grass := turf.render(2048)
	_check("airfield grass runway differs from pavement", _rms(grass) > _rms(hard))
	for row in [{"id": "helicopter-pad-surface", "type": "rotorpad"}, {"id": "strip", "type": "runway"}]:
		var field := Nitro.new()
		field.set_surfaces([row])
		road.surface_id = row.id
		field.observe(road, {}, false, true)
		_check("surface type takes priority over the field label", field.render(2048) == grass)
	road.surface_id = "gravel"
	var loose := Nitro.new()
	loose.observe(road, {}, false, true)
	_check("loose surface has stronger rolling texture", _rms(loose.render(2048)) > _rms(hard) * 1.4)
	road.wheel_slip_speed_m_per_s[0] = 6.0
	for voice in [Electric.new(), Nitro.new()]:
		voice.set_wheels(_state(0.0), model)
		var vertical := road.duplicate(true)
		vertical.speed_m_per_s = 5.0
		vertical.wheel_slip_speed_m_per_s[0] = 0.0
		voice.observe(vertical, {}, false, true)
		_check("vertical speed does not sound like rolling", _rms(voice.render(512)) == 0.0)
		voice.set_wheels(_state(70.0), model)
		voice.observe(road, {}, false, true)
		_check("loaded sliding tire", _rms(voice.render(2048)) > 0.0 and voice.last_skid_level > 0.0)
		road.wheel_load_n[0] = 0.0
		voice.observe(road, {}, false, true)
		voice.render(256)
		voice.render(256)
		_check("unloaded tire cannot scrub", voice.last_skid_level == 0.0)
		road.wheel_load_n[0] = 10.0
		voice.set_wheels(_state(0.0), model)
		voice.observe({}, {}, false, true)
		voice.render(2048)
		_check("airborne fades to silence", _rms(voice.render(1024)) == 0.0)
		voice.capture_contact({"wheel_load_n": PackedFloat64Array([27, 27, 27, 27])}, 40.0)
		voice.capture_contact({"wheel_load_n": PackedFloat64Array([60, 60, 60, 60])}, 40.0)
		voice.capture_contact(road, 40.0)
		voice.observe({}, {}, false, true)
		_check("landing survives until next mix", _rms(voice.render(512)) > 0.05)
		voice.capture_contact({"wall_normal_load_n": 250.0}, 40.0)
		voice.render(4096)
		voice.render(4096)
		voice.capture_contact({"wall_normal_load_n": 250.0}, 40.0)
		_check("sustained wall pressure does not retrigger", _rms(voice.render(512)) < 0.0001)
		voice.capture_contact(road, 40.0)
		voice.capture_contact({"wall_normal_load_n": 250.0}, 40.0)
		_check("wall impact after release", _rms(voice.render(512)) > 0.05)
		voice.observe(road, {}, true, true)
		_check("pause silences all layers", _rms(voice.render(256)) == 0.0)
		voice.observe({}, {}, false, true)
		_check("resume discards old impacts", _rms(voice.render(128)) == 0.0)
		voice.observe({}, {}, true, true)
		voice.capture_contact({"wall_normal_load_n": 250.0}, 40.0)
		voice.observe({}, {}, false, true)
		_check("accepted hit before first resumed render", _rms(voice.render(512)) > 0.05)
		voice.observe({}, {}, true, true)
		voice.observe({}, {}, false, true)
		var hull := {"damage": {"last_impact_energy_j": 0.0}, "hull_in_contact": PackedByteArray([1])}
		voice.observe(hull, {}, true, true)
		hull.damage.last_impact_energy_j = 6.0
		voice.capture_contact(hull, 40.0)
		voice.observe(hull, {}, false, true)
		_check("shell-only hit on first resumed tick", _rms(voice.render(512)) > 0.05)
		voice.render(4096)
		voice.render(4096)
		voice.capture_contact(hull, 40.0)
		_check("old damage energy stays silent", _rms(voice.render(512)) < 0.0001)
	var idle := Nitro.new()
	idle.observe({"engine_rpm": 4500.0, "engine_running": true, "fuel_kg": 0.1}, {}, false, true)
	idle.render(1024)
	_check("initial observation starts at idle without false rev", idle.current_rpm == 4500.0 and idle.last_transient_level == 0.0)
	idle.observe(road, {}, false, true)
	idle.render(256)
	_check("stall stops crank and keeps tires audible", not idle.is_sound_eligible() and _rms(idle.render(1024)) > 0.0)
	var stopped_phase := idle.phase_cycles
	idle.render(128)
	_check("no crank creep after stop", stopped_phase == idle.phase_cycles)
	await process_frame
	var player := Player.new()
	player.voice = rolling
	root.add_child(player)
	player.observe(road, {}, false, true)
	_check("electric fills bounded generator", player.refill() > 0 and player.queued_frames <= player.capacity_frames)
	player.observe(road, {}, false, false)
	_check("mute discards queue", not player.playing and player.refill() == 0 and player.queued_frames == 0)
	player.observe(road, {}, false, true)
	_check("unmute starts a fresh generator", player.playing and player.refill() > 0)
	player.queue_free()
	await process_frame
	print("CAR_AUDIO_CHECKS=%d FAILURES=%d" % [checks, failures])
	quit(1 if failures else 0)
