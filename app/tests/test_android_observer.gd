## AND-01 / AND-03. Verify the ADB observer reads the actual controls and suppresses repeated reports.
extends SceneTree

const Observer := preload("res://ui/android_preview_observer.gd")
const TouchFlight := preload("res://ui/touch_flight.gd")

var _checks := 0
var _failures := 0


class TestFlight extends Node:
	signal resetting
	signal paused_changed(paused: bool)
	var paused := false
	var input_enabled := true
	var radio := {connected = false}
	var holds := {}
	var commands := {throttle = 0.0}
	var tick := 1
	var state := PackedFloat64Array([10.0, 20.0])
	var sim: Node:
		get: return self

	func rate_profile_label() -> String:
		return "Rates: normal"


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var session := TestFlight.new()
	var observer := Observer.new()
	root.add_child(session)
	var touch := TouchFlight.new(session)
	session.add_child(touch)
	await process_frame
	for mode in [2, 1]:
		session.paused = true
		touch.set_mode(mode)
		session.paused = false
		var event := observer._flight(session, touch)
		_check("mode change emits a report", event.mode == mode and observer.changed(event))
		var view := touch.left if mode == 2 else touch.right
		var transform := view.get_screen_transform().affine_inverse()
		for key in ["idle", "full"]:
			var local := transform * Vector2(event[key][0], event[key][1])
			var normalized := TouchFlight._point(view, view.position + local)
			var target := Vector2.DOWN if key == "idle" else Vector2.UP
			_check("screen coordinate maps inside the correct stick", Rect2(Vector2.ZERO, view.size).has_point(local)
				and normalized.distance_to(target) < 0.01)
		session.tick += 10
		_check("tick changes alone stay silent", not observer.changed(observer._flight(session, touch)))
	session.commands.throttle = 0.6
	session.state[1] += 0.4
	var moved := observer._flight(session, touch)
	_check("reports accepted movement and power", observer.changed(moved) and is_equal_approx(moved.taxi_m, 0.4)
		and moved.throttle == 0.6)
	touch.sticks.press(1, false, Vector2.DOWN)
	touch.sticks.press(2, true, Vector2.ZERO)
	touch.sticks.drag(1, Vector2.LEFT)
	touch.sticks.drag(2, Vector2.RIGHT)
	touch.sticks.cut()
	var cut := observer._flight(session, touch)
	_check("crossing and cut lock are visible", cut.contacts == 2 and cut.crossed and cut.cut_held)
	_check("observer leaves accepted throttle alone", cut.throttle == 0.6 and session.commands.throttle == 0.6)
	observer.free()
	session.free()
	print("Android observer: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)
