## LGT-32: haze colours distance, by one law for every surface (render/world/air.gd, air.gdshaderinc).
## Headless: the numbers and which shaders get the haze. The pixel part needs a renderer. It draws painted cards at several
## distances and compares them with the law, calculated by a shader of the test, by day, at dusk and at night.
extends SceneTree

const Air := preload("res://render/world/air.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Shaders := preload("res://render/world/cloud_shade_shaders.gd")
const Preferences := preload("res://render/field_detail_preferences.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const SkyLight := preload("res://render/world/sky_light.gd")
const World := preload("res://render/world/world.gd")
const PAINTS := [Color(0.02, 0.02, 0.02), Color(0.18, 0.18, 0.18), Color(0.05, 0.12, 0.03), Color(0.75, 0.70, 0.65)]
const DISTANCES := [100.0, 1500.0, 4000.0, 9000.0]
const TILE := 20
## The law again, for a picture without the engine's fog or light.
const LAW := """shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://render/world/air_object.gdshaderinc"
uniform vec3 paint;
uniform vec3 fill;
void fragment() {
	vec3 ray = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	float path = length(ray);
	ray /= path;
	vec3 light = openrc_air_toward(ray, openrc_air_haze.rgb, openrc_air_sun.xyz, openrc_air_beam.rgb, openrc_air_glow1.rgb, openrc_air_glow1_at.xyz, openrc_air_sun.w, openrc_air_beam.w);
	vec3 through = openrc_air_through(openrc_air_haze.w, CAMERA_POSITION_WORLD, ray, path);
	ALBEDO = encode_for_engine(mix(light, paint * fill, through));
	OPENRC_NO_AIR
}
"""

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
	Preferences.ensure_ground_global()
	Shaders.register()
	_numbers()
	if DisplayServer.get_name() != "headless": # the headless renderer keeps no shader text
		_which_shaders()
		await _pictures()
	print("air: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _numbers() -> void:
	var before := 10.0
	for visibility_km: float in [80.0, 40.0, 23.0, 12.0, 5.0, 1.0]:
		var ratio := Air.colour(Atmosphere.KOSCHMIEDER / (visibility_km * 1000.0))
		_check("red goes farther than green, and green farther than blue, at %d km" % visibility_km,
			ratio.x < 1.0 and ratio.y == 1.0 and ratio.z > 1.0, str(ratio))
		_check("thicker haze is greyer, at %d km" % visibility_km, ratio.z / ratio.x < before, str(ratio))
		before = ratio.z / ratio.x
	_check("no haze has no colour", Air.colour(0.0) == Vector3.ONE)
	var none := Air.values_of(null)
	_check("a world without fog has clear air", none[&"openrc_air_haze"] == Vector4.ZERO and none[Air.MIST] == Vector4.ZERO)
	for key: StringName in Air.SHARED:
		_check("%s starts neutral in the project and in the export check" % key, Preferences.LIGHT_VECTORS.get(key) == Air.SHARED[key]
			and ProjectSettings.get_setting("shader_globals/%s" % key, {}).get("value") == Air.SHARED[key])
	_mist()
	_mist_between_steps()
	var environment := Atmosphere.environment()
	World.SkyRetirement.retain_until_draw(environment.sky)
	var sky := environment.sky.sky_material as ShaderMaterial
	var values := Air.values_of(environment)
	var haze: Vector3 = sky.get_shader_parameter("haze_lin")
	_check("surfaces fade into the horizon that the sky draws", values[&"openrc_air_haze"] == Vector4(haze.x, haze.y, haze.z, Atmosphere.visual_beta()))
	_check("a clear day has colour in its distances", values[Air.COLOUR].z / values[Air.COLOUR].x > 1.4, str(values[Air.COLOUR]))
	Air.enabled = false
	_check("--air=0 gives grey haze", Air.values_of(environment)[Air.COLOUR] == Vector4(1.0, 1.0, 1.0, 0.0))
	Air.enabled = true
	environment.fog_enabled = false
	_check("no fog, no haze", Air.values_of(environment)[&"openrc_air_haze"] == Vector4.ZERO)


## LGT-33: the hour and the card decide how much, and an aircraft stays clear in all of it.
func _mist() -> void:
	_check("mist belongs to the morning", Air.morning(65.0, 0.0) == 1.0 and Air.morning(295.0, 0.0) == 0.0 and Air.morning(180.0, 60.0) == 0.0)
	_check("it gathers before dawn, and the sun clears it", Air.morning(8.0, -26.0) < Air.morning(20.0, -20.0)
		and Air.morning(20.0, -20.0) < Air.morning(60.0, -2.0) and Air.morning(75.0, 10.0) < 1.0 and Air.morning(85.0, 20.0) == 0.0)
	_check("little mist forms under closed clouds", Air.morning(65.0, 0.0, 1.0) < 0.3)
	_check("Settings offers every strength", DisplayPreferences.MORNING_MIST_LEVELS == Array(Air.MIST_CHOICES.keys(), TYPE_STRING, "", null))
	_check("no mist, no layer", Air.mist(0.0, 1.0e-4) == Vector4.ZERO)
	var last := 0.0
	for step in 241: # one night and morning, without a jump
		var level := Air.morning(step * 0.5, -25.0 + step * 0.2)
		_check("mist grows and fades without a jump", absf(level - last) < 0.05, "%d: %.3f %.3f" % [step, last, level])
		last = level
	for visibility_km: float in [40.0, 23.0, 12.0, 6.0]:
		var beta := Atmosphere.KOSCHMIEDER / (visibility_km * 1000.0)
		var layer := Air.mist(1.0, beta)
		for height: float in [0.5, 5.0, 20.0, 60.0]: # an aircraft 100 m away from an eye at 1.7 m
			var through := _through(layer, 1.7, (height - 1.7) / 100.0, 100.0) * exp(-beta * Air.colour(beta).z * 100.0)
			_check("an aircraft at 100 m and %.1f m keeps its contrast, visibility %d km" % [height, visibility_km], through >= Air.CLEAR_SHARE - 0.0001, str(through))
		if visibility_km >= 23.0:
			_check("trees stand in mist, their tops less than their feet, visibility %d km" % visibility_km,
				_through(layer, 1.7, 0.0, 700.0) < 0.45 and _through(layer, 1.7, 15.0 / 700.0, 700.0) > _through(layer, 1.7, 0.0, 700.0) + 0.15,
				"%.2f %.2f" % [_through(layer, 1.7, 0.0, 700.0), _through(layer, 1.7, 15.0 / 700.0, 700.0)])
			_check("the sky overhead stays clear", _through(layer, 1.7, 0.7, 20000.0) > 0.995)


## Match World._apply_frame_sky. The sky holds the intermediate frame when the
## air uniforms are published, but the shared state has returned to the step.
func _mist_between_steps() -> void:
	var saved := Atmosphere.state
	var now := _sky_at(65.0, 9.0)
	var later := _sky_at(65.0, 9.1)
	Atmosphere.state = now
	var environment := Atmosphere.environment()
	World.SkyRetirement.retain_until_draw(environment.sky)
	var sky := environment.sky.sky_material as ShaderMaterial
	var start: Vector4 = Air.values_of(environment)[Air.MIST]
	Atmosphere.state = World.frame_state(now, later, 0.5)
	Atmosphere.apply_state_to_sky(sky)
	Atmosphere.state = now
	var middle: Vector4 = Air.values_of(environment)[Air.MIST]
	var expected := Air.mist(Air.morning(65.0, 9.05, Atmosphere._deck_cover()), environment.fog_density)
	_check("mist follows the rising solar disc between sky steps", middle.x < start.x and middle.is_equal_approx(expected),
		"start %.8f, middle %.8f, expected %.8f" % [start.x, middle.x, expected.x])
	_check("holding the frame holds the mist", Air.values_of(environment)[Air.MIST] == middle)
	Air.mist_strength = 0.0
	_check("Off suppresses mist between sky steps", Air.values_of(environment)[Air.MIST] == Vector4.ZERO)
	Air.mist_strength = 1.0
	Atmosphere.state = _sky_at(295.0, -20.0)
	Atmosphere.apply_state_to_sky(sky)
	_check("an eastern moon does not bring morning mist", Atmosphere.state.light_source == "moon"
		and Air.values_of(environment)[Air.MIST] == Vector4.ZERO)
	Atmosphere.state = now
	environment.sky = null
	_check("without a sky material the step supplies the sun", Air.values_of(environment)[Air.MIST] == start)
	Atmosphere.state = {}
	_check("fixed Day has no mist", Air.values_of(environment)[Air.MIST] == Vector4.ZERO)
	Atmosphere.state = saved


static func _sky_at(azimuth: float, elevation: float) -> Dictionary:
	return World.SkyState.state({sun = {azimuth_deg = azimuth, elevation_deg = elevation}, lst_deg = 0.0,
		moon = {azimuth_deg = 90.0, elevation_deg = 12.0, phase_angle_deg = 0.0, illuminated = 1.0}})


## openrc_mist_to_point() of air_light.gdshaderinc.
static func _through(layer: Vector4, eye: float, rise: float, path: float) -> float:
	var from := layer.y * maxf(eye - layer.z, 0.0)
	var to := layer.y * maxf(eye + rise * path - layer.z, 0.0)
	var mean := exp(-from) if absf(to - from) < 0.001 else (exp(-from) - exp(-to)) / (to - from)
	var depth := layer.x * path * mean
	return exp(-depth * depth / (depth + layer.w))


func _which_shaders() -> void:
	var head := "shader_type spatial;\n%s\nvoid fragment() { ALBEDO = vec3(0.5); %s }\n%s"
	var light := "void light() { DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION; }"
	for case: Array in [["", "", "", true], ["render_mode fog_disabled;", "", "", false], ["render_mode blend_add;", "", "", false],
			["", "FOG = vec4(0.0);", "", false], ["", "", light, true], ["render_mode blend_mix, depth_draw_never;", "EMISSION = vec3(1.0);", "", true]]:
		var code: String = Shaders.shaded(head % case.slice(0, 3)).get("code", "")
		_check("haze goes to a surface that shows the engine's fog, not to %s" % [case.slice(0, 3)], code.contains("openrc_air_haze") == case[3])
	_check("an unshaded surface keeps the engine's fog", Shaders.shaded(head % ["render_mode unshaded;", "", ""]).get("why") == "unshaded")


func _pictures() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(PAINTS.size() * TILE, DISTANCES.size() * TILE)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.own_world_3d = true
	root.add_child(view)
	var camera := Camera3D.new()
	camera.far = 20000.0
	camera.near = 1.0
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = DISTANCES.size()
	camera.position.y = 2.0
	view.add_child(camera)
	var law := Shader.new()
	law.code = LAW
	var painted := []
	var judges := []
	for row in DISTANCES.size():
		for column in PAINTS.size():
			var tile := MeshInstance3D.new()
			tile.mesh = QuadMesh.new()
			tile.position = Vector3(column - (PAINTS.size() - 1) * 0.5, camera.position.y + (DISTANCES.size() - 1) * 0.5 - row, -DISTANCES[row])
			view.add_child(tile)
			var material := StandardMaterial3D.new()
			material.albedo_color = PAINTS[column].linear_to_srgb()
			material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			material.metallic_specular = 0.0
			material.roughness = 1.0
			var judge := ShaderMaterial.new()
			judge.shader = law
			judge.set_shader_parameter("paint", Vector3(PAINTS[column].r, PAINTS[column].g, PAINTS[column].b))
			painted.append([tile, material])
			judges.append([tile, judge])
	var ear := Shaders.Ear.new()
	ear.answered.connect(func(_material: Material, shader: RID) -> void: Shaders.shade(shader))
	root.add_child(ear)
	ear.ask(painted[0][1])
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.ambient_light_color = Color.WHITE
	var owner := WorldEnvironment.new()
	owner.environment = environment
	view.add_child(owner)
	# haze, glow toward the camera's view, fill, exposure
	for light: Array in [["day", Vector3(0.58, 0.77, 0.85), Vector3.ZERO, 0.45, 0.8], ["dusk", Vector3(0.05, 0.07, 0.12), Vector3(0.30, 0.10, 0.02), 0.04, 2.0],
			["dark", Vector3(4e-6, 5e-6, 9e-6), Vector3.ZERO, 3e-6, 60000.0]]:
		if light[0] == "dark" and RenderingServer.get_current_rendering_method() == "mobile":
			continue # its picture holds 10 bits: the game stores night light multiplied (stored_light.gd)
		var beta := Atmosphere.KOSCHMIEDER / 23000.0
		var ratio := Air.colour(beta)
		var values := {Air.COLOUR: Vector4(ratio.x, ratio.y, ratio.z, 0.0), &"openrc_air_haze": Vector4(light[1].x, light[1].y, light[1].z, beta),
			&"openrc_air_glow1": Vector4(light[2].x, light[2].y, light[2].z, 0.0), &"openrc_air_glow1_at": Vector4(0.2, 0.0, -1.0, 0.0),
			&"openrc_air_beam": Vector4(0.0, 0.0, 0.0, 0.3)}
		for key: StringName in values:
			RenderingServer.global_shader_parameter_set(key, values[key])
		environment.ambient_light_energy = light[3]
		environment.tonemap_exposure = light[4]
		for pair: Array in judges:
			(pair[1] as ShaderMaterial).set_shader_parameter("fill", Vector3.ONE * float(light[3]))
			pair[0].material_override = pair[1]
		var right := await _picture(view)
		for pair: Array in painted:
			pair[0].material_override = pair[1]
		var drawn := await _picture(view)
		var worst := 0.0
		for row in DISTANCES.size():
			for column in PAINTS.size():
				var at := Vector2i(column * TILE + TILE / 2, row * TILE + TILE / 2)
				var a := right.get_pixelv(at)
				var b := drawn.get_pixelv(at)
				var apart := maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) * 255.0
				worst = maxf(worst, apart)
				if apart > 4.0:
					print("  %s %d m paint %d: law %s, drawn %s" % [light[0], DISTANCES[row], column, a.to_html(false), b.to_html(false)])
		_check("%s: a painted card fades by the law" % light[0], worst <= 4.0, "%.1f of 255" % worst)
		var near := drawn.get_pixel(TILE / 2, TILE / 2)
		var far := drawn.get_pixel(TILE / 2, view.size.y - TILE / 2)
		_check("%s: the picture is not empty" % light[0], far.get_luminance() > near.get_luminance() + 0.05, "%s %s" % [near, far])
		if light[0] == "day":
			var horizon: float = light[1].z / (light[1].x + light[1].y + light[1].z)
			_check("a dark hill turns blue on its way to the horizon", _blueness(drawn, 1) > _blueness(drawn, 2) + 0.005
				and _blueness(drawn, 2) > _blueness(drawn, 3) + 0.015 and _blueness(drawn, 3) > horizon + 0.02,
				"%.3f %.3f %.3f, horizon %.3f" % [_blueness(drawn, 1), _blueness(drawn, 2), _blueness(drawn, 3), horizon])


func _blueness(picture: Image, row: int) -> float:
	var c := picture.get_pixel(TILE / 2, row * TILE + TILE / 2).srgb_to_linear()
	return c.b / maxf(c.r + c.g + c.b, 1e-6)


func _picture(view: SubViewport) -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return view.get_texture().get_image()
