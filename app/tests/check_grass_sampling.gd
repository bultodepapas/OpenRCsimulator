## Compare the original analytic grass sampling to the C++-cooked constants.
extends SceneTree

const Ground := preload("res://render/ground.gd")
const Detail := preload("res://render/field_detail_preferences.gd")
const Horizon := preload("res://render/horizon.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Photo := preload("res://render/grass_ground_material.gd")
const SIZE := Vector2i(1920, 1080)
var surfaces: Array[MeshInstance3D] = []
var failed := false
var settle_draws := 6

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.scaling_3d_scale = 1.0
	var frames := 0
	var club := "--club-ground" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile-frames="):
			frames = arg.trim_prefix("--profile-frames=").to_int()
		if arg == "--quick":
			settle_draws = 2
	if frames > 0 and settle_draws < 6:
		printerr("--quick is for static image checks only")
		quit(2)
		return
	if frames < 0 or frames > 600 or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		quit(2)
		return
	print("Setup ", RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_method(),
		" size=", root.size, " max_fps=", Engine.max_fps, " vsync=", DisplayServer.window_get_vsync_mode(),
		" settle_draws=", settle_draws)
	if not await _check_constants():
		quit(1)
		return
	var cooked := Ground.grass_material()
	Photo.configure(cooked)
	if club:
		cooked.set_shader_parameter("tile_m", 1.5)
		cooked.set_shader_parameter("club_field_detail", true)
	var field := FieldLoader.load_from()
	if not field.ok or not Ground.configure_surfaces(cooked, field.field.surfaces):
		quit(1)
		return
	var analytic := cooked.duplicate() as ShaderMaterial
	var shader := Shader.new()
	shader.code = cooked.shader.code.replace("shader_type spatial;", "shader_type spatial;\n#define OPENRC_ANALYTIC_GRASS_SAMPLING")
	analytic.shader = shader
	var meshes := Horizon.split_far(800.0, 16)
	for mesh: ArrayMesh in [meshes.inner] + meshes.sectors:
		var piece := MeshInstance3D.new()
		piece.mesh = mesh
		surfaces.append(piece)
		root.add_child(piece)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -24, 0)
	root.add_child(sun)
	var camera := Camera3D.new()
	camera.far = 21000
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.71, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.5
	camera.environment = env
	root.add_child(camera)
	camera.current = true
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var pilot_full: Image
	for view in ["pilot", "grass_close", "photo_close", "aerial", "custom_station", "ultra", "simple"]:
		var simple: bool = view == "simple"
		Detail.apply(self, {ground_detail = view if view in ["simple", "ultra"] else "full"})
		var station := Vector2(-63.25, 47.8) if view == "custom_station" else Vector2.ZERO
		for material: ShaderMaterial in [analytic, cooked]:
			material.set_shader_parameter("pilot_xz", station)
			material.set_shader_parameter("grass_photo_enabled", club or view == "photo_close")
		camera.position = Vector3(station.x, 2.1, station.y)
		var direction := Vector3(-0.2, -0.14, -1)
		if view in ["grass_close", "photo_close"]:
			camera.position = Vector3(-29, 1.5, 36)
			direction = Vector3(0.25, -0.53, 1)
		elif view == "aerial":
			camera.position = Vector3(120, 115, 160)
			direction = Vector3(-0.25, -0.68, -1)
		camera.look_at(camera.position + direction)
		var a := await _capture(analytic)
		var b := await _capture(cooked)
		if a == null or b == null or a.get_size() != SIZE or b.get_size() != SIZE:
			quit(1)
			return
		var diff := _difference(a, b)
		print("Image ", view, " ", JSON.stringify(diff))
		if diff.mean > 1.0 or diff.within_four < 0.99 or diff.range < 12 or (simple and diff.peak > 2):
			failed = true
		if view == "pilot":
			pilot_full = b
		elif view == "ultra":
			# Same station, camera and photo binding as the initial Full frame.
			var changed := _difference(pilot_full, b)
			Detail.apply(self, {ground_detail = "full"})
			var restored := _difference(pilot_full, await _capture(cooked))
			print("Ultra change mean ", changed.mean, " Full restore peak ", restored.peak)
			if changed.mean < 0.1 or restored.peak > 1:
				failed = true
		if simple:
			var probe := cooked.duplicate() as ShaderMaterial
			var image := Image.create_empty(2, 2, false, Image.FORMAT_RGB8)
			image.fill(Color.MAGENTA)
			probe.set_shader_parameter("grass", ImageTexture.create_from_image(image))
			var control := _difference(b, await _capture(probe))
			print("Texture control mean ", control.mean)
			if control.mean < 5.0:
				failed = true
		if frames > 0 and view in ["pilot", "grass_close"]:
			for pair in 4:
				for optimized: bool in ([false, true] if pair % 2 == 0 else [true, false]):
					await _profile(cooked if optimized else analytic, view, optimized, pair, frames)
	print("Grass sampling check: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)

# Compare the tables with device arithmetic, then check the shared grass filters.
# The last column deliberately perturbs each row to verify that the test can fail.
func _check_constants() -> bool:
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
render_mode unshaded;
#include "res://render/grass_surface.gdshaderinc"
#include "res://render/rc_ground_detail.gdshaderinc"
void fragment() {
	int column = int(floor(UV.x * 10.0));
	int row = int(floor(UV.y * 6.0));
	int cell = min(column, 8);
	float i = float(cell);
	float salt = row == 0 ? 17.0 : 43.0;
	vec4 expected = vec4(hash22(vec2(i, salt)), hash22(vec2(i + 1.0, salt)));
	vec4 baked = row == 0 ? GRASS_OFFSETS[cell] : PHOTO_OFFSETS[cell];
	// Offsets address repeating textures. Measure the shortest displacement.
	vec4 delta = abs(fract(baked - expected + 0.5) - 0.5);
	float error = max(max(delta.x, delta.y), max(delta.z, delta.w));
	if (row == 2) {
		float m = 0.5 * vnoise(pilot_xz / 37.0) + 0.35 * vnoise(pilot_xz / 160.0 + 17.0) + 0.15 * vnoise(pilot_xz / 9.0 + 5.0);
		error = abs(GRASS_ORIGIN_ANCHOR - (m * 2.0 - 1.0));
	}
	if (row == 3) {
		vec2 p = vec2(i, 3.25);
		error = max(abs(filtered_vnoise(p, 0.0) - vnoise(p)), abs(filtered_vnoise(p, 1.0) - 0.5));
	}
	if (row >= 4) {
		vec3 mean = GRASS_IS_SRGB ? RC_GRASS_MEAN_SRGB : RC_GRASS_MEAN_LINEAR;
		float t = i / 8.0;
		// An equal mix of two independent samples loses sqrt(2) in contrast.
		// The same mean must stay neutral at every blend and distance.
		float expected_gain = 1.0 / length(vec2(t, 1.0 - t));
		vec3 sample_value = grass_photo_modulation(mean * 1.2, t, 1.0);
		vec3 ref = vec3(1.0 + 0.14 * expected_gain);
		if (row == 5) {
			sample_value = grass_photo_modulation(mean, t, 1.0) + grass_photo_modulation(mean * 0.2, t, 0.0);
			ref = vec3(2.0);
		}
		error = length(sample_value - ref);
	}
	if (column == 9) { error += 0.25; }
	COLOR = error <= 0.00390625 ? vec4(0, 1, 0, 1) : vec4(1, 0, 0, 1);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var rect := ColorRect.new()
	rect.size = Vector2(SIZE)
	rect.material = mat
	root.add_child(rect)
	for i in 5: await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image()
	rect.queue_free()
	if result == null or result.get_size() != SIZE:
		return false
	for row in 6:
		for column in 10:
			var pixel := result.get_pixel((column * 2 + 1) * SIZE.x / 20, (row * 2 + 1) * SIZE.y / 12)
			var correct := pixel.g > 0.9 and pixel.r < 0.1 if column < 9 else pixel.r > 0.9 and pixel.g < 0.1
			if not correct:
				printerr("Grass constant probe failed at row ", row, " column ", column, ": ", pixel)
				return false
	print("GPU grass constants and perturbed controls passed, including turf filters")
	return true

func _bind(material: ShaderMaterial) -> void:
	for piece in surfaces:
		piece.material_override = material

func _capture(material: ShaderMaterial) -> Image:
	_bind(material)
	for i in settle_draws: await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _difference(a: Image, b: Image) -> Dictionary:
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	var ref := a.get_data()
	var candidate := b.get_data()
	var total := 0
	var within := 0
	var peak := 0
	var min_green := 255
	var max_green := 0
	for i in range(0, ref.size(), 3):
		var r := absi(ref[i] - candidate[i])
		var g := absi(ref[i + 1] - candidate[i + 1])
		var blue := absi(ref[i + 2] - candidate[i + 2])
		var worst := maxi(r, maxi(g, blue))
		total += r + g + blue
		within += int(worst <= 4)
		peak = maxi(peak, worst)
		min_green = mini(min_green, ref[i + 1])
		max_green = maxi(max_green, ref[i + 1])
	return {mean = float(total) / ref.size(), within_four = 3.0 * within / ref.size(), peak = peak, range = max_green - min_green}

func _profile(material: ShaderMaterial, view: String, optimized: bool, pair: int, frames: int) -> void:
	_bind(material)
	for i in 30: await RenderingServer.frame_post_draw
	var wall := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var tick := Time.get_ticks_usec()
	for i in frames:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		wall.append((now - tick) / 1000.0)
		tick = now
		var measured := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		if measured > 0: gpu.append(measured)
	wall.sort()
	gpu.sort()
	print("Timing ", JSON.stringify({view = view, optimized = optimized, pair = pair, frames = frames,
		wall_ms = wall[frames / 2], p95_ms = wall[ceili(frames * 0.95) - 1],
		gpu_ms = gpu[gpu.size() / 2] if not gpu.is_empty() else null, gpu_samples = gpu.size()}))
