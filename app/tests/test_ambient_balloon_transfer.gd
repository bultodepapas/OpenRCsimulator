## SC-BAL-02 fixed Club study. Supply --transfer-out=<fresh dir> to capture
## the actual field before, during and after the concealed handoff at 1080p.
## Add --transfer-sky-only for an independent lit-sky positive control.
extends SceneTree

const Balloon := preload("res://scenery/ambient/balloon.gd")
const Route := preload("res://scenery/ambient/balloon_route.gd")
const Ambient := preload("res://scenery/ambient_sky.gd")
const Club := preload("res://landscapes/club_field/landscape.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Wind := preload("res://physics/wind_field.gd")
const WindConfig := preload("res://physics/wind_config.gd")
const Adapter := preload("res://sim/native/weather_adapter.gd")
const Postcard := preload("res://scenery/postcards.gd")
const Frames := preload("res://render/frames.gd")
const World := preload("res://render/world/world.gd")
const DisplayColor := preload("res://render/viewport_color.gd")
const Layer := preload("res://scenery/ambient/layers.gd").PRIMARY
const RASTER := Vector2i(1920, 1080)
const THROUGH := 269132 # Successor's solo departure plus its 12-tick drain.
var _native: RefCounted
var _viewport: SubViewport
var _camera: Camera3D
var _slots: Array[Node3D] = []
var _ticket := PackedInt64Array()
var _view := PackedFloat64Array()
var _tick := 0
var _out := ""
var _sky_only := false
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _require(ok: bool, label: String) -> bool:
	if not ok:
		_failed = true
		printerr("SC-BAL-02 FAIL ", label)
	return ok


func _run() -> void:
	var required := false
	_sky_only = OS.get_cmdline_user_args().has("--transfer-sky-only")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--transfer-out="):
			_out = arg.trim_prefix("--transfer-out=")
		required = required or arg == "--require-transfer" or not _out.is_empty()
	if _sky_only and not _require(not _out.is_empty(), "--transfer-sky-only requires --transfer-out"):
		quit(1)
		return
	var status: Dictionary = load("res://sim/native_stage.gd").library_status(true)
	if status.ok and ClassDB.class_exists(&"OpenRCNativeAmbient"):
		_native = ClassDB.instantiate(&"OpenRCNativeAmbient")
	if _native == null or not _native.has_method("configure_transfer"):
		print("SC-BAL-02 SKIP transfer extension unavailable ", status)
		quit(1 if required else 0)
		return
	if not _out.is_empty():
		if not _require(DisplayServer.get_name() != "headless" and not DirAccess.dir_exists_absolute(_out) \
				and DirAccess.make_dir_recursive_absolute(_out) == OK, "rendered run requires a new output directory"):
			quit(1)
			return
	var loaded := FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	var world := Club.collision_world(loaded.field)
	if not _require(loaded.ok and world.ok and Route.clear(world.world), "default Club swept hull"):
		quit(1)
		return
	_viewport = SubViewport.new()
	_viewport.size = RASTER
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var scene := Node3D.new()
	_viewport.add_child(scene)
	if not _out.is_empty():
		DisplayColor.configure(_viewport)
		if _sky_only:
			_light_sky_control(scene)
		else:
			World.build(scene, loaded.field)
	_camera = Camera3D.new()
	scene.add_child(_camera)
	var ref: Dictionary = Postcard.VIEWS.pilot_north
	_camera.position = Frames.ned_to_render(ref.eye)
	_camera.look_at(Frames.ned_to_render(ref.at))
	_camera.fov = ref.fov
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.far = 25000.0
	_camera.current = true
	for i in 2:
		var slot := Balloon.new(1)
		scene.add_child(slot)
		slot.configure(Layer)
		_slots.append(slot)
	_view.resize(43)
	_read_view()
	var wind := WindConfig.defaults()
	wind.speed_mps = 1.5
	wind.from_deg = 90.0
	var provider := Wind.build(wind)
	var weather := Adapter.snapshot(provider.field)
	var id := PackedInt64Array([1, scene.get_instance_id(), 1, 0, 64, 0, 0, -1, 1, scene.get_instance_id()])
	var cam_id := _camera.get_instance_id()
	_ticket = PackedInt64Array([1, id[1], 1, id[9], 64, 0, cam_id, 0, 1])
	_require(not _native.configure(id, weather, PackedVector3Array()), "ordinary bind admits transfer")
	_view[18] = 1.0
	_require(not _native.configure_transfer(id, weather, _view, cam_id, THROUGH), "one-draw reservation")
	_view[18] = 2.0
	_camera.fov = 49.0
	_read_view()
	_require(not _native.configure_transfer(id, weather, _view, cam_id, THROUGH), "unapproved lens")
	_camera.fov = ref.fov
	_read_view()
	if not _require(_native.configure_transfer(id, weather, _view, cam_id, THROUGH), "fixed native binding"):
		quit(1)
		return
	var first := _frame(0)
	if not first.is_empty():
		_require(first[1] == 1 and first[2][0] == 1 and first[2][3] == 0, "first identity")
		await _capture("01-first", first)
		var stale := _ticket.duplicate()
		stale[7] -= 1
		_require(not Ambient.publish_transfer(_slots, stale, first) and _slots[0].visible, "stale upload")
	var overlap := _frame(114572) # 3,840 ticks into the delayed 7,680-tick blend.
	if not overlap.is_empty():
		_require(overlap[1] == 0 and overlap[2][0] == 1 and overlap[2][3] == 2 and \
			is_equal_approx(overlap[3][7], 0.5) and is_equal_approx(overlap[3][15], 0.5), "concealed half-transfer")
		await _capture("02-concealed", overlap)
	var final_delay := _frame(118411, 1.0)
	if not final_delay.is_empty():
		_require(final_delay[2][0] == 1 and final_delay[3][7] == 0.0, "zero-weight outgoing identity")
	var released := _frame(118412)
	if not released.is_empty():
		_require(released[2][0] == 0 and released[2][3] == 2, "exact retirement")
	var next := _frame(150732)
	if not next.is_empty():
		_require(next[1] == 1 and next[2][3] == 2 and not _slots[0].visible and _slots[1].visible,
			"successor moved into primary view")
		await _capture("03-successor", next)
		next[3][15] = NAN
		_require(not Ambient.publish_transfer(_slots, _ticket, next) and not _slots[1].visible, "atomic refusal")
	_slots.clear()
	_viewport.free()
	if not _failed:
		var verdict := "sky-only positive control" if _sky_only else "fixed Club transfer interface"
		print("SC-BAL-02 ", verdict, " passed through tick ", _tick, " world ", world.world.identity)
	quit(1 if _failed else 0)


## Leave the full stock collision survey active. This isolated viewport draws
## only the two study subjects over a uniform daylight background.
func _light_sky_control(scene: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.51, 0.71, 0.90)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.84, 0.89, 0.98)
	env.ambient_light_energy = 0.55
	var lighting := WorldEnvironment.new()
	lighting.environment = env
	scene.add_child(lighting)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 145, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = false
	scene.add_child(sun)


