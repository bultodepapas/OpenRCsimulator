## CAM-FPV-02e. Render the actual flight camera against the same frozen airborne pose.
## --out=<absolute evidence directory> [--aircraft=<one of the five stock IDs>].
## The default runs all five at local noon and midnight. Pixel checks read uncompressed
## GPU frames. The full-resolution PNGs are for visual inspection.
extends SceneTree

const Flight := preload("res://main.gd")
const Cockpit := preload("res://render/camera/fpv_cockpit.gd")
const Mounts := preload("res://render/camera/fpv_stock_mounts.gd")
const Gimbal := preload("res://render/camera/fpv_gimbal.gd")
const SIZE := Vector2i(1920, 1080)
const AIRCRAFT := ["gp-extra-300s-60", "p51d-mustang-120", "f4u-corsair-250",
	"sebart-avanti-s-a200-p100rx", "turbo-lumber-evolution"]
const FULL := Rect2i(Vector2i.ZERO, SIZE)
const WINDSCREEN := Rect2i(672, 270, 576, 249)

var _out := ""
var _failed := false
var _rows: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _require(condition: bool, reason: String) -> bool:
	if not condition:
		printerr("FAIL FPV capture ", reason)
		_failed = true
	return condition


func _run() -> void:
	var selected := ""
	_out = ProjectSettings.globalize_path("user://fpv-cockpit")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--aircraft="):
			selected = arg.trim_prefix("--aircraft=")
	if not _require((selected.is_empty() or selected in AIRCRAFT) and _out.is_absolute_path()
			and DisplayServer.get_name() != "headless", "requires a renderer, admitted aircraft and absolute output path"):
		quit(1)
		return
	root.size = SIZE
	await process_frame
	if not _require(Vector2i(root.get_visible_rect().size) == SIZE and is_equal_approx(root.scaling_3d_scale, 1.0),
			"requires 1920x1080 at 1:1 internal scale"):
		quit(1)
		return
	for id: String in AIRCRAFT:
		if not selected.is_empty() and id != selected:
			continue
		for phase: String in ["day", "night"]:
			await _case(id, phase)
			await process_frame
			if _failed:
				quit(1)
				return
	var report := FileAccess.open(_out.path_join("metrics.json"), FileAccess.WRITE)
	if not _require(report != null, "cannot save the metric report"):
		quit(1)
		return
	report.store_string(JSON.stringify({viewport = [SIZE.x, SIZE.y], renderer = RenderingServer.get_current_rendering_method(),
		device = RenderingServer.get_video_adapter_name(), engine = Engine.get_version_info().string, cases = _rows}, "\t"))
	report.close()
	print("FPV cockpit and tail pixels passed at 1920x1080: %d lighting cases" % _rows.size())
	quit()


