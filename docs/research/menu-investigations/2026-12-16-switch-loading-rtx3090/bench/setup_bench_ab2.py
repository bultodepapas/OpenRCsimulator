"""Install the disposable Home switch bench into a scratch source tree (never the repository)."""
import importlib.util
import json
import sys
from pathlib import Path

source = Path(sys.argv[1]).resolve()
arm = sys.argv[2]
out_dir = sys.argv[3].replace("\\", "/")
tests = source / "app" / "tests"


def swap(text, old, new, count=1):
    if text.count(old) != count:
        raise SystemExit(f"anchor count {text.count(old)} != {count}: {old[:70]!r}")
    return text.replace(old, new)


FLY = '''var fly_cycles: Array[Dictionary] = []


## Bench only: fly the selected aircraft from Home and return, then follow the rebuilt Home.
func _fly_cycle() -> void:
	scene.preview_state_changed.disconnect(_on_state)
	if scene.has_signal("preview_stage"): scene.disconnect("preview_stage", _on_stage)
	active = {}
	var fly: Button = app.home.fly_button
	if fly.disabled:
		error = "Home Fly is disabled"
		return
	var cycle := {}
	var begin := Time.get_ticks_usec()
	fly.pressed.emit()
	while Time.get_ticks_usec() - begin < 120_000_000:
		await tree.process_frame
		if app._loading_active: continue
		if app.flight != null: break
	if app.flight == null:
		error = "Flight did not start"
		return
	cycle.fly_usec = Time.get_ticks_usec() - begin
	for frame in 120: await tree.process_frame
	var back := Time.get_ticks_usec()
	app.call("end_flight")
	while (app.home == null or app.home_build_pending or app.home_scene == null) and Time.get_ticks_usec() - back < 60_000_000:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	cycle.return_usec = Time.get_ticks_usec() - back
	scene = app.home_scene
	if scene == null or app.home == null:
		error = "Home did not return"
		return
	var parked: Variant = scene.get("_parked_extra_order")
	cycle.parked_extra = (parked as Array).size() if parked is Array else -1
	cycle.models_after_return = scene._preview_models.size()
	fly_cycles.append(cycle)
	scene.preview_state_changed.connect(_on_state)
	if scene.has_signal("preview_stage"): scene.connect("preview_stage", _on_stage)
	await tree.process_frame


'''
lib = (source / "research/performance/home_switch_probe.gd").read_text(encoding="utf-8")
# The queue worker gives every attempt its own APPDATA. Accept only that profile.
lib = swap(lib, '\tvar private_profile := user_dir.begins_with(expected)\n',
           '\tvar appdata := OS.get_environment("APPDATA").simplify_path().replace("\\\\", "/").to_lower()\n'
           '\tvar private_profile := not appdata.is_empty() and appdata.contains("/testqueue-bulk/attempts/") and user_dir.begins_with(appdata + "/")\n'
           '\tif expected.is_empty(): private_profile = false\n')
lib = swap(lib, '\t\t\t"--prefetch": prefetch = value\n',
           '\t\t\t"--prefetch": prefetch = value\n'
           '\t\t\t"--bench-max-fps": bench_fps = int(value)\n'
           '\t\t\t"--bench-lookahead": bench_lookahead = value != "off"\n'
           '\t\t\t"--bench-seeded": bench_seeded = value == "yes"\n')
lib = swap(lib, 'var settings_dir := ""\n',
           'var settings_dir := ""\nvar bench_fps := 60\nvar bench_lookahead := true\nvar bench_seeded := false\n'
           'func _pace() -> void:\n'
           '\tif Engine.max_fps != bench_fps: Engine.max_fps = bench_fps\n'
           '\tif DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED: DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)\n')
lib = swap(lib, '\t\tapp.home_flight_prefetch_delay_msec = delay_ms\n',
           '\t\tapp.home_flight_prefetch_delay_msec = delay_ms\n'
           '\t\tif not bench_lookahead: app.home_preview_lookahead = false\n'
           '\t\ttree.process_frame.connect(_pace)\n\t\t_pace()\n')
lib = swap(lib, '\t\tscheduled_inputs = rows.size() - 1, samples = samples, events = events}\n',
           '\t\tscheduled_inputs = rows.size() - 1, samples = samples, events = events}\n'
           '\treport.bench = {fps = bench_fps, lookahead = bench_lookahead, shader_cache_seeded = bench_seeded, user_dirs = DirAccess.get_directories_at("user://"), vsync = DisplayServer.window_get_vsync_mode(),\n'
           '\t\trefresh_hz = DisplayServer.screen_get_refresh_rate(), screen = [DisplayServer.screen_get_size().x, DisplayServer.screen_get_size().y],\n'
           '\t\tcpu = OS.get_processor_name(), cores = OS.get_processor_count(), memory = OS.get_memory_info(),\n'
           '\t\tstatic_peak = OS.get_static_memory_peak_usage(), video_now = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),\n'
           '\t\ttexture_now = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),\n'
           '\t\tbuffer_now = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),\n'
           '\t\tmodel_limit = load("res://ui/home_preview_capacity.gd").limit() if ResourceLoader.exists("res://ui/home_preview_capacity.gd") else 3,\n'
           '\t\tmemo_hits = load("res://render/presentation_input_memo.gd").hits if ResourceLoader.exists("res://render/presentation_input_memo.gd") else -1,\n'
           '\t\tgeometry_hits = load("res://ui/home_preview_geometry_cache.gd").hits if ResourceLoader.exists("res://ui/home_preview_geometry_cache.gd") else -1,\n'
           '\t\tfly_cycles = fly_cycles,\n'
           '\t\tnative_kernel = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://native"))}\n')
