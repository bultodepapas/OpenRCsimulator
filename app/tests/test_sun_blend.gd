## LGT-27: Compatibility adds a shadowed sun to the sky's light on the screen (render/world/sun_blend.gdshaderinc).
## The exact answer comes from the engine: without shadows it adds both lights before the tone curve. So each picture with
## shadows, corrected, must look like the one without. The pixel part needs --rendering-driver opengl3.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const Shaders := preload("res://render/world/cloud_shade_shaders.gd")
const SkyLight := preload("res://render/world/sky_light.gd")
const SunBlend := preload("res://render/world/sun_blend.gd")
const PAINTS := [Color(0.8, 0.8, 0.8), Color(0.18, 0.18, 0.18), Color(0.12, 0.2, 0.05), Color(0.55, 0.03, 0.05), Color(0.05, 0.1, 0.4), Color(0.7, 0.5, 0.04)]
## Sky fill, sun at right angles to a level surface, exposure, height of the sun, and haze in front (colour, optical depth):
## day, golden hour, a thin overcast, moonlight, a far hill by day and at golden hour.
const LIGHTS := [
	[Vector3(0.28, 0.35, 0.47), Vector3(1.55, 1.33, 1.12), 0.6, 45.0], [Vector3(0.10, 0.10, 0.13), Vector3(0.85, 0.47, 0.19), 1.15, 12.0],
	[Vector3(0.83, 0.87, 0.92), Vector3(0.20, 0.20, 0.20), 0.6, 60.0], [Vector3(2e-6, 2e-6, 3e-6), Vector3(9e-6, 9e-6, 9e-6), 60000.0, 40.0],
	[Vector3(0.28, 0.35, 0.47), Vector3(1.55, 1.33, 1.12), 0.6, 45.0, Vector3(0.58, 0.77, 0.85), 0.9], [Vector3(0.10, 0.10, 0.13), Vector3(0.85, 0.47, 0.19), 1.15, 12.0, Vector3(0.45, 0.28, 0.15), 0.6]]
const TILE := 24

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_go.call_deferred()


func _check(name: String, passed: bool, detail := "") -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL: %s %s" % [name, detail])


func _go() -> void:
	SkyLight.enabled = true
	Shaders.register()
	var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 1.0
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.shadow_enabled = false
	_check("a sun without shadows needs no correction", SunBlend.values_of(environment, sun).is_empty())
	sun.shadow_enabled = true
	_check("a shadowed sun is corrected on Compatibility only", SunBlend.values_of(environment, sun).is_empty() != compatibility)
	SkyLight.enabled = false
	_check("the old light has no correction", SunBlend.values_of(environment, sun).is_empty())
	SkyLight.enabled = true
	if compatibility and DisplayServer.get_name() != "headless":
		await _pictures(environment, sun)
	print("sun blend: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _pictures(environment: Environment, sun: DirectionalLight3D) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(PAINTS.size() * TILE, TILE)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.own_world_3d = true
	view.positional_shadow_atlas_size = 0
	root.add_child(view)
	var owner := WorldEnvironment.new()
	owner.environment = environment
	view.add_child(owner)
	sun.reparent(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.0
	view.add_child(camera)
	camera.look_at_from_position(Vector3(0, 5, 0), Vector3.ZERO, Vector3.FORWARD)
	for i in PAINTS.size():
		var tile := MeshInstance3D.new()
		var mesh := PlaneMesh.new()
		mesh.size = Vector2.ONE
		var material := StandardMaterial3D.new()
		material.albedo_color = PAINTS[i].linear_to_srgb()
		material.roughness = 1.0
		material.metallic_specular = 0.0
		mesh.material = material
		if i == PAINTS.size() - 1: # a shader with its own light(), like smoke, gets the same sum
			var own := Shader.new()
			own.code = "shader_type spatial;\nuniform vec3 paint;\nvoid fragment() { ALBEDO = paint; ROUGHNESS = 1.0; SPECULAR = 0.0; }\nvoid light() { DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL, LIGHT), 0.0) / PI; }"
			mesh.material = ShaderMaterial.new()
			mesh.material.shader = own
			mesh.material.set_shader_parameter("paint", Vector3(PAINTS[i].r, PAINTS[i].g, PAINTS[i].b))
			Shaders.shade(own.get_rid())
			_check("a shader with its own light() is corrected", Shaders.handled.get(own.get_rid()) == "shaded")
		tile.mesh = mesh
		tile.position.x = i - (PAINTS.size() - 1) * 0.5
		view.add_child(tile)
		if i == 0:
			var ear := Shaders.Ear.new()
			ear.answered.connect(func(_material: Material, shader: RID) -> void: Shaders.shade(shader))
			root.add_child(ear)
			ear.ask(material)
	var before := 0.0
	var after := 0.0
	var worst := 0.0
	for light: Array in LIGHTS:
		environment.ambient_light_color = Color(light[0].x, light[0].y, light[0].z).linear_to_srgb() if light[2] < 100.0 else Color(light[0].x * 1e4, light[0].y * 1e4, light[0].z * 1e4).linear_to_srgb()
		environment.ambient_light_energy = 1.0 if light[2] < 100.0 else 1e-4
		environment.tonemap_exposure = light[2]
		var peak: float = maxf(light[1].x, maxf(light[1].y, light[1].z))
		sun.light_color = Color(light[1].x / peak, light[1].y / peak, light[1].z / peak).linear_to_srgb()
		sun.rotation_degrees = Vector3(-light[3], 30.0, 0.0)
		sun.light_energy = peak
		sun.shadow_enabled = false
		_send({})
		var haze: Vector3 = light[4] if light.size() > 4 else Vector3.ZERO
		RenderingServer.global_shader_parameter_set(&"openrc_air_haze", Vector4(haze.x, haze.y, haze.z, light[5] / camera.position.y if light.size() > 4 else 0.0))
		var right := await _picture(view)
		sun.shadow_enabled = true
		sun.light_energy = peak * Atmosphere.shadow_blend()
		var plain := await _picture(view)
		_send(SunBlend.values_of(environment, sun))
		var corrected := await _picture(view)
		for i in PAINTS.size():
			var at := Vector2i(i * TILE + TILE / 2, TILE / 2)
			before += _apart(plain.get_pixelv(at), right.get_pixelv(at))
			var left := _apart(corrected.get_pixelv(at), right.get_pixelv(at))
			after += left
			worst = maxf(worst, left)
			print("  exposure %.2f paint %s: correct %s, engine %s, corrected %s" % [light[2], PAINTS[i].to_html(false),
				right.get_pixelv(at).to_html(false), plain.get_pixelv(at).to_html(false), corrected.get_pixelv(at).to_html(false)])
	var count := LIGHTS.size() * PAINTS.size()
	print("  mean luminance error, 8-bit steps: engine %.1f, corrected %.1f, worst %.1f" % [before / count, after / count, worst])
	_check("the engine's own sum is wrong, so the correction has a purpose", before / count > 10.0, str(before / count))
	_check("the corrected sum is close to the correct one", after / count < 5.0 and worst < 14.0, "%.1f %.1f" % [after / count, worst])


func _send(values: Dictionary) -> void:
	for key: StringName in SunBlend.OFF:
		RenderingServer.global_shader_parameter_set(key, values.get(key, SunBlend.OFF[key]))


func _picture(view: SubViewport) -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return view.get_texture().get_image()


func _apart(a: Color, b: Color) -> float:
	return absf((a.r - b.r) * 0.2126 + (a.g - b.g) * 0.7152 + (a.b - b.b) * 0.0722) * 255.0
