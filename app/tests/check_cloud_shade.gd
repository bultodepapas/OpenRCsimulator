## LGT-24: the surface model in cloud_shade.gdshaderinc against the engine's own, and the cloud shade it adds.
## Every lit shader of the app and a set of StandardMaterial3Ds is drawn under a sun and a lamp, then again with the
## added light(). Without shade both pictures must match. With a solid cloud the sun must go and the lamp must stay.
## Needs a real renderer: --rendering-driver opengl3, or --rendering-method mobile / forward_plus on a GPU.
extends SceneTree

const CloudShade := preload("res://render/world/cloud_shade_shaders.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const SIZE := 64
## Largest and mean difference allowed between the two pictures, in 8-bit steps. A few values may differ more: Mobile
## calculates with 16-bit numbers, which shows in the one or two pixels of a mirror-smooth glint.
const PEAK := 10.0
const GLINT_VALUES := 9
## Apple's GPU (M1, Metal) needs more room for two reasons that are not light. It moves single pixels on the edges of a
## painted pattern from one version of a shader to the next. And the engine's own highlight, in 16-bit numbers, draws
## black pixels on the unlit edge of glossy balls; the added light() does not, so those pixels are left out.
const GLINT_VALUES_APPLE := 240 # 80 pixels of 4,096
const MEAN_APPLE := 1.0
const MEAN := 0.6

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("check_cloud_shade needs a renderer")
		quit(2)
		return
	ShaderClock.register()
	Atmosphere._set_cloud_offset(Vector2.ZERO)
	CloudShade.register()
	var materials := _standard()
	for path: String in _shaders("res://"):
		var material := ShaderMaterial.new()
		material.shader = load(path)
		materials[path.trim_prefix("res://")] = material
	var part := [0, 1] # --part=0/6 draws every sixth surface, so that several runs can share the work
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = Array(arg.trim_prefix("--part=").split("/")).map(func(v: String) -> int: return int(v))
	var all := materials.keys()
	for i in all.size():
		if i % int(part[1]) != int(part[0]):
			materials.erase(all[i])
	create_timer(300.0).timeout.connect(quit.bind(3))
	var names: Array = []
	var ear := CloudShade.Ear.new()
	var heard := {}
	ear.answered.connect(func(material: Material, shader: RID) -> void: heard[material] = shader)
	root.add_child(ear)
	var rids := {}
	var own := {} # shaders that keep their own light(), and with it their own clouds
	for key: String in materials:
		var material: Material = materials[key]
		var rid := RID()
		if material is ShaderMaterial:
			rid = material.shader.get_rid()
		else:
			ear.ask(material)
			await process_frame
			await process_frame
			if not heard.has(material):
				_check("%s: the engine names its shader" % key, false)
				continue
			rid = heard[material]
		var out := CloudShade.shaded(RenderingServer.shader_get_code(rid))
		if out.has("why"):
			print("left alone: ", key, " (", out.why, ")")
			_check(key + ": only own light(), unshaded and rim are left", out.why in ["own light()", "unshaded", "not a surface", "RIM"])
			continue
		names.append(key)
		rids[key] = rid
		if not (out.code as String).contains("openrc_cloud_shade("):
			own[key] = true
		if OS.get_cmdline_user_args().has("--verbose"):
			print("cell ", names.size() - 1, " ", key)
	var stage := _stage(names, materials)
	var before := await _draw(stage)
	var again := await _draw(stage)
	for key: String in rids:
		if OS.get_cmdline_user_args().has("--verbose"):
			print("shade ", key)
		CloudShade.shade(rids[key])
	var open := await _draw(stage)
	_cover(1.0)
	var closed := await _draw(stage)
	# Hold the whole fixture near cell zero. At half coverage the five-octave
	# noise there is 0.276 for seed 2 (clear) and 0.794 for seed 11 (opaque).
	# Leave the white tile bound to catch accidental use of a stale seed.
	RenderingServer.global_shader_parameter_set(&"openrc_shade_deck", Vector4(1500.0, 0.00001, 0.5, 0.0))
	RenderingServer.global_shader_parameter_set(&"openrc_shade_analytic", true)
	RenderingServer.global_shader_parameter_set(&"openrc_shade_seed", 2)
	var clear_seed := await _draw(stage)
	RenderingServer.global_shader_parameter_set(&"openrc_shade_seed", 11)
	var opaque_seed := await _draw(stage)
	RenderingServer.global_shader_parameter_set(&"openrc_shade_analytic", false)
	_cover(1.0)
	(stage.sun as DirectionalLight3D).visible = false
	var no_sun := await _draw(stage)
	var worst := 0.0
	var mean := MEAN_APPLE if "Apple" in RenderingServer.get_video_adapter_name() else MEAN
	for i in names.size():
		var same := _difference(before, open, i, stage.columns)
		var noise := _difference(before, again, i, stage.columns)
		var shade := _difference(no_sun, closed, i, stage.columns)
		worst = maxf(worst, same.x)
		var steady := noise.x <= PEAK # else the engine's picture changes by itself, and only the mean says something
		_check("%s: same light without a cloud, peak %.1f mean %.2f (repeat %.1f)" % [names[i], same.x, same.y, noise.x],
			(same.x <= PEAK + noise.x or not steady) and same.y <= mean + noise.y)
		if own.has(names[i]):
			continue
		var clear_error := _difference(open, clear_seed, i, stage.columns)
		var opaque_error := _difference(closed, opaque_seed, i, stage.columns)
		_check("%s: pending tiles follow the new seed, mean errors %.2f and %.2f" % [names[i], clear_error.y, opaque_error.y],
			maxf(clear_error.y, opaque_error.y) <= mean + noise.y)
		_check("%s: only the sun goes under a cloud, peak %.1f mean %.2f" % [names[i], shade.x, shade.y],
			(shade.x <= PEAK or not steady) and shade.y <= mean + noise.y)
	if rids.has("standard film"):
		await _thin(materials["standard film"])
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			for picture: Array in [["before", before], ["open", open], ["closed", closed], ["no_sun", no_sun]]:
				(picture[1] as Image).save_png("%s_%s.png" % [arg.trim_prefix("--out="), picture[0]])
	print("cloud shade on %s: %d surfaces, worst peak %.1f" % [RenderingServer.get_current_rendering_method(), names.size(), worst])
	print("CHECKS %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)


func _check(what: String, good: bool) -> void:
	_checks += 1
	if not good:
		_failures += 1
		print("FAIL ", what)


## A deck that covers everything, in front of a sun that takes all its light with it.
func _cover(strength: float) -> void:
	var white := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	var tile := ImageTexture.create_from_image(white)
	set_meta("tile", tile)
	var sun := Vector3(0.35, 0.75, 0.55).normalized()
	RenderingServer.global_shader_parameter_set(&"openrc_shade_sun", Vector4(sun.x, sun.y, sun.z, strength))
	RenderingServer.global_shader_parameter_set(&"openrc_shade_deck", Vector4(1500.0, 0.004, 1.0, 0.0))
	RenderingServer.global_shader_parameter_set(&"openrc_shade_look", Vector4(0.0, 0.0, 0.0, 1.0))
	RenderingServer.global_shader_parameter_set(&"openrc_shade_tile", tile.get_rid())


func _standard() -> Dictionary:
	var out := {}
	for metal: float in [0.0, 0.5, 1.0]:
		for rough: float in [0.0, 0.1, 0.35, 0.7, 1.0]:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.75, 0.4, 0.2)
			m.metallic = metal
			m.roughness = rough
			out["standard metal %.1f rough %.2f" % [metal, rough]] = m
	var changes := {
		coat = {clearcoat_enabled = true, clearcoat = 0.8, clearcoat_roughness = 0.2, roughness = 0.5},
		coat_metal = {clearcoat_enabled = true, clearcoat = 1.0, clearcoat_roughness = 0.05, metallic = 0.8, roughness = 0.4},
		backlight = {backlight_enabled = true, backlight = Color(0.3, 0.5, 0.1)},
		wrap = {diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP},
		lambert = {diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT},
		matte = {specular_mode = BaseMaterial3D.SPECULAR_DISABLED},
		glass = {transparency = BaseMaterial3D.TRANSPARENCY_ALPHA, albedo_color = Color(0.4, 0.6, 0.8, 0.4), roughness = 0.1},
		scissor = {transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, cull_mode = BaseMaterial3D.CULL_DISABLED},
		glow = {emission_enabled = true, emission = Color(0.2, 0.1, 0.0)},
		specular = {metallic_specular = 0.9, roughness = 0.4},
		triplanar = {uv1_triplanar = true},
		vertex_colour = {vertex_color_use_as_albedo = true},
		rim = {rim_enabled = true},
	}
	for key: String in changes:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.3, 0.45, 0.7)
		for property: String in changes[key]:
			m.set(property, changes[key][property])
		out["standard " + key] = m
	# LGT-46: leaf cards and film that let nothing through must look like the engine's. _thin() opens the film.
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.25, 0.4, 0.1)
	leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.backlight_enabled = true
	leaf.backlight = Color(0.3, 0.5, 0.1)
	out["standard leaf"] = leaf
	var film := StandardMaterial3D.new()
	film.albedo_color = Color(0.7, 0.1, 0.1)
	film.roughness = 0.4
	film.subsurf_scatter_transmittance_enabled = true
	film.subsurf_scatter_transmittance_color = Color.BLACK
	out["standard film"] = film
	return out


