## DR-42: views of the club's drone race ground by day and at night, with the draw counts of each view.
## Rendered runs only; one command, one fresh directory.
##
##   godot --path app --rendering-method gl_compatibility --script res://tests/capture_race_venue.gd -- \
##       --out=/abs/new-dir --rc_track=on --race_venue=on [--times=day,blue_hour,night] [--views=pilot,aerial] [--samples=120]
##
## With --race_venue=off the same views give the field without it, which is the baseline for the counts.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const FieldBuilder := preload("res://render/field.gd")
const Conditions := preload("res://render/world/conditions.gd")
const World := preload("res://render/world/world.gd")
const Frames := preload("res://render/frames.gd")
const ParkedAircraft := preload("res://scenery/parked_aircraft.gd")
const RcTrackOption := preload("res://scenery/rc_track_option.gd")

const TIMES := {day = "", golden_hour = "golden_hour", blue_hour = "blue_hour", night = "night", night_dark = "night_dark"}
## [eye NED, target NED, vertical field of view]
const VIEWS := {
	pilot = [[0.0, 0.0, -1.7], [42.0, 52.0, -2.0], 45.0],
	pilot_wide = [[0.0, 0.0, -1.7], [44.0, 22.0, -1.0], 62.0],
	aerial = [[4.0, 40.0, -34.0], [50.0, 58.0, 0.0], 60.0],
	start = [[32.0, 26.5, -1.5], [32.0, 48.0, -2.6], 70.0],
	fpv_straight = [[31.6, 43.5, -1.8], [32.6, 74.0, -2.0], 95.0],
	fpv_tower = [[46.0, 82.5, -2.6], [60.0, 82.0, -4.4], 95.0],
	fpv_infield = [[55.4, 41.0, -1.7], [54.0, 68.0, -2.6], 95.0],
	pits = [[69.0, 45.5, -1.7], [79.5, 49.5, -1.4], 62.0],
	pylon = [[52.5, 56.5, -1.3], [49.4, 62.5, -1.2], 60.0],
	# Gate light on its neighbours: the arch and cones, a pylon with cones, and an aircraft beside a magenta and a blue gate.
	arch = [[29.2, 36.0, -1.5], [32.4, 42.6, -1.9], 70.0],
	hurdle = [[35.5, 58.0, -1.4], [32.0, 63.5, -0.6], 62.0],
	aircraft_magenta = [[55.6, 44.4, -2.2], [55.0, 48.4, -2.0], 42.0],
	aircraft_blue = [[42.9, 55.2, -1.9], [43.5, 59.4, -1.6], 42.0],
	mast = [[66.0, 45.0, -2.0], [73.5, 37.5, -4.2], 65.0],
}

var _args := {}


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		_args[pair[0]] = pair[1] if pair.size() > 1 else "on"
	_run.call_deferred()


func _run() -> void:
	var out := str(_args.get("out", ""))
	var times := str(_args.get("times", "day,night")).split(",")
	var views := str(_args.get("views", ",".join(VIEWS.keys()))).split(",")
	if DisplayServer.get_name() == "headless" or not out.is_absolute_path() or DirAccess.dir_exists_absolute(out) \
			or not TIMES.has_all(times) or not VIEWS.has_all(views) or DirAccess.make_dir_recursive_absolute(out) != OK:
		printerr("Needs a display, known --times and --views, and a fresh absolute --out directory.")
		quit(2)
		return
	root.size = Vector2i(1920, 1080)
	root.msaa_3d = Viewport.MSAA_4X
	var field: Dictionary = FieldLoader.load_from().field
	var track := RcTrackOption.resolve(field, false)
	var report := {}
	for time: String in times:
		Conditions.session_preset = TIMES[time]
		var world := Node3D.new()
		root.add_child(world)
		var built: Dictionary = World.build(world, field, func() -> void:
			world.add_child(FieldBuilder.build(field, {}, [], track)))
		var camera := Camera3D.new()
		camera.near = 0.1
		camera.far = 21000.0
		world.add_child(camera)
		camera.current = true
		var aircraft := MeshInstance3D.new()
		aircraft.mesh = ParkedAircraft.mesh("jensen-das-ugly-stik-60")
		world.add_child(aircraft)
		report[time] = {}
		for view: String in views:
			var spec: Array = VIEWS[view]
			var at := Frames.ned_to_render(spec[1])
			camera.fov = spec[2]
			aircraft.visible = view.begins_with("aircraft")
			aircraft.position = at + Vector3.DOWN * 0.2
			aircraft.rotation.y = 0.5
			camera.look_at_from_position(Frames.ned_to_render(spec[0]), at, Vector3.UP)
			World.update(built.environment, 5.3, Vector3(2.2, 0.0, 1.0), at, camera)
			if not Atmosphere.state.is_empty():
				World._adapt_clock = -1.0
				World.adapt(built.environment, at, 0.0, camera)
			for frame in 3:
				await RenderingServer.frame_post_draw
			var lamp := world.find_child("GateSpill", true, false) as SpotLight3D
			if lamp != null and lamp.visible:
				print("gate lamp %s: %s energy %.5f range %.2f on-screen %.2f" % [view, lamp.light_color, lamp.light_energy, lamp.spot_range,
					lamp.light_energy * World.Exposure.last / maxf(lamp.position.distance_squared_to(at), 0.01)])
			var row := {draw_calls = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				primitives = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}
			var samples := clampi(int(_args.get("samples", 0)), 0, 600)
			if samples > 0:
				var spans: Array[float] = []
				var last := Time.get_ticks_usec()
				for sample in samples:
					await RenderingServer.frame_post_draw
					spans.append((Time.get_ticks_usec() - last) / 1000.0)
					last = Time.get_ticks_usec()
				spans.sort()
				row.frame_median_ms = spans[samples / 2]
			var picture := World.ViewportColor.display_image(root.get_texture().get_image(), root.use_hdr_2d)
			picture.save_jpg(out.path_join("%s-%s.jpg" % [time, view]), 0.92)
			report[time][view] = row
		world.free()
	Conditions.session_preset = ""
	var file := FileAccess.open(out.path_join("report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({renderer = RenderingServer.get_current_rendering_method(),
		device = RenderingServer.get_video_adapter_name(), size = [root.size.x, root.size.y], times = report}, "  ", true))
	file.close()
	print("RACE VENUE VIEWS DONE ", out)
	quit(0)
