## SG-05. Replay a keyboard flare through a supported stop on the flat training field.
extends "play.gd"


func _create_scene() -> Scene:
	return HandCheck.new()


func _run(_args: PackedStringArray) -> void:
	scene.run()


class HandCheck extends "scene_checks.gd":
	const Reader := preload("res://tools/flight_log_cli.gd")
	var pull := false


	func _sticks() -> Dictionary:
		return {roll = 0.0, pitch = 1.0 if pull else 0.0, yaw = 0.0, throttle = 0.0, airplane_keys = true}


	func run() -> void:
		_press(KEY_2)
		flight.read_raw = _sticks
		_press(KEY_SPACE)
		countdown.timeout.emit()
		if not recorder.recording or flight.sim.paused:
			printerr("Throw failed ", recorder.failure, notice)
			quit(1)
			return
		var flare := -1
		var contact := -1
		for tick in 2400:
			if flare < 0 and -flight.sim.state[2] < 0.45: flare = tick
			# One brief stick-back pulse in a test flight. The playable lesson supplies no assistance.
			pull = flare >= 0 and tick < flare + 26
			flight._physics_process(flight.sim.dt())
			flight.sim.step()
			if contact < 0 and not flight.soft_contacts.is_empty(): contact = flight.sim.tick
			if not debrief.is_empty() or not flight.sim.fault_reason.is_empty(): break
		var stop: int = flight.sim.tick
		var summary := debrief
		var path := recorder.path
		var ok := recorder.stop() == OK and flare > 0 and contact > flare and stop > contact \
			and summary.begins_with("CONTROLLED FULL STOP")
		print("Flare ", flare, " contact ", contact, " result ", stop, " ", summary)
		_press(KEY_R)
		ok = ok and held and debrief.is_empty() and _replay(path, contact, stop, summary)
		if ok: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		print("Glider hand landing replay ", "passed" if ok else "failed")
		quit(0 if ok else 1)


	func _replay(path: String, contact: int, stop: int, summary: String) -> bool:
		var tape := Reader.inspect(path)
		if not tape.ok or not tape.complete or tape.rows != stop + 1: return false
		var releases := 0
		for event: Dictionary in tape.events:
			if event.kind == "marker" and event.detail == Flight.Scenarios.TRAINER_THROW:
				if event.tick != 0: return false
				releases += 1
		if releases != 1: return false
		var replay := Reader.prepare_replay(tape.header)
		if not replay.ok:
			printerr(replay.error)
			return false
		adapter.detach()
		var restored: Node = replay.flight
		adapter.configure(restored, "glider_trainer", _observe)
		detector.configure(adapter.profile, true)
		adapter.attach()
		var observer := Log.new(restored)
		var stream := FileAccess.open(path, FileAccess.READ)
		stream.seek(Log.MAGIC.length())
		Log.read_packet(stream)
		var first := -1
		var error := ""
		while stream.get_position() < stream.get_length() and error.is_empty():
			var block: Dictionary = Log.read_packet(stream).value
			if block.kind == "footer": break
			for row: Dictionary in block.rows:
				if row.tick > 0:
					restored.sim.inputs = row.inputs.duplicate()
					restored.sim.step()
				error = Reader.disagreement(row, observer._sample({}))
				if not error.is_empty(): break
				if first < 0 and not restored.soft_contacts.is_empty(): first = row.tick
				if row.tick < stop and not debrief.is_empty():
					error = "Premature result at tick %d" % row.tick
					break
		stream.close()
		if not error.is_empty(): printerr(error)
		var ok: bool = error.is_empty() and first == contact and restored.sim.tick == stop and debrief == summary
		adapter.detach()
		restored.free()
		return ok
