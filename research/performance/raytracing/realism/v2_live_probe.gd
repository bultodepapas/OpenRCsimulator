## V2. Use the normal frame recorder and physics clock. Observe the effective
## renderer only after the last timed sample, with no readbacks during flight.
extends SceneTree


class LiveFlight extends "res://main.gd":
	func _finish_frame_time(exit_code: int = OK) -> void:
		var report := {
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
