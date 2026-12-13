## Rendered stock-caster comparison. Run on a 1920x1080 display with the checked runner:
##   --script res://tests/check_cooked_shadow_masks.gd -- [--out=<fresh-absolute-dir>] [--profile-frames=120]
## Add --parked for the Home roster against the full collector, using the same image gates.
## A non-headless renderer is required. The optional alternating profiles are isolated projector measurements,
## not whole-flight performance; GPU timer samples can lag or repeat. No output path is required.
extends SceneTree

const Airplane = preload("res://render/airplane.gd")
const Commands = preload("res://input/commands.gd")
const Projected = preload("res://render/projected_shadow.gd")
const Cooked = preload("res://render/cooked_shadow_caster.gd")
const QuadVisual = preload("res://vehicles/multirotor/multirotor_visual.gd")
const QuadData = preload("res://physics/multirotor_data.gd")
const QuadCatalog = preload("res://vehicles/multirotor/multirotor_catalog.gd")

const STIK := "jensen-das-ugly-stik-60"
const QUAD := "openrc-fpv5-x1"
const OUTPUT_SIZE := Vector2i(1920, 1080)
const MASK_SIZE := Vector2i(256, 256)
# Raw silhouette tolerances are stricter than the blurred receiver error. Normalized L1 is divided by reference
# coverage, not the full image area, so an empty or tiny shadow cannot make an inaccurate candidate appear good.
const MASK_IOU_MIN := 0.97
const MASK_AREA_DRIFT_MAX := 0.03
const MASK_L1_MAX := 0.05
const RECEIVER_L1_MAX := 0.04
# Every covered texel must still have coverage within one texel on each axis in the opposite mask.
# This catches a lost wheel, wingtip or blade even when it covers too little area to move global IoU.
const CONTOUR_RADIUS := 1
const SUN := Vector3(0.3, 0.91, 0.28)
const LOW_SUN := Vector3(0.94, 0.08, 0.33)

var _world: Node3D
var _camera: Camera3D
var _failures: Array[String] = []
var _checks := 0
var _rows: Array = []
var _profiles: Array = []
var _out := ""
var _profile_frames := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures.append(label + (": " + detail if not detail.is_empty() else ""))
		printerr("FAIL ", _failures.back())


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--profile-frames="):
			var value := argument.trim_prefix("--profile-frames=")
			if not value.is_valid_int():
				printerr("--profile-frames must be an integer in 0..600")
				quit(2)
				return
			_profile_frames = int(value)
	if DisplayServer.get_name() == "headless" or _profile_frames < 0 or _profile_frames > 600:
		printerr("A native display and --profile-frames in 0..600 are required")
		quit(2)
		return
	if not _out.is_empty():
		if not _out.is_absolute_path() or DirAccess.dir_exists_absolute(_out) or FileAccess.file_exists(_out) \
				or DirAccess.make_dir_recursive_absolute(_out) != OK:
			printerr("--out must name a fresh absolute directory")
			quit(2)
			return
	DisplayServer.window_set_size(OUTPUT_SIZE)
	root.size = OUTPUT_SIZE
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_4X
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_world = Node3D.new()
	root.add_child(_world)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.7, 0.7, 0.7)
	_world.add_child(environment)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	ground.layers = 2
	var ground_material := StandardMaterial3D.new()
	ground_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground_material.albedo_color = Color(0.7, 0.7, 0.7)
	ground.material_override = ground_material
	_world.add_child(ground)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.cull_mask = 2 # Receiver and ground only; vehicle meshes never contaminate the measurements.
	_camera.near = 0.01
	_camera.far = 1000.0
	_world.add_child(_camera)
	_camera.current = true
	await _draws(3)
	var parked := "--parked" in OS.get_cmdline_user_args()
	if parked:
		await _parked()
	else:
		await _stik()
		await _quad()
	var report := {
		format = "openrc-cooked-shadow-render-check v1", complete = _failures.is_empty(),
		checks = _checks, failures = _failures, engine = Engine.get_version_info(),
		adapter = RenderingServer.get_video_adapter_name(), renderer = RenderingServer.get_current_rendering_method(),
		driver = RenderingServer.get_current_rendering_driver_name(), window = [root.size.x, root.size.y],
		root_3d_scale = root.scaling_3d_scale, root_msaa = root.msaa_3d,
		pack_sha256 = {stik = FileAccess.get_sha256("res://assets/shadows/%s.res" % STIK),
			quad = FileAccess.get_sha256("res://assets/shadows/%s.res" % QUAD)},
		tool_sha256 = FileAccess.get_sha256(get_script().resource_path),
		caster_sha256 = FileAccess.get_sha256("res://render/cooked_shadow_caster.gd"),
		projected_sha256 = FileAccess.get_sha256("res://render/projected_shadow.gd"),
		budgets = {mask_iou_min = MASK_IOU_MIN, mask_area_drift_max = MASK_AREA_DRIFT_MAX, contour_radius_texels = CONTOUR_RADIUS,
			mask_normalized_l1_max = MASK_L1_MAX, receiver_normalized_l1_max = RECEIVER_L1_MAX},
		cases = _rows, profiles = _profiles,
		limits = "Isolated projector and ground receiver, not whole-flight FPS, physical validation or pilot acceptance. GPU timings may lag."
	}
	if parked:
		report.format = "openrc-parked-shadow-render-check v1"
		report.erase("pack_sha256")
		report.caster_sha256 = FileAccess.get_sha256("res://ui/home_preview_geometry.gd")
	if not _out.is_empty():
		var file := FileAccess.open(_out.path_join("report.json"), FileAccess.WRITE)
		if file == null:
			_check(false, "write report")
		else:
			file.store_string(JSON.stringify(report, "\t") + "\n")
			file.close()
	print("COOKED SHADOW REPORT ", JSON.stringify(report))
	print("COOKED SHADOW CHECK: %d checks, %d failures" % [_checks, _failures.size()])
	quit(0 if _failures.is_empty() else 1)


