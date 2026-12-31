## VQ-RTL-H4b. Run in a staged app with the L2 fixture and actual ground shader.
extends "l2_diffuse_probe.gd"

const EngineScene := preload("res://render/ray_tracing/engine_scene.gd")
const Ground := preload("res://render/ground.gd")
const Clock := preload("res://render/shader_clock.gd")
const FLAGS := DIFFUSE | 4096 | 8192
var _floor: MeshInstance3D
var _material: ShaderMaterial


func _run() -> void:
	await process_frame
	_report.step = "VQ-RTL-H4b"
	if OS.get_environment("OPENRC_RT_TERRAIN") != "clipmap" or not RenderingServer.has_method(&"openrc_rt_set_debug_flags"):
		_report.errors.append("Expected clipmap and L2 lane")
		_finish()
		return
	Clock.register()
	_build_scene()
	for child in root.get_children():
		if child is MeshInstance3D and child.mesh is PlaneMesh:
			_floor = child
	_material = Ground.grass_material()
	_material.set_shader_parameter("club_field_detail",true)
	_left.material_override = _material
	RenderingServer.call(&"instance_set_openrc_rt_caster_emission",_left.get_instance(),Color.BLACK,0.0,true)
	RenderingServer.call(&"instance_set_openrc_rt_caster_color",_left.get_instance(),RED)
	RenderingServer.call(&"openrc_rt_set_debug_flags",FLAGS)
	RenderingServer.call(&"openrc_rt_set_ambient",4,1.5,1.0)
	await _measure("rough",0,0,"")
	await _measure("mown",0,0,"mown")
	await _measure("runway",0,0,"runway")
	await _measure("medium",32,0,"runway")
	await _measure("far",128,0,"runway")
	# The sampled panel is PANEL_X metres left of the camera.
	await _measure("fade_start",192+PANEL_X,0,"runway")
	await _measure("fade_mid",224+PANEL_X,0,"runway")
	await _measure("fade_end",256+PANEL_X,0,"runway")
	await _measure("invalid",288,0,"runway")
	await _measure("teleport",288,0,"runway")
	await _measure("transition",16,0,"runway")
	await _measure("edge",-32,0,"runway",true)
	await _measure("restore",0,0,"runway")
	if _report.errors.is_empty():
		var rough := _rgb("rough")
		var grey := Vector3.ONE * rough.dot(Vector3(0.2126,0.7152,0.0722))
		var turf := rough.lerp(grey,0.075)
		for label in ["runway","medium","far","fade_start","teleport","transition","restore"]:
			_compare(label,_rgb(label),turf*1.155,rough.x)
		_compare("mown",_rgb("mown"),turf*1.09,rough.x)
		_compare("fade_mid",_rgb("fade_mid"),rough.lerp(turf*1.155,0.5),rough.x)
		_compare("fade_end",_rgb("fade_end"),rough,rough.x)
		_compare("invalid",_rgb("invalid"),rough,rough.x)
		_compare("edge",_rgb("edge"),rough,rough.x)
		_report.checks.repeat = {"ok":_linear.results.runway == _linear.results.restore}
		_report.checks.lit = {"ok":rough.x > 0.02 and rough.z < 0.001}
	_finish()


func _measure(label: String,x: float,focus: float,kind: String,miss := false) -> void:
	if not _report.errors.is_empty():
		return
	_camera.position.x = x
	_floor.position.x = x
	_left.position.x = x-PANEL_X
	_right.position.x = x+PANEL_X
	_material.set_shader_parameter("pilot_xz",Vector2(focus,0))
	var surfaces := [{"type":"rough","center_east":0,"center_north":0,"length_east_west":1024,"width_north_south":1024}]
	if kind != "":
		surfaces.append({"type":"mown","center_east":x+(20 if miss else 0),"center_north":0,
				"length_east_west":24,"width_north_south":24})
	if kind == "runway":
		surfaces.append({"type":kind,"center_east":x+(20 if miss else 0),"center_north":0,
				"length_east_west":16,"width_north_south":16})
	if not Ground.configure_surfaces(_material,surfaces):
		_report.errors.append("Invalid surface layout")
		return
	if label == "teleport":
		EngineScene.update_terrain_focus(_material,_camera.global_position)
	for frame in 9:
		await RenderingServer.frame_post_draw
	var points := PackedFloat32Array()
	for dx: float in [-PANEL_X,PANEL_X]:
		var uv := _camera.unproject_position(Vector3(x+dx,0,0))/root.get_visible_rect().size
		points.append_array(PackedFloat32Array([uv.x,uv.y]))
	RenderingServer.call_on_render_thread(_linear.arm.bind(label,points.to_byte_array()))
	for frame in 24:
		await RenderingServer.frame_post_draw
		RenderingServer.force_sync()
		if _linear.results.has(label) or not _linear.failure.is_empty():
			break
	if not _linear.results.has(label):
		_report.errors.append(label+" readback "+_linear.failure)
		return
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	if status.get("debug_flags") != FLAGS or status.get("lit_reflection_only") != 1 or status.get("lit_instances") != 2:
		_report.errors.append("Missing terrain "+label)
	_report.captures[label] = {"x":x,"focus":_material.get_shader_parameter("rt_terrain_center").x,"rgb":Array(_linear.results[label].slice(0,3))}
