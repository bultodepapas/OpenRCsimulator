## AND-03. Exercise real Godot touch routing, two independent fingers and absolute pilot commands.
extends SceneTree

const TouchFlight := preload("res://ui/touch_flight.gd")
const Gimbal := preload("res://ui/controls/stick_gimbal_view.gd")
const Commands := preload("res://input/commands.gd")

var _failures := 0
var _checks := 0


class TestFlight extends Node:
	signal resetting
	signal paused_changed(paused: bool)
	var paused := false
	var tick := 0
	var commands := {throttle = 0.0}
	var input_enabled := true
	var radio := {connected = false}
	var holds := {}
	var sim: Node:
		get: return self
	var actions: Array[String] = []

	func rate_profile_label() -> String:
		return "Rates: normal"

	func controller_action(action: String) -> void:
		actions.append(action)

	func pause() -> void:
		paused = true
		paused_changed.emit(true)


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)


func _touch(index: int, position: Vector2, pressed := true, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func _drag(index: int, position: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	root.push_input(event, true)


func _at(view: Gimbal, point: Vector2) -> Vector2:
	return view.position + Gimbal.to_local_point(point, view.box_rect())


func _run() -> void:
	var safe := TouchFlight.usable_area(Rect2(0, 0, 1920, 1080), Transform2D.IDENTITY.scaled(Vector2(2, 2)),
		Rect2(120, 40, 3600, 2000))
	_check("safe insets converted from pixels", safe == Rect2(60, 20, 1800, 1000))
	_check("empty safe area keeps the visible viewport", TouchFlight.usable_area(safe, Transform2D.IDENTITY, Rect2()) == safe)
	var flight := TestFlight.new()
	root.add_child(flight)
	var controls := TouchFlight.new(flight)
	controls.pause_requested.connect(flight.pause)
	var hud_areas: Array[Rect2] = []
	controls.hud_area_changed.connect(func(area: Rect2) -> void: hud_areas.append(area))
	flight.add_child(controls)
	await process_frame
	root.size = Vector2i(1920, 1080)
	await process_frame
	var left := controls.left
	var right := controls.right
	var sticks := controls.sticks
	_check("the HUD receives the space between buttons and gimbals",
		hud_areas.back().has_area() and hud_areas.back().position.y == controls._buttons[0].get_rect().end.y
		and is_equal_approx(hud_areas.back().end.y, left.position.y))
	_check("starts at idle", sticks.read_raw().throttle == 0.0 and not sticks.has_capture())
	for mode in [1, 2]:
		flight.pause()
		controls.set_mode(mode)
		flight.paused = false
		flight.paused_changed.emit(false)
		for launch in [0.0, 0.5, 1.0]:
			flight.commands.throttle = launch
			controls.sync_launch()
			var stick: Vector2 = sticks.left if mode == 2 else sticks.right
			_check("Mode %d launch at %.1f" % [mode, launch], sticks.read_raw().throttle == launch
				and stick.y == 1.0 - 2.0 * launch and not sticks.has_capture())
		flight.pause()
		flight.paused = false
		flight.paused_changed.emit(false)
		_check("Mode %d Continue never restores launch power" % mode, sticks.read_raw().throttle == 0.0)
	_touch(5, _at(left, Vector2.DOWN))
	_touch(8, _at(right, Vector2.ZERO))
	_drag(5, _at(left, Vector2(-0.4, -0.5)))
	_drag(8, _at(right, Vector2(0.5, 0.7)))
	var sample := sticks.read_raw()
	_check("Mode 2 left throttle and rudder", is_equal_approx(sample.throttle, 0.75) and is_equal_approx(sample.yaw, -0.4))
	_check("right roll and pull for nose up", is_equal_approx(sample.roll, 0.5) and is_equal_approx(sample.pitch, 0.7))
	var position := Commands.neutral_commands()
	for tick in 240:
		position = Commands.step_commands(position, sticks.read_raw(), 1.0 / 240.0)
	_check("holding one second preserves absolute positions", position.throttle == sample.throttle and position.pitch == sample.pitch)
	_touch(3, _at(left, Vector2.UP))
	_drag(3, _at(right, Vector2.DOWN))
	_check("third finger cannot steal a stick", sticks.read_raw() == sample)
	_drag(5, right.get_global_rect().get_center())
	_check("crossing does not change ownership", sticks.left.x == 1.0 and sticks.right.x == sample.roll)
	_drag(5, _at(left, Vector2(-0.4, -0.5)))
	_touch(5, Vector2.ZERO, false)
	_check("ordinary lift centers only rudder", sticks.left.x == 0.0 and sticks.read_raw().throttle == sample.throttle)
	_touch(2, _at(left, Vector2.DOWN))
	_drag(2, _at(left, Vector2.ZERO))
	_check("fresh press must pick up throttle", sticks.read_raw().throttle == sample.throttle)
	_drag(2, _at(left, Vector2(0, -0.5)))
	_drag(2, _at(left, Vector2.UP))
	_check("pickup restores full travel", is_equal_approx(sticks.read_raw().throttle, 1.0))
	_touch(4, controls._buttons[0].get_global_rect().get_center())
	_drag(2, _at(left, Vector2.UP))
	_check("cut with both thumbs down latches idle and keeps elevator", sticks.read_raw().throttle == 0.0 and sticks.right.y == sample.pitch)
	_touch(2, Vector2.ZERO, false)
	_touch(8, Vector2.ZERO, false)
	_check("right stick springs back", sticks.right == Vector2.ZERO)
	_touch(1, controls._buttons[1].get_global_rect().get_center())
	_touch(2, controls._buttons[2].get_global_rect().get_center())
	_check("camera and rates use shared flight actions", flight.actions == ["camera_cycle", "rates_toggle"])
	_touch(7, _at(left, Vector2.DOWN))
	_drag(7, _at(left, Vector2.UP))
	_touch(9, _at(right, Vector2.RIGHT))
	_touch(9, Vector2.ZERO, false, true)
	_check("cancellation pauses, clears fingers and drops power", flight.paused and not controls.visible
		and not sticks.has_capture() and sticks.read_raw().throttle == 0.0 and sticks.right == Vector2.ZERO)
	flight.paused = false
	flight.paused_changed.emit(false)
	_drag(7, _at(left, Vector2.UP))
	_check("old drag cannot rearm after resume", sticks.read_raw().throttle == 0.0)
	_touch(6, _at(right, Vector2.LEFT))
	flight.resetting.emit()
	_check("restart clears held input", not sticks.has_capture() and sticks.right == Vector2.ZERO)
	_touch(1, controls._buttons[3].get_global_rect().get_center())
	_check("Pause acts independently of the sticks", flight.paused and not controls.visible)
	controls.set_mode(1)
	flight.paused = false
	flight.paused_changed.emit(false)
	_check("Mode 1 moves idle to the right", right.one_ended_y and not left.one_ended_y
		and sticks.left == Vector2.ZERO and sticks.right == Vector2.DOWN)
	_touch(7, _at(left, Vector2(-0.25, 0.75)))
	_touch(2, _at(right, Vector2.DOWN))
	_drag(2, _at(right, Vector2(0.5, -0.5)))
	sample = sticks.read_raw()
	_check("Mode 1 swaps only vertical axes", is_equal_approx(sample.yaw, -0.25)
		and is_equal_approx(sample.pitch, 0.75) and is_equal_approx(sample.roll, 0.5) and is_equal_approx(sample.throttle, 0.75))
	controls.set_mode(2)
	_check("live mode changes are refused", not sticks.throttle_left and sticks.read_raw() == sample)
	_touch(3, controls._buttons[0].get_global_rect().get_center())
	_drag(2, _at(right, Vector2.DOWN))
	_drag(2, _at(right, Vector2(-0.5, -1.0)))
	_check("Mode 1 cut keeps roll live but blocks the old thumb", sticks.read_raw().throttle == 0.0
		and is_equal_approx(sticks.read_raw().roll, -0.5))
	_touch(2, Vector2.ZERO, false)
	_touch(2, _at(right, Vector2.DOWN))
	_drag(2, _at(right, Vector2.UP))
	_touch(2, Vector2.ZERO, false)
	_touch(7, Vector2.ZERO, false)
	_check("fresh throttle press after cut, both lifts", is_equal_approx(sticks.read_raw().throttle, 1.0)
		and sticks.left == Vector2.ZERO and sticks.right.x == 0.0)
	flight.radio.connected = true
	flight.paused = false
	flight.paused_changed.emit(false)
	_touch(5, _at(left, Vector2.DOWN))
	_check("hardware radio excludes touch", not controls.visible and not sticks.has_capture())
	_check("hardware radio releases the touch HUD layout", hud_areas.back() == Rect2())
	flight.free()
	print("Android touch: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)
