extends SceneTree
## FW-35: replay one presentation trajectory over the club runway at two hours.
## Keep the pilot's view, sky, ground, field lights and exposure identical for OFF/ON.

const World := preload("res://render/world/world.gd")
const Airplane := preload("res://render/airplane.gd")
const Field := preload("res://render/field.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Config := preload("res://environment/time_of_day_config.gd")
const TOD := preload("res://render/time_of_day_lighting.gd")
const SIZE := Vector2i(1920, 1080)
const STATIONS := [40, 20, 10, 5, 2]
const RECEIVER := Vector3(32, 0, -15)
const DT := 1.0 / 240.0
const SPEED := 12.0

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("Landing approach pixels skipped on a headless display")
		quit()
		return
	var loaded := FieldLoader.load_from()
	_check("club field loads", loaded.ok)
	if loaded.ok:
		for preset: String in ["blue_hour", "night"]:
			await _approach(loaded.field, preset, false, "auto")
			await _approach(loaded.field, preset, true, "auto")
		await _approach(loaded.field, "night", false, "off")
		await _approach(loaded.field, "night", false, "off", Airplane.TIMBER_ID)
		await _approach(loaded.field, "night", false, "off", Airplane.STIK_ID, "fitted")
	print("Landing approach pixels: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _build_approach(field: Dictionary, preset: String, fixed_sdr: bool, activation: String, aircraft_id: String, installation: String) -> Dictionary:
	var view := SubViewport.new()
	view.size = SIZE
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(view)
	var holder := Node3D.new()
	view.add_child(holder)
	var conditions := World.Conditions.resolve(PackedStringArray(["--time_of_day=" + preset, "--time_scale=0"]))
	var snapshot := {}
	if fixed_sdr:
		var when: Dictionary = conditions.when
		var config := Config.defaults()
		config.mode = "astronomical"
		config.date = "%04d-%02d-%02d" % [when.year, when.month, when.day]
		config.latitude_deg = when.latitude_deg
		config.longitude_deg = when.longitude_deg
		config.utc_offset_minutes = roundi(60.0 * float(when.utc_offset_h))
		config.local_seconds = posmod(roundi(3600.0 * float(when.hour)), 86400)
		snapshot = TOD.snapshot(config)
	var built := World.build(holder, field, _runway.bind(holder, field, snapshot), conditions, snapshot,
		{"field_lighting": "club", "field_activation": activation, "campfire": false})
	var env: Environment = built.environment
	var camera := Camera3D.new()
	camera.fov = 55.0
	holder.add_child(camera)
	camera.position = Vector3(0, field.pilot.eye_height, 0)
	camera.current = true
	var model := Airplane.build(aircraft_id)
	if model.is_empty():
		_check(aircraft_id + " is admitted", false)
		view.queue_free()
		return {}
	var aircraft: Node3D = model.root
	holder.add_child(aircraft)
	aircraft.rotation.y = PI / 2.0 # fly west, along the runway
	var kit := World.AircraftLights.attach(aircraft, {}, installation)
	World.AircraftLights.set_mode(kit, "all")
	var primary := kit.get_node_or_null("landing_light") as SpotLight3D
	if primary == null:
		_check(aircraft_id + " has a mounted " + installation + " landing beam", false)
		view.queue_free()
		return {}
	var beams: Array[SpotLight3D] = [primary]
	if kit.has_node("landing_light_right"):
		beams.append(kit.get_node("landing_light_right") as SpotLight3D)
	_check("expected installed beam count", beams.size() == (2 if aircraft_id == Airplane.TIMBER_ID else 1))
	var aperture_offset := Vector3.ZERO
	for beam in beams: aperture_offset += beam.global_position - aircraft.global_position
	aperture_offset /= beams.size()
	return {view = view, camera = camera, aircraft = aircraft, environment = env, beams = beams,
		aperture_offset = aperture_offset, snapshot = snapshot}


func _present(run: Dictionary, tick: int) -> float:
	var distance := 40.0 - SPEED * tick * DT
	var aircraft: Node3D = run.aircraft
	var camera: Camera3D = run.camera
	aircraft.position = RECEIVER + Vector3(distance, distance * tan(deg_to_rad(6.0)), 0) - Vector3(run.aperture_offset)
	camera.look_at(aircraft.position)
	World.update(run.environment, tick * DT, Vector3.ZERO, aircraft.position, camera)
	return distance


func _approach(field: Dictionary, preset: String, fixed_sdr: bool, activation: String, aircraft_id := Airplane.STIK_ID, installation := "legacy") -> void:
	var run := _build_approach(field, preset, fixed_sdr, activation, aircraft_id, installation)
	if run.is_empty(): return
	var view: SubViewport = run.view
	var camera: Camera3D = run.camera
	var aircraft: Node3D = run.aircraft
	var env: Environment = run.environment
	var beams: Array[SpotLight3D] = run.beams
	var primary := beams[0]
	var snapshot: Dictionary = run.snapshot
	# Keep the actual installation and host transforms. Exclude the airframe and optics from the
	# measurement camera so a lens, a halo or a wing crossing the runway cannot masquerade as spill.
	for mesh: Node in aircraft.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).layers = 1 << 19
	camera.set_cull_mask_value(20, false)
	var footprint := {}
	var rows := []
	var start_exposure := 0.0
	var max_resolved_range := 0
	# 0.05 m per accepted tick. Step presentation at 60 Hz; sample the same five ticks in every run.
	for tick in range(0, 761, 4):
		var distance := _present(run, tick)
		if tick == 0: start_exposure = env.tonemap_exposure
		if not roundi(distance) in STATIONS or absf(distance - roundi(distance)) > 0.00001: continue
		var pixel := Vector2i(camera.unproject_position(RECEIVER))
		_check("runway sample is in the pilot view", camera.is_position_in_frustum(RECEIVER)
			and Rect2i(Vector2i.ZERO, SIZE).encloses(Rect2i(pixel - Vector2i.ONE, Vector2i(3, 3))))
		var exposure := env.tonemap_exposure
		for beam in beams: beam.hide()
		var off_image := await _frame(view)
		var repeat_image := await _frame(view)
		for beam in beams: beam.show()
		var on_image := await _frame(view)
		if off_image == null or repeat_image == null or on_image == null: break
		var dark := _red_patch(off_image, pixel)
		var repeated := _red_patch(repeat_image, pixel)
		var lit := _red_patch(on_image, pixel)
		if tick == 760:
			footprint = _near_footprint(camera, off_image, on_image)
			_check("near-field runway area is measurable and free of new clipping",
				footprint.pixels > 100 and footprint.newly_clipped == 0)
		var delta := lit - dark
		var noise := absf(repeated - dark)
		var resolved := delta > maxf(1.0, noise * 2.0)
		if resolved: max_resolved_range = maxi(max_resolved_range, roundi(distance))
		_check("power and eye remain fixed during paired readbacks", is_equal_approx(exposure, env.tonemap_exposure)
			and beams.all(func(beam: SpotLight3D) -> bool: return is_equal_approx(beam.light_energy, World.AircraftLights.LANDING_ENERGY / beams.size())))
		rows.append({"tick": tick, "horizontal_m": roundi(distance), "exposure": exposure,
			"off_red_code": dark, "on_red_code": lit, "noise_codes": noise})
	_check("complete approach has five measurements at the same runway patch", rows.size() == STATIONS.size())
	if fixed_sdr:
		_check("selector uses its fixed exposure", is_equal_approx(env.tonemap_exposure, float(snapshot.exposure)))
	else:
		_check("astronomical sky supplies an adapted eye", start_exposure > 1.0)
	if not fixed_sdr and activation == "off":
		_check("night beam resolves on turf with the field off", max_resolved_range >= 5)
	print("APPROACH ", JSON.stringify({"sky": preset, "aircraft": aircraft_id, "installation": installation,
		"beam_elevation_deg": rad_to_deg(asin(clampf(-primary.global_basis.z.normalized().y, -1.0, 1.0))),
		"near_footprint": footprint, "exposure_route": "fixed_sdr" if fixed_sdr else "adaptive",
		"field_activation": activation, "max_resolved_tested_m": max_resolved_range, "samples": rows}))
	view.queue_free()
	await process_frame


func _runway(holder: Node3D, field: Dictionary, snapshot: Dictionary) -> void:
	# Run exactly the ground stages used by flight. Trees and buildings are outside this fixture.
	var context := Field._BuildContext.new(field, snapshot, [])
	Field._build_ground_setup(context)
	for surface: Dictionary in field.surfaces:
		Field._build_ground_surface(context, surface)
	_check("default runway is painted on the consolidated turf", context.result.get_meta("surfaces_consolidated"))
	holder.add_child(context.result)


func _frame(view: SubViewport, raw := false) -> Image:
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	# Move subsequent scene and viewport operations out of the renderer's post-draw callback.
	await process_frame
	if img == null or img.get_size() != SIZE:
		_check("complete GPU readback", false)
		return null
	if view.use_hdr_2d and not raw: return World.ViewportColor.display_image(img, true)
	return img


func _red_patch(image: Image, center: Vector2i) -> float:
	var sum := 0
	for y in range(-1, 2):
		for x in range(-1, 2):
			sum += image.get_pixelv(center + Vector2i(x, y)).r8
	return sum / 9.0


## All visible pixels in a 12 x 10 m patch around the final approach footprint, including the
## ground directly below the light. Count a clipped channel only when the beam drove it to 255.
func _near_footprint(camera: Camera3D, dark: Image, lit: Image) -> Dictionary:
	var pixels := 0
	var newly_clipped := 0
	var peak := 0
	var peak_gain := 0
	for point: Vector2i in _near_pixels(camera):
		var before := dark.get_pixelv(point)
		var after := lit.get_pixelv(point)
		pixels += 1
		peak = maxi(peak, maxi(after.r8, maxi(after.g8, after.b8)))
		peak_gain = maxi(peak_gain, after.r8 - before.r8)
		if (after.r8 == 255 and before.r8 < 255) or (after.g8 == 255 and before.g8 < 255) or (after.b8 == 255 and before.b8 < 255):
			newly_clipped += 1
	return {"pixels": pixels, "newly_clipped": newly_clipped, "peak_code": peak, "peak_red_gain": peak_gain}


func _near_pixels(camera: Camera3D) -> Array[Vector2i]:
	var polygon := PackedVector2Array()
	for offset: Vector2 in [Vector2(-8, -5), Vector2(4, -5), Vector2(4, 5), Vector2(-8, 5)]:
		polygon.append(camera.unproject_position(RECEIVER + Vector3(offset.x, 0, offset.y)))
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon: bounds = bounds.expand(point)
	var rect := Rect2i(bounds.grow(1)).intersection(Rect2i(Vector2i.ZERO, SIZE))
	var samples: Array[Vector2i] = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if not Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), polygon): continue
			samples.append(Vector2i(x, y))
	return samples


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
