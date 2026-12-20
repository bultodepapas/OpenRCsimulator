"""Exercise loading-probe evidence and teardown, including real mixer playback.

python research/performance/test_loading_probe.py --godot <pinned-engine>
The live Linux/Windows fixture uses a private Godot profile; macOS skips that fixture.
"""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
PROBE = ROOT / "research/performance/loading_probe.gd"

FIXTURE = '''extends "{probe}"
var _held: AudioStreamPlayback

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0]
	_settings_path = args[1] + ".settings.cfg"
	var settings := FileAccess.open(_settings_path, FileAccess.WRITE)
	settings.store_string("owned by test")
	settings.close()
	_app = Node3D.new()
	root.add_child(_app)
	var player := AudioStreamPlayer3D.new()
	var stream: AudioStreamMP3 = load("res://assets/audio/water/randommind-vistula-short.mp3").duplicate()
	stream.loop = true
	player.stream = stream
	_app.add_child(player)
	player.play()
	await physics_frame
	await process_frame
	if not player.has_stream_playback():
		_fail("fixture has no playback")
		return
	var node_ref: WeakRef = weakref(_app)
	if mode == "failure":
		_fail("intentional failure after settings and audio creation")
		return
	if mode == "retained":
		_held = player.get_stream_playback()
	var shutdown := await _cleanup()
	var output := FileAccess.open(args[1], FileAccess.WRITE)
	output.store_string(JSON.stringify({{shutdown = shutdown, app_freed = node_ref.get_ref() == null}}))
	output.close()
	_held = null
	await create_timer(0.2).timeout
	if mode == "retained":
		_fail("intentional retained playback timeout")
		return
	quit(0)
'''

