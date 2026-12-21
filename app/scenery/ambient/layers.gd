extends RefCounted

## Ambient instances are primary-view-only. The magnifier uses bit 18 and the
## lake probe uses bit 3. The planar camera copies the primary mask each frame.
const PRIMARY := 1 << 16


## Submit the real primary-view geometry once in a private world during loading.
## A hidden instance alone does not exercise the first visible draw.
static func prepare_draw(parent: Node3D, source: MeshInstance3D, sun: DirectionalLight3D) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(32, 32)
	viewport.world_3d = World3D.new()
	viewport.world_3d.environment = source.get_world_3d().environment
	viewport.scaling_3d_mode = source.get_viewport().scaling_3d_mode
	viewport.scaling_3d_scale = source.get_viewport().scaling_3d_scale
	viewport.msaa_3d = source.get_viewport().msaa_3d
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	parent.add_child(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(0, 16, 32)
	camera.look_at(Vector3.ZERO)
	if sun != null:
		var light := sun.duplicate(0) as DirectionalLight3D
		viewport.add_child(light)
		light.global_transform = sun.global_transform
	var sample := MeshInstance3D.new()
	sample.mesh = source.mesh
	sample.material_override = source.material_override
	sample.layers = source.layers
	sample.cast_shadow = source.cast_shadow
	sample.gi_mode = source.gi_mode
	viewport.add_child(sample)
	# Let the next loading frame perform the submission. Forcing a draw here
	# would synchronously render every active viewport, including the Club.
	RenderingServer.frame_post_draw.connect(viewport.queue_free, CONNECT_ONE_SHOT)
	return viewport