## LGT-46: film with an open frame behind it glows on its shaded side, in the sun only.
func _thin(solid: StandardMaterial3D) -> void:
	var open := solid.duplicate() as StandardMaterial3D
	open.subsurf_scatter_transmittance_color = Color(0.63, 0.63, 0.63) # 0.35 in linear light
	open.subsurf_scatter_transmittance_depth = 0.05
	var stage := _stage(["open", "solid"], {open = open, solid = solid})
	(stage.sun as DirectionalLight3D).visible = true
	var toward := (stage.sun as DirectionalLight3D).basis.z
	RenderingServer.global_shader_parameter_set(CloudShade.TOWARD, Vector4(toward.x, toward.y, toward.z, 1.0))
	_cover(0.0)
	var glow := _glow(await _draw(stage))
	_cover(1.0)
	var clouded := _glow(await _draw(stage))
	_check("film glows from behind in the sun (%d steps) and not under a cloud (%d)" % [glow, clouded], glow > 25 and clouded <= 2)


## Largest difference between the first two surfaces in red.
func _glow(image: Image) -> int:
	var most := 0
	for y in SIZE:
		for x in SIZE:
			most = maxi(most, image.get_pixel(x, y).r8 - image.get_pixel(x + SIZE, y).r8)
	return most


func _shaders(folder: String) -> Array[String]:
	var out: Array[String] = []
	for name: String in DirAccess.get_directories_at(folder):
		if name not in ["tests", ".godot", "addons"]:
			out.append_array(_shaders(folder.path_join(name)))
	for name: String in DirAccess.get_files_at(folder):
		if name.get_extension() == "gdshader":
			out.append(folder.path_join(name))
	return out


