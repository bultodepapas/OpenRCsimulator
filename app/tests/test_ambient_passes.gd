extends SceneTree

const BlackbirdWitness := preload("res://scenery/ambient/blackbird_witness.gd")
const AmbientSky := preload("res://scenery/ambient_sky.gd")
const Passes := preload("res://scenery/ambient/passes.gd")
const Layers := preload("res://scenery/ambient/layers.gd")

class Mixer:
	extends Node
	signal buses_releasing
	signal mix_updated
	var gain := .25

	func environment_bus() -> StringName:
		return &"SC-FLYBY Test"


func _initialize() -> void:
	call_deferred("_check")


func _check_lottery() -> void:
	assert(AmbientSky._clear_corridor({preset = "classic"}))
	assert(AmbientSky._clear_corridor({preset = "clear"}))
	assert(not AmbientSky._clear_corridor({preset = "clear", motion = "aloft", wind_aloft_speed_mps = 5.}))
	assert(not AmbientSky._clear_corridor({preset = "overcast"}))
	var rng := RandomNumberGenerator.new()
	rng.seed = 711
	var wins := 0
	var delays := {}
	for launch in 100000:
		var encounter := AmbientSky._roll_encounter(rng)
		if encounter.is_empty():
			continue
		wins += 1
		assert(encounter.delay % 240 == 0 and encounter.delay >= 480 and encounter.delay <= 7680)
		delays[encounter.delay] = true
	assert(wins > 850 and wins < 1150 and delays.size() == 31)
	print("SC-FLYBY selected %d of 100000 launches, %d distinct delays" % [wins, delays.size()])


