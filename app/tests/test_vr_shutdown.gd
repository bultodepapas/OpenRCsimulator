## Exercise the quit transaction without an OpenXR loader or a native build.
extends SceneTree

const Pilot := preload("res://app_state/vr_pilot.gd")
const VrExit := preload("res://app_state/vr_exit.gd")
var checks := 0
var failures := 0


class FakeShell extends Node:
	var quits := 0
	var held := false

	func quit_app() -> void:
		quits += 1

	func hold(reason: String) -> void:
		held = reason == "vr_stopping"


class FakeBridge extends RefCounted:
	var calls := 0
	var result := 0
	var closes := 0
	var closed_before_request := false

	func close_tracking() -> void:
		closes += 1

	func request_exit() -> int:
		closed_before_request = closes == 1
		calls += 1
		return result


class TestPilot extends Pilot:
	var running := true
	var bridge := FakeBridge.new()

	func _session_running() -> bool:
		return running

	func _exit_bridge() -> RefCounted:
		return bridge


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		printerr("FAIL ", label)
		failures += 1


func _pilot() -> TestPilot:
	var pilot := TestPilot.new()
	var shell := FakeShell.new()
	pilot.add_child(shell)
	pilot._app = shell
	pilot._session = shell
	pilot._tracking = pilot.bridge
	pilot._ready_reported = true
	root.add_child(pilot)
	return pilot


func _runtime_stop(pilot: TestPilot) -> void:
	await process_frame
	check("hold before asking the runtime", pilot._app.held and not pilot.menu_focused() and pilot.bridge.calls == 1)
	await pilot.request_stop()
	pilot._session_stopping()
	pilot.running = false


func _run() -> void:
	var directory := DirAccess.create_temp("openrc-vr-exit")
	var path := directory.get_current_dir().path_join("fixture")
	check("an absent library never matches an empty pin", not VrExit.matches_pin(path, ""))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("fixture")
	file.close()
	check("packaged helper matches its digest", VrExit.matches_pin(path, "fixture".sha256_text()))
	check("mismatched or missing package pin", not VrExit.matches_pin(path, "different".sha256_text())
		and not VrExit.matches_pin(path, ""))
	var pilot := _pilot()
	_runtime_stop(pilot)
	await pilot.request_stop()
	await process_frame
	check("waited for runtime stop", pilot._stopping_seen and not pilot.running)
	check("no duplicate quit request", pilot._app.quits == 0 and pilot.bridge.calls == 1)
	var bridge := pilot.bridge
	pilot.free()
	check("owned space released once before exit", bridge.closes == 1 and bridge.closed_before_request)
	pilot = _pilot()
	pilot._session_stopping()
	pilot._stop()
	await process_frame
	await pilot.request_stop()
	check("runtime-initiated stop quits once without asking again", pilot._app.held
		and pilot._app.quits == 1 and pilot.bridge.calls == 0 and pilot.bridge.closes == 1)
	pilot.free()
	pilot = _pilot()
	bridge = pilot.bridge
	pilot.free()
	check("unexpected tree exit also releases the owned space", bridge.closes == 1 and bridge.calls == 0)
	pilot = _pilot()
	pilot.bridge = null
	pilot._tracking = null
	await pilot.request_stop()
	check("optional helper absent", pilot._app.held and not pilot._stopping_seen)
	pilot.free()
	pilot = _pilot()
	pilot.running = false
	await pilot.request_stop()
	check("no live session", pilot._app.held and pilot.bridge.calls == 0)
	pilot.free()
	pilot = _pilot()
	pilot.bridge.result = -16
	await pilot.request_stop()
	check("request failure still permits engine teardown", pilot._app.held
		and pilot.bridge.calls == 1 and not pilot._stopping_seen)
	pilot.free()
	print("VR shutdown: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