HANDOFF_FIXTURE = '''extends "{probe}"

class MockApp extends Node:
	var flight: Node
	var _loading_active := false

class MockHome extends Node:
	var fly_button: Button

class MockSession extends Node:
	var flyable := true

	func is_flyable() -> bool:
		return flyable

class MockFlight extends Node:
	var startup_error := ""
	var session: Node


func _run() -> void:
	var passed := await _deferred_success()
	if passed:
		passed = await _staged_success()
	if passed:
		passed = await _rejected_launch()
	if passed:
		passed = await _cancelled_launch()
	if passed:
		passed = await _bounded_timeout()
	if passed:
		passed = await _startup_error()
	if passed:
		passed = await _unflyable_session()
	if passed:
		print("PASS all Home Fly handoff regressions")
	quit(0 if passed else 1)


func _route() -> Array:
	var app := MockApp.new()
	var home := MockHome.new()
	home.fly_button = Button.new()
	home.fly_button.disabled = true # Models Home after it has accepted Fly.
	home.add_child(home.fly_button)
	app.add_child(home)
	root.add_child(app)
	return [app, home]


func _flight(startup_error := "", flyable := true) -> MockFlight:
	var flight := MockFlight.new()
	flight.startup_error = startup_error
	var session := MockSession.new()
	session.flyable = flyable
	flight.session = session
	flight.add_child(session)
	return flight


func _check_case(condition: bool, label: String, detail := "") -> bool:
	if condition:
		print("PASS Home Fly handoff: ", label)
		return true
	push_error("Home Fly handoff regression failed: %s %s" % [label, detail])
	return false


func _discard_app(app: Node) -> void:
	if is_instance_valid(app):
		if app.get_parent() != null:
			app.get_parent().remove_child(app)
		app.free()


func _deferred_success() -> bool:
	var route := _route()
	var app: MockApp = route[0]
	var home: MockHome = route[1]
	var flight := _flight()
	app.add_child(flight)
	app.set_deferred("flight", flight)
	if not app.flight == null:
		push_error("Home Fly handoff success fixture was not deferred")
		await _discard_app(app)
		return false
	var result: Dictionary = await _wait_for_flight(app, home, 4)
	var ok: bool = result.get("ok", false) and result.get("flight") == flight and int(result.get("ready_usec", 0)) > 0
	var checked := _check_case(ok, "deferred success", str(result))
	await _discard_app(app)
	return checked


func _rejected_launch() -> bool:
	var route := _route()
	var app: MockApp = route[0]
	var home: MockHome = route[1]
	home.fly_button.set_deferred("disabled", false) # Home.reject_start restores a retryable button.
	var result: Dictionary = await _wait_for_flight(app, home, 4)
	var ok: bool = not result.get("ok", true) and str(result.get("error", "")).begins_with("Home Fly rejected:")
	var checked := _check_case(ok, "rejected launch", str(result))
	await _discard_app(app)
	return checked


func _staged_success() -> bool:
	var route := _route()
	var app: MockApp = route[0]
	var home: MockHome = route[1]
	app._loading_active = true
	var flight := MockFlight.new() # The candidate exists before its session is ready.
	app.add_child(flight)
	app.flight = flight
	app.remove_child(home)
	_finish_staged_fixture(app, flight)
	var result: Dictionary = await _wait_for_flight(app, home, 4)
	var checked := _check_case(result.get("ok", false) and not app._loading_active,
		"staged success with detached Home and incomplete candidate", str(result))
	home.free()
	await _discard_app(app)
	return checked


func _finish_staged_fixture(app: MockApp, flight: MockFlight) -> void:
	await process_frame
	await process_frame
	flight.session = MockSession.new()
	flight.add_child(flight.session)
	app._loading_active = false


func _cancelled_launch() -> bool:
	var route := _route()
	var app: MockApp = route[0]
	var home: MockHome = route[1]
	root.call_deferred("remove_child", app)
	var result: Dictionary = await _wait_for_flight(app, home, 4)
	var ok: bool = not result.get("ok", true) and str(result.get("error", "")).begins_with("Home Fly cancelled:")
	var checked := _check_case(ok, "cancelled route", str(result))
	await _discard_app(app)
	return checked


func _bounded_timeout() -> bool:
	var route := _route()
	var app: MockApp = route[0]
	var home: MockHome = route[1]
	var max_frames := 2
	var start_frame := Engine.get_process_frames()
	var result: Dictionary = await _wait_for_flight(app, home, max_frames)
	var ok: bool = not result.get("ok", true) and str(result.get("error", "")) == \
		"Home Fly handoff exceeded %d process frames" % max_frames
	ok = ok and Engine.get_process_frames() - start_frame == max_frames
	var checked := _check_case(ok, "bounded pending timeout", str(result))
	await _discard_app(app)
	return checked


func _startup_error() -> bool:
	var route := _route()
	var app: MockApp = route[0]
	var home: MockHome = route[1]
	var flight := _flight("controlled startup error")
	app.add_child(flight)
	flight.session = null # Startup error must be reported before session validation.
	app.flight = flight
	var result: Dictionary = await _wait_for_flight(app, home, 4)
	var ok: bool = not result.get("ok", true) and str(result.get("error", "")) == \
		"Home Fly startup error: controlled startup error"
	var checked := _check_case(ok, "startup_error", str(result))
	await _discard_app(app)
	return checked


func _unflyable_session() -> bool:
	var route := _route()
	var app: MockApp = route[0]
	var home: MockHome = route[1]
	app.flight = _flight("", false)
	app.add_child(app.flight)
	var result: Dictionary = await _wait_for_flight(app, home, 4)
	var ok: bool = not result.get("ok", true) and str(result.get("error", "")) == "Flight session is not flyable"
	var checked := _check_case(ok, "unflyable session", str(result))
	await _discard_app(app)
	return checked
'''


PREPARATION_FIXTURE = '''extends "{probe}"

class PreparingApp extends Node:
	var home_flight_preparation := {{drained = false}}

	func shutdown_home_flight_preparation() -> void:
		for index in 3:
			await get_tree().process_frame
		home_flight_preparation.drained = true


func _run() -> void:
	_app = PreparingApp.new()
	root.add_child(_app)
	var app_ref: WeakRef = weakref(_app)
	var before := Engine.get_process_frames()
	var shutdown := await _cleanup()
	if not shutdown.preparation_drained or app_ref.get_ref() != null \\
			or Engine.get_process_frames() - before < 3:
		push_error("probe freed AppRoot before preparation drained")
		quit(1)
		return
	print("PASS probe waits for preparation before freeing AppRoot")
	quit(0)
'''