func _case(id: String, phase: String) -> void:
	var dir := _out.path_join(id).path_join(phase)
	if not _require(DirAccess.make_dir_recursive_absolute(dir) == OK, "cannot create " + dir):
		return
	var flight := Flight.new()
	flight.set_user_args(PackedStringArray(["--aircraft=" + id, "--start=airborne", "--alt=45", "--view=closeup",
		"--physics-backend=gdscript_reference", "--engine_shadows=off", "--shadow=off", "--soundscape=off",
		"--smoke=off", "--date=2026-03-20", "--time-of-day=" + ("12:00" if phase == "day" else "00:00")]))
	root.add_child(flight)
	if not _require(flight.startup_complete and flight.startup_error.is_empty() and is_instance_valid(flight.session)
			and flight.session.is_flyable() and root.get_camera_3d() == flight._camera, id + " flight startup"):
		flight.free()
		return
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	flight.set_overlays_visible(false)
	flight.session.input_enabled = false
	var elevation := float(flight._lighting.disc_elevation_deg)
	if not _require(elevation > 5.0 if phase == "day" else elevation < -18.0, id + "/" + phase + " solar elevation"):
		flight.free()
		return
	var pose := flight._pose_of(flight.session.sim.state)
	var surfaces: Dictionary = flight.session.surfaces()
	flight._render_pose(pose, surfaces, 0.0)
	# Sample the bare scene at this camera cut before retaining the visible frame.
	# In particular, Metal can finish updating a distant water reflection here.
	var background_before := await _environment_only(flight)
	var before := await _frame(dir, "exterior-before")
	var exterior_pose := flight._camera.global_transform
	var exterior_projection := flight._camera.get_camera_projection()
	var exterior_mask := flight._camera.cull_mask
	var exterior_parts := _part_state(flight._airplane.root)
	var row := {aircraft = id, lighting = phase, sun_elevation_deg = elevation,
		manifest = flight._airplane.model_manifest_sha256, clear_stops = []}
	if not _failed:
		await _cockpit_views(flight, pose, surfaces, dir, row)
	if not _failed and _require(flight.select_fpv_mount("tail"), "select tail " + id):
		flight._render_pose(pose, surfaces, 0.0)
		var tail := Mounts.tail(flight._airplane)
		var wanted: Transform3D = flight._airplane.root.global_transform * tail.mount
		_require(flight._camera.global_transform.is_equal_approx(wanted) and not flight._cockpit_active, id + " tail pose")
		var tail_frame := await _frame(dir, "tail")
		var background := await _environment_only(flight)
		if not _failed:
			row.tail_aircraft_fraction = _different(tail_frame, background, FULL, 3.0 / 255.0)
			_require(row.tail_aircraft_fraction > 0.001 and row.tail_aircraft_fraction < 0.88, id + " wings and open world in tail view")
	if not _failed and _require(flight._rig.set_view("closeup"), "return to exterior"):
		flight._render_pose(pose, surfaces, 0.0)
		var background_after := await _environment_only(flight)
		var after := await _frame(dir, "exterior-after")
		if not _failed:
			var camera := flight._camera
			_require(camera.global_transform.is_equal_approx(exterior_pose) and camera.get_camera_projection() == exterior_projection
				and camera.cull_mask == exterior_mask and _part_state(flight._airplane.root) == exterior_parts
				and not flight._cockpit_active, id + "/" + phase + " exterior camera, FOV and aircraft layers restored")
			var pixels := _exterior_pixels(before, background_before, after, background_after)
			row.merge(pixels)
			_require(pixels.exterior_before_fraction > 0.001 and pixels.exterior_aircraft_fraction > 0.001
				and pixels.exterior_change_fraction < 0.001,
				"%s/%s visible aircraft and restored exterior pixels %s" % [id, phase, pixels])
			if _failed:
				background_before.save_png(dir.path_join("diagnostic-background-before.png"))
				background_after.save_png(dir.path_join("diagnostic-background-after.png"))
	_rows.append(row)
	flight.free()


func _cockpit_views(flight: Flight, pose: Dictionary, surfaces: Dictionary, dir: String, row: Dictionary) -> void:
	if not _require(flight.select_fpv_mount("cockpit") and flight._rig.set_view("fpv"), "select cockpit " + dir):
		return
	flight._render_pose(pose, surfaces, 0.0)
	var mount := Cockpit.cockpit(flight._airplane)
	var neutral: Transform3D = flight._airplane.root.global_transform * mount.mount
	if not _require(flight._camera.global_transform.is_equal_approx(neutral) and flight._cockpit_active, "installed eye " + dir):
		return
	var clear := await _frame(dir, "cockpit-clear")
	var background := await _environment_only(flight)
	if _failed:
		return
	row.cockpit_structure_fraction = _different(clear, background, FULL, 3.0 / 255.0)
	row.windscreen_occluded_fraction = _different(clear, background, WINDSCREEN, 3.0 / 255.0)
	if not _require(row.cockpit_structure_fraction > 0.001 and row.windscreen_occluded_fraction < 0.75,
			"opaque cockpit structure and an open neutral windscreen " + dir):
		return
	var settings: Dictionary = flight._gimbal_preferences.duplicate(true)
	settings.camera_cockpit_glass = "realistic"
	flight._apply_fpv_presentation(settings)
	var realistic := await _frame(dir, "cockpit-realistic")
	if _failed:
		return
	row.realistic_glass_fraction = _different(clear, realistic, WINDSCREEN, 1.5 / 255.0)
	if not _require(row.realistic_glass_fraction > 0.001, "realistic glass changes the window " + dir):
		return
	settings.camera_cockpit_glass = "clear"
	flight._apply_fpv_presentation(settings)
	var sim: Node = flight.session.sim
	sim.set_paused(false)
	var travel: Vector2 = mount.look_limits_deg
	var ticks := ceili(2.0 * maxf(travel.x, travel.y) / (Gimbal.RATE_DEG_S * sim.dt())) + 1
	for yaw: float in [-1.0, 1.0]:
		for pitch: float in [-1.0, 1.0]:
			if not _require(flight._rig.submit_fpv_axes(Vector2(yaw, pitch), "camera-check", "angle"), "accept camera axes"):
				return
			flight._rig.seal_fpv_input_after(sim.tick)
			for i in ticks:
				sim.step()
			flight._render_pose(pose, surfaces, 0.0)
			var angles := travel * Vector2(yaw, pitch)
			var expected := neutral * Transform3D(Basis(Vector3.DOWN, deg_to_rad(angles.x)) * Basis(Vector3.RIGHT, deg_to_rad(angles.y)), Vector3.ZERO)
			if not _require(flight._camera.global_transform.is_equal_approx(expected), "production gimbal reaches " + str(angles)):
				return
			var stem := "look-%s-%s" % ["left" if yaw < 0.0 else "right", "down" if pitch < 0.0 else "up"]
			var stopped := await _frame(dir, stem)
			if _failed:
				return
			var delta := _different(clear, stopped, FULL, 3.0 / 255.0)
			_require(delta > 0.015, dir + " picture changes at " + stem)
			row.clear_stops.append({yaw = angles.x, pitch = angles.y, changed_fraction = delta})


