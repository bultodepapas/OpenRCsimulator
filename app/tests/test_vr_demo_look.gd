## X-PERC-9.2. Exercise actual input dispatch without installing a runtime.
extends SceneTree

const Demo := preload("res://app_state/vr_demo_look.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const RUNTIME := {"XRRuntimeName": "OpenXR Simulator Runtime"}
var checks := 0
var failures := 0

class Pilot extends Node:
	var focused := true

	func menu_focused() -> bool:
		return focused

	func can_operate() -> bool:
		return focused


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		printerr("FAIL ", label)
		failures += 1


func button(index: MouseButton, pressed := true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	root.push_input(event)


func move(offset: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = offset
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(event)


func receive(path: String) -> Dictionary:
	var deadline := Time.get_ticks_msec() + 1000
	while not FileAccess.file_exists(path) and Time.get_ticks_msec() < deadline:
		await process_frame
	if not FileAccess.file_exists(path):
		return {}
	var pose: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	DirAccess.remove_absolute(path)
	return pose


func _run() -> void:
	var directory := DirAccess.create_temp("openrc-vr-motion")
	var profile := directory.get_current_dir()
	var sim := profile.path_join("simulator")
	var path := sim.path_join(Demo.COMMAND)
	DirAccess.make_dir_absolute(sim)
	var pilot := Pilot.new()
	root.add_child(pilot)
	var ui := UiDriver.new(self)
	OS.set_environment("APPDATA", profile)
	OS.set_environment("SIMXR_DATA_DIR", sim)
	OS.set_environment("SIMXR_AUTOMATION_ONLY", "1")
	check("never send a pose to a headset", Demo.attach_to(pilot, {"XRRuntimeName": "Headset"}) == null)
	OS.set_environment("SIMXR_DATA_DIR", profile)
	check("refuse paths outside the private simulator", Demo.attach_to(pilot, RUNTIME) == null)
	OS.set_environment("SIMXR_DATA_DIR", sim)
	OS.unset_environment("SIMXR_AUTOMATION_ONLY")
	check("refuse conflicting runtime input", Demo.attach_to(pilot, RUNTIME) == null)
	OS.set_environment("SIMXR_AUTOMATION_ONLY", "1")
	var look := Demo.attach_to(pilot, RUNTIME)
	check("no polling on idle", look != null and not look.is_processing())
	move(Vector2(27, 0))
	await ui.tap(KEY_W)
	check("flight keys and unowned drags do not move the head", not FileAccess.file_exists(path))
	button(MOUSE_BUTTON_RIGHT)
	move(Vector2(225, -90))
	move(Vector2(225, -90))
	button(MOUSE_BUTTON_RIGHT, false)
	var pose := await receive(path)
	check("turn right and look up", is_equal_approx(float(pose.yaw), -PI / 2.0)
		and is_equal_approx(float(pose.pitch), deg_to_rad(36.0)) and is_zero_approx(float(pose.x)))
	for i in 5:
		button(MOUSE_BUTTON_WHEEL_UP)
	pose = await receive(path)
	check("lean is bounded and preserves rotation", is_equal_approx(float(pose.x), 0.3)
		and is_equal_approx(float(pose.yaw), -PI / 2.0))
	# A slow consumer must see a complete command, followed by the newest one.
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("busy")
	file.close()
	button(MOUSE_BUTTON_WHEEL_DOWN)
	button(MOUSE_BUTTON_WHEEL_DOWN)
	await create_timer(0.06).timeout
	check("busy command is untouched", FileAccess.get_file_as_string(path) == "busy")
	DirAccess.remove_absolute(path)
	pose = await receive(path)
	check("latest queued pose is delivered", is_equal_approx(float(pose.x), 0.1))
	button(MOUSE_BUTTON_RIGHT)
	move(Vector2(10, 10))
	pilot.focused = false
	look.cancel()
	await ui.tap(KEY_HOME)
	pilot.focused = true
	move(Vector2(45, 0))
	await ui.settle()
	check("focus loss cancels the drag and any pending pose", not FileAccess.file_exists(path) and not look.is_processing())
	button(MOUSE_BUTTON_WHEEL_DOWN)
	pose = await receive(path)
	check("a later lean cannot resurrect a cancelled turn", is_equal_approx(float(pose.yaw), -PI / 2.0)
		and is_equal_approx(float(pose.pitch), deg_to_rad(36.0)) and is_zero_approx(float(pose.x)))
	await ui.tap(KEY_HOME)
	pose = await receive(path)
	check("Home restores neutral pose", pose == {x = 0.0, y = 1.7, z = 0.0, yaw = 0.0, pitch = 0.0, roll = 0.0})
	check("no idle work or leftover temporary files", not look.is_processing() and DirAccess.get_files_at(sim).is_empty())
	pilot.free()
	print("VR demo look: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