EVIDENCE_FIXTURE = r'''extends "__PROBE__"

class MockSession extends Node:
	var status := {}

	func stage_backend_status() -> Dictionary:
		return status

class InvalidSession extends Node:
	func stage_backend_status() -> Variant:
		return "invalid"

class SoundApp extends Node:
	var trace_flight_sound_preparation := false


func _run() -> void:
	var failures := 0
	var session := MockSession.new()
	# A native request can legitimately fall back to the reference: retain both facts.
	session.status = {requested = "native", identity = {backend = "gdscript_reference"}, reason = "not admitted"}
	var reference := _stage_backend_snapshot(session)
	if not reference.available or reference.status.requested != "native" \
			or reference.status.identity.backend != "gdscript_reference" or reference.status.reason != "not admitted" \
			or reference.observed_usec <= 0:
		failures += 1
	session.status = {requested = "native", identity = {backend = "native", binary_sha256 = "native-binary"}, reason = ""}
	var native := _stage_backend_snapshot(session)
	session.status.identity.binary_sha256 = "changed"
	if not native.available or native.status.identity.backend != "native" \
			or native.status.identity.binary_sha256 != "native-binary":
		failures += 1
	if reference.status.identity.backend != "gdscript_reference": # Snapshot is per cycle, not an alias.
		failures += 1
	var absent := Node.new()
	var invalid := InvalidSession.new()
	if _stage_backend_snapshot(absent).available or _stage_backend_snapshot(invalid).available:
		failures += 1
	session.status = {requested = "native", identity = {}, reason = "bad identity"}
	if _stage_backend_snapshot(session).available:
		failures += 1
	session.status = {requested = "native", identity = {backend = 7}, reason = ""}
	if _stage_backend_snapshot(session).available:
		failures += 1
	session.status = {identity = {backend = "native"}, reason = ""}
	if _stage_backend_snapshot(session).available:
		failures += 1
	session.free()
	absent.free()
	invalid.free()

	var sound := SoundApp.new()
	var unsupported := Node.new()
	if not _configure_sound_trace(sound, false) or sound.trace_flight_sound_preparation \
			or not _configure_sound_trace(sound, true) or not sound.trace_flight_sound_preparation \
			or not _configure_sound_trace(unsupported, false) or _configure_sound_trace(unsupported, true):
		failures += 1
	sound.free()
	unsupported.free()

	# Exercise the same dynamically loaded production cache and actual counter changes.
	var world: Script = load("res://scenery/collision_world.gd")
	if not world.has_method("cache_diagnostics"):
		push_error("production collision diagnostics are not callable")
		quit(1)
		return
	world.clear_cache()
	var field := {id = "cache-probe", pilot = {north = 0.0, east = 0.0, down = 0.0},
		objects = [{id = "tree", type = "treeline", positions = [[10.0, 5.0, 0.0]]}], flight_cues = []}
	var scenery := {groups = []}
	var before: Dictionary = world.cache_diagnostics()
	var cold: Dictionary = world.build(field, scenery)
	var after_cold: Dictionary = world.cache_diagnostics()
	var warm: Dictionary = world.build(field, scenery)
	var after_warm: Dictionary = world.cache_diagnostics()
	var cold_delta := _collision_cache_delta(before, after_cold)
	var warm_delta := _collision_cache_delta(after_cold, after_warm)
	if not cold.ok or not warm.ok or cold_delta.delta != {hits = 0, misses = 1, bypasses = 0} \
			or warm_delta.delta != {hits = 1, misses = 0, bypasses = 0}:
		failures += 1
	var reset_delta := _collision_cache_delta(after_warm, before)
	var missing_delta := _collision_cache_delta(before, {main_thread = true, hits = 0})
	var off_thread := _collision_cache_delta({main_thread = false}, after_warm)
	var negative_delta := _collision_cache_delta({main_thread = true, hits = -1, misses = 0, bypasses = 0}, after_warm)
	if reset_delta.delta != null or missing_delta.delta != null or off_thread.delta != null or negative_delta.delta != null \
			or not reset_delta.has("reason") or not missing_delta.has("reason") or not off_thread.has("reason"):
		failures += 1
	world.clear_cache()
	if failures:
		push_error("loading evidence regressions: %d failures" % failures)
	else:
		print("PASS backend, sound hook and collision cache evidence")
	quit(1 if failures else 0)
'''


