## E.2. Measure a real fitted spill on an isolated matte card. Only the test
## barrier enters the TLAS. Submit the fitted axis directly as in the N3 probe.
extends SceneTree

const Airplane := preload("res://render/airplane.gd")
const Rig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Shadows := preload("res://render/shadow_settings.gd")
const Clock := preload("res://render/shader_clock.gd")
const Exposure := preload("res://render/world/exposure.gd")
const Controller := preload("res://render/ray_tracing/controller.gd")
const Lights := preload("res://render/ray_tracing/light_selection.gd")
const SIZE := Vector2i(1920, 1080)
const CARD_LAYER := 1 << 17
const NIGHT := 1000.0
const MIN_BLUE := 0.01
const MAX_LEAK := 0.05

var _report := {step = "E.2 fitted strip receiver", aircraft = {}, ok = false}
var _out := ""


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
	if _out.is_empty() or FileAccess.file_exists(_out):
		printerr("Expected a fresh receiver output")
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.engine = Engine.get_version_info().string
	_report.driver = RenderingServer.get_current_rendering_driver_name()
	_report.renderer = RenderingServer.get_current_rendering_method()
	_report.exposure = NIGHT
	if not RenderingServer.has_method(&"openrc_rt_set_light_sources") or not RenderingServer.call(&"openrc_rt_get_status").get("light_strips", false):
		_report.error = "Requires private strip API"
	else:
		OS.set_environment("OPENRC_RT_LIGHT_REPORT", "1")
		RenderingServer.call(&"openrc_rt_set_debug_flags", 1)
		Clock.register()
		Exposure.set_value(NIGHT)
		Policy.apply({"aircraft_lighting_quality": "high"})
		Shadows.apply({"shadow_technique": "off"})
		root.msaa_3d = Viewport.MSAA_4X
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.BLACK
		env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure = NIGHT
		root.get_world_3d().environment = env
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
		_report.ok = true
		for id: String in [Airplane.STIK_ID, Airplane.EXTRA_ID]:
			var row := await _aircraft(id)
			_report.aircraft[id] = row
			_report.ok = _report.ok and row.ok
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
		RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
		RenderingServer.force_sync()
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		printerr("Cannot save ", _out)
		quit(1)
		return
	file.store_string(JSON.stringify(_report, "\t") + "\n")
	file.close()
	print("E.2 receiver complete ", JSON.stringify(_report))
	quit(0 if _report.ok else 1)


func _aircraft(id: String) -> Dictionary:
	var aircraft := Airplane.build(id).get("root") as Node3D
	if aircraft == null:
		return {ok = false, error = "Missing model"}
	root.add_child(aircraft)
	var profile := Profile.preset("custom")
	profile.version = 2
	profile["installation"] = "fitted"
	profile.brightness = 1.0
	for zone: Dictionary in profile.zones:
		zone.enabled = zone.id == "strip_left"
		if zone.enabled:
			zone.pattern.id = "steady"
			zone.pattern.palette = ["#0000FF"]
			zone.brightness = 1.0
			zone.reactive = {"source": "none", "gain": 0.0}
	var rig := Rig.new()
	var result := rig.configure(aircraft, profile)
	var row := {ok = false, configuration = result}
	if result.ok:
		rig.set_mode("all")
		rig.advance(0.5, {"effects_allowed": false, "distance_m": 0.0, "exposure": NIGHT})
		var spill := rig.get_kit().get_node_or_null("strip_left/strip_spill_left") as SpotLight3D
		if spill == null or not spill.is_visible_in_tree() or spill.shadow_enabled:
			row.error = "Missing or raster-shadowed fitted spill"
		else:
			await _measure(spill, row)
	rig.dispose()
	rig.free()
	aircraft.free()
	await process_frame
	return row


