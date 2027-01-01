## X-PERC-9. One local snapshot at readiness. These are the runtime's view
## parameters. Only a capture can show what reached each eye.
extends RefCounted


static func report(interface: XRInterface, camera: Camera3D, backend: String) -> void:
	var xr := interface as OpenXRInterface
	if xr == null or not xr.is_initialized():
		return
	var target := xr.get_render_target_size()
	var offsets := xr.get_camera_offsets(&"head")
	var projections := xr.get_camera_projections(&"head", target.x / maxf(target.y, 1.0), camera.near, camera.far)
	var snapshot := {
		platform = OS.get_name(), build_commit = preload("res://app_state/build_info.gd").current().commit,
		template = OS.has_feature("template"), debug = OS.is_debug_build(), backend = backend,
		engine = Engine.get_version_info().string, renderer = RenderingServer.get_current_rendering_method(),
		driver = RenderingServer.get_current_rendering_driver_name(), gpu = RenderingServer.get_video_adapter_name(),
		system = xr.get_system_info(), session = xr.get_session_state(), space = xr.xr_play_area_mode,
		window_focused = camera.get_window().has_focus(), use_xr = camera.get_viewport().use_xr,
		world_scale = XRServer.world_scale, eye_size = [target.x, target.y],
		configuration = xr.get_active_view_configuration(), view_count = xr.get_view_count(),
		offsets = JSON.from_native(offsets), projections = JSON.from_native(projections),
	}
	# Only report the runtime's value when it exposes refresh rates. Window
	# refresh and the game's frame time cannot stand in for headset refresh.
	if not xr.get_available_display_refresh_rates().is_empty():
		var rate := xr.display_refresh_rate
		if is_finite(rate) and rate > 0.0:
			snapshot.refresh_hz = rate
	if offsets.size() == 2:
		snapshot.eye_separation_m = offsets[0].origin.distance_to(offsets[1].origin)
	print("VR_PILOT diagnostics ", JSON.stringify(snapshot))