LIVE_EVIDENCE_FIXTURE = r'''extends "__PROBE__"

func _run() -> void:
	var output := OS.get_cmdline_user_args()[0]
	var private_profile := OS.get_cmdline_user_args()[1].simplify_path().replace("\\", "/").trim_suffix("/").to_lower()
	var actual_profile := ProjectSettings.globalize_path("user://").simplify_path().replace("\\", "/").to_lower()
	if not actual_profile.begins_with(private_profile + "/"):
		_fail("fixture Godot user directory is outside its private profile")
		return
	var prefs_script: Script = load("res://app_state/preferences.gd")
	var prefs: Dictionary = prefs_script.DEFAULTS.duplicate(true)
	prefs.aircraft = "jensen-das-ugly-stik-60"
	prefs.language = "en"
	prefs.first_flight_hint_seen = true
	_settings_path = output + ".settings.cfg"
	if prefs_script.save_to(_settings_path, prefs) != OK:
		_fail("fixture cannot write private preferences")
		return
	var packed: PackedScene = load("res://app_root.tscn")
	var app: Node = packed.instantiate()
	_app = app
	app.user_args = PackedStringArray()
	app.preferences_path = _settings_path
	app.flight_loading_enabled = true # Exercise staged loading without claiming a rendered sample.
	app.home_flight_prefetch_mode = "off"
	if not _configure_sound_trace(app, true):
		_fail("fixture cannot enable sound tracing")
		return
	root.add_child(app)
	if not app.controllers.select_devices(-1, -1):
		_fail("fixture cannot select keyboard")
		return
	for _frame in 8:
		await process_frame
	var world: Script = load("res://scenery/collision_world.gd")
	var cycles := []
	for index in 2:
		var home: Node = app.home
		if not is_instance_valid(home) or home.fly_button.disabled:
			_fail("fixture Home Fly is unavailable")
			return
		var before: Dictionary = world.cache_diagnostics()
		home.fly_button.pressed.emit()
		var handoff := await _wait_for_flight(app, home)
		if not handoff.ok:
			_fail("fixture handoff failed: " + handoff.error)
			return
		var after: Dictionary = world.cache_diagnostics()
		var session: Node = handoff.flight.session
		var backend := _stage_backend_snapshot(session)
		var expected: Dictionary = session.stage_backend_status()
		var cache := _collision_cache_delta(before, after)
		var stamps: Dictionary = app.last_flight_loading.get("sound_preparation_stamps", {})
		if not backend.available or backend.status != expected or cache.delta == null \
				or not stamps.has("flight_audio") or not stamps.has("sound_operations_end"):
			_fail("fixture could not capture real backend, cache or sound evidence")
			return
		cycles.append({backend = backend, cache = cache, stamps = stamps})
		app.end_flight()
		var end := Time.get_ticks_usec() + RETURN_HOME_TIMEOUT_USEC
		while (app.home == null or app.home_build_pending) and Time.get_ticks_usec() < end:
			await process_frame
		if app.home == null or app.home_build_pending or app.flight != null:
			_fail("fixture could not restore Home")
			return
	var shutdown := await _cleanup()
	if not shutdown.audio_released or not shutdown.settings_removed or not shutdown.preparation_drained:
		_fail("fixture cleanup incomplete")
		return
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		_fail("fixture cannot write results")
		return
	file.store_string(JSON.stringify({cycles = cycles}))
	file.close()
	print("PASS real Home Fly backend, cache and sound evidence across two cycles")
	quit(0)
'''


