## CAM-FPV-02e. Render the actual flight camera against the same frozen airborne pose.
## --out=<absolute evidence directory> [--aircraft=<one of the five stock IDs>].
## The default runs all five at local noon and midnight. Pixel checks read uncompressed
## GPU frames. The full-resolution PNGs are for visual inspection.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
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
var _case_errors := PackedStringArray()
var _comparison_environment: Environment

## The field-world ephemeris includes the Harvest Moon at local midnight at its reference field.
const NIGHT_WORLD := {"OPENRC_DATE": "2026-09-27", "OPENRC_TIME": "00:00", "OPENRC_TIME_SCALE": "0",
	"OPENRC_MOON": "real", "OPENRC_MOONLIGHT": "real", "OPENRC_NIGHT_LOOK": "eye"}
var _rows: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _require(condition: bool, reason: String) -> bool:
	if not condition:
		printerr("FAIL FPV capture ", reason)
		_case_errors.append(reason)
		_failed = true
	return condition


func _run() -> void:
	_check_material_snapshot()
	if _failed or "--material-snapshot-only" in OS.get_cmdline_user_args():
		if not _failed:
			print("FPV exterior material snapshot controls passed")
		quit(1 if _failed else 0)
		return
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
	var failed_cases := {}
	for id: String in AIRCRAFT:
		if not selected.is_empty() and id != selected:
			continue
		for phase: String in ["day", "night"]:
			_failed = false
			_case_errors.clear()
			await _case(id, phase)
			await process_frame
			if _failed:
				failed_cases[id + "/" + phase] = _case_errors.duplicate()
	var report_name := "metrics.json" if failed_cases.is_empty() else "partial-metrics.json"
	var report := FileAccess.open(_out.path_join(report_name), FileAccess.WRITE)
	if not _require(report != null, "cannot save the metric report"):
		quit(1)
		return
	report.store_string(JSON.stringify({viewport = [SIZE.x, SIZE.y], renderer = RenderingServer.get_current_rendering_method(),
		device = RenderingServer.get_video_adapter_name(), engine = Engine.get_version_info().string, cases = _rows,
		failed_cases = failed_cases}, "\t"))
	report.close()
	if not failed_cases.is_empty():
		printerr("FPV cockpit failed cases: ", JSON.stringify(failed_cases))
		quit(1)
		return
	print("FPV cockpit and tail pixels passed at 1920x1080: %d lighting cases" % _rows.size())
	quit()


