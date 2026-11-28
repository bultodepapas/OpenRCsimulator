## CAM-FPV-02d: direct stock HX-700 camera, input and structural clearance.
extends SceneTree

const ControllerProfile := preload("res://input/controller_profile.gd")

const Flight := preload("res://helicopter_main.gd")

var failed := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var heli := Flight.new()
	heli.set_user_args(PackedStringArray(["--view=fpv", "--soundscape=off", "--physics-backend=gdscript_reference"]))
	root.add_child(heli)
	_check("direct stock flight starts with the nose installed", heli.startup_error.is_empty()
		and heli._rig != null and heli._rig.view == "fpv")
	if heli.startup_error.is_empty() and heli._rig != null:
		var airframe: Node3D = heli._airplane.root
		var canopy := airframe.find_child("Carenado", true, false) as MeshInstance3D
		var camera: Camera3D = heli._camera
		_check("the active stock canopy is available", canopy != null)
		if canopy != null:
			# GLB +X is the nose, +Y is up. Compare with the real mesh data and pivot.
			var eye := canopy.to_local(camera.global_position)
			var clear_m := eye.x - canopy.get_aabb().end.x
			_check("first frame places lens 15 mm ahead of the fixed canopy", absf(clear_m - 0.015) < 0.002
				and absf(eye.y - 0.155) < 0.002 and absf(eye.z) < 0.002)
			_check("the lens follows the drawn heading", (-camera.global_basis.z).dot(-airframe.global_basis.z) > 0.9999)
		var state: PackedFloat64Array = heli.session.sim.state.duplicate()
		_check("direct flight keeps the shared OSD unallocated", heli._fpv_osd == null)
		heli.apply_camera_preferences({"camera_osd_profile": "openrc", "camera_osd_screen": 4,
			"camera_osd_layouts": {version = 2, pages = {"openrc/4": {items = {
				heading_deg = {visible = true, y = 2}, pack_current_a = {visible = true, y = 3}}}}}})
		heli._present(0.0, 1.0)
		var readings: Dictionary = heli._read_fpv_osd()
		_check("onboard OSD reads the accepted local datum and terrain height", heli._fpv_osd.visible
			and is_equal_approx(readings.local_alt_m, -state[2])
			and is_equal_approx(readings.agl_m, -state[2] - heli.session.environment.ground(state[0], state[1])[0]))
		_check("no pack voltage or throttle is fabricated from rotor collective",
			not readings.has("pack_voltage_v") and not readings.has("throttle_ratio")
			and not readings.has("pack_current_a") and readings.has("heading_deg"))
		var event := InputEventKey.new()
		event.pressed = true
		event.physical_keycode = KEY_1
		heli._unhandled_input(event)
		_check("pilot view remains selectable", heli._rig.view == "pilot")
		heli._present(0.0, 1.0)
		_check("pilot camera hides the onboard readout", not heli._fpv_osd.visible)
		event.physical_keycode = KEY_3
		heli._unhandled_input(event)
		_check("3 restores stock FPV without advancing the helicopter", heli._rig.view == "fpv" and heli.session.sim.state == state)
		heli.session.sim.set_paused(false)
		var drag := InputEventMouseMotion.new()
		drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
		drag.relative = Vector2(30, -20)
		heli._unhandled_input(drag)
		heli._process(0.0)
		for i in 12:
			heli.session.sim.step()
		var aim: Vector2 = heli._rig.fpv_gimbal_status().achieved_deg
		_check("accepted helicopter ticks move both gimbal axes", aim.x > 0.0 and aim.y > 0.0)
		var radio: RefCounted = heli.session.radio
		radio.connect_device(7, {name = "FPV test", kind = "radio", guid = "fpv-fixture"}, ControllerProfile.defaults("radio", "radio_custom"))
		radio.on_motion(7, 0, 0.0)
		radio.on_motion(7, 8, 0.5)
		var context: Dictionary = heli.fpv_mount_context()
		_check("helicopter exposes only the observed spare axis", context.steerable and context.axes == [8]
			and context.aircraft.is_empty() and context.mounts.is_empty() and context.device == radio.device_key)
		var prefs: Dictionary = heli.camera_preferences.duplicate(true)
		prefs.camera_gimbal_devices = {}
		prefs.camera_gimbal_devices[radio.device_key] = {yaw = 8, pitch = -1}
		heli.apply_camera_preferences(prefs)
		heli._process(0.0)
		_check("parking the helicopter camera knob keeps mouse ownership", heli._rig.fpv_gimbal_status().requested_source == "mouse")
		var pitch: float = heli._rig.fpv_gimbal_status().achieved_deg.y
		radio.on_motion(7, 8, -0.9)
		heli._process(0.0)
		for tick in 45:
			heli.session.sim.step()
		var moved: Dictionary = heli._rig.fpv_gimbal_status()
		_check("accepted helicopter ticks drive only the selected joint", moved.source == radio.device_key
			and moved.achieved_deg.x < -1.0 and is_equal_approx(moved.achieved_deg.y, pitch))
		radio.disconnect_device()
		heli._process(0.0)
		_check("disconnect holds the helicopter gimbal", heli._rig.fpv_gimbal_status().requested_source.is_empty())
		aim = moved.achieved_deg
		heli.session.sim.set_paused(true)
		heli._unhandled_input(drag)
		_check("a stopped helicopter holds its achieved target", heli._rig.fpv_gimbal_status().achieved_deg == aim)
		heli.creator_visual = {"name": "test replacement"}
		heli._bind_stock_fpv_mount()
		_check("an imported visual cannot inherit the HX-700 lens", not heli._rig.set_view("fpv") and heli._rig.view == "pilot" and not heli.fpv_mount_context().steerable)
	heli.free()
	print("helicopter FPV: %d checks, %d failures" % [checks, failed])
	quit(1 if failed else 0)


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failed += 1
		printerr("FAIL ", label)