func _stage(names: Array, materials: Dictionary) -> Dictionary:
	var columns := 16
	var rows := ceili(names.size() / float(columns))
	var view := SubViewport.new()
	view.size = Vector2i(columns, rows) * SIZE
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.1, 0.1, 0.1)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.4, 0.5, 0.6)
	environment.environment.ambient_light_energy = 0.3
	view.add_child(environment)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = rows * 1.2
	camera.position = Vector3((columns - 1) * 0.6, -(rows - 1) * 0.6, 20.0)
	view.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.transform = Transform3D(Basis.looking_at(-Vector3(0.35, 0.75, 0.55).normalized()), Vector3.ZERO)
	sun.light_energy = 1.2
	view.add_child(sun)
	for i in names.size():
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		var arrays := sphere.get_mesh_arrays()
		var colours := PackedColorArray()
		colours.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		colours.fill(Color(0.8, 0.7, 0.6, 1.0))
		arrays[Mesh.ARRAY_COLOR] = colours
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		ball.mesh = mesh
		ball.material_override = materials[names[i]]
		if names[i] == "render/treeline.gdshader":
			ball.scale = Vector3.ONE * 0.05 # draws a whole tree from its own data
		@warning_ignore("integer_division")
		ball.position = Vector3((i % columns) * 1.2, -(i / columns) * 1.2, 0.0)
		view.add_child(ball)
	for i in rows * 2: # two lamps in each row
		var lamp := OmniLight3D.new()
		@warning_ignore("integer_division")
		lamp.position = Vector3(4.5 + 9.0 * (i % 2), -(i / 2) * 1.2, 5.0)
		lamp.omni_range = 9.0
		lamp.light_energy = 1.0
		lamp.light_color = Color(1.0, 0.7, 0.4)
		view.add_child(lamp)
	return {view = view, sun = sun, columns = columns}


func _draw(stage: Dictionary) -> Image:
	for i in 4:
		await RenderingServer.frame_post_draw
	var image: Image = (stage.view as SubViewport).get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


## Largest difference in one cell without the GLINT_VALUES largest, and the mean of all. `a` is the engine's picture.
func _difference(a: Image, b: Image, index: int, columns: int) -> Vector2:
	@warning_ignore("integer_division")
	var cell := Rect2i(Vector2i(index % columns, index / columns) * SIZE, Vector2i.ONE * SIZE)
	var one := a.get_region(cell).get_data()
	var two := b.get_region(cell).get_data()
	var gaps := PackedInt32Array()
	gaps.resize(256)
	var sum := 0
	var apple := "Apple" in RenderingServer.get_video_adapter_name()
	var glints := GLINT_VALUES_APPLE if apple else GLINT_VALUES
	for i in one.size():
		var red := i - i % 3
		if apple and one[red] + one[red + 1] + one[red + 2] == 0: # nothing else in these pictures is quite black
			continue
		var gap := absi(one[i] - two[i])
		gaps[gap] += 1
		sum += gap
	var peak := 255
	var above := gaps[255]
	while peak > 0 and above <= glints:
		peak -= 1
		above += gaps[peak]
	return Vector2(peak, float(sum) / one.size())
