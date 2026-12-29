## SCENERY-PLAN SC-03: renders the named views of postcards.gd with the production field, sky, haze and sun, and writes
## <out>/<view>.png plus <out>/views.json (draw calls, primitives, objects, build stats). Needs a real renderer:
##   xvfb-run -a -s '-screen 0 1920x1080x24' godot --path app --rendering-driver opengl3 --resolution 1280x720 \
##     --script res://scenery/capture_views.gd -- --out=/tmp/scn [--scenery=on] [--rc_track=on] [--ground_detail=simple|full|ultra] [--views=a,b] [--t=1.5]
## With --scenery=off the same views give the empty-field baseline the budget check subtracts.
extends SceneTree

const Atmosphere = preload("res://render/atmosphere.gd")
const FieldLoader = preload("res://data/field_loader.gd")
const FieldBuilder = preload("res://render/field.gd")
const DisplayPreferences = preload("res://app_state/display_preferences.gd")
const FieldDetail = preload("res://render/field_detail_preferences.gd")
const RcTrackOption = preload("res://scenery/rc_track_option.gd")
const World = preload("res://render/world/world.gd")
const ShaderClock = preload("res://render/shader_clock.gd")
const Frames = preload("res://render/frames.gd")
const Postcards = preload("res://scenery/postcards.gd")
const Scenery = preload("res://scenery/scenery.gd")
const ShadowSettings = preload("res://render/shadow_settings.gd")

