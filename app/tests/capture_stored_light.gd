## LGT-04 · Does every kind of light carry the stored-light factor (render/world/stored_light.gd)?
## Builds the real sky, exposure and sun or moon around one small object per kind of light, draws each hour with the
## factor on and then off, and compares them. A small scene, so it also runs on a software Vulkan driver in about a minute.
##
##   godot --path app --rendering-method forward_plus --script res://tests/capture_stored_light.gd -- \
##       --out=/abs/new-dir [--times=day,blue_hour,night,night_dark] [--size=480x270]
##
## Forward+ fails if a patch differs while the factor-off image still has enough steps to compare (up to Blue hour).
## At night the factor-off image is the defect itself, so those numbers only show what it loses. Compatibility never
## uses the factor: its `sky_levels` is the reference for a smooth sky. Do not compare `sky_colours` between renderers;
## Compatibility dithers its sky, which mixes the same levels into more colours.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const World := preload("res://render/world/world.gd")
const Conditions := preload("res://render/world/conditions.gd")
const Exposure := preload("res://render/world/exposure.gd")
const ViewportColor := preload("res://render/viewport_color.gd")
const EYE := Vector3(0.0, 1.7, 7.0)
const PATCH_PX := 5
## Largest accepted difference of a patch mean, in display levels (0-255), and as a share of the brighter one.
const TOLERANCE := 3.0
const TOLERANCE_SHARE := 0.06
const JUDGED_GAIN := 1024.0
## Centre of each measured object. `far` is a wall 1.5 km away, so it is mostly haze.
const PATCHES := {turf = Vector3(0, 0, 2.5), card = Vector3(-3.0, 1.2, 0), lamplit = Vector3(-1.5, 1.2, 0),
	mirror = Vector3(0, 1.2, 0), lens = Vector3(1.0, 1.2, 0), unshaded = Vector3(2.0, 1.2, 0),
	readback = Vector3(3.2, 1.2, 0), far = Vector3(-300.0, 60.0, -1500.0)}

var _out := ""
var _size := Vector2i(480, 270)
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var times := PackedStringArray(["day", "blue_hour", "night", "night_dark"])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--times="):
			times = arg.trim_prefix("--times=").split(",")
		elif arg.begins_with("--size="):
			var wh := arg.trim_prefix("--size=").split("x")
			_size = Vector2i(int(wh[0]), int(wh[1]))
	if DisplayServer.get_name() == "headless" or not _out.is_absolute_path() or DirAccess.dir_exists_absolute(_out) \
			or DirAccess.make_dir_recursive_absolute(_out) != OK:
		printerr("Needs a display and a fresh absolute --out directory.")
		quit(2)
		return
	root.size = _size
	var method := RenderingServer.get_current_rendering_method()
	var report := {renderer = method, device = RenderingServer.get_video_adapter_name(), times = {}}
	for time in times:
		var on := await _draw(time, true)
		if method == "gl_compatibility":
			report.times[time] = {on = on}
			print("%s %s" % [time, on])
			continue
		var off := await _draw(time, false)
		report.times[time] = {on = on, off = off}
		print("%s: exposure %.1f, stored x%d, sky levels on %d / off %d" % [time, on.exposure, on.gain, on.sky_levels, off.sky_levels])
		for id: String in PATCHES:
			var a: float = on[id]
			var b: float = off[id]
			var same := absf(a - b) <= maxf(TOLERANCE, TOLERANCE_SHARE * maxf(a, b))
			var judged: bool = method == "forward_plus" and on.gain <= JUDGED_GAIN
			print("  %s %-9s on %6.1f off %6.1f" % ["ok  " if same else ("FAIL" if judged else "diff"), id, a, b])
			_failures += int(judged and not same)
	var file := FileAccess.open(_out.path_join("report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  ", true, true))
	file.close()
	print("Stored light: %d times, %d failed" % [times.size(), _failures])
	quit(1 if _failures else 0)


