extends SceneTree

const Passes := preload("res://scenery/ambient/passes.gd")
const Layers := preload("res://scenery/ambient/layers.gd")

class Mixer:
	extends Node
	signal buses_releasing
	var gain := .25

	func environment_bus() -> StringName:
		return &"SC-FLYBY Test"


func _initialize() -> void:
	call_deferred("_check")


func _check() -> void:
	var pass_view := Passes.new()
	root.add_child(pass_view)
	pass_view.setup(Layers.PRIMARY)
	assert(pass_view.get_child_count()==5)
	for child: MeshInstance3D in pass_view.get_children():
		assert(not child.visible and child.layers==Layers.PRIMARY)
		assert(child.gi_mode==GeometryInstance3D.GI_MODE_DISABLED)
		assert(child.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		assert(child.mesh.get_surface_count()==1)
	var fast := pass_view.get_node("ResearchAircraft") as MeshInstance3D
	var disc := pass_view.get_node("Disc") as MeshInstance3D
	var bounds := fast.mesh.get_aabb().size
	assert(absf(bounds.x-32.73)<.002 and absf(bounds.z-16.94)<.002)
	assert(fast.mesh.surface_get_array_index_len(0) > 0 and fast.mesh.surface_get_array_index_len(0) <= 4500)
	assert(fast.material_override.shader.resource_path.ends_with("passes_blackbird.gdshader"))
	assert(disc.mesh.get_aabb().size.is_equal_approx(Vector3(12.,3.11,12.)))
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0,1.7,0)
	camera.current = true
	var packet := PackedFloat64Array()
	packet.resize(Passes.SIZE)
	packet[0]=1.
	packet[4]=1000.
	packet[5]=-2400.
	packet[6]=1.
	packet[9]=1.
	packet[13]=1.
	packet[27]=1080.
	pass_view.present(packet,camera)
	assert(pass_view.get_node("Twinjet").visible and not fast.visible)
	packet[0]=2.
	pass_view.present(packet,camera)
	assert(fast.visible and not pass_view.get_node("Twinjet").visible)
	packet[0]=3.
	packet[2]=1.
	packet[9]=.75
	packet[19]=.36
	packet[20]=-.93
	packet[21]=1.
	packet[24]=81.+2./3.
	pass_view.present(packet,camera)
	assert(disc.visible and pass_view.get_node("Meteor").visible)
	assert(absf(float(disc.material_override.get_shader_parameter("visibility_gain"))-.75)<1e-6)
	pass_view.present(PackedFloat64Array(),camera)
	for child: MeshInstance3D in pass_view.get_children():
		assert(not child.visible)
	var mixer := Mixer.new()
	root.add_child(mixer)
	AudioServer.add_bus()
	var bus := AudioServer.bus_count-1
	AudioServer.set_bus_name(bus,mixer.environment_bus())
	pass_view.bind_sound(mixer)
	var voice := pass_view.get_child(5) as AudioStreamPlayer
	assert(voice!=null and not voice.playing and voice.bus==mixer.environment_bus())
	packet[0]=0.; packet[2]=0.; packet[29]=1.
	pass_view.present(packet,camera)
	pass_view.pause_sound(true)
	assert(not voice.playing and not pass_view.is_processing())
	AudioServer.set_bus_mute(bus, true)
	pass_view.present(packet,camera)
	pass_view._process(0.)
	assert(not voice.playing)
	AudioServer.set_bus_mute(bus, false)
	pass_view.present(packet,camera)
	pass_view._process(0.)
	assert(voice.playing and absf(voice.volume_db-linear_to_db(.25))<.0001)
	mixer.buses_releasing.emit()
	assert(not voice.playing)
	# Retire the queued playback on the dummy mix thread before removing its bus.
	await create_timer(.12).timeout
	AudioServer.remove_bus(bus)
	mixer.free()
	pass_view.free()
	camera.free()
	print("SC-JET SC-FLYBY SC-SKY-N pass meshes and packet lifecycle passed")
	quit()
