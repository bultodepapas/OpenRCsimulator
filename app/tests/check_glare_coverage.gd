## Rendered SUN-02/03 coverage regression. Compare the production quad with the
## same fragment shader drawn across the whole viewport. Run with a real GPU.
extends SceneTree

const Glare := preload("res://render/landscape_upgrade/sun_glare.gd")
const Clock := preload("res://render/shader_clock.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Glare coverage needs a rendered viewport.")
		quit(1)
		return
	Clock.register()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(800, 500)
	var camera := Camera3D.new()
	camera.far = 500.0
	root.add_child(camera)
	camera.make_current()
	var backdrop := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = Vector2(2500, 2000)
	backdrop.mesh = plane
	backdrop.position.z = -310.0
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.12, 0.15, 0.18)
	backdrop.material_override = material
	root.add_child(backdrop)

	var overlay := MeshInstance3D.new()
	overlay.mesh = Glare._quad()
	Glare._configure_overlay(overlay)
	root.add_child(overlay)
	var source: String = Glare.GLARE_SHADER.code
	var vertex_start := source.find("void vertex() {")
	var vertex_end := source.find("\n}", vertex_start)
	if vertex_start < 0 or vertex_end < 0:
		printerr("Cannot build the full-screen reference for the glare vertex shader.")
		quit(1)
		return
	# Use one program for both draws. Compiling away the vertex bounds in a
	# separate reference changed some RGB8 values on Intel Mobile/Vulkan.
	var coverage := Shader.new()
	var override_position := "\n\tif (full_reference) { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }"
	coverage.code = source.insert(vertex_end, override_position).insert(vertex_start, "uniform bool full_reference;\n")
	var ok := true
	for view: String in ["lens", "eye", "behind", "perpendicular", "frustum", "portrait_msaa", "scaled"]:
		var lens := view in ["lens", "portrait_msaa"]
		var dir := Vector3(-0.67, 0.33, -1.0)
		if view == "behind":
			camera.fov = 100.0
			dir = Vector3(1.0, -0.4, 0.12)
		elif view == "perpendicular":
			dir = Vector3(1.0, -0.35, 0.0)
		elif view == "frustum":
			camera.set_frustum(0.2, Vector2(0.03, -0.04), 0.08, 500)
		elif view == "portrait_msaa":
			root.size = Vector2i(400, 640)
			camera.set_perspective(68, 0.05, 500)
			root.msaa_3d = Viewport.MSAA_4X
			dir = Vector3(0.13, -0.32, -1.0)
		elif view == "scaled":
			root.scaling_3d_scale = 0.667
		var actual := Glare._pass_material(1 if lens else 0)
		actual.shader = coverage
		actual.set_shader_parameter("optics", 1 if lens else 0)
		actual.set_shader_parameter("far_distance", 200.0)
		actual.set_shader_parameter("source_dir", dir.normalized())
		actual.set_shader_parameter("source_scale", 20.0)
		actual.set_shader_parameter("full_reference", true)
		var expected := await _capture(overlay, actual)
		actual.set_shader_parameter("full_reference", false)
		var result := await _capture(overlay, actual)
		var clear := await _capture(overlay, null)
		var passed := not expected.is_empty() and expected == result and expected != clear
		print("Glare coverage ", view, ": ", passed)
		ok = ok and passed
	# Fine stripes make the blur visible even while the cell is still lit.
	var stripes := GradientTexture1D.new()
	stripes.gradient = Gradient.new()
	material.albedo_texture = stripes
	material.uv1_scale = Vector3(384, 1, 1)
	var afterimage_ok := await _afterimage_coverage(camera)
	ok = ok and afterimage_ok
	quit(0 if ok else 1)


## The canvas blur uses SCREEN_UV. Compare the bounded draw against the same
## material at full output size, including overlapping and clipped patches.
func _afterimage_coverage(camera: Camera3D) -> bool:
	var glare := Glare.new()
	root.add_child(glare)
	glare.set_process(false)
	glare._ensure_afterimage()
	camera.set_perspective(50, 0.05, 500)
	var ok := true
	for output: Vector2i in [Vector2i(1920, 1080), Vector2i(721, 963)]:
		root.size = output
		camera.keep_aspect = Camera3D.KEEP_HEIGHT if output.x > output.y else Camera3D.KEEP_WIDTH
		root.scaling_3d_scale = 0.75 if output.x > output.y else 0.67
		glare._after_layer.visible = false
		var clear := await _pixels()
		var size := root.get_visible_rect().size
		var aspect := size.x / size.y
		var height := Glare.SunOptics.AFTER_TAN_HALF_HEIGHT
		for center: Vector2 in [Vector2(0.5, 0.5), Vector2(-0.005, 0.4), Vector2(0.99, 0.995)]:
			var offset := (center * 2.0 - Vector2.ONE) * Vector2(aspect, -1.0) * height
			var ray := Vector3(offset.x, offset.y, -1.0).normalized()
			glare._afterimage = {patches = [{dir = ray, dose = 1.0},
				{dir = ray.rotated(Vector3.UP, 0.025), dose = 0.7}]}
			var dose := 1.0 if center.x == 0.5 else 0.0
			glare._after_layer.visible = glare._show_afterimage(ray, dose)
			var bounded := glare._after_rect.get_rect()
			var result := await _pixels()
			glare._after_rect.position = Vector2.ZERO
			glare._after_rect.size = size
			var expected := await _pixels()
			var passed := result == expected and result != clear and size == Vector2(output) \
				and bounded.has_area() and bounded.get_area() < size.x * size.y * 0.1
			print("Afterimage ", output, " ", center, " ", bounded, " matched=", passed)
			ok = ok and passed
		# Even eight coincident cells must leave as much detail at their centre
		# as a single saturated cell. Compare against the actual screen texture.
		glare._afterimage = {patches = [{dir = Vector3.FORWARD, dose = 1.0}]}
		glare._after_layer.visible = glare._show_afterimage(Vector3.FORWARD, 0.0)
		var single := await _pixels()
		for i in Glare.SunOptics.AFTER_PATCHES - 1:
			glare._afterimage.patches.append(glare._afterimage.patches[0])
		glare._show_afterimage(Vector3.FORWARD, 0.0)
		var overlap := await _pixels()
		var pixel := ((output.y >> 1) * output.x + (output.x >> 1)) * 3
		var bounded_mask := single.size() > pixel + 2 and overlap.size() == single.size() and single != clear
		if bounded_mask:
			for channel in 3:
				bounded_mask = bounded_mask and absi(single[pixel + channel] - overlap[pixel + channel]) <= 1
		print("Afterimage overlap ", output, " bounded=", bounded_mask)
		ok = ok and bounded_mask
	glare.free()
	return ok


func _capture(overlay: MeshInstance3D, material: ShaderMaterial) -> PackedByteArray:
	overlay.material_override = material
	overlay.visible = material != null
	return await _pixels()


func _pixels() -> PackedByteArray:
	for i in 6:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		return PackedByteArray()
	image.convert(Image.FORMAT_RGB8)
	return image.get_data()