func _draw(time: String, stored: bool) -> Dictionary:
	World.StoredLight.enabled = stored
	var holder := Node3D.new()
	root.add_child(holder)
	var args := PackedStringArray() if time == "day" else PackedStringArray(["--time_of_day=" + time])
	var conditions := {time_of_day = false} if time == "day" else Conditions.resolve(args)
	# An id of its own keeps the club field, its lamps and its people out of this world.
	var world := World.build(holder, {id = "stored-light-check"}, _objects.bind(holder), conditions)
	var camera := Camera3D.new()
	camera.fov = 60.0
	camera.far = 4000.0
	holder.add_child(camera)
	camera.look_at_from_position(EYE, Vector3(0, 1.7, 0), Vector3.UP)
	camera.make_current()
	if not Atmosphere.state.is_empty():
		World._adapt_clock = -1.0
		World.adapt(world.environment, EYE, 0.0, World.ground_share(camera))
	for i in 8:
		await RenderingServer.frame_post_draw
	var image := ViewportColor.display_image(root.get_texture().get_image(), root.use_hdr_2d)
	image.convert(Image.FORMAT_RGB8)
	image.save_png(_out.path_join("%s-%s.png" % [time, "on" if stored else "off"]))
	var out := {exposure = (world.environment as Environment).tonemap_exposure, gain = Exposure.stored}
	for id: String in PATCHES:
		var at := Vector2i(camera.unproject_position(PATCHES[id]))
		out[id] = _mean(image, Rect2i(at - Vector2i.ONE * PATCH_PX / 2, Vector2i.ONE * PATCH_PX))
	var colours := {}
	var levels := {}
	for y in _size.y / 3:
		for x in _size.x:
			var c := image.get_pixel(x, y)
			colours[c.to_rgba32()] = true
			levels[Vector2i(0, c.r8)] = true
			levels[Vector2i(1, c.g8)] = true
			levels[Vector2i(2, c.b8)] = true
	out.sky_colours = colours.size()
	out.sky_levels = levels.size() # brightness steps used, over the three channels
	holder.free()
	await process_frame
	return out


static func _mean(image: Image, area: Rect2i) -> float:
	var total := 0.0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var c := image.get_pixel(x, y)
			total += c.r + c.g + c.b
	return total * 255.0 / (3.0 * area.get_area())


func _objects(holder: Node3D) -> void:
	_add(holder, _box(Vector3(400, 0.02, 400)), Vector3(0, -0.01, -150), _lit(Color(0.3, 0.36, 0.22)))
	_add(holder, _box(Vector3(500, 300, 1)), Vector3(-300, 60, -1500), _lit(Color(0.2, 0.25, 0.2)))
	_add(holder, _box(Vector3(0.7, 0.7, 0.05)), PATCHES.card, _lit(Color(0.46, 0.46, 0.46)))
	_add(holder, _box(Vector3(0.7, 0.7, 0.05)), PATCHES.lamplit, _lit(Color(0.46, 0.46, 0.46)))
	var mirror := _lit(Color(0.9, 0.9, 0.9))
	mirror.metallic = 1.0
	mirror.roughness = 0.25
	var ball := SphereMesh.new()
	ball.radius = 0.4
	ball.height = 0.8
	_add(holder, ball, PATCHES.mirror, mirror)
	var lens := _lit(Color.BLACK)
	lens.emission_enabled = true
	lens.emission = Color(1.0, 0.8, 0.5)
	lens.emission_energy_multiplier = Exposure.lens_energy(0.8)
	_add(holder, _box(Vector3(0.5, 0.5, 0.05)), PATCHES.lens, lens)
	_add(holder, _box(Vector3(0.5, 0.5, 0.05)), PATCHES.unshaded, _shader("unshaded",
		"ALBEDO = encode_for_engine(vec3(0.5, 0.35, 0.2) * 0.6 / max(world_exposure, 0.6));"))
	# Shows the scene behind it, like the lake: here the turf and the far wall.
	_add(holder, _box(Vector3(0.7, 0.7, 0.05)), PATCHES.readback, _shader("diffuse_lambert, specular_disabled, specular_occlusion_disabled",
		"ALBEDO = vec3(0.0); EMISSION = encode_lit_for_engine(texture(screen, SCREEN_UV).rgb * EXPOSURE);"))
	# A lamp in real candela, close enough to read at every hour except Day.
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.4 / 100_000.0
	lamp.omni_range = 3.0
	lamp.omni_attenuation = 2.0
	lamp.position = PATCHES.lamplit + Vector3(0, 0, 0.9)
	holder.add_child(lamp)


static func _add(holder: Node3D, mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	holder.add_child(node)


static func _box(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


static func _lit(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 1.0
	# The engine dims reflections by the stored ambient light, so without the factor it removes them all at night
	# (scene_forward_clustered.glsl, specular_occlusion). Switched off here, so both images hold the same light.
	material.disable_specular_occlusion = true
	return material


static func _shader(modes: String, body: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode %s;\n#include \"res://render/world/engine_srgb.gdshaderinc\"\n" % modes \
		+ "global uniform float world_exposure;\nuniform sampler2D screen : hint_screen_texture, filter_linear;\n" \
		+ "void fragment() { %s }\n" % body
	var material := ShaderMaterial.new()
	material.shader = shader
	return material
