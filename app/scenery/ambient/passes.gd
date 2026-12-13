## Primary-view consumer for the C++ fixed-size pass packet. Each subject owns
## one cached draw. Mesh vertices, materials and audio are allocated on setup.
extends Node3D

const Art = preload("res://scenery/ambient/passes_art.gd")
const JetShader = preload("res://scenery/ambient/passes_jet.gdshader")
const IceShader = preload("res://scenery/ambient/passes_ice.gdshader")
const MeteorShader = preload("res://scenery/ambient/passes_meteor.gdshader")
const BlackbirdShader = preload("res://scenery/ambient/passes_blackbird.gdshader")
const SolidShader = preload("res://scenery/ambient/passes_solid.gdshader")
const Exposure = preload("res://render/world/exposure.gd")
const Clip = preload("res://scenery/ambient/passes_pressure.wav")

const ICE_OFFSET := 36
const ICE_VERTICES := 18
const STRIDE := 6
const SIZE := ICE_OFFSET+ICE_VERTICES*STRIDE
var _mask := 0
var _jet: MeshInstance3D
var _ice: MeshInstance3D
var _meteor: MeshInstance3D
var _blackbird: MeshInstance3D
var _disc: MeshInstance3D
var _corners := PackedVector4Array()
var _parcels := PackedVector2Array()
var _player: AudioStreamPlayer
var _soundscape: Node
var _mix_updated: Signal


func _mesh(label: String, mesh: Mesh, shader: Shader, priority: int) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.layers = _mask
	instance.visible = false
	add_child(instance)
	return instance


static func _ice_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ICE_VERTICES:
		st.set_uv(Vector2(i,0.))
		st.add_vertex(Vector3(float(i%3==0),float(i%3==1),0))
	return st.commit()


