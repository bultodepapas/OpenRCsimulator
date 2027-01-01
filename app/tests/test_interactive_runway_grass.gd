extends SceneTree

const Grass := preload("res://render/runway_grass.gd")
const Detail := preload("res://render/field_detail_preferences.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Session := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const Aircraft := preload("res://render/airplane.gd")
const Gear := preload("res://render/ground_gear.gd")
const Layers := preload("res://scenery/ambient/layers.gd")
const Clock := preload("res://render/shader_clock.gd")
const Ground := preload("res://render/ground.gd")
const Display := preload("res://app_state/display_preferences.gd")

var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		printerr("FAIL ", label)
		failed += 1


func _run() -> void:
	_check("automatic graphics cannot opt in", not Display.recommended_defaults().interactive_grass)
	var invalid := Display.defaults()
	invalid.interactive_grass = "true"
	_check("reject non-boolean preferences", not Display.validate(invalid).ok)
	_check("lowest main survives rotation", Grass.clearance(PackedFloat64Array([-0.8, -0.1, 0.002])) == 0.0)
	_check("signed separation", Grass.clearance(PackedFloat64Array([-0.8, -0.2, -0.9])) == 0.2)
	_check("incomplete observations sleep", is_inf(Grass.clearance(PackedFloat64Array())))
	_check("invalid observations sleep", is_inf(Grass.clearance(PackedFloat64Array([0, NAN, 0]))))
	var field := Node3D.new()
	root.add_child(field)
	var ground := Atmosphere.ground_material(null)
	field.set_meta("lighting_materials", [ground])
	field.set_meta("surfaces_consolidated", true)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 50.0
	camera.position = Vector3(-1, 1.2, -11)
	camera.look_at(Vector3(0, 0.15, -15))
	var front := Grass._foreground(camera.position, camera.basis, camera.get_camera_projection())
	var projected := camera.unproject_position(Vector3(front.x, 0, front.y)) / root.get_visible_rect().size
	_check("raised chase view keeps the foreground patch in the lower fifth",
		absf(projected.x - 0.5) < 0.01 and projected.y > 0.8 and projected.y < 0.9)
	camera.position = Vector3(1, 0.32, -14)
	camera.look_at(Vector3(0, 0, -15))
	for spec in [["jensen_ugly_stik_60", Aircraft.STIK_ID, 0.024, 0.022],
			["gp_extra_300s_60", Aircraft.EXTRA_ID, 0.022, 0.010]]:
		_exercise(field, camera, ground, spec)
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus":
		await _check_pixels(field, camera)
	Detail.apply(self, {})
	field.free()
	camera.free()
	print("interactive runway grass: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)


func _exercise(field: Node3D, camera: Camera3D, ground: ShaderMaterial, spec: Array) -> void:
	var session := Session.new()
	session.setup("res://data/aircraft/%s.json" % spec[0], spec[1])
	session.set_field(Field.load_from().field)
	session.input_enabled = false
	session.start_choice = Session.START_RUNWAY
	root.add_child(session)
	session.reset()
	var airplane := Aircraft.build(spec[1])
	root.add_child(airplane.root)
	airplane.root.position = Vector3(0.0, 0.22, -15.0)
	Aircraft.prepare_flight_view(airplane)
	var observer := Gear.attach(airplane, session)
	Detail.apply(self, {ground_detail = "ultra", interactive_grass = false})
	# Explicit binding exercises presentation without requiring a GPU in CI.
	observer.bind_runway_grass(field, camera)
	_check("off allocates no layer", field.get_child_count(true) == 0)
	var state: PackedFloat64Array = session.sim.state.duplicate()
	var callbacks: int = session.sim.stepped.get_connections().size()
	Detail.apply(self, {ground_detail = "ultra", interactive_grass = true})
	var grass := field.get_node_or_null("InteractiveRunwayGrass")
	_check("%s bound" % spec[1], grass != null)
	if grass != null:
		_check("static field walks exclude the live grass", field.get_children().is_empty()
			and field.get_child_count(true) == 1)
		_check("model-specific rubber widths", is_equal_approx(grass._sizes[0].y, spec[2])
			and is_equal_approx(grass._sizes[2].y, spec[3]))
		var tuft: ArrayMesh = grass._patches[0].multimesh.mesh
		_check("six leaves still fit twelve triangles per tuft", tuft.surface_get_array_len(0) == 24
			and tuft.surface_get_array_index_len(0) == 36)
		var total := 0
		for patch: MultiMeshInstance3D in grass._patches:
			total += patch.multimesh.instance_count
			_check("primary only, no extra shadow pass", patch.layers == Layers.PRIMARY
				and patch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		_check("trim only unreachable corners in shared buffers", total == 5140
			and grass._patches[0].multimesh.instance_count == 1988
			and grass._patches[0].multimesh == grass._patches[1].multimesh
			and grass._patches[2].multimesh == grass._patches[4].multimesh)
		_check("only wheel windows use the tighter pixel cutoff",
			not grass._patches[0].get_instance_shader_parameter(&"wheel_detail")
			and not grass._patches[1].get_instance_shader_parameter(&"wheel_detail")
			and grass._patches[2].get_instance_shader_parameter(&"wheel_detail"))
		observer.present_at(1.0)
		_check("real runway start activates the layer", grass._active and grass._weight == 1.0)
		_check("snapshot reports submitted candidates", grass.snapshot().visible_batches > 0)
		var aircraft: MultiMeshInstance3D = grass._patches[0]
		var span := Grass.GRID * Grass.PITCH * aircraft.scale.x
		var covered := true
		for wheel: Node3D in grass._wheels:
			var delta := wheel.global_position - aircraft.global_position
			covered = covered and Vector2(delta.x, delta.z).length() < 0.4 * span
		_check("the aircraft window connects all three wheel patches", covered)
		if spec[1] == Aircraft.STIK_ID:
			var hub: Vector3 = airplane.propeller.global_position
			var delta := hub - aircraft.global_position
			_check("the Stik hub projects inside the broad grass window",
				Vector2(delta.x, delta.z).length() < 0.3 * span)
		_check("foreground covers the same width on both models",
			aircraft.scale.x > 1.0 and grass._patches[1].scale.x * Grass.PITCH == Grass.FOREGROUND_PITCH)
		_check("light receiver is bound once", field.get_meta("lighting_materials").size() == 2
			and Atmosphere.is_cloud_receiver(grass._material))
		_check("read-only presentation", session.sim.state == state and session.sim.stepped.get_connections().size() == callbacks)
		grass.present(PackedFloat64Array([-0.675, -0.75, -0.7]))
		_check("smooth climb fade", is_equal_approx(grass._weight, 0.5))
		grass.present(PackedFloat64Array([-0.9, -1, -1]))
		_check("at 90 cm all submissions stop", grass._armed and not grass._active and grass._weight == 0.0
			and grass._patches.all(func(p: Node3D) -> bool: return not p.visible))
		grass.present(PackedFloat64Array([-1, -1.5, -1.4]))
		_check("disarm at one metre", not grass._armed and field.get_meta("lighting_materials").size() == 1)
		observer.present_at(1.0)
		session.resetting.emit()
		_check("reset retires without another frame", not grass._active and grass._weight == 0.0)
		airplane.root.position.x = 85.0
		observer.present_at(1.0)
		_check("outside the field", not grass._active and grass._weight == 0.0)
		airplane.root.position.x = 0.0
		observer.present_at(1.0)
		grass.present(PackedFloat64Array())
		_check("invalid data retires an active patch", not grass._active and grass._weight == 0.0)
		observer.present_at(1.0)
		Detail.apply(self, {ground_detail = "ultra", interactive_grass = false})
		_check("live off releases all windows and restores the ground", not is_instance_valid(grass)
			and field.get_child_count(true) == 0 and ground.get_shader_parameter("runway_response") == 0.0)
		Detail.apply(self, {ground_detail = "ultra", interactive_grass = true})
		_check("live re-enable creates one layer", field.get_child_count(true) == 1)
		Detail.apply(self, {ground_detail = "full", interactive_grass = true})
		_check("lowering detail releases the layer", field.get_child_count(true) == 0)
	airplane.root.free()
	session.free()


func _pixels() -> PackedByteArray:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_data()


## The node state and draw count still look correct if a flipped Vulkan projection
## collapses every blade. Hold the model and clock fixed and check actual pixels.
func _check_pixels(field: Node3D, camera: Camera3D) -> void:
	Detail.apply(self, {ground_detail = "ultra", interactive_grass = true})
	var ground := Ground.grass_material()
	ground.set_shader_parameter("club_field_detail", true)
	ground.set_shader_parameter("tile_m", 1.5)
	preload("res://render/grass_ground_material.gd").configure(ground)
	Ground.configure_surfaces(ground, Field.load_from().field.surfaces)
	field.set_meta("lighting_materials", [ground])
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 60)
	surface.mesh = plane
	surface.material_override = ground
	field.add_child(surface)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 2.5
	field.add_child(sun)
	var model := Aircraft.build(Aircraft.STIK_ID)
	field.add_child(model.root)
	var wheel: Node3D = model.gear.left
	model.root.position = Vector3(0, 0.0381, -15) - wheel.global_position
	camera.near = 0.02
	camera.position = wheel.global_position + Vector3(-0.32, 0.035, 0.075)
	camera.look_at(wheel.global_position - Vector3(0, 0.025, 0))
	var grass := Grass.install(field, camera, model.gear)
	var loaded := PackedFloat64Array([0, 0, 0])
	Clock.update(8.0)
	var off := await _pixels()
	grass.present(loaded)
	grass.visible = false
	var thatch := await _pixels()
	_check("mown underlayer reaches the gaps with the jet off", thatch != off)
	grass.visible = true
	var on := await _pixels()
	_check("blades reach the framebuffer independently of the underlayer", on != thatch)
	# Change just the posed left wheel. Hide the geometry so the only pixels
	# that can change through this touchdown and bounce belong to the grass.
	model.root.visible = false
	var rest := wheel.transform
	var touching := await _pixels()
	wheel.global_position += Vector3.UP * 0.15
	grass.present(loaded)
	var clear := await _pixels()
	_check("isolated tyre brush changes the tips", clear != touching)
	wheel.global_position -= Vector3.UP * 0.14
	grass.present(loaded)
	var skimming := await _pixels()
	_check("lowering the tyre brushes tips before touchdown", skimming != clear and skimming != touching)
	wheel.transform = rest
	grass.present(loaded)
	_check("touchdown repeats the same contact", await _pixels() == touching)
	wheel.global_position += Vector3.UP * 0.08
	grass.present(loaded)
	_check("a bounce clears the tips and contact shade", await _pixels() == clear)
	wheel.transform = rest
	model.root.visible = true
	grass.present(loaded)
	_check("returning to contact at the same tick repeats the image", await _pixels() == on)
	Clock.update(8.0, Vector3.ZERO, Vector4(0, -15.45, 0.1524, 1.0), Vector2(0, 1))
	surface.visible = false
	var blown := await _pixels()
	Clock.update(8.0)
	_check("outflow changes blades independently of ground shading", await _pixels() != blown)
	# 1.25 m is a whole number of snap strides on all three Stik lattices.
	# Move the camera with the rig so the view of the gear stays identical.
	model.root.visible = false
	var original_eye := camera.position
	var original_model: Vector3 = model.root.position
	var first_cut := await _pixels()
	Clock.update(19.0)
	_check("still grass never rerolls with the clock", await _pixels() == first_cut)
	camera.position.x += 1.25
	model.root.position.x += 1.25
	grass.present(loaded)
	_check("another strip of turf has different blades", await _pixels() != first_cut)
	camera.position = original_eye
	model.root.position = original_model
	grass.present(loaded)
	_check("returning to the same strip restores its precise pattern", await _pixels() == first_cut)
	model.root.visible = true
	Clock.update(8.0)
	surface.visible = true
	grass.present(PackedFloat64Array([-1, -1, -1]))
	_check("sleep restores the baseline pixels", await _pixels() == off)
	# Sight horizontally over a 5 cm ruler. Only uncut tips can reach the upper half.
	surface.visible = false
	model.root.visible = false
	for site: Vector3 in [Vector3(12, 0.05, -8), Vector3(12, 0.05, -22),
			Vector3(12, 0.05, -15), Vector3(0, 0.05, -8)]:
		camera.position = site
		camera.look_at(site + Vector3.RIGHT)
		grass.present(loaded)
		grass.visible = false
		var empty := await _pixels()
		grass.visible = true
		var strip := await _pixels()
		var above := strip.slice(0, strip.size() >> 1) != empty.slice(0, empty.size() >> 1)
		if site.x == 0:
			_check("rotor pad stays clear", strip == empty)
		elif site.z == -15:
			_check("cut blades stay below 5 cm", strip != empty and not above)
		else:
			_check("uncut tips exceed 5 cm at z=%d" % site.z, above)
	surface.visible = true
	model.root.visible = true
	# Keep the same angular pixel size as a 1080p, 50-degree pilot even on a smaller test viewport.
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(25.0)) * root.size.y / 1080.0))
	camera.position = Vector3(0, 1.7, 0)
	camera.look_at(Vector3(-47, 0, -15))
	model.root.position.x -= 47.0
	Clock.update(8.0, Vector3.ZERO, Vector4(-47.5, -15, 0.1524, 1.0), Vector2.RIGHT)
	grass.present(loaded)
	grass.visible = false
	var filtered := await _pixels()
	grass.sleep()
	_check("filtered ground response survives pilot distance", await _pixels() != filtered)
	Clock.update(0.0)
	grass.free()
	model.root.visible = false
	surface.visible = false
	await _check_verge(field, camera, model.gear, ground)


