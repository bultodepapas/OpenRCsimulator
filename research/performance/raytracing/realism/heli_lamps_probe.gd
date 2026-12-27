## E.2. Use the helicopter's own capture and inspect the post-draw lamp list.
extends SceneTree

const Helicopter := preload("res://helicopter_main.gd")
var flight := Helicopter.new()
var result_path := ""
var lamps := false


func _initialize() -> void:
	var args := flight._user_args()
	var light := Helicopter.LightingConfig.from_args(args)
	result_path = str(args.get("out", ""))
	var image := result_path.get_base_dir().path_join("helicopter.png")
	if not light.ok or args.get("time-of-day") != "21:00" or args.get("rt") != "full" \
			or args.get("rt_lights") not in ["off", "on"] or args.get("heli-lights") != "all" \
			or not args.has("capture") or result_path.is_empty() or FileAccess.file_exists(result_path) or FileAccess.file_exists(image):
		flight.free()
		printerr("Expected a fresh HX-700 capture at 21:00 with explicit Full and lamp selection")
		quit(2)
		return
	flight.lighting_config = light.config
	lamps = args.rt_lights == "on"
	var launch := OS.get_cmdline_user_args()
	launch.append("--out=" + image)
	flight.set_user_args(launch)
	flight.startup_finished.connect(_record.bind(image), CONNECT_ONE_SHOT)
	root.add_child.call_deferred(flight)


func _record(image: String) -> void:
	var status := flight._ray_tracing.status()
	var lights: Dictionary = status.get("lights", {})
	var engine: Dictionary = status.get("engine_status", {})
	var report := {"step": "E.2", "aircraft": flight.aircraft_id, "lighting": flight.lighting_config,
		"rt_lights": lamps, "lights": lights, "state": status.state, "scene_confirmed": status.get("scene_confirmed", false),
		"scene_live": status.get("scene_live", false), "engine": {},
		"pose": var_to_bytes([flight._camera.global_transform, flight._camera.fov, flight._airplane.root.global_transform,
			flight._environment.tonemap_exposure]).hex_encode(), "image_sha256": FileAccess.get_sha256(image)}
	for key in ["enabled", "active", "engine_scene", "tlas_instances", "lights_matched", "debug_flags"]:
		report.engine[key] = engine.get(key)
	var ok: bool = report.image_sha256.length() == 64 and get_root().size == Vector2i(1920, 1080) \
		and status.get("seam") == "integrated" and status.state in ["ACTIVE", "SUSPENDED"] and not lights.is_empty() \
		and report.scene_live and engine.get("enabled", false) and engine.get("active", false) \
		and engine.get("engine_scene", false) and engine.get("tlas_instances", 0) > 0 \
		and engine.get("debug_flags", -1) == 1 and engine.get("lights_matched", -1) == lights.count
	if ok and lamps:
		# Sun ownership is suspended at 21:00. Verify the active TLAS and the
		# carried lights in the last view's native light buffer independently.
		var carried := {}
		for lamp: Dictionary in lights.list:
			if lamp.role in ["landing", "nav"] and lamp.get("in_light_buffer", false):
				carried[lamp.fixture_id] = lamp.role
		ok = carried.size() == 3 and lights.roles.landing.chosen == 1 \
			and lights.roles.nav.chosen == 2 and lights.unclassified == 0
	elif ok:
		ok = lights.count == 0
	report.ok = ok
	var file := FileAccess.open(result_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "  ") + "\n")
		file.close()
	if not ok or not file:
		printerr("HX-700 lamp selection failed")
		quit(1)
	else:
		print("HX-700 lamp selection confirmed")