func _case(id: String, phase: String) -> void:
	var dir := _out.path_join(id).path_join(phase)
	if not _require(DirAccess.make_dir_recursive_absolute(dir) == OK, "cannot create " + dir):
		return
	var flight := Flight.new()
	var args := PackedStringArray(["--aircraft=" + id, "--start=airborne", "--alt=45", "--view=closeup",
		"--physics-backend=gdscript_reference", "--engine_shadows=off", "--shadow=off", "--soundscape=off", "--smoke=off"])
	var saved_environment := {}
	if phase == "day":
		args.append_array(PackedStringArray(["--date=2026-03-20", "--time-of-day=12:00"]))
	else:
		# World.build reads field-world controls at startup. Restore the process environment
		# immediately after this activity has constructed its frozen solar/lunar sky.
		for key: String in NIGHT_WORLD:
			saved_environment[key] = OS.get_environment(key) if OS.has_environment(key) else null
			OS.set_environment(key, NIGHT_WORLD[key])
	flight.set_user_args(args)
	root.add_child(flight)
	for key: String in saved_environment:
		if saved_environment[key] == null:
			OS.unset_environment(key)
		else:
			OS.set_environment(key, saved_environment[key])
	if not _require(flight.startup_complete and flight.startup_error.is_empty() and is_instance_valid(flight.session)
			and flight.session.is_flyable() and root.get_camera_3d() == flight._camera, id + " flight startup"):
		flight.free()
		return
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	flight.set_overlays_visible(false)
	flight.session.input_enabled = false
	var sky: Dictionary = Atmosphere.state
	var elevation := float(flight._lighting.disc_elevation_deg) if phase == "day" else float(sky.get("sun_elevation_deg", NAN))
	var row := {aircraft = id, lighting = phase, sun_elevation_deg = elevation,
		manifest = flight._airplane.model_manifest_sha256, clear_stops = []}
	if phase == "night":
		row.moon_elevation_deg = float(sky.get("moon_elevation_deg", NAN))
		row.moon_illuminated = float(sky.get("moon_illuminated", NAN))
		if not _require(row.moon_elevation_deg > 0.0 and row.moon_illuminated > 0.9, id + "/night full moon above the field"):
			flight.free()
			return
	if not _require(elevation > 5.0 if phase == "day" else elevation < -18.0, id + "/" + phase + " solar elevation"):
		flight.free()
		return
	var pose := flight._pose_of(flight.session.sim.state)
	var surfaces: Dictionary = flight.session.surfaces()
	flight._render_pose(pose, surfaces, 0.0)
	# Sample the bare scene at this camera cut before retaining the visible frame.
	# In particular, Metal can finish updating a distant water reflection here.
	_comparison_environment = null
	var background_before := await _environment_only(flight)
	if _failed:
		flight.free()
		return
	row.environment_signal_fraction = _signal_fraction(background_before)
	if phase == "night" and row.environment_signal_fraction < 0.05:
		_comparison_environment = _neutral_environment()
		background_before = await _environment_only(flight)
	row.comparison_lighting = "simulation" if _comparison_environment == null else "neutral_ambient_control"
	var before := await _frame(dir, "exterior-before")
	var exterior_pose := flight._camera.global_transform
	var exterior_projection := flight._camera.get_camera_projection()
	var exterior_mask := flight._camera.cull_mask
	var exterior_parts := _part_state(flight._airplane.root)
	var exterior_bounds := _aircraft_bounds(flight)
	var control_dir := (_out.trim_suffix("/") + "-restoration").path_join(id).path_join(phase)
	if not _require(DirAccess.make_dir_recursive_absolute(control_dir) == OK, "create " + control_dir):
		flight.free()
		return
	row.restoration_control = "same_tick_aircraft_only"
	row.restoration_tick_before = flight.session.sim.tick
	var reference := await _isolated_aircraft(flight, control_dir, "before", true)
	if reference.has("warmup_draws"):
		row.exterior_reference_warmup_draws = reference.warmup_draws
		row.exterior_reference_cold_change_fraction = reference.cold_change_fraction
	var clear: Image
	if not _failed:
		clear = await _cockpit_glass(flight, pose, surfaces, dir, row)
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
			_check_exterior(flight, exterior_pose, exterior_projection, exterior_mask, exterior_parts)
			var bounds := exterior_bounds.merge(_aircraft_bounds(flight))
			row.exterior_projected_bounds = [bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y]
			var pixels := _exterior_pixels(before, background_before, after, background_after, bounds)
			row.merge(pixels)
			_require(pixels.exterior_before_fraction > 0.001 and pixels.exterior_aircraft_fraction > 0.001,
				"%s/%s visible aircraft in both field views %s" % [id, phase, pixels])
			var restored := await _isolated_aircraft(flight, control_dir, "after")
			row.restoration_tick_after = flight.session.sim.tick
			if not _failed:
				const TOLERANCE := 3.0 / 255.0
				row.exterior_control_aircraft_fraction = _different(reference.before, reference.empty, FULL, TOLERANCE)
				row.exterior_repeat_change_fraction = _different(reference.before, reference.repeat, FULL, TOLERANCE)
				row.exterior_change_fraction = _different(reference.before, restored.after, FULL, TOLERANCE)
				_require(row.restoration_tick_before == row.restoration_tick_after
					and row.exterior_control_aircraft_fraction > 0.001 and row.exterior_repeat_change_fraction < 0.001
					and row.exterior_change_fraction < 0.001, "%s/%s same-tick aircraft restoration %s" % [id, phase, row])
	# Exercise accepted camera input separately from the same-tick image comparison.
	# A real tick also advances the vehicle and its presentation clock.
	var restoration_failed := _failed
	_failed = false
	if clear != null and _require(flight.select_fpv_mount("cockpit") and flight._rig.set_view("fpv"), "re-enter cockpit"):
		flight._render_pose(pose, surfaces, 0.0)
		await _cockpit_travel(flight, pose, surfaces, clear, dir, row)
		if _require(flight._rig.set_view("closeup"), "return from gimbal travel"):
			flight._render_pose(pose, surfaces, 0.0)
			_check_exterior(flight, exterior_pose, exterior_projection, exterior_mask, exterior_parts)
			if not _failed:
				var moved := await _isolated_aircraft(flight, control_dir, "post-travel")
				if not _failed:
					row.exterior_post_travel_change_fraction = _different(reference.before, moved["post-travel"], FULL, 3.0 / 255.0)
					row.exterior_post_travel_tick = flight.session.sim.tick
	_failed = _failed or restoration_failed
	_rows.append(row)
	print("FPV cockpit pixels ", JSON.stringify(row))
	_comparison_environment = null
	flight.free()


