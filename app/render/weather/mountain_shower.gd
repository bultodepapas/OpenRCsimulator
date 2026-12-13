## A passing screen of sunlit drops beyond the stock Club ridges. Each flight
## owns its presenter. The native schedule consumes the unwrapped accepted clock.
extends Node3D

const PRIMARY := preload("res://scenery/ambient/layers.gd").PRIMARY
const Atmosphere := preload("res://render/atmosphere.gd")
const StormBank := preload("res://render/weather/storm_bank.gd")
const Spec := preload("res://spec.gd")
const CLEAR_FIELD_SKIES := ["classic", "clear", "cirrus", "fair_cumulus", "broken"]
# The nearest ridge starts at 1.6 km and the last ridge ends at 8.6 km.
const SCREEN_Z := -9000.0
const SIZE := Vector2(25400.0, 7200.0)
var _sheet: MeshInstance3D
var _material: ShaderMaterial
var _sky: ShaderMaterial
var _preset := ""
var _seed := -1
var _cloud_step := -1


static func supported() -> bool:
	return ClassDB.class_exists(&"OpenRCNativeAmbient") and ClassDB.class_has_method(
		&"OpenRCNativeAmbient", &"mountain_shower_strength")


func present(environment: Environment, camera: Camera3D, sky_config: Dictionary, clock_s: float) -> void:
	var preset: String = sky_config.get("preset", "classic")
	if not preset in CLEAR_FIELD_SKIES or environment == null or environment.sky == null \
			or not is_instance_valid(camera) or camera.projection != Camera3D.PROJECTION_PERSPECTIVE \
			or not (camera.cull_mask & PRIMARY):
		hide()
		return
	var seed := int(sky_config.get("seed", 1253))
	var water: float = ClassDB.class_call_static(&"OpenRCNativeAmbient", &"mountain_shower_strength", seed, clock_s)
	if water <= 0.0:
		hide()
		return
	var sky := environment.sky.sky_material as ShaderMaterial
	var eye := camera.get_camera_transform().origin
	if sky == null or eye.z <= SCREEN_Z + 500.0:
		hide()
		return
	var sun: Vector3 = sky.get_shader_parameter(&"disc_dir") if sky.get_shader_parameter(&"disc_cloud_occlusion") \
		else sky.get_shader_parameter(&"sun_dir")
	var disc := float(sky.get_shader_parameter(&"sun_disc"))
	# Above the pilot's horizon, the crown sinks below the ridge as the Sun
	# rises. An elevated observer can still look down into the shower.
	var depression := atan2(maxf(eye.y, 0.0), eye.z - SCREEN_Z)
	var height := asin(clampf(sun.y, -1.0, 1.0)) - depression
	var daylight := smoothstep(0.035, 0.12, sun.y) * (1.0 - smoothstep(deg_to_rad(40.0), deg_to_rad(44.0), height))
	if disc <= 0.0 or daylight <= 0.0 or not sun.is_normalized():
		hide()
		return
	if _sheet == null:
		_build()
	var step := floori(clock_s * 4.0)
	if _sky != sky or _preset != preset or _seed != seed or _cloud_step != step:
		_sync_clouds(sky)
		_sky = sky
		_preset = preset
		_seed = seed
		_cloud_step = step
	var direct: Vector3 = sky.get_shader_parameter(&"sun_lin")
	_material.set_shader_parameter(&"sun_direction", sun)
	_material.set_shader_parameter(&"direct_rgb", direct * clampf(disc, 0.0, 1.0) / (PI * Atmosphere.shadow_compensation()))
	_material.set_shader_parameter(&"haze_density", environment.fog_density * 0.35 if environment.fog_enabled else 0.0)
	_material.set_shader_parameter(&"water", water * daylight * smoothstep(500.0, 2000.0, eye.z - SCREEN_Z))
	show()


func _build() -> void:
	var quad := QuadMesh.new()
	quad.size = SIZE
	# Incident sunlight is sampled at the vertices, then interpolated through the shower.
	quad.subdivide_width = 32
	quad.subdivide_depth = 12
	_material = ShaderMaterial.new()
	_material.shader = load("res://render/weather/mountain_shower.gdshader")
	_material.set_shader_parameter(&"bow_lut", load("res://scenery/ambient/habitat_spectrum.tres"))
	_material.set_shader_parameter(&"shaft_texture", load(StormBank.RAIN_TEXTURE))
	_sheet = MeshInstance3D.new()
	_sheet.mesh = quad
	_sheet.position = Vector3(0, SIZE.y * 0.5, SCREEN_Z)
	_sheet.material_override = _material
	_sheet.layers = PRIMARY
	_sheet.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)


func _sync_clouds(sky: ShaderMaterial) -> void:
	var layered := bool(sky.get_shader_parameter(&"layered_appearance"))
	_material.set_shader_parameter(&"layered", layered)
	if layered:
		for key: StringName in [&"appearance_layer_count", &"appearance_layer_parameters",
				&"appearance_layer_motion", &"appearance_layer_seeds", &"appearance_cloud_density"]:
			_material.set_shader_parameter(key, sky.get_shader_parameter(key))
	else:
		for key: StringName in [&"cloud_offset", &"cloud_seed", &"cloud_coverage", &"cloud_scale", &"cluster_strength",
				&"cirrus_strength", &"cirrus_coverage"]:
			_material.set_shader_parameter(key, sky.get_shader_parameter(key))
		_material.set_shader_parameter(&"cloud_deck_m", Spec.ATMOSPHERE.cloud_deck_m)
