## LGT-24: which shaders receive cloud shade, how it finds them, and that it follows the ground's own values.
## The headless renderer keeps no shader text, so there a stand-in replaces the include and the scene part is skipped.
## Run it with --rendering-driver opengl3 for all of it. check_cloud_shade.gd compares the drawn light.
extends SceneTree

const CloudShade := preload("res://render/world/cloud_shade.gd")
const Shaders := preload("res://render/world/cloud_shade_shaders.gd")
const SkyLight := preload("res://render/world/sky_light.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const SkyCards := preload("res://environment/sky_appearance_config.gd")
const SkyMirror := preload("res://render/sun/sky_mirror.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const World := preload("res://render/world/world.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	create_timer(60.0).timeout.connect(quit.bind(3))
	ShaderClock.register()
	Shaders.register()
	var renderer := DisplayServer.get_name() != "headless"
	if not renderer:
		Shaders.expand = _stand_in
	_test_text()
	_test_known()
	_test_values()
	_test_two_worlds()
	if renderer:
		await _test_world()
	else:
		print("headless: the scene part needs a renderer")
	print("Cloud shade: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(what: String, good: bool, detail := "") -> void:
	_checks += 1
	if not good:
		_failures += 1
		print("FAIL ", what, " ", detail)


static func _stand_in(source: String) -> String:
	var out := ""
	if source.contains(Shaders.AIR):
		out += "uniform vec4 openrc_air_haze;\n"
	if source.contains(Shaders.SUM):
		out += "vec3 openrc_sun_share() { return vec3(1.0); }\n"
	if source.contains(Shaders.INCLUDE):
		out += "float openrc_cloud_shade() { return 1.0; }\nvoid light() { float os_%s; }\n" % ("edge" if "BURLEY" in source else "none")
	var body := source.find("void ")
	return out + (source.substr(body).replace("OPENRC_AIR_OBJECT", "FOG = openrc_air_haze;").replace("OPENRC_SUN_BLEND", "float os_sum;") if body >= 0 else "")


func _test_text() -> void:
	var plain := "shader_type spatial;\nrender_mode diffuse_burley;\nvarying vec3 point;\nvoid fragment() {\n\tif (UV.x > 0.5) { ALBEDO = vec3(1.0); }\n}\nfloat after() { return 1.0; }"
	var out := Shaders.shaded(plain)
	var code: String = out.get("code", "")
	_check("a plain surface is shaded", code.contains("void light()") and code.count("void fragment()") == 1)
	_check("the position is stored inside fragment()", code.find("openrc_shade_point = ") > code.find("ALBEDO = vec3(1.0); }")
		and code.find("openrc_shade_point = ") < code.find("float after()"))
	_check("the functions come before the shader's own names", code.find("float openrc_cloud_shade") < code.find("varying vec3 point;"))
	_check("no preprocessor line or include mark is left", not code.contains("#") and not code.contains("@@"))
	_check("Burley only when the shader asks for it", code.contains("os_edge")
		and not Shaders.shaded(plain.replace("render_mode diffuse_burley;", "")).code.contains("os_edge"))
	_check("a second pass changes nothing", Shaders.shaded(code).get("why") == "own light()")
	_check("clear coat is stored", Shaders.shaded(plain.replace("ALBEDO = vec3(1.0);", "CLEARCOAT = 1.0;")).code.contains("openrc_shade_coat ="))
	# LGT-45: Compatibility alone would turn metal black in the dusk. The other renderers keep the engine's rule.
	var raw_ambient := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	for modes: String in ["render_mode diffuse_burley;", ""]:
		var text: String = Shaders.shaded(plain.replace("render_mode diffuse_burley;", modes)).code
		_check("reflections in the dusk (%s)" % modes, text.contains("specular_occlusion_disabled") == raw_ambient \
			and text.count("render_mode") == int(raw_ambient or modes != "") and text.find("openrc_shade_point = ") < text.find("float after()"), text)
	for row: Array in [
		["unshaded", plain.replace("diffuse_burley", "unshaded")],
		["vertex_lighting", plain.replace("diffuse_burley", "vertex_lighting")],
		["own light()", plain.replace("diffuse_burley", "fog_disabled") + "\nvoid light() { if (LIGHT.x > 0.0) { return; } DIFFUSE_LIGHT += vec3(1.0); }"],
		["RIM", plain.replace("ALBEDO = vec3(1.0);", "RIM = 1.0;")],
		["not a surface", "shader_type canvas_item;\nvoid fragment() { COLOR = vec4(1.0); }"],
		["not a surface", "// shader_type spatial;\nshader_type sky;"],
		["no fragment()", "shader_type spatial;\nvoid vertex() {}"],
	]:
		_check("left alone: %s" % row[0], Shaders.shaded(row[1]).get("why") == row[0], str(Shaders.shaded(row[1])))
	# LGT-27: a shader with its own light(), like smoke, keeps it and gets the one sum of sun and sky on Compatibility.
	var smoke := Shaders.shaded(plain + "\nvoid light() { if (LIGHT.x > 0.0) { DIFFUSE_LIGHT += vec3(1.0); } }\nfloat last() { return 1.0; }")
	if raw_ambient:
		var sum := "os_sum" if DisplayServer.get_name() == "headless" else "os_share"
		var summed: String = smoke.get("code", "")
		_check("own light() ends with the sum of sun and sky", summed.count("void light()") == 1 and not summed.contains("openrc_cloud_shade")
			and summed.rfind(sum) > summed.find("DIFFUSE_LIGHT += vec3(1.0);") and summed.rfind(sum) < summed.find("float last()")
			and summed.find("openrc_sun_share(") < summed.find("varying vec3 point;"), str(smoke))
	var hazy: String = smoke.get("code", "")
	_check("own light() gets the haze of the field, inside fragment()", hazy.rfind("openrc_air_haze") < hazy.find("float after()")
		and hazy.rfind("openrc_air_haze") > hazy.find("ALBEDO = vec3(1.0); }"), hazy)
	_check("and only once", Shaders.shaded(hazy).get("why") == "own light()")
	var still := Shaders.shaded(plain.replace("diffuse_burley", "fog_disabled") + "\nvoid light() { }")
	_check("own light() without fog is changed only where the engine adds light wrongly", still.has("code") == raw_ambient, str(still))
	# A comment or a brace in a comment must not move the end of fragment().
	var comment := Shaders.shaded("shader_type spatial;\n/* void light() { */\nvoid fragment() { // }\n\tALBEDO = vec3(0.5);\n}")
	_check("comments are ignored", comment.has("code") and comment.code.find("ALBEDO") < comment.code.find("openrc_shade_point = "))


## The list for the brand intro. A name that no longer exists costs a new player time, not an error.
func _test_known() -> void:
	var list := Shaders.known()
	_check("the list of known shaders reads", list.get("shaders", []).size() > 20 and list.get("materials", []).size() > 20, str(list.keys()))
	var plain := StandardMaterial3D.new()
	for path: String in list.get("shaders", []):
		_check("%s exists" % path, ResourceLoader.exists(path, "Shader"))
	var seen := {}
	for settings: Dictionary in list.get("materials", []):
		var material := Shaders.known_material(settings)
		for key: String in settings:
			_check("built-in setting %s" % key, key == "orm" or (key in plain and int(material.get(key)) == int(settings[key])))
		seen[JSON.stringify(settings, "", true)] = true
	_check("no built-in material is listed twice", seen.size() == list.get("materials", []).size())


## The numbers sent to all surfaces must give the ground's shade, which atmosphere.gd computes on the CPU.
func _test_values() -> void:
	var tile := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
	for card: String in ["classic", "fair_cumulus", "broken", "overcast"]:
		var config := SkyCards.for_preset(card)
		_check(card + " configures", Atmosphere.configure_appearance(config))
		var environment := Atmosphere.environment()
		World.SkyRetirement.retain_until_draw(environment.sky)
		Atmosphere.update_clouds(environment, 7.25)
		var ground := Atmosphere.ground_material(null)
		ground.set_shader_parameter("cloud_shadow_map_enabled", false)
		var pending := CloudShade.values_of(ground)
		_check(card + ": a pending tile keeps analytic shade", pending.get(&"openrc_shade_analytic") == true
			and pending.get(&"openrc_shade_tile") == null)
		var layered: bool = ground.get_shader_parameter("appearance_cloud_shadow") == true
		ground.set_shader_parameter("cloud_shadow_map_enabled", true)
		ground.set_shader_parameter("cloud_shadow_map_ground_enabled", true)
		ground.set_shader_parameter("cloud_shadow_map", tile)
		var seed_value: int = ground.get_shader_parameter("appearance_shadow_seed" if layered else "cloud_seed")
		ground.set_shader_parameter("cloud_shadow_map_seed", seed_value + 1)
		_check(card + ": reject a stale tile", CloudShade.values_of(ground) == pending)
		ground.set_shader_parameter("cloud_shadow_map_seed", seed_value)
		ground.set_shader_parameter("cloud_shadow_map_ground_enabled", false)
		_check(card + ": a sky-only tile keeps analytic shade", CloudShade.values_of(ground) == pending)
		ground.set_shader_parameter("cloud_shadow_map_ground_enabled", true)
		var values := CloudShade.values_of(ground)
		pending[&"openrc_shade_tile"] = tile
		pending[&"openrc_shade_analytic"] = false
		_check(card + ": the ready tile replaces only the noise lookup", values == pending)
		if values.is_empty():
			continue
		var worst := 0.0
		var darkest := 1.0
		for i in 60:
			var point := Vector3(i * 37.0 - 1100.0, 12.0, i * 23.0)
			var there := _shade(point, values)
			worst = maxf(worst, absf(there - Atmosphere.cloud_sunlight(point)))
			darkest = minf(darkest, there)
		_check(card + ": the same shade as the ground", worst < 0.0005 and darkest < 0.99, "worst %.4f darkest %.2f" % [worst, darkest])
		if layered:
			ground.set_shader_parameter("appearance_shadow_cluster", 0.8)
			for key: String in ["appearance_shadow_coverage", "appearance_shadow_density"]:
				var old: Variant = ground.get_shader_parameter(key)
				ground.set_shader_parameter(key, 0.0)
				_check(card + ": no tile shade with zero " + key, CloudShade.values_of(ground).is_empty())
				ground.set_shader_parameter(key, old)
		Atmosphere.ShadowSettings.apply({shadow_cloud = "off"})
		Atmosphere.update_cloud_shade(ground)
		_check(card + ": Cloud shadows Off removes it", CloudShade.values_of(ground).is_empty())
		Atmosphere.ShadowSettings.apply({shadow_cloud = "on"})
	Atmosphere.configure_appearance(SkyCards.for_preset("classic"))


## Home and a flight share the values while one replaces the other.
func _test_two_worlds() -> void:
	Atmosphere.configure_appearance(SkyCards.for_preset("fair_cumulus"))
	var environment := Atmosphere.environment()
	World.SkyRetirement.retain_until_draw(environment.sky)
	Atmosphere.update_clouds(environment, 7.25)
	var ground := Atmosphere.ground_material(null)
	ground.set_shader_parameter("cloud_shadow_map_enabled", true)
	ground.set_shader_parameter("cloud_shadow_map_seed", ground.get_shader_parameter("appearance_shadow_seed"))
	var leaving := CloudShade.new()
	var entering := CloudShade.new()
	leaving._ground = weakref(ground)
	leaving._follow_ground()
	entering._follow_ground()
	_check("a world without ground leaves the shade on", CloudShade._sent.get(&"openrc_shade_sun", Shaders.OFF) != Shaders.OFF)
	var light: bool = Atmosphere.SkyLight.enabled
	Atmosphere.SkyLight.enabled = true
	var sky := WorldEnvironment.new() # it has a sun to correct, but no ground yet
	sky.environment = Environment.new()
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sky.add_child(sun)
	root.add_child(sky)
	Atmosphere.ShadowSettings.apply_sun(sun, true)
	sun.shadow_enabled = true
	_check("(the scene has a sun to correct on Compatibility)", CloudShade.SunBlend.values_of(sky.environment,
		Atmosphere.ShadowSettings.casting_sun(root.find_world_3d())).is_empty() != (RenderingServer.get_current_rendering_method() == "gl_compatibility"))
	entering._owner = weakref(sky)
	entering._follow_ground()
	_check("nor does its sun", CloudShade._sent.get(&"openrc_shade_sun", Shaders.OFF) != Shaders.OFF)
	# LGT-46: Projected shadows, or none, take the maps from the sun. It shines through film all the same.
	sun.rotation_degrees = Vector3(-10.0, 30.0, 0.0)
	sun.shadow_enabled = false
	entering._ground = weakref(ground)
	entering._follow_ground()
	var toward: Vector4 = CloudShade._sent.get(Shaders.TOWARD, Vector4.ZERO)
	_check("a sun without shadow maps shines through film, from where it stands", toward.w == 1.0
		and Vector3(toward.x, toward.y, toward.z).is_equal_approx(sun.global_basis.z.normalized()))
	sun.light_energy = 0.0
	entering._follow_ground()
	_check("and at night nothing is left of it", (CloudShade._sent[Shaders.TOWARD] as Vector4).w == 0.0)
	sky.free()
	Atmosphere.SkyLight.enabled = light
	entering._ground = weakref(ground)
	entering._follow_ground()
	leaving._let_go()
	_check("the world that leaves does not take the shade along", CloudShade._sent.get(&"openrc_shade_sun", Shaders.OFF) != Shaders.OFF)
	entering._let_go()
	_check("the last one switches it off", CloudShade._sent.get(&"openrc_shade_sun", Shaders.OFF) == Shaders.OFF)
	Atmosphere.configure_appearance(SkyCards.for_preset("classic"))


func _shade(point: Vector3, values: Dictionary) -> float:
	var sun: Vector4 = values[&"openrc_shade_sun"]
	var deck: Vector4 = values[&"openrc_shade_deck"]
	var look: Vector4 = values[&"openrc_shade_look"]
	var ray := Vector3(sun.x, sun.y, sun.z)
	var cells := SkyMirror.intercept(point, ray, deck.x) * deck.y + Vector2(look.x, look.y)
	var density := SkyMirror.cloud_density(cells, values[&"openrc_shade_seed"], deck.z, deck.w)
	if look.z > 0.5:
		density = SkyMirror.stratus_body(density, ray.y, deck.z)
	return 1.0 - clampf(sun.w * density * look.w, 0.0, 1.0) * smoothstep(0.01, 0.1, ray.y)


func _test_world() -> void:
	var before := SkyLight.enabled
	var own := Shader.new()
	own.code = "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(0.2); }"
	var text := own.code
	var painted := MeshInstance3D.new()
	painted.mesh = BoxMesh.new()
	painted.material_override = ShaderMaterial.new()
	painted.material_override.shader = own
	root.add_child(painted)
	SkyLight.enabled = false
	var plain := World.OwnedWorldEnvironment.new()
	plain.environment = Environment.new()
	root.add_child(plain)
	_check("the default light changes no shader", not RenderingServer.frame_pre_draw.is_connected(plain.cloud_shade._before_draw)
		and not Shaders.handled.has(own.get_rid()))
	plain.free()
	SkyLight.enabled = true
	var world := World.OwnedWorldEnvironment.new()
	world.environment = Environment.new()
	root.add_child(world)
	var late := MeshInstance3D.new()
	late.mesh = BoxMesh.new()
	var standard := StandardMaterial3D.new()
	standard.metallic = 0.4
	standard.albedo_color = Color.RED
	late.mesh.material = standard
	root.add_child(late)
	var dust := CPUParticles3D.new()
	dust.mesh = QuadMesh.new()
	dust.mesh.material = StandardMaterial3D.new()
	dust.mesh.material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	root.add_child(dust)
	var mist := GPUParticles3D.new()
	mist.draw_pass_1 = QuadMesh.new()
	mist.draw_pass_1.material = StandardMaterial3D.new()
	mist.draw_pass_1.material.backlight_enabled = true
	root.add_child(mist)
	for i in 4:
		await process_frame
		world.cloud_shade._before_draw()
	var original := own.get_rid()
	_check("a shader in the scene is shaded", Shaders.handled.get(original) == "shaded")
	_check("its materials draw with a new shader first", Shaders._due.has(original)
		and RenderingServer.shader_get_code(Shaders._due[original].copy.get_rid()).contains("openrc_shade_point"))
	_check("the original keeps its text meanwhile", not RenderingServer.shader_get_code(original).contains("openrc_shade_point"))
	# Material classes hide their shader, so ask the engine the same way.
	var ear := Shaders.Ear.new()
	root.add_child(ear)
	var heard := {}
	ear.answered.connect(func(material: Material, shader: RID) -> void: heard[material] = shader)
	var swapped := StandardMaterial3D.new() # new material and features on a known node
	swapped.clearcoat_enabled = true
	swapped.emission_enabled = true
	ear.ask(standard)
	ear.ask(swapped)
	ear.ask(dust.mesh.material)
	ear.ask(mist.draw_pass_1.material)
	await process_frame
	_check("particles are shaded too", Shaders.handled.get(heard.get(dust.mesh.material)) == "shaded"
		and Shaders.handled.get(heard.get(mist.draw_pass_1.material)) == "shaded")
	_check("the engine names each built-in shader", heard.size() == 4 and heard[standard] != heard[swapped]
		and RenderingServer.shader_get_code(heard[swapped]).contains("CLEARCOAT")
		and not RenderingServer.shader_get_code(heard[standard]).contains("CLEARCOAT"), str(heard))
	_check("a node added later is shaded", Shaders.handled.get(heard.get(standard)) == "shaded"
		and Shaders._due[heard[standard]].dressed.has(standard.get_instance_id()))
	late.material_override = swapped
	for i in 6:
		await process_frame
		world.cloud_shade._before_draw()
	_check("a new material on an old node is found", Shaders.handled.get(heard.get(swapped)) == "shaded")
	var brief := StandardMaterial3D.new() # a flight that ends before the original's turn
	brief.grow = true
	brief.clearcoat_enabled = true
	ear.ask(brief)
	await process_frame
	var orphan: RID = heard[brief]
	Shaders.dress(brief, orphan)
	heard.erase(brief)
	brief = null
	await process_frame
	await process_frame
	_check("a shader waits for its text without its material", Shaders._due.has(orphan)
		and RenderingServer.shader_get_code(orphan).contains("CLEARCOAT"))
	Shaders._due_from = 0
	for i in Shaders._due.size():
		Shaders.catch_up()
	_check("the originals get the text too, for later materials", Shaders._due.is_empty()
		and RenderingServer.shader_get_code(original).contains("openrc_shade_point")
		and RenderingServer.shader_get_code(heard[swapped]).contains("openrc_shade_point"))
	_check("the game's shader keeps its text", own.code == text)
	_check("no ground, no shade", CloudShade._sent.get(&"openrc_shade_sun", Shaders.OFF) == Shaders.OFF)
	Shaders.release()
	_check("a copy without materials is freed", not Shaders._copies.has(orphan))
	var copies := Shaders._copies.size()
	Shaders.release()
	_check("a copy stays while a material draws with it", Shaders._copies.size() == copies and Shaders._copies.has(original))
	painted.free()
	Shaders.release()
	_check("and goes with the last one", not Shaders._copies.has(original) and Shaders._copies.size() == copies - 1)
	dust.free()
	mist.free()
	late.free()
	world.cloud_shade._before_draw()
	root.remove_child(world)
	_check("leaving the scene lets go", not RenderingServer.frame_pre_draw.is_connected(world.cloud_shade._before_draw)
		and not node_added.is_connected(world.cloud_shade._add))
	root.add_child(world)
	_check("and it can come back", RenderingServer.frame_pre_draw.is_connected(world.cloud_shade._before_draw))
	world.free()
	SkyLight.enabled = before