func _check_exterior(flight: Flight, pose: Transform3D, projection: Projection, mask: int, parts: Dictionary) -> void:
	var camera := flight._camera
	_require(camera.global_transform.is_equal_approx(pose) and camera.get_camera_projection() == projection
		and camera.cull_mask == mask and _part_state(flight._airplane.root) == parts
		and not flight._cockpit_active, "exterior camera, FOV and aircraft layers restored")


func _cockpit_glass(flight: Flight, pose: Dictionary, surfaces: Dictionary, dir: String, row: Dictionary) -> Image:
	if not _require(flight.select_fpv_mount("cockpit") and flight._rig.set_view("fpv"), "select cockpit " + dir):
		return null
	flight._render_pose(pose, surfaces, 0.0)
	var mount := Cockpit.cockpit(flight._airplane)
	var neutral: Transform3D = flight._airplane.root.global_transform * mount.mount
	if not _require(flight._camera.global_transform.is_equal_approx(neutral) and flight._cockpit_active, "installed eye " + dir):
		return null
	var clear := await _frame(dir, "cockpit-clear")
	var background := await _environment_only(flight)
	if _failed:
		return null
	row.cockpit_structure_fraction = _different(clear, background, FULL, 3.0 / 255.0)
	row.windscreen_occluded_fraction = _different(clear, background, WINDSCREEN, 3.0 / 255.0)
	if not _require(row.cockpit_structure_fraction > 0.001 and row.windscreen_occluded_fraction < 0.75,
			"%s opaque cockpit structure and an open neutral windscreen %s" % [dir, row]):
		return null
	var settings: Dictionary = flight._gimbal_preferences.duplicate(true)
	settings.camera_cockpit_glass = "realistic"
	flight._apply_fpv_presentation(settings)
	var realistic := await _frame(dir, "cockpit-realistic")
	if _failed:
		return null
	row.realistic_glass_fraction = _different(clear, realistic, WINDSCREEN, 1.5 / 255.0)
	if not _require(row.realistic_glass_fraction > 0.001, "realistic glass changes the window " + dir):
		return null
	settings.camera_cockpit_glass = "clear"
	flight._apply_fpv_presentation(settings)
	return clear


func _cockpit_travel(flight: Flight, pose: Dictionary, surfaces: Dictionary, clear: Image, dir: String, row: Dictionary) -> void:
	var mount := Cockpit.cockpit(flight._airplane)
	var neutral: Transform3D = flight._airplane.root.global_transform * mount.mount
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
	var restore_model := model.visible
	model.hide()
	if restore_blur:
		blur.hide()
	var image := await _frame()
	model.visible = restore_model
	if restore_blur:
		blur.show()
	return image


## Isolate the aircraft against a uniform backdrop while preserving its original geometry,
## shaders, lights, camera projection and cull mask. Water and reflection updates in the
## field can otherwise resemble added or missing pixels through transparent materials.
func _isolated_aircraft(flight: Flight, dir: String, stem: String, baseline := false) -> Dictionary:
	var model: Node3D = flight._airplane.root
	var blur := flight.get_node_or_null("PropellerBlur") as Node3D
	var world_parts: Array[GeometryInstance3D] = []
	for node: GeometryInstance3D in flight.find_children("*", "GeometryInstance3D", true, false):
		if node.is_visible_in_tree() and node != model and not model.is_ancestor_of(node) and (blur == null or (
				node != blur and not blur.is_ancestor_of(node))):
			world_parts.append(node)
	# Collect before hiding anything, since some drawable field nodes parent other drawables.
	for part in world_parts:
		part.hide()
	var camera := flight._camera
	var previous := camera.environment
	camera.environment = _neutral_environment()
	var images := {}
	var cold: Image
	var warmup_draws := 0
	if baseline:
		var mask := camera.cull_mask
		camera.cull_mask = 0
		images["empty"] = await _readback()
		camera.cull_mask = mask
		# On Metal a cold Avanti exterior changed 49 samples after four draws without
		# moving the camera. Preserve that first draw and warm only the reference.
		cold = await _readback()
		warmup_draws = await _warm_reference()
	images[stem] = await _readback()
	if baseline:
		images["repeat"] = await _readback()
	camera.environment = previous
	for part in world_parts:
		part.show()
	for key: String in images:
		var image := images[key] as Image
		if image != null:
			_require(image.save_png(dir.path_join(key + ".png")) == OK, "write exterior control " + key)
	if cold != null and images[stem] != null:
		var cold_dir := (_out.trim_suffix("/") + "-diagnostics").path_join(dir.get_base_dir().get_file()).path_join(dir.get_file())
		if _require(DirAccess.make_dir_recursive_absolute(cold_dir) == OK, "create " + cold_dir):
			_require(cold.save_png(cold_dir.path_join("exterior-cold.png")) == OK, "write first exterior control")
		images.warmup_draws = warmup_draws
		images.cold_change_fraction = _different(cold, images[stem], FULL, 3.0 / 255.0)
	return images


