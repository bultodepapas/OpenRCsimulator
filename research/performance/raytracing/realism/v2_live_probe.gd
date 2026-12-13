## V2. Use the normal frame recorder and physics clock. Observe the effective
## renderer only after the last timed sample, with no readbacks during flight.
extends SceneTree


class LiveFlight extends "res://main.gd":
	# The two endpoints bracket the same frame ends as measured_simulation.
	# schedstat counts scheduled CPU time, including engine and simulation work.
	# Time off CPU also includes pacing and descheduling, not just renderer waits.
	var _first_cpu: Dictionary = {}
	var _started := false

	func _thread_sample() -> Dictionary:
		if OS.get_name() != "Linux" or not Thread.is_main_thread():
			return {}
		var stats := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
		if stats == null:
			return {}
		var fields := stats.get_line().split(" ", false)
		if fields.size() != 3 or not fields[0].is_valid_int() or int(fields[0]) <= 0:
			return {}
		return {"cpu_ns": int(fields[0]), "wall_us": Time.get_ticks_usec()}

	func _log_frame_time(delta: float) -> void:
		super._log_frame_time(delta)
		if not _started and _frametime_samples._actual_sample_start_usec >= 0:
			_started = true
			_first_cpu = _thread_sample()

	func _finish_frame_time(exit_code: int = OK) -> void:
		var last := _thread_sample()
		var report := {
			"main_thread": {"first": _first_cpu, "last": last},
			"arguments": OS.get_cmdline_user_args(),
			"seed": OS.get_environment("OPENRC_CLUB_PITS_SEED"),
			"msaa4": get_viewport().msaa_3d == Viewport.MSAA_4X,
			"scale_3d": get_viewport().scaling_3d_scale,
			"quad_azimuth_requested": OS.get_environment("OPENRC_RT_QUAD_AZIMUTH") == "1",
			"engine_sha256": FileAccess.get_sha256(OS.get_executable_path()),
			"backend": session.stage_backend_status(),
			"scripted": _scripted,
			"crashed": not session.crash.is_empty(),
			"rt": _ray_tracing_status(),
			"device": RenderingServer.get_video_adapter_name(),
		}
		print("V2 live ", JSON.stringify(report))
		super._finish_frame_time(exit_code)


func _initialize() -> void:
	var flight := LiveFlight.new()
	var args := flight._user_args()
	if not args.has("frametimes") or args.has("scripted") or args.has("capture") or args.has("inspect") \
			or args.get("aircraft") != "jensen-das-ugly-stik-60" or args.get("rt") not in ["off", "full"]:
		printerr("V2 requires live Stik flight with --frametimes and explicit --rt=off or full")
		flight.free()
		quit(2)
		return
	flight.ready.connect(func() -> void:
		if is_instance_valid(flight.session):
			flight.session.input_enabled = false
	, CONNECT_ONE_SHOT)
	root.add_child.call_deferred(flight)
