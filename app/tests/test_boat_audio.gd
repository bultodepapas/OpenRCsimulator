## RCB-07. Check mixer inputs without requiring speakers, scenery or a GPU.
extends SceneTree

const Activity := preload("res://vehicles/boat/boat_scene.gd")
const Design := Activity.Manta.Design
var failures := 0


func _check(ok: bool, label: String) -> void:
	print("ok " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id: String in [Design.SPRINT, Design.ELECTRIC, Design.NITRO]:
		await _exercise(id)
	var silent := Activity.new()
	silent.enable_world = false
	silent.enable_effects = false
	silent.enable_audio = false
	root.add_child(silent)
	_check(silent._audio == null and silent.find_children("*", "AudioStreamPlayer3D", true, false).is_empty(),
			"disabled ride has no sound players")
	silent.free()
	# Let the mixer retire the last stopped playbacks before shutdown.
	await create_timer(0.25).timeout
	print("Boat audio failures: ", failures)
	quit(int(failures != 0))


func _exercise(id: String) -> void:
	var ride := Activity.new()
	ride.enable_world = false
	ride.enable_effects = false
	ride.vehicle_id = id
	root.add_child(ride)
	ride.set_process(false)
	ride.set_physics_process(false)
	var mix := ride._audio
	var s := ride.session
	var nitro := id == Design.NITRO
	var sprint := id == Design.SPRINT
	var name := "two_stroke" if nitro else "sprint" if sprint else "outboard"
	_check(mix.motor.stream.resource_path.ends_with("/" + name + ".wav"), "own engine " + id)
	for voice: AudioStreamPlayer3D in [mix.motor, mix.prop, mix.wash, mix.servo]:
		var stream := voice.stream as AudioStreamWAV
		_check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_end > 0
				and not stream.stereo and stream.format == AudioStreamWAV.FORMAT_16_BITS, "PCM loop " + voice.name)
	_check(s.arm(0.0, 0.0), "arm")
	for i in 240:
		ride._advance(0.0, 0.0)
	ride._process(0.0)
	_check((mix.motor.volume_db > -60.0) == nitro and mix.prop.volume_db < -70.0,
			"only the unclutched nitro fires at rest")
	for i in 300:
		ride._advance(0.84, 0.28 if i > 284 else 0.0)
		if i % 4 == 3:
			ride._process(0.0)
	_check(mix.wash.volume_db > -55.0 and mix.prop.volume_db > -55.0 and mix.servo.volume_db > -55.0
			and ride.visual._trail == null, "moving water, blades and steering with graphics disabled")
	var saved := s.sim.checkpoint()
	ride._process(0.0)
	_check(s.sim.checkpoint() == saved, "presenting again never writes to the simulation")
	# A 3D voice starts on the next internal physics callback.
	await physics_frame
	await physics_frame
	s.set_pause(true)
	ride._process(0.0)
	_check(mix.motor.stream_paused and mix.wash.stream_paused, "pause preserves loops")
	ride._sync_lake()
	_check(not mix.motor.playing and not mix.prop.playing, "reset clears running voices")
	var drive := {current = 12.0, rpm = 12000.0, running = true, fuel_ml_s = 0.26}
	var source := mix.motor.global_position
	mix.landing(source, 1.1, false)
	mix.present(0, s.sim.dt(), true, false, source, Vector3.ZERO, 0.0, drive, 0.0, 0.0, 0.0, 0.0)
	await physics_frame
	await physics_frame
	_check(not mix.splash.playing or mix.splash.stream_paused, "pause before pending splash starts")
	mix.reset()
	for i in range(1, 13):
		mix.present(i*24, s.sim.dt(), false, false, source, Vector3.ZERO, 12000.0,
				drive, 0.0, 1.0, 7.0, 0.0)
	_check(absf(mix.prop.pitch_scale - (1.0 if sprint else 1.5)) < 0.001,
			"blade frequency follows geometry")
	var close := mix.motor.volume_db
	for i in range(13, 25):
		mix.present(i*24, s.sim.dt(), false, true, source + Vector3.RIGHT*36.0, Vector3.ZERO,
				12000.0, drive, 0.0, 0.0, 0.0, 0.0)
	_check(mix.prop.volume_db < -70.0 and mix.wash.volume_db < -70.0
			and mix.motor.volume_db < close - 12.0 and absf(mix.motor.pitch_scale - 0.25) < 0.001,
			"dry prop, dry hull, distant engine and quarter-speed replay")
	if sprint:
		for buoy in [true, false]:
			_check(s.launch(true), "launch incident")
			ride._sync_lake()
			var state := s.sim.state.duplicate()
			state[0] = 105.0 if buoy else 110.0
			state[1] = 138.53 if buoy else 169.85
			state[3] = 5.0
			_check(s.sim.reset(state) and s.arm(0.0, 0.0), "approach mark or shore")
			ride._advance(1.0, 0.0)
			ride._process(0.0)
			var clip := "/float.wav" if buoy else "/ground.wav"
			_check(mix.strike.stream != null and mix.strike.stream.resource_path.ends_with(clip)
					and mix.splash.position == mix.strike.position and mix.splash.volume_db > -40.0,
					"contact sounds anchored together " + clip)
			ride._sync_lake()
			_check(not mix.strike.playing and not mix.splash.playing, "retrieval clears impacts")
	ride.free()
