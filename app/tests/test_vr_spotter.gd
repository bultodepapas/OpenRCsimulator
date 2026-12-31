## X-PERC-9.4c. Repeat the desktop / VR flight card with the optional screen on.
extends "res://tests/test_vr_flight.gd"

const Magnifier := preload("res://render/camera/magnifier.gd")
var _station_screen: Transform3D
var _initial_sun_layers: int


func _start_vr(flight: Main) -> void:
	super._start_vr(flight)
	_initial_sun_layers = flight._sun.layers
	flight.set_vr_spotter(true)
	var spotter := flight._vr_spotter
	_station_screen = spotter.screen.global_transform
	_check("one fixed display independent of XR and audio", not spotter._viewport.use_xr
		and not spotter._viewport.audio_listener_enable_3d
		and (spotter.screen.layers & spotter.camera.cull_mask) == 0
		and spotter.screen.material_override.albedo_texture == spotter._viewport.get_texture()
		and flight.vr_view.to_local(_station_screen.origin).is_equal_approx(spotter.OFFSET))
	_guard_checks(flight)


func _pause_restart(flight: Main, start: Vector3) -> void:
	var spotter := flight._vr_spotter
	var actor: Node = flight._airplane.root
	var before: PackedByteArray = var_to_bytes(flight.session.sim.checkpoint())
	var ray: Vector3 = flight._last_render_pose.pos - flight._camera.global_position
	_check("only the inset camera aims at the flying aircraft", spotter.shown
		and root.get_camera_3d() == flight._camera and spotter.screen.global_transform == _station_screen
		and -spotter.camera.global_basis.z.dot(ray.normalized()) > 0.9999
		and Magnifier.camera_for_actor(actor) == spotter.camera
		and (flight._sun.layers & Magnifier.LAYER) != 0)
	flight.set_vr_spotter(false)
	_check("dismissal releases the feed and restores lighting without simulation writes",
		not is_instance_valid(spotter) and Magnifier.camera_for_actor(actor) == null
		and flight._sun.layers == _initial_sun_layers and before == var_to_bytes(flight.session.sim.checkpoint()))
	super._pause_restart(flight, start)


func _guard_checks(flight: Main) -> void:
	var spotter := flight._vr_spotter
	var camera := flight._camera
	var head := camera.global_transform
	var actor := Node3D.new()
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.04
	visual.mesh = mesh
	actor.add_child(visual)
	root.add_child(actor)
	var middle := _station_screen.origin
	var right := _station_screen.basis.x
	var normal := _station_screen.basis.z
	var eye := middle + normal * 1.8
	# The two simulated eye origins now lie along the screen's local X axis.
	camera.global_transform = Transform3D(_station_screen.basis, eye)
	var before := var_to_bytes(flight.session.sim.checkpoint())
	var show_at := func(projected_x: float) -> bool:
		actor.global_position = eye + (middle + right * projected_x - eye) * 5.0
		spotter.update(camera, actor.global_position, 0.04, actor, true)
		return spotter.shown
	for side in [-1.0, 1.0]:
		_check("clear approach", show_at.call(0.40 * side))
		# At 0.25 m the midpoint ray clears the edge. Only one eye is at risk.
		_check("either eye suppresses both views", not show_at.call(0.25 * side)
			and not spotter.screen.visible and spotter._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED
			and Magnifier.camera_for_actor(actor) == null and flight._sun.layers == _initial_sun_layers)
		var flicker := false
		for i in 24:
			if show_at.call(side * (0.25 if i % 2 == 0 else 0.29)):
				flicker = true
		_check("edge jitter does not restart the feed", not flicker)
		_check("both views clear before the screen returns", show_at.call(0.32 * side)
			and show_at.call(0.28 * side) and spotter.screen.visible)
	_check("central crossing hides the inset", not show_at.call(0.0))
	actor.global_position = middle + normal * 0.5
	spotter.update(camera, actor.global_position, 0.04, actor, true)
	_check("aircraft in front of the screen remains visible", spotter.shown)
	# A geometry change must not inherit the tiny test object's radius.
	var larger := Node3D.new()
	var wing := MeshInstance3D.new()
	wing.mesh = BoxMesh.new()
	larger.add_child(wing)
	root.add_child(larger)
	larger.global_position = eye + (middle + right * 0.38 - eye) * 5.0
	spotter.update(camera, larger.global_position, 1.0, larger, true)
	_check("mesh extremities can overlap while the center is clear", not spotter.shown)
	camera.global_transform = head
	spotter.update(camera, larger.global_position, 1.0, larger, false)
	actor.free()
	larger.free()
	_check("visibility tests preserve the station and checkpoint", _station_screen == spotter.screen.global_transform
		and var_to_bytes(flight.session.sim.checkpoint()) == before)