func _stik() -> void:
	var airplane: Dictionary = Airplane.build(STIK)
	var model := airplane.get("root") as Node3D
	_check(model != null, "stock Stik builds")
	if model == null:
		return
	_world.add_child(model)
	Projected.tag_articulation(airplane)
	var projectors := _bind(model, STIK)
	if projectors.is_empty():
		model.queue_free()
		return
	var pose := Basis.from_euler(Vector3(0.08, 0.35, 0.0))
	model.transform = Transform3D(pose, Vector3(0, 0.5, 0))
	var landing := await _case("stik", "landing", model, projectors, 0.5, SUN.normalized(), true)
	var repeat := await _case("stik", "repeat", model, projectors, 0.5, SUN.normalized(), false)
	_check_repeat("stik", landing, repeat)
	var command := Commands.neutral_commands()
	command.roll = 1.0
	command.pitch = 1.0
	command.yaw = 1.0
	Airplane.apply_surfaces(airplane, Commands.hinge_rotations(command))
	var deflected := await _case("stik", "controls_deflected_after_bind", model, projectors, 0.5, SUN.normalized(), true)
	_check_changed("stik control deflection changes the rendered silhouette", repeat, deflected)
	Airplane.apply_surfaces(airplane, Commands.hinge_rotations(Commands.neutral_commands()))
	model.transform = Transform3D(Basis.from_euler(Vector3(0.08, 0.35, deg_to_rad(60.0))), Vector3(0, 2, 0))
	await _case("stik", "bank_low_sun", model, projectors, 2.0, LOW_SUN.normalized(), true)
	if _profile_frames > 0:
		await _profile_pair("stik", model, projectors, 2.0, LOW_SUN.normalized())
	await _retire(model, projectors)