func _measure(spill: SpotLight3D, row: Dictionary) -> void:
	var axis := Controller._strip_half_axis(spill)
	var stop := Lights.strip_stop(Controller._strip_width(spill))
	var source := spill.get_base().get_id()
	row.source = str(source)
	row.light_energy = spill.light_energy
	row.stop_m = stop
	row.half_axis_m = [axis.x, axis.y, axis.z]
	row.raster_shadows = spill.shadow_enabled
	if axis.is_zero_approx():
		row.error = "No straight fitted centerline"
		return
	# The camera filters positional lights by instance layer too. Isolate
	# the actual lamp and card together, leaving the aircraft out of view.
	spill.layers = CARD_LAYER
	spill.light_cull_mask = CARD_LAYER
	# The spot points down in card coordinates, the strip runs along Z.
	var fixture := Node3D.new()
	var up := spill.global_basis.z.normalized()
	var across := up.cross(axis).normalized()
	fixture.transform = Transform3D(Basis(across, up, across.cross(up)), spill.global_position - 0.24 * up)
	root.add_child(fixture)
	var camera := Camera3D.new()
	camera.cull_mask = CARD_LAYER
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.48
	camera.near = 0.01
	fixture.add_child(camera)
	camera.transform = Transform3D(Basis.looking_at(Vector3.DOWN, Vector3.FORWARD), Vector3.UP)
	camera.current = true
	var paint := StandardMaterial3D.new()
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	paint.albedo_color = Color(0.7, 0.7, 0.7)
	var card := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.8, 0.4)
	card.mesh = plane
	card.layers = CARD_LAYER
	card.material_override = paint
	fixture.add_child(card)
	var barrier := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.008, 0.36, 2.0 * axis.length() + 0.2)
	barrier.mesh = box
	barrier.material_override = paint
	barrier.position = Vector3(0.12, 0.12, 0)
	fixture.add_child(barrier)
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", barrier.get_instance(), Color.WHITE)
	RenderingServer.call(&"instance_set_openrc_rt_caster", barrier.get_instance(), true)
	var left := Vector2i(camera.unproject_position(fixture.to_global(Vector3.LEFT * 0.24)))
	var right := Vector2i(camera.unproject_position(fixture.to_global(Vector3.RIGHT * 0.24)))
	row.samples = {}
	row.ok = true
	var delta := {}
	var dark := Vector2.ZERO
	for label: String in ["dark", "clear", "point", "line", "edge_point", "edge_line", "withdraw"]:
		spill.visible = label != "dark"
		# The near edge now covers Z >= -0.1 half-length at mid-distance.
		# Point remains blocked, roughly 40% of the line becomes visible.
		if label == "edge_point":
			barrier.position.z = 0.5 * box.size.z - 0.1 * axis.length()
		elif label == "withdraw":
			barrier.position.z = 0.0
		var trace := label.ends_with("point") or label.ends_with("line")
		if trace:
			var half_axis := axis if label.ends_with("line") else Vector3.ZERO
			RenderingServer.call(&"openrc_rt_set_light_sources", PackedInt64Array([source]), PackedFloat32Array([stop]),
					4, PackedFloat32Array([0]), PackedInt32Array([4]), PackedVector3Array([half_axis]))
		else:
			RenderingServer.call(&"openrc_rt_set_light_sources", PackedInt64Array(), PackedFloat32Array(), 1)
		for frame in 14:
			RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
			await RenderingServer.frame_post_draw
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var image := root.get_texture().get_image()
		var present := source in PackedInt64Array(status.get("light_buffer_sources", []))
		var sample := {matched = status.get("lights_matched"), casters = status.get("tlas_instances"), in_buffer = present}
		row.samples[label] = sample
		if image == null or image.get_size() != SIZE or not Rect2i(Vector2i(5, 5), SIZE - Vector2i(10, 10)).has_point(left) \
				or not Rect2i(Vector2i(5, 5), SIZE - Vector2i(10, 10)).has_point(right):
			row.error = "Invalid 1080p readback or card coordinates"
			row.ok = false
			continue
		var reading := Vector2(_blue(image, left), _blue(image, right))
		if label == "dark":
			dark = reading
		delta[label] = reading - dark
		sample.blue = [reading.x, reading.y]
		sample.increment = [delta[label].x, delta[label].y]
		row.ok = row.ok and sample.matched == int(trace) and present == (label != "dark") and sample.casters == 1
	if delta.size() == 7:
		var reference: Vector2 = delta["clear"]
		row.ok = row.ok and minf(reference.x, reference.y) > MIN_BLUE and maxf(reference.x, reference.y) < 0.99 \
				and absf(reference.x - reference.y) <= 0.10 * reference.x
		for label: String in ["point", "line", "edge_point", "edge_line", "withdraw"]:
			var value: Vector2 = delta[label]
			var ratio := value.y / maxf(reference.y, 0.000001)
			row.samples[label].right_fraction = ratio
			row.ok = row.ok and absf(value.x - reference.x) <= 0.10 * reference.x
			if label == "withdraw":
				row.ok = row.ok and absf(ratio - 1.0) <= 0.10
			elif label == "edge_line":
				row.ok = row.ok and absf(ratio - 0.4) <= 0.10
			else:
				row.ok = row.ok and absf(ratio) <= MAX_LEAK
	fixture.free()


func _blue(image: Image, center: Vector2i) -> float:
	var blue := 0.0
	for y in range(center.y - 4, center.y + 5):
		for x in range(center.x - 4, center.x + 5):
			var pixel := image.get_pixel(x, y)
			blue += pixel.b if root.use_hdr_2d else pixel.srgb_to_linear().b
	return blue / 81.0
