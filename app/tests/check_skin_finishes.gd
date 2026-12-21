## VQ-02-SK3b. Isolate stock finishes from mesh shape, exposure and scenery.
## These are material samples. The assembled surfaces are checked in test_vehicle_paint.
extends SceneTree

const Paint := preload("res://render/vehicle_paint.gd")
const Timber := preload("res://render/timber_stock_paint.gd")
const Quality := preload("res://render/skin_quality.gd")
const ViewportColor := preload("res://render/viewport_color.gd")
const SIZE := Vector2i(1920, 1080)
const RADIUS := 162
const JET := "sebart-avanti-s-a200-p100rx"
const STIK := "jensen-das-ugly-stik-60"
const STIK_WHEEL := preload("res://aircraft/ugly_stik_geometry.gd").DATA.equipment.main_wheel_diameter
const TRUCK := "mt8-bisonte"
const NAMES := ["Élan 35   /   Smoke", "Vitral   /   Turquoise", "MT8   /   Azul Glaciar",
	"Élan 35   /   Neutral", "Vitral   /   Neutral", "Ugly Stik   /   Tire rubber"]

var viewport: SubViewport
var sun: DirectionalLight3D
var angle_label: Label
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() != 2 or args[0] not in Quality.TIERS \
			or not args[1].is_absolute_path() or DirAccess.dir_exists_absolute(args[1]) \
			or DirAccess.make_dir_recursive_absolute(args[1]) != OK:
		printerr("Requires a renderer and arguments <low|medium|high> <new absolute directory>")
		quit(2)
		return
	var tier := args[0]
	_build(tier)
	var report := {tier = tier, renderer = RenderingServer.get_current_rendering_method(),
		adapter = RenderingServer.get_video_adapter_name(), engine = Engine.get_version_info().string,
		width = SIZE.x, height = SIZE.y, samples = NAMES, frames = []}
	var frames: Array[Image] = []
	for degrees in [-42, 42]:
		sun.rotation_degrees.y = degrees
		angle_label.text = "%s     /     SUN   %+d°" % [tier.to_upper(), degrees]
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var image := ViewportColor.display_image(viewport.get_texture().get_image(), viewport.use_hdr_2d)
		if image == null or image.get_size() != SIZE:
			printerr("Missing 1920×1080 readback")
			quit(1)
			return
		var file := "sun_%d.png" % degrees
		_check(image.save_png(args[1].path_join(file)) == OK, file)
		frames.append(image)
		report.frames.append({file = file, sun_degrees = degrees})
	for i in frames.size():
		report.frames[i].readings = _measure(frames[i], frames[1 - i], report.frames[i].sun_degrees)
	var output := FileAccess.open(args[1].path_join("measurements.json"), FileAccess.WRITE)
	if output == null:
		quit(1)
		return
	output.store_string(JSON.stringify(report, "\t") + "\n")
	output.close()
	viewport.queue_free()
	await process_frame
	print("Skin finishes: %s, %s, %s, %d failed" % [tier, report.renderer, report.adapter, failures])
	quit(1 if failures else 0)


func _materials(tier: String) -> Array[StandardMaterial3D]:
	var textures := {}
	var jet: Dictionary = Paint._skin(JET, "elan_35").materials.canopy_glass
	var smoke := Paint._paint(StandardMaterial3D.new(), Paint._tier_binding(jet, tier), textures)
	var preset: ShaderMaterial = load(Paint._skin(Timber.FAMILY, "vitral").covering)
	var turquoise := Timber._canopy(StandardMaterial3D.new(), preset.get_meta("canopy_tint"))
	var truck: Dictionary = Paint._bindings(TRUCK, Paint._skin(TRUCK, "azul_glaciar"), []).materials.MT8_Paint_Orange
	var lacquer := Paint._paint(StandardMaterial3D.new(), Paint._tier_binding(truck, tier), textures)
	var tread: Dictionary = Paint._vehicles()[STIK].base_nodes.gear_left["rubber:202124ff"]
	var rubber := Paint._paint(StandardMaterial3D.new(), Paint._tier_binding(tread, tier), textures)
	for path: String in textures:
		_check(textures[path] != null, path)
	return [smoke, turquoise, lacquer, _neutral(smoke), _neutral(turquoise), rubber]


func _neutral(source: StandardMaterial3D) -> StandardMaterial3D:
	var neutral := source.duplicate() as StandardMaterial3D
	var gray := source.albedo_color.srgb_to_linear().get_luminance()
	neutral.albedo_color = Color(gray, gray, gray, source.albedo_color.a).linear_to_srgb()
	return neutral


func _center(index: int) -> Vector2i:
	return Vector2i(360 + 600 * (index % 3), 313 if index < 3 else 781)