func _check() -> void:
	_check_lottery()
	var witness := BlackbirdWitness.new()
	var route := PackedVector3Array([Vector3(-480, 115, -480), Vector3(480, 115, 480)])
	var outside := {identity = "fixture", proxies = [{bounds_north_min = 300., bounds_north_max = 309.,
		bounds_east_min = 300., bounds_east_max = 309., bounds_down_min = -120., bounds_down_max = -100.}]}
	assert(not BlackbirdWitness.route_clear({}, route))
	assert(BlackbirdWitness.route_clear(outside, route))
	var reverse := route.duplicate()
	reverse.reverse()
	assert(BlackbirdWitness.route_clear(outside, reverse))
	# A roof within the expanded diagonal intersects the body, even when the
	# centerline misses it. The same roof is below a higher northbound pass.
	var roof := {identity = "fixture", proxies = [{bounds_north_min = -124., bounds_north_max = -120.,
		bounds_east_min = 101., bounds_east_max = 105., bounds_down_min = -100., bounds_down_max = -70.}]}
	assert(not BlackbirdWitness.route_clear(roof, route))
	var northbound := PackedVector3Array([Vector3(102, 150, 600), Vector3(102, 150, -600)])
	assert(BlackbirdWitness.route_clear(roof, northbound))
	northbound[1] = Vector3(102, 150, -780)
	assert(not BlackbirdWitness.route_clear(roof, northbound))
	witness.calm = true
	assert(witness.can_hear(Vector3(0, 1.7, 0)))
	assert(not witness.can_hear(Vector3(0, 3, 0)))
	var traffic := Passes.new()
	root.add_child(traffic)
	traffic.setup(Layers.PRIMARY, false)
	assert(not ResourceLoader.has_cached("res://data/scenery/blackbird/detailed.glb"))
	assert(traffic.get_child_count() == 4)
	var pass_view := Passes.new()
	root.add_child(pass_view)
	pass_view.setup(Layers.PRIMARY, true)
	assert(pass_view.get_child_count() == 1)
	for child: MeshInstance3D in traffic.get_children() + pass_view.get_children():
		assert(not child.visible and child.layers==Layers.PRIMARY)
		assert(child.gi_mode==GeometryInstance3D.GI_MODE_DISABLED)
		assert(child.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		assert(child.mesh.get_surface_count()==1)
	var fast := pass_view.get_node("ResearchAircraft") as MeshInstance3D
	var disc := traffic.get_node("Disc") as MeshInstance3D
	var bounds := fast.mesh.get_aabb().size
	assert(absf(bounds.x-32.73)<.02 and absf(bounds.z-16.94)<.02)
	assert(fast.material_override.shader.resource_path.ends_with("passes_blackbird.gdshader"))
	var mesh := fast.mesh as ArrayMesh
	assert(mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR)
	assert(mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_NORMAL)
	assert(mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV)
	assert(mesh.surface_get_array_index_len(0) == 17224 * 3)
	assert(disc.mesh.get_aabb().size.is_equal_approx(Vector3(12.,3.11,12.)))
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0,1.7,0)
	camera.current = true
	# The isolated viewport must submit the real aircraft before releasing it.
	# This also guards against replacing its draw with a hidden preload.
	var original_scale := root.scaling_3d_scale
	root.scaling_3d_scale = 0.75
	var prepared_triangles: Array[int] = []
	var observe_preparation := func(child: Node) -> void:
		if child is SubViewport:
			assert(is_equal_approx(child.scaling_3d_scale, root.scaling_3d_scale))
			prepared_triangles.append(child.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,
				Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	pass_view.child_exiting_tree.connect(observe_preparation)
	pass_view.prepare_blackbird(null)
	var compatibility := DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "gl_compatibility"
	if compatibility:
		assert(pass_view.get_child_count() == 2 and prepared_triangles.is_empty())
		await RenderingServer.frame_post_draw
		await process_frame
	pass_view.child_exiting_tree.disconnect(observe_preparation)
	root.scaling_3d_scale = original_scale
	if compatibility:
		assert(prepared_triangles == [17224])
	else:
		assert(prepared_triangles.is_empty())
	assert(pass_view.get_child_count() == 1 and not fast.visible and root.get_camera_3d() == camera)
	var packet := PackedFloat64Array()
	packet.resize(Passes.SIZE)
	packet[0]=1.
	packet[4]=1000.
	packet[5]=-2400.
	packet[6]=1.
	packet[9]=1.
	packet[13]=1.
	packet[27]=1080.
	traffic.present(packet,camera)
	assert(traffic.get_node("Twinjet").visible and not fast.visible)
	packet[0]=2.
	for heading: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK,
			Vector3(3.,0.,-4.).normalized(), Vector3(-4.,0.,3.).normalized(),
			Vector3(3.,.3,-4.).normalized(), Vector3(-3.,-.3,-4.).normalized()]:
		packet[6] = heading.x
		packet[7] = heading.y
		packet[8] = heading.z
		for bank: float in [-.36, 0., .36]:
			packet[33] = bank
			pass_view.present(packet,camera)
			assert(fast.visible)
			assert(fast.basis.x.dot(heading) > .99999)
			var level_up := Vector3.UP.slide(heading).normalized()
			assert(fast.basis.y.is_equal_approx(level_up.rotated(heading, bank)))
	packet[6] = 1.
	packet[7] = 0.
	packet[8] = 0.
	packet[33] = 0.
	packet[0]=3.
	packet[2]=1.
	packet[9]=.75
	packet[19]=.36
	packet[20]=-.93
	packet[21]=1.
	packet[24]=81.+2./3.
	traffic.present(packet,camera)
	assert(disc.visible and traffic.get_node("Meteor").visible and not traffic.get_node("Twinjet").visible)
	assert(absf(float(disc.material_override.get_shader_parameter("visibility_gain"))-.75)<1e-6)
	pass_view.present(PackedFloat64Array(),camera)
	traffic.present(PackedFloat64Array(),camera)
	for child: MeshInstance3D in traffic.get_children() + pass_view.get_children():
		assert(not child.visible)
	var mixer := Mixer.new()
	root.add_child(mixer)
	AudioServer.add_bus()
	var bus := AudioServer.bus_count-1
	AudioServer.set_bus_name(bus,mixer.environment_bus())
	pass_view.bind_sound(mixer, mixer.mix_updated)
	var voice := pass_view.get_child(1) as AudioStreamPlayer
	assert(voice!=null and not voice.playing and voice.bus==mixer.environment_bus())
	packet[0]=0.; packet[2]=0.; packet[29]=1.
	pass_view.present(packet,camera)
	pass_view.pause_sound(true)
	assert(not voice.playing and not mixer.mix_updated.has_connections())
	AudioServer.set_bus_mute(bus, true)
	pass_view.present(packet,camera)
	mixer.mix_updated.emit()
	assert(not voice.playing)
	AudioServer.set_bus_mute(bus, false)
	pass_view.present(packet,camera)
	pass_view.hide_all(false)
	mixer.mix_updated.emit()
	pass_view.hide_all(false)
	assert(voice.playing and absf(voice.volume_db-linear_to_db(.25))<.0001)
	var playback := weakref(voice.get_stream_playback()) as WeakRef
	mixer.buses_releasing.emit()
	assert(not voice.playing)
	# The mix thread retires the stopped voice independently of the render clock.
	var deadline := Time.get_ticks_msec() + 2000
	while playback.get_ref() != null and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(playback.get_ref() == null)
	AudioServer.remove_bus(bus)
	mixer.free()
	pass_view.free()
	traffic.free()
	camera.free()
	print("SC-JET SC-FLYBY SC-SKY-N pass meshes and packet lifecycle passed")
	quit()