## A new material/light combination can trigger a native draw pipeline and specializations.
## Observe eight quiet draws at the frozen pose; a perpetually compiling renderer fails the case.
func _warm_reference() -> int:
	var previous := _pipeline_compilations()
	var quiet := 0
	for draw in range(1, 121):
		await RenderingServer.frame_post_draw
		var current := _pipeline_compilations()
		quiet = quiet + 1 if current == previous else 0
		if quiet >= 8:
			return draw
		previous = current
	_require(false, "renderer did not settle before the exterior reference")
	return 120


func _pipeline_compilations() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)) + int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))


## Delivered images always use the game's own environment. A naturally dark field may
## need a separate illuminated measurement of the same materials and optical geometry.
func _frame(dir := "", stem := "") -> Image:
	if not stem.is_empty() or _comparison_environment == null:
		var actual := await _readback()
		if _failed:
			return null
		if not stem.is_empty():
			_require(actual.save_png(dir.path_join(stem + ".png")) == OK, "write " + stem)
		if _comparison_environment == null:
			return actual
	var camera := root.get_camera_3d()
	var previous := camera.environment
	camera.environment = _comparison_environment
	var control := await _readback()
	camera.environment = previous
	if control != null and not stem.is_empty():
		var control_root := _out.trim_suffix("/") + "-controls"
		var control_dir := control_root.path_join(dir.get_base_dir().get_file()).path_join(dir.get_file())
		if _require(DirAccess.make_dir_recursive_absolute(control_dir) == OK, "create " + control_dir):
			_require(control.save_png(control_dir.path_join(stem + ".png")) == OK, "write control " + stem)
	return control


func _readback() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if not _require(image != null and image.get_size() == SIZE, "missing 1080p GPU readback"):
		return null
	return image


## Count background pixels with enough signal for a small glass transmittance change.
## On the SDR midnight fixture all 2,304 windscreen samples were exactly black on M1.
func _signal_fraction(image: Image) -> float:
	var lit := 0
	var total := 0
	for y in range(0, SIZE.y, 8):
		for x in range(0, SIZE.x, 8):
			var c := image.get_pixel(x, y)
			lit += int(maxf(c.r, maxf(c.g, c.b)) > 32.0 / 255.0)
			total += 1
	return float(lit) / total


func _neutral_environment() -> Environment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.34, 0.46, 0.62)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 1.0
	environment.ambient_light_sky_contribution = 0.0
	return environment


## Fraction of sampled readback pixels whose largest RGB channel change exceeds the tolerance.
func _different(a: Image, b: Image, region: Rect2i, threshold: float) -> float:
	var changed := 0
	var total := 0
	for y in range(region.position.y, region.end.y, 8):
		for x in range(region.position.x, region.end.x, 8):
			changed += int(_rgb_delta(a.get_pixel(x, y), b.get_pixel(x, y)) > threshold)
			total += 1
	return float(changed) / float(total)


## A recreated part, a leaked cabin lining or a change in the exterior layer or material
## is a regression even when the affected geometry covers very few sampled pixels.
func _part_state(model: Node3D) -> Dictionary:
	var parts := {}
	var finishes := {}
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var materials := []
		_snapshot_material(part.material_override, finishes)
		_snapshot_material(part.material_overlay, finishes)
		if part.mesh != null:
			for surface in part.mesh.get_surface_count():
				var imported := part.mesh.surface_get_material(surface)
				var override := part.get_surface_override_material(surface)
				materials.append([imported, override])
				_snapshot_material(imported, finishes)
				_snapshot_material(override, finishes)
		parts[part.get_instance_id()] = [part.mesh, part.layers, part.visible, part.cast_shadow,
			part.material_override, part.material_overlay, materials]
	return {parts = parts, finishes = finishes}