func _quad() -> void:
	var loaded: Dictionary = QuadData.load_file(QuadCatalog.DATA_PATH)
	var prepared: Dictionary = QuadData.prepare(loaded.data, loaded.sha256) if loaded.get("ok", false) else {}
	_check(prepared.get("ok", false), "stock quad data prepares")
	if not prepared.get("ok", false):
		return
	var visual := QuadVisual.new()
	var built: bool = visual.build(prepared.prepared)
	_check(built and not visual.fixture and visual.complete_rotors, "stock imported quad and its rotors build", visual.fallback_reason)
	if not built:
		return
	var model: Node3D = visual.root
	_world.add_child(model)
	var body := PackedFloat64Array([0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	var stopped := PackedFloat64Array([0, 0, 0, 0])
	var spinning := PackedFloat64Array([2000, 2000, 2000, 2000])
	visual.pose(body, stopped, 0.0)
	for rotor: Dictionary in visual.rotors:
		Projected.tag_rotor(rotor.pivot)
	var projectors := _bind(model, QUAD)
	if projectors.is_empty():
		model.queue_free()
		return
	var pose := Basis.from_euler(Vector3(0.08, 0.35, 0.0))
	model.transform = Transform3D(pose, Vector3(0, 0.5, 0))
	var landing := await _case("quad", "rotors_visible_landing", model, projectors, 0.5, SUN.normalized(), true)
	var repeat := await _case("quad", "repeat", model, projectors, 0.5, SUN.normalized(), false)
	_check_repeat("quad", landing, repeat)
	visual.pose(body, spinning, 0.0)
	model.transform = Transform3D(pose, Vector3(0, 0.5, 0))
	_check(visual.rotors.all(func(rotor: Dictionary) -> bool: return float(rotor.blur.blur) == 1.0),
		"quad rotor blur hides all blades after bind")
	var hidden := await _case("quad", "rotors_hidden_after_bind", model, projectors, 0.5, SUN.normalized(), true)
	_check_changed("quad rotor visibility changes the rendered silhouette", repeat, hidden)
	visual.pose(body, stopped, 0.0)
	model.transform = Transform3D(Basis.from_euler(Vector3(0.08, 0.35, deg_to_rad(60.0))), Vector3(0, 2, 0))
	await _case("quad", "bank_low_sun", model, projectors, 2.0, LOW_SUN.normalized(), true)
	if _profile_frames > 0:
		await _profile_pair("quad", model, projectors, 2.0, LOW_SUN.normalized())
	await _retire(model, projectors)


## Both are installed once, before controls and rotor visibility change, through the production projector setup.
func _bind(model: Node3D, id: String) -> Array:
	var full: Dictionary = Projected.collect(model)
	_check(not full.is_empty(), id + " collected full geometry")
	if full.is_empty():
		return []
	var reduced: Dictionary = Cooked.collect(model, id)
	var accepted: bool = not reduced.is_empty() and reduced.get("representation", "") == "cooked-caster" \
		and int(reduced.get("triangles", 0)) > 0 and int(reduced.get("triangles", 0)) < int(full.triangles) \
		and reduced.get("bounds") == full.bounds and reduced.get("mesh") != full.mesh
	_check(accepted, id + " selects independent reduced cooked geometry",
		"representation=%s triangles=%s/%s" % [reduced.get("representation", ""), reduced.get("triangles", 0), full.triangles])
	if not accepted:
		return []
	var full_parts: Array = full.get("parts", [])
	var cooked_parts: Array = reduced.get("parts", [])
	var paths := []
	var cooked_paths := []
	for part: Dictionary in full_parts: paths.append(part.path)
	for part: Dictionary in cooked_parts: cooked_paths.append(part.path)
	_check(not paths.is_empty() and paths == cooked_paths, id + " retains bound articulated paths",
		"full=%s cooked=%s" % [str(paths), str(cooked_paths)])
	return _projectors(model, full, reduced)


func _parked() -> void:
	const Home := preload("res://ui/home_scene.gd")
	var home := Home.new(Home.Catalog.DEFAULT_ID, Home.FieldLoader.DEFAULT_PATH, {}, {}, {}, Home.Landscapes.DEFAULT_ID, "", true)
	var shared := 0
	for id: String in Home.VehiclePreview.Roster.ids():
		var built := Home._build_model(id, "")
		_check(not built.is_empty(), id + " built a parked model")
		if built.is_empty(): continue
		if not built.has("vehicle"): Home.Presentation.extend_gear(built)
		home._parked_pose(id, built, {})
		var model: Node3D = built.root
		var candidate := Home.PreviewGeometry.parked_shadow(model)
		var full := Projected.collect(model)
		_check(not full.is_empty() and not candidate.is_empty(), id + " has both shadow shapes")
		if full.is_empty() or candidate.is_empty():
			model.free()
			continue
		_check(candidate.triangles == full.triangles and candidate.bounds.is_equal_approx(full.bounds),
			id + " keeps all caster triangles and the mask frame")
		if candidate.get("representation") == "parked": shared += 1
		_world.add_child(model)
		var projectors := _projectors(model, full, candidate)
		await _case(id, "vertical", model, projectors, 0.1, Vector3.UP, true)
		await _case(id, "sun", model, projectors, 0.1, SUN.normalized(), true)
		await _case(id, "low", model, projectors, 0.1, LOW_SUN.normalized(), true)
		await _retire(model, projectors)
	home.free()
	print("Parked models sharing caster buffers: ", shared)
	_check(shared > 0, "roster exercises imported buffer sharing")


func _projectors(model: Node3D, full: Dictionary, reduced: Dictionary) -> Array:
	var projectors := []
	for shape: Dictionary in [full, reduced]:
		var projector := Projected.new()
		_world.add_child(projector)
		projector.setup(model, shape)
		projector.receiver.layers = 2
		projector.receiver.visible = false
		projectors.append(projector)
	return projectors


func _case(vehicle: String, name: String, model: Node3D, projectors: Array, height: float,
		direction: Vector3, expect_redraw: bool) -> Dictionary:
	var redraws := []
	for projector: Node in projectors:
		projector.receiver.visible = false
		var before: int = projector.redraw_count
		projector.refresh(height, direction, 0.65, true)
		redraws.append(projector.redraw_count - before)
		projector.receiver.visible = false
	_check(redraws == ([1, 1] if expect_redraw else [0, 0]), vehicle + "/" + name + " redraw/reuse",
		str(redraws))
	var first: Node = projectors[0]
	var center: Vector3 = first.receiver.position
	var side: float = first.receiver.basis.x.length()
	_camera.size = side * 1.1
	_camera.look_at_from_position(center + Vector3(0, side + 10, side * 0.2), center, Vector3.FORWARD)
	await _draws(3)
	var background := root.get_texture().get_image()
	var masks: Array[Image] = []
	var receivers: Array[Image] = []
	for index in 2:
		var projector: Node = projectors[index]
		projector.receiver.visible = true
		await _draws(3)
		masks.append(projector.viewport.get_texture().get_image())
		receivers.append(root.get_texture().get_image())
		projector.receiver.visible = false
	var sizes_ok := background.get_size() == OUTPUT_SIZE
	for mask: Image in masks: sizes_ok = sizes_ok and mask.get_size() == MASK_SIZE
	for receiver: Image in receivers: sizes_ok = sizes_ok and receiver.get_size() == OUTPUT_SIZE
	_check(sizes_ok, vehicle + "/" + name + " captured 256² masks and 1080p receivers")
	if not sizes_ok:
		return {}
	var mask_result := _difference(masks[0], masks[1], null, true)
	var receiver_result := _difference(receivers[0], receivers[1], background, false)
	var mask_valid: bool = mask_result.ref_area > 0 and mask_result.candidate_area > 0 \
		and mask_result.ref_coverage > 0 and mask_result.candidate_coverage > 0
	var receiver_valid: bool = receiver_result.ref_area > 0 and receiver_result.candidate_area > 0 \
		and receiver_result.ref_coverage > 0 and receiver_result.candidate_coverage > 0
	_check(mask_valid, vehicle + "/" + name + " nonempty actual masks", str(mask_result))
	_check(receiver_valid, vehicle + "/" + name + " nonempty actual receivers", str(receiver_result))
	_check(mask_valid and mask_result.iou >= MASK_IOU_MIN and mask_result.area_drift <= MASK_AREA_DRIFT_MAX \
		and mask_result.normalized_l1 <= MASK_L1_MAX, vehicle + "/" + name + " crisp silhouette budget", str(mask_result))
	_check(mask_valid and mask_result.unmatched_texels == 0, vehicle + "/" + name + " thin-feature coverage", str(mask_result))
	_check(receiver_valid and receiver_result.normalized_l1 <= RECEIVER_L1_MAX,
		vehicle + "/" + name + " softened receiver budget", str(receiver_result))
	var row := {vehicle = vehicle, case_id = name, height_m = height,
		light = [direction.x, direction.y, direction.z], triangles = [projectors[0].triangle_count, projectors[1].triangle_count],
		redraws = redraws, mask = mask_result, receiver = receiver_result}
	_rows.append(row)
	print("COOKED SHADOW CASE ", JSON.stringify(row))
	if not _out.is_empty():
		for index in 2:
			var prefix := vehicle + "-" + name + ("-full" if index == 0 else "-cooked")
			_check(masks[index].save_png(_out.path_join(prefix + "-mask.png")) == OK, prefix + " save mask")
			_check(receivers[index].save_png(_out.path_join(prefix + "-receiver.png")) == OK, prefix + " save receiver")
	return {mask = masks[0], cooked_mask = masks[1], receiver = receivers[0], cooked_receiver = receivers[1]}


## Image intensities are 8-bit alpha for the raw mask, and the largest RGB change from the captured empty ground
## for receivers. IoU and area use alpha >= 128 and ground darkening >= 5 respectively. L1 uses all pixel values.
func _difference(reference: Image, candidate: Image, background: Image, mask: bool) -> Dictionary:
	reference.convert(Image.FORMAT_RGBA8)
	candidate.convert(Image.FORMAT_RGBA8)
	if background != null:
		background.convert(Image.FORMAT_RGBA8)
	var a := reference.get_data()
	var b := candidate.get_data()
	var ground := background.get_data() if background != null else PackedByteArray()
	var area_a := 0
	var area_b := 0
	var intersection := 0
	var union := 0
	var sum_a := 0
	var sum_b := 0
	var l1 := 0
	var changed := 0
	var unmatched := 0
	var peak := 0
	for offset in range(0, a.size(), 4):
		var first: int
		var second: int
		var delta: int
		if mask:
			first = a[offset + 3]
			second = b[offset + 3]
			delta = absi(first - second)
		else:
			first = maxi(absi(int(a[offset]) - int(ground[offset])), maxi(absi(int(a[offset + 1]) - int(ground[offset + 1])), absi(int(a[offset + 2]) - int(ground[offset + 2]))))
			second = maxi(absi(int(b[offset]) - int(ground[offset])), maxi(absi(int(b[offset + 1]) - int(ground[offset + 1])), absi(int(b[offset + 2]) - int(ground[offset + 2]))))
			delta = maxi(absi(int(a[offset]) - int(b[offset])), maxi(absi(int(a[offset + 1]) - int(b[offset + 1])), absi(int(a[offset + 2]) - int(b[offset + 2]))))
		var threshold := 128 if mask else 5
		var in_a := first >= threshold
		var in_b := second >= threshold
		if mask and in_a != in_b and not _covered_near(b if in_a else a, offset / 4):
			unmatched += 1
		area_a += int(in_a)
		area_b += int(in_b)
		intersection += int(in_a and in_b)
		union += int(in_a or in_b)
		sum_a += first
		sum_b += second
		l1 += delta
		changed += int(delta > 0)
		peak = maxi(peak, delta)
	return {ref_area = area_a, candidate_area = area_b, intersection = intersection, union = union,
		iou = float(intersection) / float(maxi(union, 1)),
		area_drift = float(absi(area_b - area_a)) / float(maxi(area_a, 1)),
		ref_coverage = sum_a, candidate_coverage = sum_b, changed_pixels = changed,
		l1 = l1, normalized_l1 = float(l1) / float(maxi(sum_a, 1)), peak_8bit = peak, unmatched_texels = unmatched}


func _covered_near(rgba: PackedByteArray, pixel: int) -> bool:
	var x := pixel % MASK_SIZE.x
	var y := pixel / MASK_SIZE.x
	for row in range(maxi(0, y - CONTOUR_RADIUS), mini(MASK_SIZE.y, y + CONTOUR_RADIUS + 1)):
		for col in range(maxi(0, x - CONTOUR_RADIUS), mini(MASK_SIZE.x, x + CONTOUR_RADIUS + 1)):
			if rgba[4 * (row * MASK_SIZE.x + col) + 3] >= 128:
				return true
	return false


func _check_repeat(vehicle: String, first: Dictionary, second: Dictionary) -> void:
	if first.is_empty() or second.is_empty():
		_check(false, vehicle + " repeat comparison has captures")
		return
	var exact := true
	for key: String in ["mask", "cooked_mask", "receiver", "cooked_receiver"]:
		exact = exact and (first[key] as Image).get_data() == (second[key] as Image).get_data()
	_check(exact, vehicle + " unchanged inputs reuse identical masks and receivers")


func _check_changed(label: String, first: Dictionary, second: Dictionary) -> void:
	if first.is_empty() or second.is_empty():
		_check(false, label + " (missing captures)")
		return
	var delta := _difference(first.mask, second.mask, null, true)
	_check(delta.l1 > 0, label, str(delta))


func _profile_pair(vehicle: String, model: Node3D, projectors: Array, height: float, direction: Vector3) -> void:
	# Alternate order to expose warmup/order effects. Draw changing attitudes so each frame redraws the target.
	for pair in 2:
		var order := [0, 1] if pair == 0 else [1, 0]
		for selected: int in order:
			for projector: Node in projectors:
				projector.receiver.visible = false
				projector.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
			var active: Node = projectors[selected]
			var rid: RID = active.viewport.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(rid, true)
			var samples := []
			var redraw_before: int = active.redraw_count
			var drawn_before := Engine.get_frames_drawn()
			for frame in _profile_frames + 30:
				model.transform = Transform3D(Basis.from_euler(Vector3(0.08, 0.35, deg_to_rad(float(frame) * 3.0))), Vector3(0, height, 0))
				var start := Time.get_ticks_usec()
				active.refresh(height, direction, 0.65, true)
				active.receiver.visible = false # refresh() shows it again. Time the redraw with both receivers hidden.
				await _draws(1)
				if frame >= 30:
					samples.append({wall_usec = Time.get_ticks_usec() - start,
						mask_cpu_ms = RenderingServer.viewport_get_measured_render_time_cpu(rid),
						mask_gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(rid),
						primitives = RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)})
			RenderingServer.viewport_set_measure_render_time(rid, false)
			var batch := {vehicle = vehicle, pair = pair, role = "full" if selected == 0 else "cooked",
				triangles = active.triangle_count, redraws = active.redraw_count - redraw_before,
				frames = _profile_frames + 30, root_frames = Engine.get_frames_drawn() - drawn_before, samples = samples}
			_profiles.append(batch)
			print("COOKED SHADOW PROFILE ", JSON.stringify(batch))


func _retire(model: Node3D, projectors: Array) -> void:
	model.hide()
	for projector: Node in projectors:
		var before: int = projector.redraw_count
		projector.refresh(2.0, SUN, 0.65, true)
		_check(not projector.receiver.visible and projector.redraw_count == before \
				and projector.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"hidden model stops receiver and mask draws")
	for projector: Node in projectors:
		projector.queue_free()
	model.queue_free()
	await _draws(2)


func _draws(count: int) -> void:
	for frame in count:
		await process_frame
		await RenderingServer.frame_post_draw