lib = swap(lib, '''				"paint":
					if row.vehicle != previous.vehicle or row.skin == previous.skin: return "Invalid paint transition"
''', '''				"paint":
					if row.vehicle != previous.vehicle or row.skin == previous.skin: return "Invalid paint transition"
				"fly":
					if row.vehicle != previous.vehicle or row.skin != previous.skin: return "Fly keeps the selection"
''')
lib = swap(lib, '''	var previous_dispatch := 0
	for row in rows:
		var button: Button
''', '''	var previous_dispatch := 0
	for row in rows:
		if row.action == "fly":
			await _fly_cycle()
			if not error.is_empty(): break
			previous_dispatch = 0
			continue
		var button: Button
''')
lib = swap(lib, '''func _target(row: Dictionary) -> Button:''', FLY + '''func _target(row: Dictionary) -> Button:''')
(tests / "bench_home_switch_lib.gd").write_text(lib, encoding="utf-8", newline="\n")

host = '''# Disposable bench host for the queue's rendered checked preset. Not part of the repository.
extends SceneTree

const AUDIO_DRAIN_TIMEOUT_USEC := 1_000_000
const OUT_DIR := "__OUT__"
const ARM := "__ARM__"
var _app: Node
var _settings_path := ""
var _last_shutdown: Dictionary = {}


func _variant() -> Dictionary:
	return {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var v := _variant()
	var stamp := int(Time.get_unix_time_from_system())
	var output := OUT_DIR.path_join("%s-%s-%d.json" % [ARM, v.name, stamp])
	var args := PackedStringArray(["--switch-cases=" + ProjectSettings.globalize_path("res://tests/bench_cases_%s.jsonl" % v.cases),
		"--output=" + output, "--switch-dwell-ms=%d" % int(v.get("dwell", 400)), "--bench-max-fps=%d" % int(v.get("fps", 60)),
		"--bench-lookahead=" + ("on" if v.get("lookahead", true) else "off"), "--switch-interval-ms=" + str(v.get("interval", "settled"))])
	if v.get("staged", true): args.append("--switch-staged")
	if v.has("prefetch"): args.append("--prefetch=" + str(v.prefetch))
	var costs_store := OUT_DIR.path_join("../costs-%s.cfg" % ARM).simplify_path()
	var costs_seeded := false
	if v.get("seed_costs", false) and FileAccess.file_exists(costs_store):
		DirAccess.copy_absolute(costs_store, "user://home_preview_costs.cfg")
		costs_seeded = true
	var geometry_store := OUT_DIR.path_join("../geometry-%s" % ARM).simplify_path()
	if v.get("seed_costs", false) and DirAccess.dir_exists_absolute(geometry_store):
		DirAccess.make_dir_recursive_absolute("user://home_preview_geometry")
		for name in DirAccess.get_files_at(geometry_store):
			DirAccess.copy_absolute(geometry_store.path_join(name), "user://home_preview_geometry".path_join(name))
	print("BENCH COSTS SEEDED %s" % costs_seeded)
	var shader_store := OUT_DIR.path_join("../shader-" + RenderingServer.get_current_rendering_method()).simplify_path()
	var user_dir := ProjectSettings.globalize_path("user://").simplify_path()
	var seeded := false
	if v.get("seed", false) and DirAccess.dir_exists_absolute(shader_store):
		for name in DirAccess.get_directories_at(shader_store):
			OS.execute("robocopy", [shader_store.path_join(name).replace("/", "\\\\"), user_dir.path_join(name).replace("/", "\\\\"), "/E", "/NFL", "/NDL", "/NJH", "/NJS", "/R:1", "/W:1"])
		seeded = true
	args.append("--bench-seeded=" + ("yes" if seeded else "no"))
	var probe: RefCounted = load("res://tests/bench_home_switch_lib.gd").new()
	var error: String = await probe.run(self, args)
	print("BENCH RESULT %s error=[%s]" % [output, error])
	if FileAccess.file_exists("user://home_preview_costs.cfg") and not FileAccess.file_exists(costs_store):
		DirAccess.copy_absolute("user://home_preview_costs.cfg", costs_store)
	if DirAccess.dir_exists_absolute("user://home_preview_geometry") and not DirAccess.dir_exists_absolute(geometry_store):
		DirAccess.make_dir_recursive_absolute(geometry_store)
		for name in DirAccess.get_files_at("user://home_preview_geometry"):
			DirAccess.copy_absolute("user://home_preview_geometry".path_join(name), geometry_store.path_join(name))
	if not DirAccess.dir_exists_absolute(shader_store) and OS.get_name() == "Windows":
		for name in ["shader_cache", "vulkan"]:
			if DirAccess.dir_exists_absolute(user_dir.path_join(name)):
				OS.execute("robocopy", [user_dir.path_join(name).replace("/", "\\\\"), shader_store.path_join(name).replace("/", "\\\\"), "/E", "/NFL", "/NDL", "/NJH", "/NJS", "/R:1", "/W:1"])
	var cache := OUT_DIR.path_join("../godot-cache").simplify_path()
	if not DirAccess.dir_exists_absolute(cache) and OS.get_name() == "Windows":
		var code := OS.execute("robocopy", [ProjectSettings.globalize_path("res://.godot").replace("/", "\\\\"), cache.replace("/", "\\\\"), "/E", "/NFL", "/NDL", "/NJH", "/NJS", "/R:1", "/W:1"])
		print("BENCH IMPORT COPY robocopy=%d" % code)
	print("BENCH DONE")
	quit(0)


func _cleanup() -> Dictionary:
	if not _last_shutdown.is_empty():
		return _last_shutdown
	var playbacks: Array[WeakRef] = []
	var preparation_drained := true
	if is_instance_valid(_app):
		if _app.has_method("shutdown_home_flight_preparation"):
			await _app.call("shutdown_home_flight_preparation")
			var preparation: Variant = _app.get("home_flight_preparation")
			if preparation is Dictionary: preparation_drained = preparation.get("drained", true)
		_collect_playbacks(_app, playbacks)
		_app.queue_free()
		_app = null
	var begin := Time.get_ticks_usec()
	await process_frame
	await process_frame
	var remaining := _remaining_playbacks(playbacks)
	while remaining > 0 and Time.get_ticks_usec() - begin < AUDIO_DRAIN_TIMEOUT_USEC:
		await process_frame
		remaining = _remaining_playbacks(playbacks)
	var settings_removed := true
	if not _settings_path.is_empty():
		settings_removed = DirAccess.remove_absolute(_settings_path) == OK
		if settings_removed:
			_settings_path = ""
	_last_shutdown = {tracked_playbacks = playbacks.size(), remaining_playbacks = remaining,
		preparation_drained = preparation_drained, audio_released = remaining == 0,
		elapsed_usec = Time.get_ticks_usec() - begin, settings_removed = settings_removed}
	return _last_shutdown


func _collect_playbacks(node: Node, refs: Array[WeakRef]) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		if node.has_stream_playback():
			refs.append(weakref(node.get_stream_playback()))
	for child in node.get_children():
		_collect_playbacks(child, refs)


func _remaining_playbacks(refs: Array[WeakRef]) -> int:
	var remaining := 0
	for ref in refs:
		if ref.get_ref() != null:
			remaining += 1
	return remaining
'''
(tests / "bench_home_switch_host.gd").write_text(host.replace("__OUT__", out_dir).replace("__ARM__", arm), encoding="utf-8", newline="\n")

