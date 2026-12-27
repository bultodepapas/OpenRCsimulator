## An independent, unscored lesson. Only the sampled pair may advance here.
extends RefCounted

const Pair := preload("tow_pair.gd")
const Tape := preload("tow_record.gd")
const Visual := preload("tow_visual.gd")
const Commands := preload("res://input/commands.gd")
const Frames := preload("res://render/frames.gd")
const Atmosphere := preload("res://render/atmosphere.gd")

var pair := Pair.new()
var tape := Tape.new()
var visual := Visual.new()
var pending := false
var inspect := false
var command := Commands.neutral_commands()
var notice := ""


func prepare(world: Node3D, large: bool, native: bool, breeze: bool) -> String:
	var error := pair.prepare(large, native, breeze)
	if not error.is_empty(): return error
	pair.sim.set_paused(true)
	if not visual.build(world, pair.tug_name, pair.tug.data): return visual.error
	return ""


func close() -> void:
	if tape.recording: tape.stop("leave")
	visual.dispose()
	pair.close()


func pause() -> void:
	pending = false
	pair.sim.set_paused(true)


func key(code: Key) -> void:
	var sim := pair.sim
	match code:
		KEY_J:
			if not sim.paused and pair.attached(): pending = true
		KEY_C: inspect = not inspect
		KEY_SPACE:
			if not sim.paused: pause()
			elif sim.fault_reason.is_empty() and not pair.finished(): sim.set_paused(false)
		KEY_L:
			if tape.recording: tape.stop()
			elif sim.tick == 0: tape.start(pair)
			else: notice = tr("Start the log before launch.")
		KEY_R:
			pause()
			if tape.recording: tape.stop("reset")
			notice = pair.reset()
			command = Commands.neutral_commands()


func step(reader: Callable) -> void:
	if pair.sim.paused: return
	var next := Commands.step_commands(command, reader.call(), pair.sim.dt())
	if not pair.advance(next.roll, next.pitch, next.yaw, int(pending)):
		pause()
		if tape.recording: tape.stop("step refused")
		return
	command = next
	pending = false
	if tape.recording and not tape.observe(pair): pause()
	if pair.finished():
		pause()
		if tape.recording: tape.stop("exercise complete")


func surfaces() -> Dictionary:
	return pair.glider.evaluator._surface_angles_from_aux(pair.sim.aux.slice(pair.ta, pair.ga))


func draw(scene: Node3D) -> void:
	var s := pair.sim
	var g := s.continuous.slice(0, 13)
	var pos := Frames.ned_to_render([g[0], g[1], g[2]])
	scene._pose_glider(g, pos, surfaces())
	var line := pair.line(s.state, g, pair.attached())
	var angles := pair.tug.evaluator._surface_angles_from_aux(s.aux.slice(0, pair.ta))
	visual.update(s.state, line, s.aux[0], angles, s.time())
	visual.aim(scene.camera, pos, scene.plane.transform, inspect, scene.span)
	Atmosphere.update_clouds(scene.world.get_world_3d().environment, s.time())
	var state := [tr("ON TOW"), tr("RELEASED"), tr("SAFETY RELEASE"), tr("TIME LIMIT RELEASE")][s.modes[Pair.Mode.REASON]] as String
	if pair.finished():
		state = tr("END · SEPARATION LIMIT") if s.modes[Pair.Mode.END] == Pair.End.NEAR else tr("END · HEIGHT LIMIT")
	var backend := tr("C++ stage") if pair.tug.native and pair.glider.native else tr("Reference")
	scene.heading.text = "  ·  ".join([tr("AI TOW / EXPERIMENTAL"), state, backend])
	if s.paused: scene.heading.text += "  ·  " + tr("PAUSED")
	if tape.recording: scene.heading.text += "  ·  REC"
	var air := pair.glider.evaluator.air_data(g, s.time())
	scene.hud.text = "%.1f m AGL      %.1f m/s TAS      %.1f s" % [-g[2], air.V, s.time()]
	if pair.attached():
		scene.hud.text += "\n" + tr("%s    ·    %.0f m line    ·    %.1f N") % [
			"Stik 6S" if pair.large else "Turbo Lumber", pair.length_m, line.tension]
		if line.tension == 0.0: scene.hud.text += "  ·  " + tr("SLACK")
		if s.time() < 4.0: scene.hud.text += "\n" + tr("Climb together    ·    Follow the tug")
		elif s.time() < 6.0: scene.hud.text += "\n" + tr("Turning left in %d s") % ceili(6.0 - s.time())
		elif s.time() < 18.0: scene.hud.text += "\n" + tr("Left turn    ·    Follow the arc")
		else: scene.hud.text += "\n" + tr("J   Release now    ·    Automatic release in %d s") % maxi(0, ceili(Pair.OPEN_BY - s.time()))
	else:
		scene.hud.text += "\n" + tr("Free glide    ·    Tug %.0f m away") % line.distance
	if pair.breeze:
		var wind := pair.glider.evaluator.wind_at(s.time(), g)
		scene.hud.text += "\n" + tr("Wind from SE    ·    %.1f m/s") % sqrt(wind[0]*wind[0] + wind[1]*wind[1])
	elif s.paused: scene.hud.text += "\n" + tr("Calm air")
	for warning: String in [notice, s.fault_reason, tape.failure]:
		if not warning.is_empty(): scene.hud.text += "\n" + warning
	scene.controls.text = (tr("J   Release cable") + "       " if pair.attached() else "") + tr("Space   Play / pause       R   Reset       C   View       Esc   Leave")
	if s.paused:
		scene.controls.text += "\n" + tr("Arrows   Roll / pitch       A / D   Rudder       4   Return to solo")
		if s.tick == 0 or tape.recording: scene.controls.text += "       " + tr("L   Log")
