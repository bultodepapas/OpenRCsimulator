## R2-PERF-02. Pass an absolute path to the original birds.gd after --.
## Add --transitions-only to measure preference reversals and a stepped sunset.
## Both arms run the stock bird layer's poll() with the same 60 Hz clock and sky.
extends SceneTree

const Birds = preload("res://scenery/birds.gd")
const Director = preload("res://scenery/birds/bird_director.gd")
const Atmosphere = preload("res://render/atmosphere.gd")
const Clock = preload("res://render/shader_clock.gd")
const WARMUP := 600
const FRAMES := 24_000
const PAIRS := 8


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or args.size() > 2 or (args.size() == 2 and args[1] != "--transitions-only"):
		printerr("Expected the absolute path to the baseline birds.gd and optional --transitions-only")
		quit(2)
		return
	var baseline: Script = load(args[0])
	if baseline == null or baseline == Birds:
		quit(2)
		return
	var arms := [baseline, Birds]
	print("BIRD inputs ", JSON.stringify({"baseline": FileAccess.get_sha256(args[0]),
		"candidate": FileAccess.get_sha256("res://scenery/birds.gd"), "frames": FRAMES,
		"engine": Engine.get_version_info().string}))
	var modes: Array[String] = ["off", "off_flow", "normal", "normal_flow"]
	var transitions := args.size() == 2
	if transitions:
		modes = ["reversals", "sunset"]
	for mode: String in modes:
		for pair in PAIRS:
			var first_evidence := {}
			for side in [pair % 2, 1 - pair % 2]:
				var row := _measure_transitions(arms[side], mode) if transitions else _measure(arms[side], mode)
				if not row.ok:
					printerr("Unexpected bird state ", mode, " ", row)
					quit(1)
					return
				if transitions:
					if first_evidence.is_empty():
						first_evidence = row.evidence
					elif first_evidence != row.evidence:
						printerr("Transition checkpoints differ between arms, pair ", pair)
						quit(1)
						return
				print("BIRD poll ", JSON.stringify({"pair": pair, "mode": mode,
					"arm": "before" if side == 0 else "after", "total_usec": row.total_usec}))
	print("Bird poll comparison passed")
	quit(0)


func _measure(impl: Script, mode: String) -> Dictionary:
	var flowing := mode.ends_with("_flow")
	var visible := mode.begins_with("normal")
	Director.set_preference("normal" if visible else "off")
	Atmosphere.state = {sun_elevation_deg = 45.0, sun_azimuth_deg = 180.0}
	Clock.last_clock = 0.0
	var layer: Node3D = impl.build(Atmosphere.state.duplicate(), "high")
	# The production runtime loads birds.gd on its first poll. Bind each arm to its own implementation.
	layer.set("_birds", impl)
	var started := 0
	var changes := 0
	for frame in WARMUP + FRAMES:
		if frame == WARMUP:
			started = Time.get_ticks_usec()
			changes = 0
		Clock.last_clock = frame / 60.0
		if flowing and frame % 20 == 0:
			Atmosphere.state.sun_elevation_deg = 45.5 if frame % 40 == 20 else 45.0
		if layer.call("poll"):
			changes += 1
	var elapsed := Time.get_ticks_usec() - started
	var drawn: int = impl.drawn_primitives(layer)
	var ok: bool = (drawn > 0 if visible else drawn == 0) and not impl.pending(layer) \
		and changes == (FRAMES / 20 if flowing else 0)
	layer.free()
	return {"ok": ok, "changes": changes, "drawn": drawn, "total_usec": elapsed}


func _measure_transitions(impl: Script, mode: String) -> Dictionary:
	var sunset := mode == "sunset"
	Director.set_preference("normal" if sunset else "off")
	Atmosphere.state = {sun_elevation_deg = 20.0 if sunset else 6.0, sun_azimuth_deg = 225.0}
	Clock.last_clock = 1000.0
	var layer: Node3D = impl.build(Atmosphere.state.duplicate(), "high")
	layer.set("_birds", impl)
	for frame in WARMUP:
		Clock.last_clock = 1000.0 + frame / 60.0
		layer.call("poll")

	# Reverse twice across the clock wrap, or lower the sun 0.125 degrees each
	# second for 225 s to stagger the birds' starts. Both finish with an empty sky.
	var events := {}
	var start_clock := 1000.0 + WARMUP / 60.0
	var started := Time.get_ticks_usec()
	for frame in FRAMES:
		Clock.last_clock = Clock.value(start_clock + frame / 60.0)
		if sunset:
			if frame < 225 * 60 and frame % 60 == 0:
				Atmosphere.state.sun_elevation_deg -= 0.125
		else:
			match frame:
				0, 960:
					Director.set_preference("normal")
				600, 12000:
					Director.set_preference("off")
		if layer.call("poll"):
			var groups := {}
			for group: MultiMeshInstance3D in layer.get_meta("bird_groups"):
				var states: PackedFloat32Array = group.get_meta("states")
				groups[group.name] = [group.multimesh.visible_instance_count, states.duplicate()]
			events[frame] = groups
	var elapsed := Time.get_ticks_usec() - started
	var ok: bool = not impl.pending(layer) and impl.drawn_primitives(layer) == 0
	if sunset:
		ok = ok and events.size() > 225
	else:
		ok = ok and events.has_all([0, 600, 960, 12000]) and events.size() > 4
	layer.free()
	return {"ok": ok, "total_usec": elapsed, "evidence": events}
