## CR-22c-R1: compile the crash-only draw paths during flight setup on Compatibility.
## A loaded material is not a compiled draw variant. Use disposable visible samples in
## an isolated viewport; never run a synthetic crash, advance physics, or play audio.
extends RefCounted
const AirframeScuffs = preload("res://render/crash/airframe_scuffs.gd")

static func prepare(owner_node: Node3D, effects: Node3D, shadow_source: MeshInstance3D,
		sun_source: DirectionalLight3D) -> Dictionary:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return {drawn = false, usec = 0}
	var began := Time.get_ticks_usec()
	var viewport := SubViewport.new()
	viewport.name = "CrashShaderWarmup"
	viewport.size = Vector2i(64, 64)
	viewport.world_3d = World3D.new()
	var output := owner_node.get_viewport()
	viewport.msaa_3d = output.msaa_3d
	# A scaled picture is tone mapped after the scene and a native one inside each material: two shader variants.
	viewport.use_hdr_2d = output.use_hdr_2d
	viewport.scaling_3d_mode = output.scaling_3d_mode
	viewport.scaling_3d_scale = output.scaling_3d_scale
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	owner_node.add_child(viewport)
	viewport.world_3d.environment = owner_node.get_world_3d().environment
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(0, 8, 12)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	if sun_source != null:
		var sun := sun_source.duplicate(0) as DirectionalLight3D
		viewport.add_child(sun)
		sun.global_transform = sun_source.global_transform
	var lamp := OmniLight3D.new()
	lamp.omni_range = 30
	lamp.visible = false
	viewport.add_child(lamp)
	lamp.position = Vector3(0, 3, 0)
	# Particles and chips are drawn in the real field instead: field_samples, render/flight_draw_warmup.gd.
	_sample_mesh(viewport, effects.marks[0], Vector3(-2, 0, 3))
	if not effects.mark_decals.is_empty():
		var decal := effects.mark_decals[0].duplicate(0) as Decal
		decal.visible = true
		viewport.add_child(decal)
		decal.position = Vector3(-2, 0, 3)
		var receiver := MeshInstance3D.new()
		receiver.mesh = PlaneMesh.new()
		receiver.layers = decal.cull_mask
		receiver.material_override = preload("res://render/ground.gd").grass_material({})
		receiver.position = decal.position
		viewport.add_child(receiver)
	_sample_mesh(viewport, shadow_source, Vector3(2, 0, 3))
	var scuff := MeshInstance3D.new()
	scuff.mesh = QuadMesh.new()
	scuff.material_override = AirframeScuffs.material("mown")
	scuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viewport.add_child(scuff)
	scuff.position = Vector3(0, 2, 0)
	scuff.look_at(camera.global_position, Vector3.UP, true)
	# Force actual submissions before returning from setup, without presenting the
	# temporary image to the window. Cover lighting with and without the fire light.
	RenderingServer.force_draw(false)
	lamp.visible = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.force_draw(false)
	viewport.free()
	return {drawn = true, usec = Time.get_ticks_usec() - began, draws = 2}

## One visible copy of every particle and chip, for the loading draws in the real field. Their shader variant follows the
## lights around them: the moon and the field lamps of a night never reach an isolated scene. A particle emitter draws
## its mesh as a batch with colours and custom data, so a batch of one needs no simulation while the flight is held.
static func field_samples(effects: Node3D) -> Node3D:
	var samples := Node3D.new()
	for emitter: CPUParticles3D in effects.emitters:
		samples.add_child(_sample_batch(emitter.mesh, emitter.material_override, emitter.cast_shadow, true))
	if effects.fragments != null:
		samples.add_child(_sample_batch(effects.fragments.multimesh.mesh, null, effects.fragments.cast_shadow, false))
	for index in samples.get_child_count():
		samples.get_child(index).position = Vector3(index % 4 * 0.2 - 0.3, index / 4 * 0.2, 0.0)
	return samples


static func _sample_batch(mesh: Mesh, material: Material, shadow: GeometryInstance3D.ShadowCastingSetting, custom_data: bool) -> MultiMeshInstance3D:
	var sample := MultiMeshInstance3D.new()
	sample.multimesh = MultiMesh.new()
	sample.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	sample.multimesh.use_colors = true
	sample.multimesh.use_custom_data = custom_data
	sample.multimesh.mesh = mesh
	sample.multimesh.instance_count = 1
	sample.multimesh.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.2), Vector3.ZERO))
	sample.multimesh.set_instance_color(0, Color.WHITE)
	sample.material_override = material
	sample.cast_shadow = shadow
	return sample


static func _sample_mesh(viewport: SubViewport, source: MeshInstance3D, at: Vector3) -> void:
	var sample := MeshInstance3D.new()
	sample.mesh = source.mesh
	sample.material_override = source.material_override
	sample.cast_shadow = source.cast_shadow
	sample.position = at
	viewport.add_child(sample)