func _build(tier: String) -> void:
	viewport = SubViewport.new()
	viewport.size = SIZE
	ViewportColor.configure(viewport)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10.8 # 100 pixels per world unit
	# Keep view vectors nearly parallel even on backends that compute
	# specular from camera position with an orthographic projection.
	camera.position.z = 500.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("111923")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.28
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	viewport.add_child(camera)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees.x = 22.0
	sun.light_energy = 1.5
	viewport.add_child(sun)
	var materials := _materials(tier)
	for i in materials.size():
		var center := _center(i)
		var point := Vector3((center.x - 960) * 0.01, (540 - center.y) * 0.01, 0.0)
		if i % 3 != 2:
			_card(point, -1, Color("616161"))
			_card(point, 1, Color("bdbdbd"))
		var sphere := SphereMesh.new()
		# Magnify after choosing local dimensions. Object-space triplanar
		# rubber needs a wheel-sized sample to show its authored grain.
		sphere.radius = STIK_WHEEL * 0.5 if i == 5 else 0.16
		sphere.height = sphere.radius * 2.0
		sphere.radial_segments = 128
		sphere.rings = 64
		sphere.material = materials[i]
		_mesh(sphere, point, RADIUS * 0.01 / sphere.radius)
		_label(NAMES[i], center.x - 285, center.y + 181, 570, 25, HORIZONTAL_ALIGNMENT_CENTER)
	_label("OpenRC    /    Material samples", 82, 32, 850, 34, HORIZONTAL_ALIGNMENT_LEFT)
	angle_label = _label("", 960, 38, 874, 26, HORIZONTAL_ALIGNMENT_RIGHT)


func _card(point: Vector3, side: int, color: Color) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(4.6, 1.62)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	quad.material = mat
	_mesh(quad, point + Vector3(0, 0.81 * side, -2))


func _mesh(mesh: Mesh, point: Vector3, magnification := 1.0) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = point
	node.scale = Vector3.ONE * magnification
	viewport.add_child(node)


func _label(title: String, x: int, y: int, width: int, font_size: int, alignment: HorizontalAlignment) -> Label:
	var caption := Label.new()
	caption.text = title
	caption.add_theme_font_size_override("font_size", font_size)
	caption.horizontal_alignment = alignment
	caption.position = Vector2(x, y)
	caption.size.x = width
	viewport.add_child(caption)
	return caption


func _measure(image: Image, opposite: Image, degrees: int) -> Array:
	var rows := []
	for i in NAMES.size():
		var center := _center(i)
		var name := str(NAMES[i])
		# Compare identical texels with the light on opposite sides. A white
		# printed line on the truck must not count as a moving reflection.
		var gain := 0.0
		for y in range(12, 52):
			for x in range(30, 92):
				var p := center + Vector2i(x * signi(degrees), y)
				gain = maxf(gain, (image.get_pixelv(p) - opposite.get_pixelv(p)).get_luminance())
		_check(gain > 0.025, name + " responds to the moving sun")
		var row := {sample = name, peak_luminance_change = gain}
		rows.append(row)
		if i % 3 == 2: continue
		# Sample close to the card edge so both normals receive similar light.
		var upper := image.get_pixelv(center + Vector2i(0, -6))
		var lower := image.get_pixelv(center + Vector2i(0, 6))
		var contrast := upper.get_luminance() - lower.get_luminance()
		var peak := 0.0
		var highlight := Color.BLACK
		var offset := 0
		# The light is tilted toward the lower card. Search the highlight
		# in two dimensions, away from the backing's contrast edge.
		for y in range(8, 56):
			for x in range(-112, 113):
				var value := image.get_pixelv(center + Vector2i(x, y)).get_luminance()
				if value > peak:
					peak = value
					highlight = image.get_pixelv(center + Vector2i(x, y))
					offset = x
		_check(contrast > 0.035, name + " shows the card through the glass")
		_check(offset * signi(degrees) > 20 and peak > lower.get_luminance() + 0.06,
			name + " highlight follows the light")
		if i < 2:
			_check(lower.b > lower.r + 0.012, name + " retains its tint")
			_check(highlight.s < lower.s, name + " glint is less saturated than its tint")
		else:
			_check(absf(lower.b - lower.r) < 0.012, name + " stays neutral")
			_check(absf(contrast - float(rows[i - 3].card_contrast)) < 0.04, name + " retains card contrast")
		row.merge({card_contrast = contrast, peak_x_offset = offset, highlight_rgb = highlight.to_html(false),
			peak_luminance = peak, upper_rgb = upper.to_html(false), lower_rgb = lower.to_html(false)})
	_check(rows[2].peak_luminance_change > rows[5].peak_luminance_change,
		"truck lacquer responds more strongly than matte rubber")
	return rows


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", message)