## Snapshot authored aircraft materials once per instance. A shader's global world clock
## and the live rotor blur on the flight scene are separate from these exterior finishes.
func _snapshot_material(material: Material, finishes: Dictionary) -> void:
	if material == null or finishes.has(material):
		return
	var values := {}
	finishes[material] = values
	for entry: Dictionary in material.get_property_list():
		var key: StringName = entry.name
		if not (int(entry.usage) & PROPERTY_USAGE_STORAGE) or String(key).begins_with("metadata/"):
			continue
		var value: Variant = material.get(key)
		if value is Array or value is Dictionary:
			value = value.duplicate(true)
		values[key] = value.get_instance_id() if value is Resource else value
	if material is ShaderMaterial and material.shader != null:
		values.shader_code = material.shader.code
	_snapshot_material(material.next_pass, finishes)


## Exercise a hidden imported paint and a visible surface override, mutating the same
## resources in place. Restoring their authored properties must recover the original snapshot.
func _check_material_snapshot() -> void:
	var model := Node3D.new()
	var part := MeshInstance3D.new()
	model.add_child(part)
	var mesh := BoxMesh.new()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color.WHITE
	mesh.material = paint
	part.mesh = mesh
	var glass := ShaderMaterial.new()
	glass.shader = Cockpit.GlassShader
	glass.set_shader_parameter("strength", 0.25)
	part.set_surface_override_material(0, glass)
	var original := _part_state(model)
	paint.albedo_color = Color.RED
	_require(_part_state(model) != original, "detect in-place imported paint mutation")
	paint.albedo_color = Color.WHITE
	glass.set_shader_parameter("strength", 0.75)
	_require(_part_state(model) != original, "detect in-place glazing parameter mutation")
	glass.set_shader_parameter("strength", 0.25)
	_require(_part_state(model) == original, "recover restored material values")
	model.free()


## A distant reflection probe can change between paired frames. Only the aircraft
## and propeller can contribute within their projected mesh bounds in either exterior.
func _aircraft_bounds(flight: Flight) -> Rect2i:
	var camera := flight._camera
	var parts: Array[Node] = flight._airplane.root.find_children("*", "MeshInstance3D", true, false)
	var prop := flight.get_node_or_null("PropellerBlur")
	if prop != null:
		if prop is MeshInstance3D:
			parts.append(prop)
		parts.append_array(prop.find_children("*", "MeshInstance3D", true, false))
	var projected := Rect2()
	var has_point := false
	for node: Node in parts:
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree() or not (mesh.layers & camera.cull_mask):
			continue
		var box := mesh.get_aabb()
		for i in 8:
			var corner := mesh.global_transform * box.get_endpoint(i)
			if -camera.to_local(corner).z <= camera.near:
				return FULL # A near-plane crossing cannot be safely clamped from corners.
			var pixel := camera.unproject_position(corner)
			projected = projected.expand(pixel) if has_point else Rect2(pixel, Vector2.ZERO)
			has_point = true
	if not has_point:
		return Rect2i()
	# One sample of padding includes antialiasing and endpoint rounding.
	var lo := Vector2i(projected.position.floor()) - Vector2i(8, 8)
	var hi := Vector2i(projected.end.ceil()) + Vector2i(8, 8)
	return FULL.intersection(Rect2i(lo, hi - lo))


static func _rgb_delta(a: Color, b: Color) -> float:
	# Compare decoded 8-bit SDR samples exactly, including values three levels apart.
	return maxi(absi(a.r8 - b.r8), maxi(absi(a.g8 - b.g8), absi(a.b8 - b.b8))) / 255.0


## A pixel belongs to the aircraft if hiding it changes the pixel in either exterior.
## Using the union catches both a lost part and a new occluder. The denominator and
## three-level threshold match the original full-frame restoration test.
func _exterior_pixels(before: Image, background_before: Image, after: Image, background_after: Image,
		bounds: Rect2i) -> Dictionary:
	const TOLERANCE := 3.0 / 255.0
	var before_pixels := 0
	var after_pixels := 0
	var changed := 0
	var total := 0
	for y in range(0, SIZE.y, 8):
		for x in range(0, SIZE.x, 8):
			total += 1
			if not bounds.has_point(Vector2i(x, y)):
				continue
			var a := before.get_pixel(x, y)
			var b := after.get_pixel(x, y)
			var start := _rgb_delta(a, background_before.get_pixel(x, y)) > TOLERANCE
			var end := _rgb_delta(b, background_after.get_pixel(x, y)) > TOLERANCE
			before_pixels += int(start)
			after_pixels += int(end)
			changed += int((start or end) and _rgb_delta(a, b) > TOLERANCE)
	return {exterior_before_fraction = float(before_pixels) / total,
		exterior_aircraft_fraction = float(after_pixels) / total, exterior_world_change_fraction = float(changed) / total}