func _check_verge(field: Node3D, camera: Camera3D, gear: Dictionary, ground: ShaderMaterial) -> void:
	var loaded := PackedFloat64Array([0, 0, 0])
	var shaft := Node3D.new()
	field.add_child(shaft)
	# The stock circuit's access ramp is 32 mm above the blade roots here.
	# Keep the entire image inside that footprint and the model out of view.
	camera.fov = 50.0
	camera.position = Vector3(-10, 0.24, -22)
	camera.look_at(Vector3(-9.95, 0, -22))
	var empty := await _pixels()
	var grass := Grass.install(field, camera, gear, Track.load_default().track)
	grass.present(loaded)
	_check("fully covered foreground avoids a draw", not grass._patches[1].visible)
	_check("raised access excludes all standing blades", await _pixels() == empty)
	_check("access uses the same field bounds on both materials",
		ground.get_shader_parameter(&"runway_access") == grass._material.get_shader_parameter(&"runway_access"))
	# The view still fits over the shoulder, but the grid now straddles its
	# eastern edge. Only the shader can exclude the roots inside the frame.
	camera.position.x += 2.2
	grass.present(loaded)
	_check("partly covered window masks roots per tuft", grass._patches[1].visible and await _pixels() == empty)
	camera.position.x -= 2.2
	grass.free()
	_check("switching off clears the circuit mask", ground.get_shader_parameter(&"runway_access") == Vector4.ZERO)
	var meadow := Node3D.new()
	meadow.name = "RunwayMeadow"
	meadow.visible = false
	field.add_child(meadow)
	grass = Grass.install(field, camera, gear, {}, shaft, 0.1524)
	grass.present(loaded)
	var standing := await _pixels()
	_check("the same patch grows when the circuit is absent", standing != empty)
	meadow.visible = true
	_check("meadow adds low broad leaves in the rough", await _pixels() != standing)
	meadow.visible = false
	_check("meadow off restores plain grass", await _pixels() == standing)
	# Hold wind, clock, tyre positions and all camera matrices fixed. Vary
	# only the invisible test shaft and its accepted rotational speed.
	shaft.position = Vector3(-9.92, 0.173, -22)
	grass.present(loaded, 3600.0)
	_check("a partial sweep cannot clip as a full disc", await _pixels() == standing)
	grass.present(loaded, 9000.0)
	var clipped := await _pixels()
	_check("low swept rim clips tall tips", grass._cutting and clipped != standing)
	shaft.position.z -= 0.45
	grass.present(loaded, 9000.0)
	_check("no clipping beyond the axial slab", await _pixels() == standing)
	shaft.position = Vector3(-9.92, 0.30, -22)
	grass.present(loaded, 9000.0)
	_check("a raised propeller clears the verge", not grass._cutting and await _pixels() == standing)
	shaft.position.y = 0.173
	grass.present(loaded, 9000.0)
	_check("the same tip intersection repeats", await _pixels() == clipped)
	shaft.rotation.x = PI * 0.5
	grass.present(loaded, 9000.0)
	_check("horizontal disc clears the tips", not grass._cutting and await _pixels() == standing)
	shaft.rotation.x = 0.0
	shaft.visible = false
	grass.present(loaded, 9000.0)
	_check("hidden rotor cannot trim", not grass._cutting and await _pixels() == standing)
	shaft.visible = true
	shaft.position.y = 0.14
	grass.present(loaded, 9000.0)
	_check("ground penetration disarms the effect", not grass._cutting and await _pixels() == standing)
	shaft.position.y = 0.173
	grass.present(loaded, 9000.0)
	grass.present(loaded, 0.0)
	_check("stopped propeller clears the brush", not grass._cutting and await _pixels() == standing)
	grass.present(loaded, 9000.0)
	grass.sleep()
	_check("sleep disarms the disc", not grass._cutting and await _pixels() == empty)
	grass.free()
	meadow.free()
	shaft.free()