func _read_view() -> void:
	var xf := _camera.get_camera_transform()
	var offset := 1
	for v: Vector3 in [xf.origin, -xf.basis.z, xf.basis.x, xf.basis.y]:
		for k in 3:
			_view[offset + k] = v[k]
		offset += 3
	_view[13] = _camera.near
	_view[14] = _camera.far
	_view[15] = _camera.fov
	_view[16] = float(_viewport.size.x) / _viewport.size.y
	_view[17] = roundf(_viewport.size.y * _viewport.scaling_3d_scale)
	_view[18] = 2.0


func _frame(tick: int, fraction := 0.0) -> Array:
	while _tick < tick:
		var end := mini(_tick + 12, tick)
		if not _require(_native.accept(1, _tick + 1, end), "native accepted ticks"):
			return []
		_tick = end
	_read_view()
	_view[0] = fraction
	_ticket[5] = tick
	_ticket[7] += 1
	var result: Array = _native.evaluate(_ticket, _view)
	if not _require(Ambient.publish_transfer(_slots, _ticket, result), "presentation packet at tick %d" % tick):
		return []
	return result


func _capture(label: String, packet: Array) -> void:
	if _out.is_empty():
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var pixels := DisplayColor.display_image(_viewport.get_texture().get_image(), _viewport.use_hdr_2d)
	if not _require(pixels != null and pixels.get_size() == RASTER, "actual internal pixels"):
		return
	if _sky_only:
		label = "sky-only-" + label
	_require(pixels.save_png(_out.path_join(label+".png")) == OK, "write capture")
	if packet[1] == 0:
		return
	var active := _slots[0] if _slots[0].visible else _slots[1]
	var center := Vector2i(_camera.unproject_position(active.global_position))
	active.hide()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var baseline := DisplayColor.display_image(_viewport.get_texture().get_image(), _viewport.use_hdr_2d)
	var changed := 0
	for y in range(center.y - 25, center.y + 26):
		for x in range(center.x - 25, center.x + 26):
			var a := pixels.get_pixel(x, y)
			var b := baseline.get_pixel(x, y)
			if maxf(absf(a.r-b.r), maxf(absf(a.g-b.g), absf(a.b-b.b))) > 0.04:
				changed += 1
	_require(changed > 40, "visible hull against matched background")
	print("SC-BAL-02 ", label, " projected center ", center, " changed pixels ", changed)
	active.show()
