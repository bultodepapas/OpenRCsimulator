## Real-renderer three-tier field comparison. Keep the layout, cameras and the rest of the field fixed.
## --benchmark also builds Off and samples the runway, both shelters and the waiting bay.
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
	var tiers := ["lightweight", "standard", "detailed"]
	if _args.has("benchmark"):
		tiers.push_front("off")
		_args.views = "pilot_north,pilot_south,postcard_club,postcard_pits,club_waiting_close,club_heli_mechanism"
	else:
		_args.views = "club_waiting_close,club_waiting_tail,club_heli_bench,club_heli_mechanism,hangar_bench,club_trolley"
	_args.samples = 0 if _args.has("counts-only") else 50
	OS.set_environment("OPENRC_CLUB_PITS_SEED", "72")
	OS.set_environment("OPENRC_SCENERY_QUALITY", "balanced")
	var preceding := -1
	for tier: String in tiers:
		# Compare Off to Low with the same common furniture and crew.
		var detail := "lightweight" if tier == "off" else tier
		OS.set_environment("OPENRC_PARKED_AIRCRAFT", "off" if tier == "off" else "on")
		OS.set_environment("OPENRC_PARKED_DETAIL", detail)
		_args.out = output.path_join(tier)
		if await capture_field() != 0:
			quit(1)
			return
		var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_args.out.path_join("views.json")))
		var triangles := int(report.stats.get("fleet_triangles", -1))
		if triangles <= preceding or (triangles == 0) != (tier == "off") \
				or report.stats.get("pit_detail") != detail or report.views.size() != 6:
			printerr("Unexpected Club inventory or tier: ", tier, " ", triangles)
			quit(1)
			return
		preceding = triangles
	print("CLUB PIT TIERS PASSED ", output)
	quit(0)