def run_live_evidence(engine: str, folder: Path, profile: Path) -> None:
    live_script = folder / "live_evidence_fixture.gd"
    live_script.write_text(LIVE_EVIDENCE_FIXTURE.replace("__PROBE__", PROBE.as_posix()), encoding="utf-8")
    live_output = folder / "live-evidence.json"
    live_marker = "PASS real Home Fly backend, cache and sound evidence across two cycles"
    live = subprocess.run([sys.executable, str(ROOT / "tools/godot/run_checked.py"),
                           "--out-dir", str(folder / "checks"), "--timeout", "180", "--require-text",
                           live_marker, "--", engine, "--headless", "--path", str(ROOT / "app"),
                           "--audio-driver", "Dummy", "--script", str(live_script), "--", str(live_output),
                           str(profile)], capture_output=True, text=True, timeout=190)
    live_log = live.stdout + live.stderr
    assert live.returncode == 0 and live_marker in live_log, live_log
    assert not Path(str(live_output) + ".settings.cfg").exists(), live_log
    live_report = json.loads(live_output.read_text())
    assert len(live_report["cycles"]) == 2, live_report
    assert all(cycle["backend"]["available"] and cycle["cache"]["delta"] is not None
               and cycle["stamps"]["sound_operations_end"] >= cycle["stamps"]["flight_audio"]
               for cycle in live_report["cycles"]), live_report
    print("PASS real Home Fly evidence across two headless cycles", flush=True)


