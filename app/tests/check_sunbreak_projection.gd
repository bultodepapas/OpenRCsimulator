## S09. Read the production projection before exposure. The red channel flags
## disagreement and the green channel must detect a deliberately vertical ray.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Weather := preload("res://physics/wind_config.gd")
const SOURCE := """
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;
#include "res://render/cloud_sunlight.gdshaderinc"

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

void fragment() {
	vec3 ray = vec3(0.8660254, 0.5, 0.0);
	vec3 wing = vec3((UV.x - 0.5) * 1200.0, 10.0, (UV.y - 0.5) * 400.0);
	vec3 ground = wing - vec3(17.320508, 10.0, 0.0);
	float direct = cloud_sunlight(wing, ray);
	float paired = cloud_sunlight(ground, ray);
	float vertical = cloud_sunlight(vec3(wing.x, 0.0, wing.z), ray);
	float error = max(abs(direct - paired), abs(1.0 - cloud_sunlight(vec3(wing.x, 1700.0, wing.z), ray)));
	ALBEDO = vec3(step(0.0001, error), step(0.01, abs(direct - vertical)), step(0.02, 1.0 - direct));
}
"""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Cloud projection needs a renderer")
		quit(2)
		return
	var config := SkyConfig.for_preset("fair_cumulus")
	config.motion = "aloft"
	config.wind_aloft_from_deg = 90.0
	config.wind_aloft_speed_mps = 20.0
	Atmosphere.ShadowSettings.apply({shadow_cloud = "on"})
	if not Atmosphere.configure_appearance(config):
		quit(1)
		return
	var env := Atmosphere.environment()
	var target := SubViewport.new()
	target.size = Vector2i(256, 96)
	target.own_world_3d = true
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(target)
	var camera := Camera3D.new()
	camera.position.z = 2.0
	target.add_child(camera)
	var screen := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	screen.mesh = quad
	var shader := Shader.new()
	shader.code = SOURCE
	var probe := ShaderMaterial.new()
	probe.shader = shader
	screen.material_override = probe
	target.add_child(screen)
	var ground := Atmosphere.ground_material(null)
	for frame in 90:
		if ground.get_shader_parameter("cloud_shadow_map_enabled") == true:
			break
		await RenderingServer.frame_post_draw
	var cached: bool = ground.get_shader_parameter("cloud_shadow_map_enabled") == true
	for entry: Dictionary in shader.get_shader_uniform_list():
		var value: Variant = ground.get_shader_parameter(entry.name)
		if value != null:
			probe.set_shader_parameter(entry.name, value)
	var success := true
	var fallback: Dictionary = {}
	for mode in (["cache", "missing_seed", "analytic", "off"] if cached else ["analytic", "off"]):
		probe.set_shader_parameter("cloud_shadow_map_enabled", mode in ["cache", "missing_seed"])
		if mode == "missing_seed":
			probe.set_shader_parameter("cloud_shadow_map_seed", 0)
		if mode == "off":
			probe.set_shader_parameter("cloud_shadow_strength", 0.0)
		var replay := PackedByteArray()
		for seconds in [4.0, 4.5, 5.0, 4.5]:
			Atmosphere.update_clouds(env, seconds)
			for frame in 2:
				await RenderingServer.frame_post_draw
			var pixels := target.get_texture().get_image()
			if pixels == null or pixels.get_size() != target.size:
				success = false
				break
			var counts := Vector3i.ZERO
			for y in pixels.get_height():
				for x in pixels.get_width():
					var pixel := pixels.get_pixel(x, y)
					counts += Vector3i(int(pixel.r > 0.5), int(pixel.g > 0.5), int(pixel.b > 0.5))
			var ok := counts == Vector3i.ZERO if mode == "off" else (
				counts.x == 0 and counts.y > 0 and counts.z > 0 and counts.z < pixels.get_width() * pixels.get_height())
			if seconds == 4.5:
				if replay.is_empty():
					replay = pixels.get_data()
				else:
					ok = ok and replay == pixels.get_data()
			if mode == "missing_seed":
				fallback[seconds] = pixels.get_data()
			elif mode == "analytic" and cached:
				ok = ok and fallback[seconds] == pixels.get_data()
			print("Sunbreak ", mode, " ", seconds, " mismatch, negative control, shaded ", counts)
			success = success and ok
	# Compare actual shade pixels with an independently specified aloft wind.
	probe.set_shader_parameter("cloud_shadow_strength", ground.get_shader_parameter("cloud_shadow_strength"))
	# The missing-seed and Off controls changed the sampler key and bypassed the tile.
	if cached:
		probe.set_shader_parameter("cloud_shadow_map_seed", ground.get_shader_parameter("cloud_shadow_map_seed"))
	for use_cache in ([false, true] if cached else [false]):
		var drift_ok := await _check_motion(target, probe, env, use_cache)
		success = success and drift_ok
	target.free()
	print("Sunbreak projection ", "PASS" if success else "FAIL", " cache=", cached)
	quit(0 if success else 1)


func _check_motion(target: SubViewport, probe: ShaderMaterial, env: Environment, cached: bool) -> bool:
	probe.set_shader_parameter("cloud_shadow_map_enabled", cached)
	var mean := SkyConfig.mean_wind_ned(Weather.preset("spatial-light-breeze-v1"))
	var masks := {}
	for motion in ["still", "follow_wind", "aloft"]:
		var selection := SkyConfig.for_preset("fair_cumulus")
		selection.motion = motion
		if motion == "aloft":
			selection.wind_aloft_from_deg = 90.0
			selection.wind_aloft_speed_mps = 2.5
		if not Atmosphere.configure_appearance(selection, mean):
			return false
		Atmosphere.update_clouds(env, 20.5)
		for frame in 2:
			await RenderingServer.frame_post_draw
		var image := target.get_texture().get_image()
		if image == null or image.get_size() != target.size:
			break
		masks[motion] = image.get_data()
	var drift_ok: bool = masks.size() == 3 and masks.follow_wind == masks.aloft and masks.follow_wind != masks.still
	print("Spatial cloud shade matches 2.5 m/s FROM east and differs from Still: ", drift_ok, " cache=", cached)
	return drift_ok
