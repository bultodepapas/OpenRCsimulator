extends SceneTree
## VQ-RT-R0 / lane patch 0010: the pure caster-colour helper (render/ray_tracing/caster_color.gd). Headless, no GPU.

const CasterColor := preload("res://render/ray_tracing/caster_color.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	CasterColor.clear_cache()
	_test_base_material()
	_test_texture()
	_test_last_mip()
	_test_shader_material()
	_test_mustang()
	_test_wood_atlas()
	_test_fallbacks()
	_test_cache()
	_test_largest_surface()
	_test_multimesh()
	print("RT caster colour: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func check(label: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label, (" " + detail) if detail != "" else "")


func _near(a: Color, b: Color, tolerance := 0.02) -> bool:
	return absf(a.r - b.r) <= tolerance and absf(a.g - b.g) <= tolerance and absf(a.b - b.b) <= tolerance


func _box(material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.material = material
	node.mesh = box
	return node


## A 2x2 texture: two red and two white texels.
func _red_white_texture() -> ImageTexture:
	var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	image.set_pixel(0, 0, Color.RED)
	image.set_pixel(1, 0, Color.WHITE)
	image.set_pixel(0, 1, Color.WHITE)
	image.set_pixel(1, 1, Color.RED)
	return ImageTexture.create_from_image(image)


func _test_last_mip() -> void:
	# Three BC1 levels. Red at 4x4, green at 2x2, blue at 1x1.
	var blocks := PackedByteArray()
	blocks.resize(24)
	blocks.encode_u16(0, 0xf800)
	blocks.encode_u16(8, 0x07e0)
	blocks.encode_u16(16, 0x001f)
	var compressed := Image.create_from_data(4, 4, true, Image.FORMAT_DXT1, blocks)
	var decoded := compressed.duplicate() as Image
	check("decode BC1 reference", decoded.decompress() == OK)
	var result: Variant = CasterColor._image_average(compressed)
	check("compressed mip matches full decode", result is Color and _near(result, Color.BLUE)
		and result == CasterColor._image_average(decoded))
	check("source remains compressed and unchanged", compressed.is_compressed() and compressed.get_data() == blocks)
	var rgba := Image.create(16, 8, false, Image.FORMAT_RGBA8)
	rgba.fill(Color.GREEN)
	rgba.generate_mipmaps()
	rgba.set_pixel(0, 0, Color.RED)
	check("non-square mip chain uses the last level", _near(CasterColor._image_average(rgba), Color.GREEN))
	check("empty input", CasterColor._image_average(null) == null)


func _test_base_material() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.8, 0.2, 0.1)
	var node := _box(material)
	var color := CasterColor.for_mesh_instance(node)
	check("base material: albedo_color alone", _near(color, Color(0.8, 0.2, 0.1), 0.005) and color.a == 1.0, str(color))
	# The mesh instance's surface override wins over the mesh material (get_active_material).
	var override := StandardMaterial3D.new()
	override.albedo_color = Color(0.1, 0.4, 0.9)
	node.set_surface_override_material(0, override)
	check("base material: the surface override is the active one",
		_near(CasterColor.for_mesh_instance(node), Color(0.1, 0.4, 0.9), 0.005))
	node.free()


func _test_texture() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1, 1, 1)
	material.albedo_texture = _red_white_texture()
	var node := _box(material)
	# Linear average of red (1,0,0) and white (1,1,1) is (1,0.5,0.5); as sRGB: (1, 0.7354, 0.7354).
	var expected := Color(1.0, 0.5, 0.5).linear_to_srgb()
	var color := CasterColor.for_mesh_instance(node)
	check("texture: the average is taken in linear space", _near(color, expected, 0.03), "%s vs %s" % [color, expected])
	material.albedo_color = Color(0.5, 0.5, 0.5)
	var tinted := Color(Color(0.5, 0.5, 0.5).srgb_to_linear().r * 1.0, Color(0.5, 0.5, 0.5).srgb_to_linear().g * 0.5,
		Color(0.5, 0.5, 0.5).srgb_to_linear().b * 0.5).linear_to_srgb()
	color = CasterColor.for_mesh_instance(node)
	check("texture: albedo_color multiplies the average", _near(color, tinted, 0.03), "%s vs %s" % [color, tinted])
	node.free()


func _shader(code: String) -> Shader:
	var shader := Shader.new()
	shader.code = code
	return shader


func _test_shader_material() -> void:
	var material := ShaderMaterial.new()
	material.shader = _shader("shader_type spatial;\nuniform vec4 openrc_paint_factor : source_color;\n"
		+ "uniform sampler2D openrc_paint_texture : source_color;\nvoid fragment() { ALBEDO = openrc_paint_factor.rgb; }")
	material.set_shader_parameter("openrc_paint_factor", Color(0.6, 0.3, 0.2))
	var node := _box(material)
	var resolved := CasterColor.resolve(node)
	check("shader: a conventional colour parameter is read", _near(resolved.color, Color(0.6, 0.3, 0.2), 0.005)
		and not resolved.fallback, str(resolved))
	material.set_shader_parameter("openrc_paint_texture", _red_white_texture())
	var factor := Color(0.6, 0.3, 0.2).srgb_to_linear()
	var expected := Color(factor.r, factor.g * 0.5, factor.b * 0.5).linear_to_srgb()
	check("shader: a conventional texture parameter multiplies", _near(CasterColor.for_mesh_instance(node), expected, 0.03))
	# The shader default applies when the parameter was never set.
	var defaulted := ShaderMaterial.new()
	defaulted.shader = _shader("shader_type spatial;\nuniform vec4 paint_factor : source_color = vec4(0.2, 0.5, 0.7, 1.0);\n"
		+ "void fragment() { ALBEDO = paint_factor.rgb; }")
	node.material_override = defaulted
	# The dummy (headless) renderer may not report shader defaults; the fallback then applies.
	if RenderingServer.shader_get_parameter_default(defaulted.shader.get_rid(), &"paint_factor") != null:
		check("shader: an unset parameter reads the shader default", _near(CasterColor.for_mesh_instance(node),
			Color(0.2, 0.5, 0.7), 0.005), str(CasterColor.for_mesh_instance(node)))
	node.free()


func _test_mustang() -> void:
	const Finish := preload("res://aircraft/p51d_finish.gd")
	var wing := Finish.material(Finish.WING, Transform3D.IDENTITY)
	var node := _box(wing)
	var resolved := CasterColor.resolve(node)
	check("Mustang wing reflects sprayed silver", not resolved.fallback
		and _near(resolved.color, Color(Finish.A.colors.wing_aluminium), 0.005), str(resolved))
	node.material_override = Finish.material(Finish.FUSELAGE, Transform3D.IDENTITY)
	check("Mustang fuselage reflects bare sheet", _near(CasterColor.for_mesh_instance(node),
		Color(Finish.A.colors.aluminium), 0.005))
	var tail := Finish.material(Finish.TAIL_H, Transform3D.IDENTITY)
	node.material_override = tail
	check("tailplane reflects silver on the fin", _near(CasterColor.for_mesh_instance(node),
		Color(Finish.A.colors.aluminium), 0.005))
	var red := tail.duplicate() as ShaderMaterial
	red.shader = preload("res://assets/vehicle-paints/p51d-mustang-120/red_tail.gdshader")
	red.set_shader_parameter("part", Finish.TAIL_H)
	red.set_shader_parameter("aluminium", Color(Finish.A.colors.aluminium))
	red.set_shader_parameter("red", Color(0.70, 0.1, 0.12))
	node.material_override = red
	check("Red Tail reflects its own paint", _near(CasterColor.for_mesh_instance(node),
		Color(0.70, 0.1, 0.12), 0.005))
	node.material_override = Finish.material(Finish.GLARE, Transform3D.IDENTITY)
	check("anti-glare panel does not inherit aluminium", CasterColor.resolve(node).fallback)
	var painted := wing.duplicate() as ShaderMaterial
	painted.shader = preload("res://assets/vehicle-paints/p51d-mustang-120/radiolink_red_arc.gdshader")
	painted.set_shader_parameter("part", Finish.WING)
	painted.set_shader_parameter("aluminium", Color(Finish.A.colors.wing_aluminium))
	painted.set_shader_parameter("white", Color(0.94, 0.91, 0.90))
	node.material_override = painted
	check("livery tint wins over aluminium", _near(CasterColor.for_mesh_instance(node),
		Color(0.94, 0.91, 0.90), 0.005))
	painted.shader = preload("res://assets/vehicle-paints/p51d-mustang-120/yellow_nose.gdshader")
	painted.set_shader_parameter("part", Finish.WING)
	painted.set_shader_parameter("aluminium", Color(Finish.A.colors.wing_aluminium))
	check("camouflage does not inherit silver", CasterColor.resolve(node).fallback)
	node.free()


func _test_wood_atlas() -> void:
	const Wood := preload("res://assets/vehicle-paints/turbo-lumber-evolution/aserradero.tres")
	var veneer := Wood.duplicate() as ShaderMaterial
	var node := _box(veneer)
	var averages := CasterColor.averages_computed
	var palette: PackedColorArray = veneer.get_meta(&"openrc_rt_part_colors", PackedColorArray())
	for index in 7:
		veneer.set_shader_parameter("part", index)
		var hit := CasterColor.resolve(node)
		check("wood atlas: sRGB swatch for part %d" % index,
			index < palette.size() and not hit.fallback and _near(hit.color, palette[index], 0.001))
	veneer.set_shader_parameter("part", 0)
	var wing := CasterColor.resolve(node)
	veneer.set_shader_parameter("part", 4)
	var canopy := CasterColor.resolve(node)
	check("wood atlas: pale wing and smoked canopy use different swatches",
		not wing.fallback and not canopy.fallback and wing.color.r > canopy.color.r + 0.3
		and wing.color.r > wing.color.g and canopy.color.g > canopy.color.b)
	check("wood atlas: no texture readback", CasterColor.averages_computed == averages)
	for index in [-1, 7]:
		veneer.set_shader_parameter("part", index)
		check("wood atlas: unassigned part %d" % index, CasterColor.resolve(node).fallback)
	veneer.set_shader_parameter("part", 0)
	veneer.set_meta(&"openrc_rt_part_colors", Color.WHITE)
	check("wood atlas: invalid palette falls back", CasterColor.resolve(node).fallback)
	veneer.set_meta(&"openrc_rt_part_colors", palette)
	veneer.shader = _shader("shader_type spatial;\nuniform int part;\nuniform vec4 paint_factor : source_color;\n"
		+ "void fragment() { ALBEDO = paint_factor.rgb; }")
	veneer.set_shader_parameter("part", 0)
	veneer.set_shader_parameter("paint_factor", Color.BLUE)
	check("wood atlas: explicit paint wins over a swatch", _near(CasterColor.for_mesh_instance(node), Color.BLUE))
	node.free()


func _test_fallbacks() -> void:
	var unsupported := ShaderMaterial.new()
	unsupported.shader = _shader("shader_type spatial;\nuniform vec4 mystery : source_color;\nvoid fragment() { ALBEDO = mystery.rgb; }")
	var node := _box(unsupported)
	var resolved := CasterColor.resolve(node)
	check("unsupported shader: the fallback", resolved.color == CasterColor.FALLBACK and resolved.fallback, str(resolved))
	node.mesh = ArrayMesh.new()
	resolved = CasterColor.resolve(node)
	check("no surface: the fallback", resolved.color == CasterColor.FALLBACK and resolved.surface == -1)
	node.mesh = BoxMesh.new()
	resolved = CasterColor.resolve(node)
	check("no material: the fallback", resolved.color == CasterColor.FALLBACK and resolved.fallback and resolved.material == 0)
	var black := StandardMaterial3D.new()
	black.albedo_color = Color.BLACK
	node.mesh.material = black
	var color := CasterColor.for_mesh_instance(node)
	check("black material: clamped away from zero", _near(color, Color(0.02, 0.02, 0.02), 0.001) and color.r > 0.0,
		str(color))
	node.free()


func _test_cache() -> void:
	CasterColor.clear_cache()
	var texture := _red_white_texture()
	var nodes: Array[MeshInstance3D] = []
	for index in 80:
		var material := StandardMaterial3D.new()
		material.albedo_texture = texture
		nodes.append(_box(material))
	for node in nodes:
		CasterColor.for_mesh_instance(node)
	check("cache: 80 materials sharing a texture average it once", CasterColor.averages_computed == 1,
		str(CasterColor.averages_computed))
	var other := StandardMaterial3D.new()
	other.albedo_texture = _red_white_texture()
	nodes[0].mesh.material = other
	CasterColor.for_mesh_instance(nodes[0])
	check("cache: another texture is averaged separately", CasterColor.averages_computed == 2)
	CasterColor.clear_cache()
	check("cache: clear_cache resets", CasterColor.averages_computed == 0 and CasterColor._cache.is_empty())
	for node in nodes:
		node.free()


func _surface(mesh: ArrayMesh, triangles: int, material: Material) -> void:
	var vertices := PackedVector3Array()
	for index in triangles:
		var x := float(index)
		vertices.append_array([Vector3(x, 0, 0), Vector3(x + 1, 0, 0), Vector3(x, 1, 0)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)


func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


func _test_largest_surface() -> void:
	var mesh := ArrayMesh.new()
	_surface(mesh, 2, _flat(Color(1, 0, 0)))
	_surface(mesh, 12, _flat(Color(0, 0, 1)))
	var node := MeshInstance3D.new()
	node.mesh = mesh
	check("largest surface: the one with more triangles", CasterColor.main_surface(node) == 1
		and _near(CasterColor.for_mesh_instance(node), Color(0, 0, 1), 0.005), str(CasterColor.resolve(node)))
	# A blended (glass) surface is not traced: the casting one is chosen even though it is smaller.
	var glass := _flat(Color(0, 1, 0))
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mixed := ArrayMesh.new()
	_surface(mixed, 40, glass)
	_surface(mixed, 4, _flat(Color(1, 0, 0)))
	node.mesh = mixed
	check("largest surface: a non-casting surface is skipped", CasterColor.main_surface(node) == 1)
	node.free()


func _test_multimesh() -> void:
	var batch := MultiMeshInstance3D.new()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var mesh := ArrayMesh.new()
	_surface(mesh, 3, _flat(Color(0.2, 0.6, 0.3)))
	multimesh.mesh = mesh
	multimesh.instance_count = 2
	batch.multimesh = multimesh
	check("multimesh: the mesh's surface material", _near(CasterColor.for_multimesh(batch), Color(0.2, 0.6, 0.3), 0.005),
		str(CasterColor.for_multimesh(batch)))
	batch.material_override = _flat(Color(0.9, 0.1, 0.1))
	check("multimesh: the node's material_override wins", _near(CasterColor.for_multimesh(batch), Color(0.9, 0.1, 0.1), 0.005))
	batch.multimesh = null
	check("multimesh: no multimesh gives the fallback", CasterColor.for_multimesh(batch) == CasterColor.FALLBACK)
	batch.free()