def check_switch_options(engine, folder):
    fixture = folder / "switch.jsonl"
    output = folder / "switch-output.json"
    rows = [
        dict(seq=0, action="setup", vehicle="jensen-das-ugly-stik-60", skin=""),
        dict(seq=1, action="next", vehicle="stik-electric-6s", skin=""),
    ]

    private_profile = str(output) + ".profile"
    env = dict(os.environ, APPDATA=private_profile, LOCALAPPDATA=private_profile, XDG_DATA_HOME=private_profile)

    def reject(schedule, expected, *options):
        source = schedule if isinstance(schedule, str) else "".join(json.dumps(row) + "\n" for row in schedule)
        fixture.write_text(source, encoding="utf-8")
        result = subprocess.run([engine, "--headless", "--path", str(ROOT / "app"),
                                 "--audio-driver", "Dummy", "--script", str(PROBE), "--",
                                 "--output=" + str(output), "--switch-cases=" + str(fixture),
                                 *options], env=env, capture_output=True, text=True, timeout=30)
        log = result.stdout + result.stderr
        assert result.returncode == 1 and expected in log, log
        assert "SCRIPT ERROR:" not in log and "Error parsing JSON" not in log, log
        assert not output.exists() and not Path(str(output) + ".frames").exists()
        assert not list(Path(private_profile).rglob("switch-session"))

    reject(rows, "require a rendered viewport", "--switch-interval-ms=50", "--switch-capture")
    reject(rows, "require a rendered viewport", "--switch-staged", "--switch-dwell-ms=400", "--switch-session-paint-seed=42")
    base = dict(rows[0], vehicle="mega-stick")
    variant = dict(rows[1], action="variant", vehicle="mega-stick-low-wing")
    reject([base, variant, dict(base, seq=2, action="variant")], "require a rendered viewport", "--switch-close-variants")
    reject([base, variant], "Use --switch-close-variants without a value", "--switch-close-variants=no")
    reject([base, dict(variant, vehicle="stik-glow-61fx-2t")], "Invalid switch schedule row 1")
    reject([base, dict(variant, action="row")], "Invalid switch schedule row 1")
    reject([base, dict(variant, vehicle=base["vehicle"])], "Invalid variant transition")
    reject([rows[0], variant], "Invalid variant transition")
    reject([base, variant, dict(variant, seq=2)], "Invalid variant transition")
    reject(rows, "Use --switch-staged without a value", "--switch-staged=true")
    reject(rows, "Invalid session paint seed", "--switch-session-paint-seed=-1")
    reject(rows, "Invalid switch dwell", "--switch-dwell-ms=10001")
    reject("not-json\n", "Invalid switch schedule row 0")
    reject([rows[0], dict(rows[1], seq=0)], "Invalid switch schedule row 1")
    reject([rows[0], dict(rows[1], vehicle="mt8-bisonte")], "Arrow target does not match")
    reject([rows[0], dict(rows[1], action="launch")], "Unknown switch action")
    reject([rows[0], dict(rows[1], vehicle="missing")], "Invalid switch schedule row 1")
    if sys.platform != "darwin":  # Mac profiles require a disposable checkout with its own override.cfg.
        reject([rows[0], dict(rows[1], skin="missing_stock")], "Unknown effective stock paint at row 1")
        reject([rows[0], dict(rows[1], vehicle="f4u-corsair-250", action="row", skin="midnight")],
               "Unknown effective stock paint at row 1")  # Named factory card normalizes to "" at runtime.
        reject(rows + [dict(rows[0], seq=2, action="row", skin="silver_ace")],
               "Revisited vehicle does not retain its last paint at row 2")
    print("PASS switch schedule admission and rendered-only boundary", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    args = parser.parse_args()
    engine = str(args.godot.resolve())
    with tempfile.TemporaryDirectory(prefix="openrc-loading-probe-") as directory:
        folder = Path(directory)
        profile = folder / "profile"
        profile.mkdir()
        (profile / "config").mkdir()
        (profile / "cache").mkdir()
        os.environ.update(APPDATA=str(profile), LOCALAPPDATA=str(profile), XDG_DATA_HOME=str(profile),
                          XDG_CONFIG_HOME=str(profile / "config"), XDG_CACHE_HOME=str(profile / "cache"))
        script = folder / "fixture.gd"
        script.write_text(FIXTURE.format(probe=PROBE.as_posix()), encoding="utf-8")
        for mode in ("success", "failure", "retained"):
            output = folder / (mode + ".json")
            command = [engine, "--headless", "--path", str(ROOT / "app"), "--audio-driver", "Dummy",
                       "--verbose", "--script", str(script), "--", mode, str(output)]
            result = subprocess.run(command, capture_output=True, text=True, timeout=15)
            log = result.stdout + result.stderr
            assert result.returncode == (0 if mode == "success" else 1), log
            assert not Path(str(output) + ".settings.cfg").exists(), log
            assert "instances were leaked" not in log, log
            if mode == "failure":
                assert "intentional failure after settings and audio creation" in log, log
                assert '"audio_released":true' in log and '"settings_removed":true' in log, log
                assert not output.exists(), "Failure must not emit a successful timing report"
                assert log.count("ERROR:") == 1, log
            else:
                if mode == "success":
                    assert not re.search(r"(?m)^(?:SCRIPT )?ERROR:", log), log
                else:
                    assert "intentional retained playback timeout" in log and log.count("ERROR:") == 1, log
                report = json.loads(output.read_text())
                state = report["shutdown"]
                assert report["app_freed"] and state["settings_removed"], report
                assert state["tracked_playbacks"] == 1, report
                assert state["audio_released"] == (mode == "success"), report
                assert state["remaining_playbacks"] == (0 if mode == "success" else 1), report
                if mode == "retained":
                    assert 1_000_000 <= state["elapsed_usec"] < 2_000_000, report
            print("PASS", mode, flush=True)
        # A rejected invocation must never remove an existing output or settings file.
        output = folder / "existing.json"
        settings = Path(str(output) + ".settings.cfg")
        output.write_bytes(b"existing report")
        settings.write_bytes(b"existing settings")
        rejected = subprocess.run([engine, "--headless", "--path", str(ROOT / "app"), "--audio-driver",
                                   "Dummy", "--script", str(PROBE), "--", "--output=" + str(output)],
                                  capture_output=True, timeout=15)
        assert rejected.returncode == 1
        assert output.read_bytes() == b"existing report" and settings.read_bytes() == b"existing settings"
        print("PASS existing files preserved")

        check_switch_options(engine, folder)

        diagnostic_output = folder / "headless-diagnostics.json"
        rejected = subprocess.run([engine, "--headless", "--path", str(ROOT / "app"), "--audio-driver",
                                   "Dummy", "--script", str(PROBE), "--", "--output=" + str(diagnostic_output),
                                   "--trace-sound", "--observe-collision-cache"],
                                  capture_output=True, text=True, timeout=15)
        rejected_log = rejected.stdout + rejected.stderr
        assert rejected.returncode == 1 and "require a native renderer" in rejected_log, rejected_log
        assert "Unknown or invalid option" not in rejected_log and not diagnostic_output.exists(), rejected_log
        print("PASS diagnostic options accepted before headless refusal")

        handoff_script = folder / "handoff_fixture.gd"
        handoff_script.write_text(HANDOFF_FIXTURE.format(probe=PROBE.as_posix()), encoding="utf-8")
        handoff = subprocess.run([engine, "--headless", "--path", str(ROOT / "app"), "--audio-driver",
                                  "Dummy", "--verbose", "--script", str(handoff_script)],
                                 capture_output=True, text=True, timeout=15)
        handoff_log = handoff.stdout + handoff.stderr
        assert handoff.returncode == 0, handoff_log
        assert "PASS all Home Fly handoff regressions" in handoff_log, handoff_log
        for case in ("deferred success", "rejected launch", "cancelled route", "bounded pending timeout",
                     "startup_error", "unflyable session"):
            assert "PASS Home Fly handoff: " + case in handoff_log, handoff_log
        assert not re.search(r"(?m)^(?:SCRIPT )?ERROR:", handoff_log), handoff_log
        assert "instances were leaked" not in handoff_log, handoff_log
        print("PASS Home Fly handoff states", flush=True)

        preparation_script = folder / "preparation_fixture.gd"
        preparation_script.write_text(PREPARATION_FIXTURE.format(probe=PROBE.as_posix()), encoding="utf-8")
        preparation = subprocess.run([engine, "--headless", "--path", str(ROOT / "app"), "--audio-driver",
                                      "Dummy", "--verbose", "--script", str(preparation_script)],
                                     capture_output=True, text=True, timeout=15)
        preparation_log = preparation.stdout + preparation.stderr
        assert preparation.returncode == 0, preparation_log
        assert "PASS probe waits for preparation before freeing AppRoot" in preparation_log, preparation_log
        assert not re.search(r"(?m)^(?:SCRIPT )?ERROR:", preparation_log), preparation_log
        assert "instances were leaked" not in preparation_log, preparation_log
        print("PASS preparation drain before teardown", flush=True)

        evidence_script = folder / "evidence_fixture.gd"
        evidence_script.write_text(EVIDENCE_FIXTURE.replace("__PROBE__", PROBE.as_posix()), encoding="utf-8")
        evidence = subprocess.run([sys.executable, str(ROOT / "tools/godot/run_checked.py"),
                                   "--out-dir", str(folder / "checks"), "--timeout", "30", "--require-text",
                                   "PASS backend, sound hook and collision cache evidence", "--", engine,
                                   "--headless", "--path", str(ROOT / "app"), "--audio-driver",
                                   "Dummy", "--verbose", "--script", str(evidence_script)],
                                  capture_output=True, text=True, timeout=35)
        evidence_log = evidence.stdout + evidence.stderr
        assert evidence.returncode == 0, evidence_log
        assert "PASS backend, sound hook and collision cache evidence" in evidence_log, evidence_log
        assert not re.search(r"(?m)^(?:SCRIPT )?ERROR:", evidence_log), evidence_log
        assert "instances were leaked" not in evidence_log, evidence_log
        print("PASS backend, sound hook and collision cache evidence", flush=True)

        if sys.platform in ("linux", "win32"):
            run_live_evidence(engine, folder, profile)
        else:
            print("SKIP real Home Fly evidence: private Godot profile is not established on this OS", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
