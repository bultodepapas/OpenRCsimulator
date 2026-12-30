## X-PERC-9.2. Input for a private Windows OpenXR Simulator instance only.
## Send physical poses to its command file. The runtime updates the actual camera.
extends Node

const RADIANS_PER_PIXEL := PI / 900.0
const COMMAND := "head_pose_command.json"
var _pilot: Node
var _directory: String
var _dragging := false
var _angles := Vector2.ZERO
var _lean := 0.0
var _sent_angles := Vector2.ZERO
var _sent_lean := 0.0
var _next_write := 0
var _deadline := 0


static func attach_to(pilot: Node, system: Dictionary) -> Node:
	var profile := OS.get_environment("APPDATA").replace("\\", "/")
	if OS.has_feature(preload("res://app_state/build_info.gd").VR_VARIANT):
		profile = OS.get_user_data_dir().replace("\\", "/")
	var folder := OS.get_environment("SIMXR_DATA_DIR").replace("\\", "/")
	if system.get("XRRuntimeName") != "OpenXR Simulator Runtime" \
			or OS.get_environment("SIMXR_AUTOMATION_ONLY") != "1" \
			or not profile.is_absolute_path() or folder != profile.path_join("simulator") \
			or not DirAccess.dir_exists_absolute(folder):
		push_warning("VR demo look needs the private OpenXR Simulator profile.")
		return null
	var look := preload("res://app_state/vr_demo_look.gd").new()
	look._pilot = pilot
	look._directory = folder
	pilot.add_child(look)
	print("VR_PILOT demo_look=enabled")
	return look


func _ready() -> void:
	set_process(false)


func cancel() -> void:
	_dragging = false
	# Drop the accumulated input too. A later wheel event must not send a
	# turn that was still queued when the pilot lost focus.
	_angles = _sent_angles
	_lean = _sent_lean
	set_process(false)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_dragging = event.pressed and _pilot.can_operate()
		if _dragging or not event.pressed:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if not _dragging or not (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
			_dragging = false
			return
		if not _pilot.menu_focused():
			cancel()
			return
		_angles -= event.relative * RADIANS_PER_PIXEL
		_angles.x = wrapf(_angles.x, -PI, PI)
		_angles.y = clampf(_angles.y, deg_to_rad(-85.0), deg_to_rad(85.0))
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if not _pilot.can_operate():
			return
		_lean = clampf(_lean + (0.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.1), -0.3, 0.3)
	elif event is InputEventKey and event.keycode == KEY_HOME and event.pressed and not event.echo \
			and not event.get_modifiers_mask() and _pilot.can_operate():
		_angles = Vector2.ZERO
		_lean = 0.0
	else:
		return
	get_viewport().set_input_as_handled()
	# Coalesce input while the simulator consumes its previous command.
	if not is_processing():
		_deadline = Time.get_ticks_msec() + 2000
		set_process(true)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now < _next_write:
		return
	_next_write = now + 33
	if not _pilot.can_operate():
		cancel()
		return
	var target := _directory.path_join(COMMAND)
	if FileAccess.file_exists(target):
		if now >= _deadline:
			push_warning("VR simulator did not consume its head pose.")
			cancel()
		return
	set_process(false)
	var temporary := target + ".%d.tmp" % OS.get_process_id()
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		push_warning("Cannot write the VR simulator pose.")
		cancel()
		return
	file.store_string(JSON.stringify({x = _lean, y = 1.7, z = 0.0, yaw = _angles.x, pitch = _angles.y, roll = 0.0}))
	var ok := file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(temporary, target) != OK:
		DirAccess.remove_absolute(temporary)
		push_warning("Cannot deliver the VR simulator pose.")
		cancel()
		return
	_sent_angles = _angles
	_sent_lean = _lean
