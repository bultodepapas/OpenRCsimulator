## Exercise the actual flight entry point and its scenery, catalog and environment bus.
extends SceneTree

const MainScene := preload("res://main.tscn")
const Recordings := preload("res://audio/field_recordings.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var flight: Node = MainScene.instantiate()
	flight.set_user_args(PackedStringArray(["--audio-seed=123", "--crash-effects=off"]))
	flight.interactive_start = true
	root.add_child(flight)
	for frame in 1200:
		if flight.startup_complete or not str(flight.startup_error).is_empty(): break
		await process_frame
	var ok: bool = flight.startup_complete and flight._soundscape_audio != null
	if ok:
		var site: Node = flight._soundscape_audio.site_audio
		ok = site != null and site._anchors.has("parking") and site._anchors.has("roof") and site._anchors.has("shore")
		if ok:
			ok = site._bus == flight._soundscape_audio.soundscape.environment_bus() and site._clips.size() == 55
		if flight._field_node.has_node("Scenery/Ambience"):
			printerr("The flight mixer owns ambience, but scenery also built a synthesis player")
			ok = false
		var rows := Recordings.rows()
		ok = ok and rows.size() == 129
		for row: Dictionary in rows:
			var stream := ResourceLoader.load(Recordings.ROOT + str(row.file)) as AudioStream
			if stream == null or absf(stream.get_length() - float(row.duration_s)) > 0.15:
				printerr("Invalid field recording ", row.id)
				ok = false
	if not ok: printerr("Field audio flight integration failed: ", flight.startup_error)
	flight.queue_free()
	await process_frame
	await process_frame
	if ok: print("Flight field ambience and 129 streams verified")
	quit(0 if ok else 1)