static func _meteor_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		for uv: Vector2 in [Vector2(0,0),Vector2(1,0),Vector2(1,1),
				Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
			var at := Vector2((i+uv.x)/32.,uv.y)
			st.set_uv(at)
			st.add_vertex(Vector3(at.x,at.y,0.))
	return st.commit()


static func _blackbird_mesh() -> Mesh:
	var packed := load("res://data/scenery/blackbird/detailed.glb") as PackedScene
	if packed == null:
		return null
	var source := packed.instantiate()
	var aircraft := source as MeshInstance3D
	if aircraft == null:
		aircraft = source.find_child("Blackbird", true, false) as MeshInstance3D
	var mesh: Mesh = aircraft.mesh if aircraft != null else null
	source.free()
	return mesh


func setup(layer_mask: int, blackbird: bool) -> bool:
	if _mask != 0 or layer_mask <= 0:
		return false
	_mask = layer_mask
	if blackbird:
		var body := _blackbird_mesh()
		if body == null:
			return false
		_blackbird = _mesh("ResearchAircraft", body, BlackbirdShader, 3)
		return true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_jet = _mesh("Twinjet",quad,JetShader,3)
	_ice = _mesh("HighIce",_ice_mesh(),IceShader,2)
	_meteor = _mesh("Meteor",_meteor_mesh(),MeteorShader,1)
	_disc = _mesh("Disc",Art.disc(),SolidShader,3)
	# Positions are supplied by the shader after native view culling.
	var bounds := AABB(Vector3.ONE*-100000.,Vector3.ONE*200000.)
	_ice.custom_aabb = bounds
	_meteor.custom_aabb = bounds
	_corners.resize(ICE_VERTICES)
	_parcels.resize(ICE_VERTICES)
	return true


## Prepare the first Compatibility draw during loading. GLES3 selects the lit
## variant using the environment, lights and whether 3D is scaled.
func prepare_blackbird(sun: DirectionalLight3D) -> SubViewport:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return null
	var viewport := SubViewport.new()
	viewport.size = Vector2i(32, 32)
	viewport.world_3d = World3D.new()
	viewport.world_3d.environment = get_world_3d().environment
	viewport.scaling_3d_mode = get_viewport().scaling_3d_mode
	viewport.scaling_3d_scale = get_viewport().scaling_3d_scale
	viewport.msaa_3d = get_viewport().msaa_3d
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(0, 16, 32)
	camera.look_at(Vector3.ZERO)
	if sun != null:
		var light := sun.duplicate(0) as DirectionalLight3D
		viewport.add_child(light)
		light.global_transform = sun.global_transform
	var sample := MeshInstance3D.new()
	sample.mesh = _blackbird.mesh
	sample.material_override = _blackbird.material_override
	sample.layers = _blackbird.layers
	sample.cast_shadow = _blackbird.cast_shadow
	sample.gi_mode = _blackbird.gi_mode
	viewport.add_child(sample)
	# Let the next loading frame perform the submission. Forcing a draw here
	# would synchronously render every active viewport, including the Club.
	RenderingServer.frame_post_draw.connect(viewport.queue_free, CONNECT_ONE_SHOT)
	return viewport


func bind_sound(soundscape: Node, mix_updated: Signal) -> void:
	_unbind_sound()
	if not is_instance_valid(soundscape) or not soundscape.is_inside_tree():
		return
	if not soundscape.has_method("environment_bus") or not soundscape.has_signal("buses_releasing"):
		return
	var bus := StringName(soundscape.call("environment_bus"))
	if bus==&"Master" or AudioServer.get_bus_index(bus)<0:
		return
	_mix_updated = mix_updated
	_soundscape = soundscape
	_soundscape.connect("buses_releasing",_unbind_sound)
	_player = AudioStreamPlayer.new()
	_player.stream = Clip
	_player.bus = bus
	add_child(_player)


func _unbind_sound() -> void:
	pause_sound(true)
	_mix_updated = Signal()
	if _player != null:
		_player.queue_free()
		_player = null
	if is_instance_valid(_soundscape) and _soundscape.is_connected("buses_releasing",_unbind_sound):
		_soundscape.disconnect("buses_releasing",_unbind_sound)
	_soundscape = null


func _exit_tree() -> void:
	_unbind_sound()


func _notification(what: int) -> void:
	if what==NOTIFICATION_PAUSED:
		pause_sound(true)


func pressure_playing() -> bool:
	return _player != null and _player.playing


func pause_sound(paused: bool) -> void:
	if paused:
		if not _mix_updated.is_null() and _mix_updated.is_connected(_play_pressure):
			_mix_updated.disconnect(_play_pressure)
		if _player != null:
			_player.stop()


func hide_all(stop_sound := true) -> void:
	if _jet != null:
		_jet.hide()
		_ice.hide()
		_meteor.hide()
		_disc.hide()
	if _blackbird != null:
		_blackbird.hide()
	if stop_sound:
		pause_sound(true)


static func _vec(p: PackedFloat64Array, at: int) -> Vector3:
	return Vector3(p[at],p[at+1],p[at+2])


func _present_jet(p: PackedFloat64Array, camera: Camera3D) -> void:
	var position_world := _vec(p,3)
	var forward := _vec(p,6)
	var right := forward.cross(Vector3.UP)
	var view := camera.get_camera_transform()
	var basis_world := view.basis.orthonormalized()
	var depth := (position_world-view.origin).dot(-basis_world.z)
	var pixels := p[27]*camera.get_camera_projection().y.y/(2.*maxf(.01,depth))
	var body_pixels := pixels*p[13]
	var quad_size := Vector2.ONE*(48.*body_pixels+4.)
	_jet.global_transform = Transform3D(basis_world.scaled_local(
		Vector3(quad_size.x/pixels,quad_size.y/pixels,1.)),position_world)
	var mat: ShaderMaterial = _jet.material_override
	mat.set_shader_parameter(&"quad_px",quad_size)
	mat.set_shader_parameter(&"px_per_m",body_pixels)
	mat.set_shader_parameter(&"along",Vector2(forward.dot(basis_world.x),forward.dot(basis_world.y)))
	mat.set_shader_parameter(&"starboard",Vector2(right.dot(basis_world.x),right.dot(basis_world.y)))
	mat.set_shader_parameter(&"vertical",Vector2(basis_world.x.y,basis_world.y.y))
	mat.set_shader_parameter(&"opacity",p[9])
	mat.set_shader_parameter(&"night",p[10])
	mat.set_shader_parameter(&"duty",Vector2(p[11],p[12]))
	mat.set_shader_parameter(&"exposure_gain",maxf(.0001,Exposure.last))
	var eye_dir := view.origin-position_world
	var azimuth := atan2(eye_dir.dot(right),eye_dir.dot(forward))
	var side := smoothstep(-deg_to_rad(5.),deg_to_rad(5.),azimuth)
	var aft := smoothstep(deg_to_rad(105.),deg_to_rad(115.),absf(azimuth))
	mat.set_shader_parameter(&"sectors",Vector3((1.-side)*(1.-aft),side*(1.-aft),aft))


func _present_ice(p: PackedFloat64Array) -> void:
	var n := int(p[1])
	for i in ICE_VERTICES:
		# Collapse complete unused triangles to their last active vertex.
		var j := ICE_OFFSET+STRIDE*mini(i,n-1)
		_corners[i] = Vector4(p[j],p[j+1],p[j+2],p[j+4])
		_parcels[i] = Vector2(p[j+3],p[j+5])
	var mat: ShaderMaterial = _ice.material_override
	mat.set_shader_parameter(&"corners",_corners)
	mat.set_shader_parameter(&"parcels",_parcels)
	mat.set_shader_parameter(&"local_time",p[14])
	mat.set_shader_parameter(&"life",p[15])
	mat.set_shader_parameter(&"gap",p[16])
	mat.set_shader_parameter(&"sunlight",p[17])
	mat.set_shader_parameter(&"moonlight",p[26])
	mat.set_shader_parameter(&"night",p[10])


func present(p: PackedFloat64Array, camera: Camera3D) -> void:
	if (_blackbird == null and _jet == null) or p.size()!=SIZE or not is_instance_valid(camera):
		hide_all()
		return
	var kind := int(p[0])
	if _blackbird != null:
		_blackbird.visible = kind == 2
		if _blackbird.visible:
			# Local +X is the nose. Bank about the inclined track.
			var forward := _vec(p,6)
			var span := forward.cross(Vector3.UP).normalized()
			var level := Basis(forward, span.cross(forward), span)
			_blackbird.global_position = _vec(p,3)
			_blackbird.basis = level * Basis(Vector3.RIGHT, p[33])
			_blackbird.material_override.set_shader_parameter(&"visibility_gain", p[9])
		# The wave reaches the pilot even if the entire pass was offscreen.
		if p[29] > 0 and _player != null and not get_tree().paused and not _mix_updated.is_connected(_play_pressure):
			_mix_updated.connect(_play_pressure, CONNECT_ONE_SHOT)
		return
	_jet.visible = kind==1
	_disc.visible = kind==3
	_ice.visible = p[1]>=3 and p[1]<=ICE_VERTICES
	_meteor.visible = p[2]==1
	if _jet.visible:
		_present_jet(p,camera)
	if _disc.visible:
		_disc.global_position = _vec(p,3)
		_disc.rotation = Vector3(0., PI if p[6] < 0. else 0., p[33])
		var solid_mat: ShaderMaterial = _disc.material_override
		solid_mat.set_shader_parameter(&"visibility_gain",p[9])
		solid_mat.set_shader_parameter(&"rim_night",p[10])
		solid_mat.set_shader_parameter(&"rim_phase",p[32])
		solid_mat.set_shader_parameter(&"reduced",bool(p[28]))
	if _ice.visible:
		_present_ice(p)
	if _meteor.visible:
		var mat: ShaderMaterial = _meteor.material_override
		mat.set_shader_parameter(&"origin_dir",_vec(p,18))
		mat.set_shader_parameter(&"tangent_dir",_vec(p,21))
		mat.set_shader_parameter(&"age_ticks",p[24])
		mat.set_shader_parameter(&"sky_gain",p[25])
		mat.set_shader_parameter(&"pixel_height",p[27])


func _play_pressure() -> void:
	if _player == null or not is_instance_valid(_soundscape) or get_tree().paused:
		return
	var bus := AudioServer.get_bus_index(_soundscape.environment_bus())
	if bus < 1 or AudioServer.is_bus_mute(bus) or AudioServer.is_bus_mute(0):
		return
	var gain := float(_soundscape.get("gain"))
	if is_finite(gain) and gain > 0.:
		_player.volume_db = linear_to_db(clampf(gain, 0., 1.))
		_player.play()
