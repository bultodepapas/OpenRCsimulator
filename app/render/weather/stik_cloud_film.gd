## VQ-04b-S09. One flight-local receiver for the original opaque Stik wing film.
## The stock mesh, painted atlas, gap faces and hardware remain shared and immutable.
extends Node

const Atmosphere := preload("res://render/atmosphere.gd")
const Finish := preload("res://aircraft/ugly_stik_finish.gd")
const SHADER := preload("res://render/weather/stik_cloud_film.gdshader")

var material: ShaderMaterial
var _panels: Array[MeshInstance3D] = []
var _sun: DirectionalLight3D
var _lighting: Dictionary
var _fair := false


func bind(aircraft: Node3D, sun: DirectionalLight3D, preset: String, lighting: Dictionary) -> void:
	_sun = sun
	for side in ["left", "right"]:
		var frame := aircraft.get_node_or_null("wing_frame_" + side)
		if frame == null:
			continue
		for panel: MeshInstance3D in frame.find_children("*", "MeshInstance3D", true, false):
			if panel.mesh != null and panel.mesh.get_surface_count() > 0 \
					and panel.get_active_material(0) == Finish.covering() and panel.material_override == null \
					and panel.get_surface_override_material(0) == null:
				_panels.append(panel)
	add_to_group(&"shadow_policy_consumers")
	refresh(preset, lighting)


func refresh(preset: String, lighting: Dictionary) -> void:
	_fair = preset == "fair_cumulus"
	_lighting = lighting
	apply_shadow_policy()


func apply_shadow_policy() -> void:
	# The experiment has only one directional source. Storm flashes, other
	# decks and finite-size sources keep the engine's original film.
	if not _fair or _panels.is_empty() or not is_instance_valid(_sun) \
			or _sun.light_angular_distance > 0.0 or _sun.basis.z.y <= 0.01 \
			or not Atmosphere.ShadowSettings.cloud_shadows_enabled():
		_restore()
		return
	if material == null:
		var paint := Finish.covering()
		material = ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("film", paint.albedo_texture)
		material.set_shader_parameter("relief", paint.normal_texture)
		material.set_shader_parameter("relief_depth", paint.normal_scale)
		material.set_shader_parameter("film_roughness", paint.roughness)
		for panel in _panels:
			if is_instance_valid(panel) and panel.material_override == null and panel.get_active_material(0) == paint \
					and panel.get_surface_override_material(0) == null:
				panel.set_surface_override_material(0, material)
	Atmosphere.update_ground_material(material, _lighting)


func _restore() -> void:
	if material == null:
		return
	for panel in _panels:
		if is_instance_valid(panel) and panel.get_surface_override_material(0) == material:
			panel.set_surface_override_material(0, null)
	Atmosphere.CloudShadowMap.clear_ground(material)
	material = null
