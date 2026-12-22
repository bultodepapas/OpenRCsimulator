## VQ-04b-S09 / S11d. Compare one sun ray on stock Stik film, runway and blades.
## The single-light reference is isolated to ONE visible receiver at a time.
## --film enables the experimental receiver. --require-wing rejects missing reception.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const Ground := preload("res://render/ground.gd")
const NearGrass := preload("res://render/near_grass.gd")
const Stik := preload("res://aircraft/ugly_stik_model.gd")
const Film := preload("res://render/weather/stik_cloud_film.gd")
const Spec := preload("res://spec.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const SIZE := Vector2i(320, 180)
const STRIP := Vector3(0.0, 0.0, -Spec.RUNWAY.center_north)
const ENERGY := 0.85
const PIXEL_TOLERANCE := 1.0 # Mean absolute error in 8-bit levels on sun-responsive pixels.

var target: SubViewport
var camera: Camera3D
var sun: DirectionalLight3D
var lamp: OmniLight3D
var lighting := Spec.ATMOSPHERE.duplicate()
var sky: Environment
var failures := 0
var output := ""
var missing_wing := false
var film: Film
var panel: MeshInstance3D
var paint: StandardMaterial3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Sunbreak receivers require a renderer")
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
			if not output.is_absolute_path() or DirAccess.dir_exists_absolute(output) \
					or DirAccess.make_dir_recursive_absolute(output) != OK:
				printerr("Expected a new absolute output directory")
				quit(2)
				return
	var fair := SkyConfig.for_preset("fair_cumulus")
	fair.motion = "aloft"
	fair.wind_aloft_speed_mps = 20.0
	fair.wind_aloft_from_deg = 90.0
	if not Atmosphere.configure_appearance(fair):
		quit(1)
		return
	sky = Atmosphere.environment()
	lighting.sun_azimuth_deg = 90.0
	lighting.sun_elevation_deg = 30.0
	Atmosphere.ShadowSettings.apply({shadow_cloud = "on"})
	_build_stage()
	var ground := Ground.grass_material(lighting)
	var field := MeshInstance3D.new()
	field.mesh = PlaneMesh.new()
	field.material_override = Ground.surface_material(ground, "runway", Vector2(STRIP.x, STRIP.z),
		Vector2(Spec.RUNWAY.length_east_west, Spec.RUNWAY.width_north_south) * 0.5)
	field.position = STRIP
	target.add_child(field)
	# Use the field builder's own material and a single clump. No blades are planted on the real runway.
	var grass := NearGrass.build({pilot = {north = 0, east = 0}, surfaces = []}, ground)
	var blades := MeshInstance3D.new()
	blades.mesh = NearGrass.clump_mesh()
	blades.material_override = grass.get_meta("lighting_material")
	grass.free()
	blades.position = STRIP
	target.add_child(blades)
	var builder: Script = load("res://render/airplane.gd") if OS.get_cmdline_user_args().has("--flight-builder") else Stik
	var aircraft: Node3D = builder.build().root
	target.add_child(aircraft)
	panel = aircraft.get_node("wing_frame_right/wing_right_0") as MeshInstance3D
	paint = panel.get_active_material(0) as StandardMaterial3D
	_check(paint != null and paint.albedo_texture != null and paint.normal_enabled and paint.normal_texture != null,
		"Expected the Classic Red film and its normal map")
	var point := _paint_point(panel)
	var ray := Atmosphere.sun_direction(lighting)
	aircraft.position = STRIP + ray * (10.0 / ray.y) - point
	var wing := _paint_point(panel)
	var intercept := wing - ray * (wing.y / ray.y)
	_check(intercept.distance_to(STRIP) < 0.0001 and absf(wing.x - STRIP.x - 17.320508) < 0.0001,
		"Painted triangle misses the sun-ray intercept")
	# Fixed crossing, sampled on both sides of the one-second radiance update.
	var samples := _crossing(wing)
	_check(samples[0].transmission < 0.88 and samples[1].error > 0.04 and samples[2].transmission == 1.0,
		"Expected shade, a discriminating edge and clear sky")
	print("Sun ray wing=", wing, " intercept=", intercept, " samples=", samples)
	for node: Node3D in [aircraft, field, blades]:
		node.hide()
	if OS.get_cmdline_user_args().has("--film"):
		film = Film.new()
		target.add_child(film)
		film.bind(aircraft, sun, fair.preset, lighting)
		_check(film.material != null and panel.get_active_material(0) == film.material
			and film.material.get_shader_parameter("film") == paint.albedo_texture
			and film.material.get_shader_parameter("relief") == paint.normal_texture, "Film binding failed")
	await _compare("wing", aircraft, wing, 0.36, samples)
	if film != null:
		await _check_wing_lighting(aircraft, wing, samples[0])
	await _compare("runway", field, STRIP, 0.36, samples)
	await _compare("blades", blades, STRIP, 0.21, samples)
	target.free()
	if missing_wing:
		print("Stock painted wing has no spatial reception")
		_check(film == null and not OS.get_cmdline_user_args().has("--require-wing"), "Missing wing reception")
	print("Sunbreak receiver reference ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)


func _build_stage() -> void:
	lamp = OmniLight3D.new()
	sun = DirectionalLight3D.new()
	camera = Camera3D.new()
	target = SubViewport.new()
	target.size = SIZE
	target.own_world_3d = true
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(target)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color(0.35, 0.4, 0.5)
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	target.add_child(camera)
	sun.basis = Basis.looking_at(-Atmosphere.sun_direction(lighting), Vector3.UP)
	target.add_child(sun)
	lamp.light_color = Color(1.0, 0.75, 0.55)
	lamp.light_energy = 0.08
	target.add_child(lamp)


func _paint_point(mesh: MeshInstance3D) -> Vector3:
	# Pick a point on the upper film, away from the wing root and hinge gap.
	var origin := mesh.to_global(Vector3(0.31, 1.0, 0.11))
	var vertices := mesh.mesh.get_faces()
	var best := Vector3(0, -INF, 0)
	for i in range(0, vertices.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, Vector3.DOWN,
			mesh.to_global(vertices[i]), mesh.to_global(vertices[i + 1]), mesh.to_global(vertices[i + 2]))
		if hit != null and hit.y > best.y:
			best = hit
	if not best.is_finite():
		_check(false, "Missing wing triangle")
		return Vector3.ZERO
	return best


func _crossing(wing: Vector3) -> Array:
	var samples := []
	for seconds in [766.0, 767.5, 769.0]:
		Atmosphere.update_clouds(sky, seconds)
		var t := Atmosphere.cloud_sunlight(wing, lighting)
		var vertical := Atmosphere.cloud_sunlight(Vector3(wing.x, 0, wing.z), lighting)
		samples.append({seconds = seconds, transmission = t, error = vertical - t})
	return samples


func _compare(label: String, node: Node3D, point: Vector3, width: float, samples: Array) -> void:
	node.show()
	camera.size = width
	camera.position = point + Vector3.UP
	camera.look_at(point, Vector3.FORWARD)
	lamp.position = point + Vector3(0.15, 0.6, 0.0)
	# An unmodulated reference, a fill-only control and the production path.
	var full := await _frame(label + "_full", false, 1.0)
	var fill := await _frame(label + "_fill", false, 0.0)
	lamp.visible = false
	var ambient := await _frame("", false, 0.0)
	_check(ambient.get_data() != fill.get_data(), label + " lamp has no effect")
	lamp.visible = true
	var phases := ["shade", "edge", "clear"]
	var unshaded := 0
	var first_fill: Image
	for i in samples.size():
		var sample: Dictionary = samples[i]
		# The light-only controls disable the spatial field, including its CPU mirror.
		Atmosphere.ShadowSettings.apply({shadow_cloud = "on"})
		Atmosphere.update_clouds(sky, sample.seconds)
		var t: float = sample.transmission
		_check(absf(Atmosphere.cloud_sunlight(STRIP, lighting) - t) < 0.0001, label + " ray mismatch")
		var name: String = label + "_" + phases[i]
		var reference := await _frame(name + "_reference", false, t)
		var actual := await _frame(name, true, 1.0)
		if node is MeshInstance3D or film != null:
			var material := (node as MeshInstance3D).material_override as ShaderMaterial if node is MeshInstance3D else film.material
			print(name, " cached=", material.get_shader_parameter("cloud_shadow_map_enabled") == true
				and material.get_shader_parameter("cloud_shadow_map_ground_enabled") == true
				and material.get_shader_parameter("cloud_shadow_map_seed") == material.get_shader_parameter("appearance_shadow_seed"))
		var zero := await _frame(name + "_zero", true, 0.0)
		if label == "wing" and film != null:
			if first_fill == null:
				first_fill = zero
				_check_fill(fill, zero, "Lamp and ambient")
			_check(first_fill.get_data() == zero.get_data(), name + " cloud motion changed fill")
		else:
			_check(fill.get_data() == zero.get_data(), name + " changed lamp or ambient without a solar beam")
		var errors := _measure(full, fill, reference, actual)
		print(name, " sun pixels=", errors.x, " reference error=", errors.y, " full error=", errors.z)
		_check(errors.x >= 100, name + " has too few lit pixels")
		if phases[i] == "clear":
			_check(errors.z <= PIXEL_TOLERANCE, name + " changed the unblocked patch")
		else:
			if phases[i] == "edge":
				var wrong := await _frame(name + "_vertical", false, t + sample.error)
				var displaced := _measure(full, fill, reference, wrong)
				print(label, " vertical error=", displaced.y)
				_check(displaced.y > PIXEL_TOLERANCE, name + " insensitive to a vertical lookup")
			if label == "wing" and errors.z == 0.0 and errors.y > PIXEL_TOLERANCE:
				unshaded += 1
			else:
				_check(errors.y <= PIXEL_TOLERANCE and errors.z > PIXEL_TOLERANCE, name + " direct shade mismatch")
	if label == "wing":
		_check(unshaded in [0, 2], "Intermittent wing reception")
		missing_wing = unshaded == 2
	node.hide()


func _check_wing_lighting(aircraft: Node3D, wing: Vector3, shade: Dictionary) -> void:
	aircraft.show()
	Atmosphere.update_clouds(sky, shade.seconds)
	camera.position = wing + sun.basis.z.reflect(Vector3.UP)
	camera.look_at(wing, Vector3.FORWARD)
	var original_specular := sun.light_specular
	var shaded := await _frame("film_shaded", false, shade.transmission)
	sun.light_specular = 0.0
	var diffuse := await _frame("film_diffuse", false, shade.transmission)
	var film_diffuse := await _frame("", true, 1.0)
	sun.light_specular = original_specular
	var glossy := await _frame("film_glossy", true, 1.0)
	# Select pixels where the stock specular response is visible, including the leading edge.
	var highlight := _measure(shaded, diffuse, shaded, glossy)
	var matte := _measure(shaded, diffuse, diffuse, film_diffuse)
	print("Film highlight pixels=", highlight.x, " error=", highlight.y, " diffuse error=", matte.y)
	_check(highlight.x >= 10 and highlight.y <= PIXEL_TOLERANCE and matte.y <= PIXEL_TOLERANCE,
		"Gloss or diffuse lighting changed at the highlight")
	# Keep the strongest reflection below clipping and include all channels, even at the silhouette.
	lamp.hide()
	camera.environment.ambient_light_energy = 0.0
	for view in ["aligned", "grazing"]:
		if view == "grazing":
			camera.position = wing + Vector3(-1.0, 0.15, 0.0)
			camera.look_at(wing, Vector3.FORWARD)
		var control := await _frame(view + "_stock", false, shade.transmission, 0.02)
		var result := await _frame(view + "_film", true, 1.0, 0.02)
		_check_reflection(view, control, result)
	camera.environment.ambient_light_energy = 1.0
	lamp.show()
	camera.position = wing + Vector3.UP
	camera.look_at(wing, Vector3.FORWARD)
	var other := DirectionalLight3D.new()
	# Close enough to fool a loose dot-product match, but still a distinct source.
	other.basis = sun.basis.rotated(Vector3.UP, deg_to_rad(0.5))
	other.light_energy = 0.4
	target.add_child(other)
	var fill := await _frame("other_stock", false, 0.0)
	var other_only := await _frame("other_film", true, 0.0)
	_check_fill(fill, other_only, "Other directional")
	Atmosphere.update_clouds(sky, 769.0)
	var other_clear := await _frame("other_clear", true, 0.0)
	_check(other_only.get_data() == other_clear.get_data(), "Cloud motion dimmed another directional light")
	Atmosphere.update_clouds(sky, shade.seconds)
	other.free()
	# Put a small caster between the wing and the sun. Removing it must change the image.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 3.0
	sun.shadow_enabled = true
	camera.far = 4.0
	var clear := await _frame("wing_unblocked", false, shade.transmission)
	var blocker := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.075, 0.02, 0.08)
	blocker.mesh = box
	blocker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	blocker.position = wing + sun.basis.z * 0.12
	target.add_child(blocker)
	var blocked := await _frame("wing_blocked_reference", false, shade.transmission)
	var actual := await _frame("wing_blocked", true, 1.0)
	var shadow := _measure(clear, blocked, blocked, actual)
	print("Film shadowed pixels=", shadow.x, " error=", shadow.y)
	_check(shadow.x >= 100 and shadow.y <= PIXEL_TOLERANCE, "Missing or incorrect native occlusion")
	blocker.free()
	sun.shadow_enabled = false
	aircraft.hide()


func _check_fill(stock: Image, candidate: Image, label: String) -> void:
	# Bound the change of shading model independently of cloud motion, including dark pixels.
	var baseline := stock.get_data()
	var result := candidate.get_data()
	var peak := 0
	var changed := 0
	for i in baseline.size():
		if baseline[i] != result[i]:
			changed += 1
			peak = maxi(peak, absi(baseline[i] - result[i]))
	print(label, " changed bytes=", changed, " peak=", peak)
	_check(peak <= 1, label + " changed by more than one 8-bit level")


func _check_reflection(view: String, stock: Image, candidate: Image) -> void:
	var peak := 0
	var error := 0
	for y in range(SIZE.y / 4, SIZE.y * 3 / 4):
		for x in range(SIZE.x / 4, SIZE.x * 3 / 4):
			var a := stock.get_pixel(x, y)
			var b := candidate.get_pixel(x, y)
			peak = maxi(peak, maxi(a.r8, maxi(a.g8, a.b8)))
			error = maxi(error, maxi(absi(a.r8 - b.r8), maxi(absi(a.g8 - b.g8), absi(a.b8 - b.b8))))
	print("Film ", view, " peak=", peak, " maximum error=", error)
	_check(peak > 20 and peak < 250 and error <= 4, view + " reflection missing, clipped or displaced")


func _frame(label: String, spatial: bool, fraction: float, energy := ENERGY) -> Image:
	# Never attenuate the light and enable material shade at the same time.
	Atmosphere.ShadowSettings.apply({shadow_cloud = "on" if spatial else "off"})
	if film != null and panel.is_visible_in_tree():
		_check(panel.get_active_material(0) == (film.material if spatial else paint), "Wrong wing control")
	sun.light_energy = energy * fraction
	for frame in 2:
		await RenderingServer.frame_post_draw
	var image := target.get_texture().get_image()
	if image == null or image.get_size() != SIZE:
		_check(false, "Missing readback")
		return Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	if not output.is_empty() and not label.is_empty():
		_check(image.save_png(output.path_join(label + ".png")) == OK, "Could not save " + label)
	return image


func _measure(full: Image, fill: Image, reference: Image, actual: Image) -> Vector3:
	# Compare like-for-like rendered pixels, never infer linear transmission from display RGB.
	var count := 0
	var reference_error := 0.0
	var full_error := 0.0
	for y in range(SIZE.y / 4, SIZE.y * 3 / 4):
		for x in range(SIZE.x / 4, SIZE.x * 3 / 4):
			var a := full.get_pixel(x, y)
			var b := fill.get_pixel(x, y)
			var channel := Vector3(a.r - b.r, a.g - b.g, a.b - b.b).max_axis_index()
			if a[channel] - b[channel] < 0.08 or a[channel] > 0.98:
				continue
			count += 1
			var value: float = actual.get_pixel(x, y)[channel]
			reference_error += absf(value - reference.get_pixel(x, y)[channel])
			full_error += absf(value - a[channel])
	var scale := 255.0 / maxi(count, 1)
	return Vector3(count, reference_error * scale, full_error * scale)


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		printerr(reason)
