## Neutral-stick flight card. Also exercises edge timing, rejection and checkpoint continuation.
extends SceneTree
const Pair := preload("res://vehicles/glider/tow_pair.gd")
const M := preload("res://physics/math3d.gd")
var errors := 0


class Trial extends Pair:
	var fail_on := -1
	var calls := 0

	func _stage(t: PackedFloat64Array, x: PackedFloat64Array, at: float, ctx: Dictionary) -> Variant:
		calls += 1
		if calls == fail_on: return null
		return super._stage(t, x, at, ctx)


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if ok: return
	printerr("FAIL ", message)
	errors += 1


func _edges(pair: Trial) -> void:
	var s := pair.sim
	for phase in 4:
		var prior := s.checkpoint()
		check(prior.get("tick", -1) == phase, "checkpoint phase")
		if prior.is_empty(): return
		pair.fail_on = pair.calls + 3
		check(not pair.advance(0, 0, 0, 1) and not s.fault_reason.is_empty(), "reject third stage")
		check(pair.attached() and s.tick == phase and s.state == prior.state and s.continuous == prior.continuous \
			and s.modes == prior.modes and s.aux == prior.aux and s.inputs == prior.inputs, "no partial release")
		check(s.restore_checkpoint(prior), "recover")
		check(pair.advance(0, 0, 0, 1) and s.modes[Pair.Mode.OPENED] == phase, "immediate retry")
		var released := s.checkpoint()
		check(pair.advance(0, 0, 0, 1) and s.modes[Pair.Mode.OPENED] == phase, "duplicate release")
		var after := var_to_bytes(s.checkpoint())
		check(s.restore_checkpoint(released) and pair.advance(0, 0, 0, 1) and var_to_bytes(s.checkpoint()) == after, "restore after")
		check(s.restore_checkpoint(prior) and pair.advance(0, 0, 0, 1) and var_to_bytes(s.checkpoint()) == var_to_bytes(released), "restore before")
		check(s.restore_checkpoint(prior) and pair.advance(0, 0, 0, 0), "attached continuation")
	var checkpoint := s.checkpoint()
	# A shortened line carries no load. A manual opening must still work.
	checkpoint.continuous[1] += 1.0
	check(s.restore_checkpoint(checkpoint) and pair.advance(0, 0, 0, 1) and s.aux[pair.tc+4] == 0.0, "slack release")
	checkpoint.continuous[1] += pair.length_m * 0.4
	check(s.restore_checkpoint(checkpoint) and pair.advance(0, 0, 0, 0) and s.modes[Pair.Mode.REASON] == Pair.Release.LIMIT, "envelope release")
	checkpoint.continuous[2] = -2.95
	check(s.restore_checkpoint(checkpoint) and pair.advance(0, 0, 0, 0) and pair.finished() and not pair.advance(0, 0, 0, 0), "height guard")
	check(pair.reset().is_empty(), "fresh generation")
	s.inputs = PackedFloat64Array([0,0,0,1,pair.generation - 1])
	s.step()
	check(not s.fault_reason.is_empty() and s.tick == 0 and pair.attached(), "refuse stale edge")
	check(pair.reset().is_empty(), "reset after stale edge")


func _fly(pair: Trial, seconds: int, release: int) -> void:
	var s := pair.sim
	var peak := 0.0
	var orbit_error := 0.0
	var opened := mini(release, 24) * Pair.STEP
	for i in seconds * Pair.STEP + 1:
		var t := s.state
		var g := s.continuous.slice(0, 13)
		var cable := pair.line(t, g, pair.attached())
		peak = maxf(peak, cable.tension)
		if i == 0 or i == opened or i == seconds * Pair.STEP:
			var air := pair.glider.evaluator.air_data(g, s.time())
			print("t=%.1f tug=%.2fm glider=%.2fm TAS=%.2f distance=%.2fm F=%.2fN" % [
				s.time(), -t[2], -g[2], air.V, cable.distance, cable.tension])
			if i == 0: check(absf(air.V - pair.speed) < 1e-6, "initial TAS")
		if i == opened and i >= 18*Pair.STEP:
			check(-g[2] > 63 and -t[2] > 64 and absf(M.q_to_euler(t.slice(6,10))[0]) < 0.9, "climb and turn")
		if i > opened and (pair.attached() or cable.tension != 0 or cable.energy != 0 or s.modes[2] != opened):
			check(false, "line after opening")
			break
		if i > opened + 12*Pair.STEP:
			var dn := t[0] - s.aux[pair.tc+5]
			var de := t[1] - s.aux[pair.tc+6]
			orbit_error = maxf(orbit_error, absf(sqrt(dn*dn + de*de) - pair._radius()))
		if i == seconds * Pair.STEP: break
		if not pair.advance(0, 0, 0, int(i == release * Pair.STEP)):
			check(false, "step %d %s" % [i, s.fault_reason])
			break
	if s.tick > opened:
		check(s.modes[3] == (Pair.Release.PILOT if release <= 24 else Pair.Release.TIMEOUT), "cause")
	print("Peak tension %.2f N, peak settled radius error %.2f m" % [peak, orbit_error])
	check(peak > 0.0 and orbit_error < 25.0, "loaded tow and bounded orbit")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var secs := 40
	var release := 20
	var extension := false
	for arg in args:
		if arg.begins_with("--seconds="): secs = int(arg.get_slice("=", 1))
		if arg.begins_with("--release="): release = int(arg.get_slice("=", 1))
		if arg.begins_with("--extension="):
			extension = true
			check(GDExtensionManager.load_extension(arg.get_slice("=", 1)) == OK, "extension")
	for big in [false, true]:
		var pair := Trial.new()
		var err := pair.prepare(big, "--native" in args, "--breeze" in args)
		check(err.is_empty(), err)
		if err.is_empty():
			print("Minuet ", big, " wind ", pair.breeze, " native stages ", pair.tug.native, "/", pair.glider.native, " line ", pair.native_line != null)
			if "--native" in args: check(pair.tug.native and pair.glider.native, "native stages")
			if extension: check(pair.native_line != null, "native line")
			_edges(pair)
			if errors == 0: _fly(pair, secs, release)
		pair.close()
	print("Mission failures ", errors)
	quit(int(errors > 0))