variants = {
    "fwd400": dict(cases="forward", dwell=400),
    "fwd400seed": dict(cases="forward", dwell=400, seed_costs=True),
    "jump400seed": dict(cases="jump", dwell=400, seed_costs=True),
    "flyseed": dict(cases="fly", dwell=400, seed_costs=True),
}
for name, v in variants.items():
    v = dict(v, name=name)
    body = ", ".join(f"{k} = {json.dumps(val)}" for k, val in v.items())
    (tests / f"bench_home_switch_{name}.gd").write_text(
        'extends "res://tests/bench_home_switch_host.gd"\n\n\nfunc _variant() -> Dictionary:\n\treturn {' + body + '}\n',
        encoding="utf-8", newline="\n")

spec = importlib.util.spec_from_file_location("home_switch", source / "research/performance/home_switch.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
stock = module.catalog(source / "app")
ids = list(stock)
fly_rows = [dict(seq=0, action="setup", vehicle=ids[0], skin=stock[ids[0]][0])]
for step in range(1, 7):
    fly_rows.append(dict(seq=len(fly_rows), action="next", vehicle=ids[step], skin=stock[ids[step]][0]))
fly_rows.append(dict(seq=len(fly_rows), action="row", vehicle=ids[0], skin=stock[ids[0]][0]))
fly_rows.append(dict(seq=len(fly_rows), action="fly", vehicle=ids[0], skin=stock[ids[0]][0]))
for step in range(1, 7):
    fly_rows.append(dict(seq=len(fly_rows), action="next", vehicle=ids[step], skin=stock[ids[step]][0]))
(tests / "bench_cases_fly.jsonl").write_text("".join(json.dumps(r) + "\n" for r in fly_rows), encoding="utf-8", newline="\n")
for suite in ("forward", "jump", "stock", "paint"):
    rows = module.schedule(stock, suite)
    (tests / f"bench_cases_{suite}.jsonl").write_text("".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8", newline="\n")
print("installed", arm, len(variants), "variants;", len(stock), "vehicles;", sum(map(len, stock.values())), "appearances")
