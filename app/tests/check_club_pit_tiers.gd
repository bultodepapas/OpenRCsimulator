## Real-renderer three-tier field comparison. Keep the layout, cameras and the rest of the field fixed.
extends "res://scenery/capture_views.gd"

func _run() -> void:
	var attempt := OS.get_environment("OPENRC_TESTQUEUE_ATTEMPT_DIR")
	var output := str(_args.get("out", "user://club-pit-tiers" if attempt.is_empty() else attempt.path_join("checks/club-pits")))
	if DisplayServer.get_name() == "headless":
		printerr("Club pit captures require a renderer")
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_args.views = "club_waiting_close,club_waiting_tail,club_heli_bench,club_heli_mechanism,hangar_bench,club_trolley"
	_args.samples = 50
	OS.set_environment("OPENRC_CLUB_PITS_SEED", "72")
	OS.set_environment("OPENRC_SCENERY_QUALITY", "balanced")
	OS.set_environment("OPENRC_PARKED_AIRCRAFT", "on")
	var preceding := 0
	for tier: String in ["lightweight", "standard", "detailed"]:
		OS.set_environment("OPENRC_PARKED_DETAIL", tier)
		_args.out = output.path_join(tier)
		if await capture_field() != 0:
			quit(1)
			return
		var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_args.out.path_join("views.json")))
		var triangles := int(report.stats.get("fleet_triangles", 0))
		if triangles <= preceding or report.stats.get("pit_detail") != tier or report.views.size() != 6:
			printerr("Unexpected Club inventory or tier: ", tier, " ", triangles)
			quit(1)
			return
		preceding = triangles
	print("CLUB PIT TIERS PASSED ", output)
	quit(0)