const DETAIL_VIEWS := {
	"club_waiting": {eye = [0.0, 0.0, -1.7], at = [0.0, -6.0, -0.40], fov = 51.0},
	"club_waiting_close": {eye = [2.1, -6.6, -1.1], at = [0.0, -6.0, -0.28], fov = 41.0},
	"club_waiting_tail": {eye = [-1.53, -7.32, -0.78], at = [0.0, -6.0, -0.26], fov = 44.0},
	"club_heli_mechanism": {eye = [-21.26, 42.52, -1.47], at = [-19.9, 42.21, -1.14], fov = 48.0},
	"club_trolley": {eye = [-15.1, 44.0, -1.14], at = [-17.42, 42.8, -0.51], fov = 45.0},
	"club_heli_bench": {eye = [-17.8, 40.4, -1.75], at = [-19.9, 42.26, -1.15], fov = 40.0},
	"hedge_ash": {eye = [227.0, -98.0, -2.0], at = [246.0, -78.0, -4.5], fov = 58.0},
	"hedge_gap": {eye = [211.0, 64.0, -3.0], at = [242.0, 65.0, -1.0], fov = 52.0},
	"hedge_birches": {eye = [219.0, 200.0, -3.0], at = [248.0, 230.0, -4.5], fov = 55.0},
	"hedge_meadow": {eye = [27.0, 29.0, -0.8], at = [32.0, 35.0, -0.10], fov = 52.0},
	"hedge_club_ferns": {eye = [-56.0, -26.0, -1.3], at = [-52.0, -23.0, -0.2], fov = 54.0},
	"clubhouse_front": {eye = [-6.8, 7.4, -2.1], at = [-20.3, 0.0, -1.9], fov = 47.0},
	"clubhouse_porch": {eye = [-16.8, -4.84, -1.63], at = [-17.45, 0.85, -1.99], fov = 58.0},
	"clubhouse_ridge": {eye = [-24.7, 4.7, -5.45], at = [-22.4, 1.4, -4.36], fov = 51.0},
	"clubhouse_entry": {eye = [-16.75, -0.35, -1.54], at = [-19.0, 0.02, -1.30], fov = 58.0},
	"clubhouse_roof": {eye = [-12.5, 9.7, -8.6], at = [-21.2, 0.0, -3.0], fov = 47.0},
	"clubhouse_rear": {eye = [-31.8, 8.9, -2.3], at = [-24.0, 0.1, -1.9], fov = 52.0},
	"clubhouse_window": {eye = [-21.1, 7.15, -1.7], at = [-22.0, 4.5, -1.50], fov = 47.0},
	"clubhouse_lamp": {eye = [-17.1, -3.75, -1.77], at = [-18.9, -3.95, -1.86], fov = 42.0},
	"clubhouse_eave": {eye = [-27.5, 5.65, -1.83], at = [-25.2, 4.27, -2.48], fov = 53.0},
	"club_close": {eye = [-12.0, -5.0, -1.0], at = [-15.2, -4.7, -0.18], fov = 55.0},
	"flower_close": {eye = [-14.0, -3.0, -0.7], at = [-15.4, -3.0, -0.2], fov = 55.0},
	"carpark_close": {eye = [-39.0, -10.0, -1.4], at = [-39.0, -18.0, 0.0], fov = 55.0},
	"runway_aerial": {eye = [-24.0, 0.0, -38.0], at = [12.0, 0.0, 0.0], fov = 55.0},
	"runway_verge": {eye = [5.0, 46.0, -1.25], at = [10.0, 31.0, 0.0], fov = 48.0},
	"grove_approach": {eye = [168.0, -354.0, -16.0], at = [200.0, -445.0, -4.0], fov = 46.0},
	"grove_edge": {eye = [-112.0, -645.0, -107.0], at = [-96.0, -540.0, 0.0], fov = 55.0},
	"circuit_overview": {eye = [15.0, 17.0, -24.0], at = [39.6, 0.0, 0.0], fov = 56.0},
	"circuit_grid": {eye = [31.0, -9.8, -1.2], at = [37.0, -3.2, -0.2], fov = 56.0},
	"circuit_plan": {eye = [38.6, 0.0, -32.0], at = [39.6, 0.0, 0.0], fov = 48.0},
	"circuit_bank": {eye = [35.5, 15.5, -1.1], at = [39.7, 19.65, -0.80], fov = 60.0},
	"circuit_apex": {eye = [37.1, 18.6, -0.82], at = [40.2, 16.9, -0.08], fov = 60.0},
	"circuit_infield": {eye = [34.8, 13.6, -0.56], at = [37.3, 11.9, -0.25], fov = 49.0},
	"circuit_slalom": {eye = [28.8, 14.4, -8.6], at = [39.6, 11.35, -0.15], fov = 50.0},
	"circuit_quarry": {eye = [30.6, -9.2, -7.8], at = [39.6, -17.3, -0.55], fov = 55.0},
	"circuit_portal": {eye = [34.6, -17.75, -1.18], at = [40.5, -19.2, -0.92], fov = 66.0},
	"circuit_tunnel": {eye = [41.65, -18.55, -0.92], at = [36.6, -18.8, -1.0], fov = 77.0},
	"circuit_kicker": {eye = [46.9, -13.6, -1.54], at = [45.45, -16.92, -0.62], fov = 57.0},
	"circuit_bridge": {eye = [29.6, -1.8, -4.7], at = [39.6, 0.0, -0.62], fov = 43.0},
	"circuit_under": {eye = [37.26, -3.12, -0.65], at = [41.4, 2.4, -0.40], fov = 61.0},
	"circuit_deck": {eye = [35.16, 5.92, -1.94], at = [40.2, -0.8, -1.15], fov = 52.0},
	"circuit_hedge": {eye = [139.0, 56.0, -1.7], at = [150.0, 62.0, -1.0], fov = 48.0},
	"worn_path": {eye = [-15.0, 11.0, -1.3], at = [-13.8, 18.0, 0.0], fov = 48.0},
	"taxi_close": {eye = [5.0, -31.0, -2.0], at = [14.0, -27.0, -0.1], fov = 55.0},
	"hangar_west": {eye = [-8.0, -55.0, -3.2], at = [-17.0, -36.0, -0.8], fov = 52.0},
	"hangar_east": {eye = [-7.5, 52.0, -3.1], at = [-18.0, 35.0, -0.9], fov = 52.0},
	"hangar_service": {eye = [-17.0, -21.8, -2.1], at = [-19.9, -19.6, -1.2], fov = 47.0},
	"hangar_micro": {eye = [-14.0, -53.0, -1.8], at = [-19.0, -48.0, -0.45], fov = 48.0},
	"hangar_bench": {eye = [-17.2, -44.0, -1.8], at = [-19.9, -42.6, -1.0], fov = 45.0},
	"hangar_ready": {eye = [-12.0, 23.0, -2.0], at = [-18.3, 28.7, -0.6], fov = 57.0},
	"hangar_east_bench": {eye = [-14.0, 16.5, -2.0], at = [-19.4, 20.2, -0.8], fov = 50.0},
}

var _args := {}


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "on"
	_run.call_deferred()


func _run() -> void:
	quit(await capture_field())


