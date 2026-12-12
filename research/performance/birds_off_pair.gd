## R2-PERF-02. Pass an absolute path to the original birds.gd after --.
## Add --transitions-only to measure preference reversals and a stepped sunset.
## Use --storm for the same noon controls with a layered sky. For cross-file
## changes, point the baseline's preloads at copies of its own dependencies.
## Both arms run the stock bird layer's poll() with the same 60 Hz clock and sky.
extends SceneTree

const Birds = preload("res://scenery/birds.gd")
const SkyPresets = preload("res://environment/sky_appearance_config.gd")
const Clock = preload("res://render/shader_clock.gd")
const WARMUP := 600
const FRAMES := 24_000
const PAIRS := 8


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or args.size() > 2 or (args.size() == 2 and args[1] not in ["--transitions-only", "--storm"]):
		printerr("Expected the absolute path to the baseline birds.gd and optional --transitions-only or --storm")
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
	var transitions := args.has("--transitions-only")
	if args.has("--storm"):
		for arm: Script in arms:
			var sky: Script = arm.BirdDirector.Atmosphere
			if not sky.configure_appearance(SkyPresets.for_preset("electrical_storm")):
				quit(2)
				return
			var snapshot: Dictionary = sky.cloud_state_snapshot()
			print("BIRD sky ", snapshot.profile_id, " layers ", snapshot.cloud_layers.size())
			# Isolated Atmosphere copies each register the same process-wide uniform on first use.
			if sky != Birds.BirdDirector.Atmosphere:
				RenderingServer.global_shader_parameter_remove(&"cloud_drift_offset")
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
				if first_evidence.is_empty():
					first_evidence = row.evidence
				elif first_evidence != row.evidence:
					printerr("Bird checkpoints differ between arms, pair ", pair)
					quit(1)
					return
				print("BIRD poll ", JSON.stringify({"pair": pair, "mode": mode,
					"arm": "before" if side == 0 else "after", "total_usec": row.total_usec}))
	print("Bird poll comparison passed")
	quit(0)


func _measure(impl: Script, mode: String) -> Dictionary:
	var flowing := mode.ends_with("_flow")
	var visible := mode.begins_with("normal")
	var director: Script = impl.BirdDirector
	var sky: Script = director.Atmosphere
	director.set_preference("normal" if visible else "off")
	var noon := {sun_elevation_deg = 45.0, sun_azimuth_deg = 180.0}
	sky.state = noon if flowing else {}
	Clock.last_clock = 0.0
	var layer: Node3D = impl.build({} if flowing else noon, "high")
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
			sky.state.sun_elevation_deg = 45.5 if frame % 40 == 20 else 45.0
		if layer.call("poll"):
			changes += 1
	var elapsed := Time.get_ticks_usec() - started
	var drawn: int = impl.drawn_primitives(layer)
	var ok: bool = (drawn > 0 if visible else drawn == 0) and not impl.pending(layer) \
		and changes == (FRAMES / 20 if flowing else 0)
	var evidence := {"conditions": layer.get_meta("conditions"), "drawn": impl.drawn(layer)}
	for group: MultiMeshInstance3D in layer.get_meta("bird_groups"):
		evidence[group.name] = group.get_meta("states")
	layer.free()
	return {"ok": ok, "changes": changes, "drawn": drawn, "total_usec": elapsed, "evidence": evidence}


func _measure_transitions(impl: Script, mode: String) -> Dictionary:
	var sunset := mode == "sunset"
	var director: Script = impl.BirdDirector
	var sky: Script = director.Atmosphere
	director.set_preference("normal" if sunset else "off")
	var evening := {sun_elevation_deg = 20.0 if sunset else 6.0, sun_azimuth_deg = 225.0}
	sky.state = evening if sunset else {}
	Clock.last_clock = 1000.0
	var layer: Node3D = impl.build({} if sunset else evening, "high")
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
				sky.state.sun_elevation_deg -= 0.125
		else:
			match frame:
				0, 960:
					director.set_preference("normal")
				600, 12000:
					director.set_preference("off")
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
