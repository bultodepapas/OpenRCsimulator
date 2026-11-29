## CAM-FPV-02b: enter and fly the admitted nose view through the stock aircraft routes.
extends SceneTree

const CameraSettings := preload("res://render/camera/camera_settings.gd")

const Flight := preload("res://main.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")

var _failures := 0
var _flights := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, id: String, description: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", id, ": ", description)


func _run() -> void:
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		_fly(str(entry.id), Catalog.is_player_selectable(str(entry.id)))
		await process_frame
	_fly("skywalker-x8", false)
	await process_frame
	print("Stock FPV airplane routes: %d flights, %d failed" % [_flights, _failures])
	quit(1 if _failures else 0)


func _fly(id: String, home: bool) -> void:
	_flights += 1
	var flight := Flight.new()
	var args := PackedStringArray(["--physics-backend=gdscript_reference", "--soundscape=off", "--smoke=off", "--crash-effects=off"])
	if home:
		flight.interactive_start = true
		flight.aircraft_id = id
		flight.start_choice = "airborne"
		flight.camera_preferences = {"camera_view": "fpv"}
	else:
		args.append_array(PackedStringArray(["--aircraft=" + id, "--start=airborne", "--view=fpv"]))
	flight.set_user_args(args)
	root.add_child(flight)
	var ready := flight.startup_complete and flight.startup_error.is_empty() and is_instance_valid(flight.session)
	_check(ready, id, "stock aircraft starts: " + flight.startup_error)
	if not ready:
		flight.free()
		return
	var sim: Node = flight.session.sim
	var body: Node3D = flight._airplane.root
	var camera: Camera3D = flight._camera
	var local_lens := body.global_transform.affine_inverse() * camera.global_transform
	_check(flight.aircraft_id == Catalog.canonical_id(id) and flight._airplane.aircraft_id == flight.aircraft_id,
		id, "flight and visible model agree on identity")
	_check(sim.tick == 0 and flight._rig.view == "fpv" and flight._rig.can_drag_fpv()
		and local_lens.origin.z < 0.0 and local_lens.basis.is_equal_approx(Basis.IDENTITY), id, "first frame looks forward at the nose")
	flight.session.input_enabled = false
	sim.set_paused(false)
	sim.step()
	flight._render_pose(flight._pose_of(sim.state), flight.session.surfaces(), 0.0)
	_check(sim.tick == 1 and camera.global_transform.is_equal_approx(body.global_transform * local_lens),
		id, "accepted airborne tick carries the same structural lens")
	var checkpoint: Dictionary = sim.checkpoint()
	var context := flight.fpv_mount_context()
	var has_tail := id in ["gp-extra-300s-60", "p51d-mustang-120", "f4u-corsair-250", "sebart-avanti-s-a200-p100rx", "turbo-lumber-evolution"]
	_check(context.mounts.has("tail") == has_tail, id, "only airplanes with an admitted fixed fin offer the tail")
	_check(context.mounts.has("cockpit") == has_tail, id, "only prepared interiors offer the cockpit")
	if has_tail:
		var options := {"camera_view": "fpv"}
		CameraSettings.set_mount_option(options, id, context.revision, "cockpit", "camera_onboard_hfov", 65)
		CameraSettings.set_mount_option(options, id, context.revision, "cockpit", "camera_cockpit_glass", "realistic")
		CameraSettings.set_mount_option(options, id, context.revision, "cockpit", "camera_glass_strength", 75)
		CameraSettings.set_mount_option(options, id, context.revision, "cockpit", "camera_gimbal_axis_mode", "rate")
		flight.apply_camera_preferences(options)
		_check(flight.select_fpv_mount("cockpit"), id, "choose the admitted eye station")
		flight._render_pose(flight._pose_of(sim.state), flight.session.surfaces(), 0.0)
		var cockpit: Transform3D = body.global_transform.affine_inverse() * camera.global_transform
		_check(flight._cockpit_active and (cockpit.origin - local_lens.origin).length() > 0.15
			and flight._rig.can_drag_fpv(), id, "inside view has a distinct steerable eye point")
		_check(flight._rig._fpv_hfov_deg == 65 and flight._rig.fpv_gimbal_status().axis_mode == "rate"
			and flight._cockpit_glass == "realistic" and flight._glass_strength == 75, id, "cockpit restores its lens, glass and servo mode")
		options.camera_fpv_mounts = {id: {"mount": "tail", "revision": context.revision}}
		flight.apply_camera_preferences(options)
		_check(flight._rig._fpv_hfov_deg == 90 and not flight._cockpit_active and flight._rig.fpv_gimbal_status().axis_mode == "angle",
			id, "tail restores inherited optics and the rigid installation")
		flight._render_pose(flight._pose_of(sim.state), flight.session.surfaces(), 0.0)
		var tail := body.global_transform.affine_inverse() * camera.global_transform
		_check(flight.fpv_mount_context().selected == "tail" and tail.origin.z > 0.0 and tail.origin.y > local_lens.origin.y,
			id, "changing the saved position moves the actual eye to the fin")
		var pose_before_refusal := camera.global_transform
		if id == "gp-extra-300s-60":
			var windshield := body.find_child("canopy", true, false)
			windshield.name = "MissingCockpitGlass"
			_check(not flight.select_fpv_mount("cockpit") and flight.fpv_mount_context().selected == "tail"
				and not flight._cockpit_active, id, "refusing incomplete cockpit preserves the active tail")
			windshield.name = "canopy"
		_check(not flight.select_fpv_mount("missing") and flight.fpv_mount_context().selected == "tail"
			and camera.global_transform == pose_before_refusal, id, "invalid selection preserves the active tail")
		flight.apply_camera_preferences({"camera_view": "fpv", "camera_fpv_mounts": {id: {"mount": "tail", "revision": "0".repeat(64)}}})
		flight._render_pose(flight._pose_of(sim.state), flight.session.surfaces(), 0.0)
		_check(flight.fpv_mount_context().selected == "front" and camera.global_transform.is_equal_approx(body.global_transform * local_lens),
			id, "stale model binding restores the admitted nose")
	else:
		_check(not flight.select_fpv_mount("tail") and flight.fpv_mount_context().selected == "front", id, "refused tail preserves the nose")
	for key: Key in [KEY_1, KEY_3]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = true
		flight._unhandled_input(event)
		_check(flight._rig.view == ("pilot" if key == KEY_1 else "fpv"), id, "camera shortcut " + str(key))
	_check(not checkpoint.is_empty() and sim.checkpoint() == checkpoint, id, "switching camera preserves the physical checkpoint")
	flight.free()