func capture_field() -> int:
	var out := str(_args.get("out", "/tmp/scenery-views"))
	if DirAccess.make_dir_recursive_absolute(out) != OK: return 1
	ShaderClock.register()
	ShaderClock.update(float(_args.get("t", "1.5")))
	var ground_detail := str(_args.get("ground_detail", "full"))
	if ground_detail not in DisplayPreferences.GROUND_DETAILS:
		printerr("Unknown ground detail: ", ground_detail)
		return 1
	if _args.has("ground_detail"):
		FieldDetail.apply(self, {ground_detail = ground_detail})
	if _args.has("shadow_technique"):
		ShadowSettings.apply(_args)
	var world := Node3D.new()
	root.add_child(world)
	var loaded: Dictionary = FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	if not loaded.ok:
		printerr("field invalid")
		world.free()
		return 1
	var build_field := Callable()
	var circuit := RcTrackOption.enabled(false)
	if circuit:
		var track := RcTrackOption.resolve(loaded.field, false)
		build_field = func() -> void:
			world.add_child(FieldBuilder.build(loaded.field, {}, [], track))
	var built: Dictionary = World.build(world, loaded.field, build_field)
	var field_node := world.get_node_or_null("Field") as Node3D
	if field_node == null or (circuit and not field_node.has_meta("rc_track_identity")):
		printerr("Requested field or circuit could not be built")
		world.free()
		return 1
	var build_ms: float = built.field_build_ms
	var cam := Camera3D.new()
	cam.near = 0.1
	cam.far = 21000.0
	world.add_child(cam)
	cam.current = true
	var scenery := field_node.get_node_or_null("Scenery")
	var report := {scenery = Scenery.enabled(), ground_detail = ground_detail, rc_track_identity = field_node.get_meta("rc_track_identity", ""),
		field_build_ms = build_ms, adapter = RenderingServer.get_video_adapter_name(),
		renderer = RenderingServer.get_current_rendering_method(), shadows = ShadowSettings.effective(),
		viewport = [root.size.x, root.size.y], window = [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		viewport_hdr_2d = root.use_hdr_2d,
		scale_3d = root.scaling_3d_scale, vsync = DisplayServer.window_get_vsync_mode(),
		stats = scenery.get_meta("stats") if scenery else {}, views = {}}
	var grove_study: bool = _args.get("grove_study", "off") == "on"
	var cover := field_node.get_node_or_null("TreelineGround") as FieldBuilder.TreelineGround
	report["club_margin_plants"] = cover.margin_count() if cover else 0
	if cover and cover._cover:
		report["grove_map_pixels"] = [cover._cover.get_width(), cover._cover.get_height()]
	report["grove_study"] = grove_study
	var wanted: Array = Postcards.names()
	if _args.has("views"):
		wanted = str(_args.views).split(",")
	for name: String in wanted:
		var v: Dictionary = DETAIL_VIEWS.get(name, Postcards.VIEWS.get(name, {}))
		if v.is_empty():
			printerr("Unknown capture view: ", name)
			world.free()
			return 1
		cam.fov = v.fov
		cam.look_at_from_position(Frames.ned_to_render(v.eye), Frames.ned_to_render(v.at), Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var frame_times: Array[float] = []
		var samples := clampi(int(_args.get("samples", 0)), 0, 600)
		if samples > 0:
			for warm in 24: await RenderingServer.frame_post_draw
			var last := Time.get_ticks_usec()
			for sample in samples:
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				frame_times.append((now - last) / 1000.0)
				last = now
			frame_times.sort()
		# World enables linear HDR on Mobile. Encode for display after the timed draws.
		var pixels := World.ViewportColor.display_image(root.get_texture().get_image(), root.use_hdr_2d)
		report["output_pixels"] = [pixels.get_width(), pixels.get_height()]
		if pixels.save_png(out.path_join(name + ".png")) != OK:
			world.free()
			return 1
		report.views[name] = {
			draw_calls = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			primitives = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			objects = Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			shadow_draw_calls = RenderingServer.viewport_get_render_info(root.get_viewport_rid(),
				RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		}
		if not frame_times.is_empty():
			report.views[name].samples = samples
			report.views[name].wall_median_ms = frame_times[samples / 2]
			report.views[name].wall_p95_ms = frame_times[ceili(samples * 0.95) - 1]
			print("CLUB PIT VIEW ", report.stats.get("pit_detail", ""), " ", name, " ", JSON.stringify(report.views[name]))
		if grove_study and not await _grove_study(cover, out.path_join(name)):
			world.free()
			return 1
	world.free()
	var f := FileAccess.open(out.path_join("views.json"), FileAccess.WRITE)
	if f == null: return 1
	f.store_string(JSON.stringify(report, "  ", true))
	f.close()
	print("SCENERY VIEWS DONE ", out)
	return 0


## Keep the same scene and clock. Remove one contribution at a time.
func _grove_study(cover: FieldBuilder.TreelineGround, prefix: String) -> bool:
	if cover == null or cover._cover == null or cover._materials.is_empty() or cover._margins == null \
			or not ShadowSettings.projected_enabled():
		printerr("--grove_study requires Club, Ultra or the Full understory trial, full trees and projected shade")
		return false
	var bounds: Vector4 = cover._materials[0].get_shader_parameter("grove_bounds")
	for mode: String in ["floor", "unshaded", "bare"]:
		for mat: ShaderMaterial in cover._materials:
			mat.set_shader_parameter("grove_projected", false)
			mat.set_shader_parameter("grove_bounds", bounds if mode == "floor" else Vector4.ZERO)
		cover._margins.visible = mode != "bare"
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var pixels := World.ViewportColor.display_image(root.get_texture().get_image(), root.use_hdr_2d)
		if pixels.save_png(prefix + "_" + mode + ".png") != OK:
			return false
	cover._margins.show()
	for mat: ShaderMaterial in cover._materials:
		mat.set_shader_parameter("grove_bounds", bounds)
	cover.apply_shadow_policy()
	return true
