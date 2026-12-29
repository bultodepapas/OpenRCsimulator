## FLP-04/07 controlled flight cards. Add --landing after the installation for short final.
extends SceneTree

const Session := preload("res://sim/floatplane_session.gd")
const M := Session.M


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or args[0] not in ["g30", "n120", "e6s"] or (args.size() == 2 and args[1] != "--landing"):
		printerr("Choose g30, n120 or e6s with optional --landing")
		quit(2)
		return
	var card := args[0]
	var s := Session.new()
	s.input_enabled = false
	s.external_driver_enabled = true
	root.add_child(s)
	var ok := s.prepare_floatplane(card)
	if ok: ok = _fly(s, card, args.size() == 2)
	if not ok: printerr("Heron ", card, " refused or outside envelope ", s.pause_reason, " ", s.start_error)
	s.free()
	quit(0 if ok else 1)


func _fly(s: Session, card: String, landing: bool) -> bool:
	var lake := s.lake_context()
	var level: float = lake.water_level_down_m
	if landing:
		# Start already on short final at 12 m/s and 0.55 m/s sink.
		var pose := s._water_pose.duplicate()
		pose[2] = -0.04
		var q := M.q_from_euler(PI / 2, 0.08, 0)
		var velocity := M.q_rotate(M.q_conj(q), M.v3(0, 12.0, 0.55))
		for i in 4: pose[6+i] = q[i]
		for i in 3: pose[3+i] = velocity[i]
		s._water_pose = pose
		s.reset()
	var transition := -1
	var peak_pack := 0.0
	var peak_rpm := 0.0
	var ramp := 480.0 if card == "e6s" else 300.0
	var ticks := 720 if landing else 830
	s.resume()
	for i in ticks:
		var pitch := 0.27 if s.sim.state[3] > 9.0 else 0.0
		if landing: pitch = 0.23 if i < 210 else 0.08
		# Simulate the N120 pilot cutting glow power with F6 after touchdown.
		if landing and card == "n120" and i == 180:
			if transition < 0 or not s.glow_cut(): return false
		var packet := {roll = 0.0, pitch = pitch, yaw = 0.0,
				throttle = 0.0 if landing else minf(1.0, i / ramp)}
		if not s.prepare_external_tick(packet).ok or not s.step_external_tick() or not s.crash.is_empty():
			return false
		peak_rpm = maxf(peak_rpm, s.sim.aux[0])
		if card == "e6s": peak_pack = maxf(peak_pack, s.electrical_state().pack_current_a)
		if transition < 0:
			var loads := s.floats.water_loads(s.sim.state, lake, 0.0)
			var supported := loads.size() == 6 and M.norm(loads.slice(0, 3)) > 0.01
			if supported == landing:
				transition = i
				print(card, " support change tick ", i+1, " NED ", s.sim.state.slice(0, 3))
	var b: PackedFloat64Array = s.sim.state
	print(card, " final tick ", s.sim.tick, " position and velocity ", b.slice(0, 6),
			" peak rpm ", peak_rpm, " peak pack A ", peak_pack, " hull ",
			"reference" if s.floats.native == null else "native")
	if transition <= 0 or s.sim.tick != ticks or b[1] >= 145.0 or not s.sim.fault_reason.is_empty(): return false
	if landing:
		return b[3] < 9.0 and absf(b[2] - 0.12) < 0.05 and not s.floats.water_loads(b, lake, 0.0).is_empty()
	return level - b[2] > 1.0 and s.floats.water_loads(b, lake, 0.0).is_empty() and peak_pack < 150.0