func _environment_only(flight: Flight) -> Image:
	var model: Node3D = flight._airplane.root
	var blur := flight.get_node_or_null("PropellerBlur") as Node3D
	var restore_blur := is_instance_valid(blur) and blur.visible
	model.hide()
	if restore_blur:
		blur.hide()
	var image := await _frame()
	model.show()
	if restore_blur:
		blur.show()
	return image


func _frame(dir := "", stem := "") -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if not _require(image != null and image.get_size() == SIZE, "missing 1080p GPU readback"):
		return null
	if not stem.is_empty():
		_require(image.save_png(dir.path_join(stem + ".png")) == OK, "write " + stem)
	return image


## Fraction of sampled readback pixels whose largest RGB channel change exceeds the tolerance.
func _different(a: Image, b: Image, region: Rect2i, threshold: float) -> float:
	var changed := 0
	var total := 0
	for y in range(region.position.y, region.end.y, 8):
		for x in range(region.position.x, region.end.x, 8):
			var d := a.get_pixel(x, y) - b.get_pixel(x, y)
			changed += int(maxf(absf(d.r), maxf(absf(d.g), absf(d.b))) > threshold)
			total += 1
	return float(changed) / float(total)


## A recreated part, a leaked cabin lining or a change in the exterior layer or material
## is a regression even when the affected geometry covers very few sampled pixels.
func _part_state(model: Node3D) -> Dictionary:
	var parts := {}
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		parts[part.get_instance_id()] = [part.layers, part.visible, part.cast_shadow, part.material_override]
	return parts


static func _rgb_delta(a: Color, b: Color) -> float:
	var d := a - b
	return maxf(absf(d.r), maxf(absf(d.g), absf(d.b)))


## A pixel belongs to the aircraft if hiding it changes the pixel in either exterior.
## Using the union catches both a lost part and a new occluder. The denominator and
## three-level threshold match the original full-frame restoration test.
func _exterior_pixels(before: Image, background_before: Image, after: Image, background_after: Image) -> Dictionary:
	const TOLERANCE := 3.0 / 255.0
	var before_pixels := 0
	var after_pixels := 0
	var changed := 0
	var total := 0
	for y in range(0, SIZE.y, 8):
		for x in range(0, SIZE.x, 8):
			var a := before.get_pixel(x, y)
			var b := after.get_pixel(x, y)
			var start := _rgb_delta(a, background_before.get_pixel(x, y)) > TOLERANCE
			var end := _rgb_delta(b, background_after.get_pixel(x, y)) > TOLERANCE
			before_pixels += int(start)
			after_pixels += int(end)
			changed += int((start or end) and _rgb_delta(a, b) > TOLERANCE)
			total += 1
	return {exterior_before_fraction = float(before_pixels) / total,
		exterior_aircraft_fraction = float(after_pixels) / total, exterior_change_fraction = float(changed) / total}
