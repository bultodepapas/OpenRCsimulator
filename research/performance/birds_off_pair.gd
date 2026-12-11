## R2-PERF-02. Pass an absolute path to the original birds.gd after --.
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
	if args.size() != 1:
		printerr("Expected the absolute path to the baseline birds.gd")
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
	for mode: String in ["off", "off_flow", "normal", "normal_flow"]:
		for pair in PAIRS:
			for side in [pair % 2, 1 - pair % 2]:
				var row := _measure(arms[side], mode)
				if not row.ok:
					printerr("Unexpected bird state ", mode, " ", row)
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
