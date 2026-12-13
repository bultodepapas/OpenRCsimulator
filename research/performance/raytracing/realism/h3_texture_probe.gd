## VQ-RTL-H3. One textured hit and a stable white reference in the L1 mirror.
extends "l1_reflection_probe.gd"

const ATTRIBUTES := LIT | 4096
const TEXTURED := ATTRIBUTES | 8192
const TINT := Color("cc9966")
const REPLACEMENT := Color("66bbdd")
const BANDS := [Color("df6050"), Color("5fdf60"), Color("505fdf")]
const UPDATED := Color("a054cc")
const SWAPPED := Color("54ccea")
const SIZE := 256

var _stripes: ImageTexture
var _solid: ImageTexture
var _front_u := 0.0
var _expected := {}


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-H3 reflected albedo"
	_modes.assign(["control", "bands", "offset", "scale", "seam", "tail", "update", "swap", "replace", "absent", "restore", "disable"])


func _build_scene() -> void:
	super._build_scene()
	# White packed albedo calibrates all three lighting channels independently.
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _red.get_instance(), Color.WHITE)
	var arrays := (_red.mesh as BoxMesh).get_mesh_arrays()
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var front: Array[int] = []
	for i in positions.size():
		if normals[i].z > 0.99:
			front.append(i)
	if front.size() != 4:
		_failed = "Expected four front vertices"
		return
	# The ray from the virtual eye to the box centre first crosses its +Z face.
	var hit_x := (EYE.x - RED_CENTRE.x) * BOX_SIZE * 0.5 / (EYE.z - RED_CENTRE.z)
	for i in front:
		var weight := (0.5 + signf(positions[i].x) * hit_x / BOX_SIZE) * 0.5
		_front_u += weight * uvs[i].x
	if _front_u < 0.1 or _front_u > 0.9:
		_failed = "Unexpected front face UV"
		return
	_report.scene.front_u = _front_u
	_stripes = ImageTexture.create_from_image(_image(BANDS))
	_solid = ImageTexture.create_from_image(_image([SWAPPED]))


func _image(colors: Array) -> Image:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for x in SIZE:
		# Centre one repeating band around the measured front UV.
		var u := fposmod((x + 0.5) / SIZE - _front_u + 1.0 / 6.0, 1.0)
		image.fill_rect(Rect2i(x, 0, 1, SIZE), colors[int(u * colors.size())])
	image.generate_mipmaps()
	return image


func _begin_mode(mode: String) -> void:
	if mode == "off":
		super._begin_mode(mode)
		return
	_mode = mode
	_flags = ATTRIBUTES if mode in ["control", "disable"] else TEXTURED
	var material := _red.material_override as StandardMaterial3D
	var texel := Color.WHITE
	match mode:
		"control":
			material.albedo_color = TINT
			material.albedo_texture = _stripes
		"bands":
			texel = BANDS[0]
		"offset":
			material.uv1_offset = Vector3(1.0 + 1.0 / 3.0, 0, 0)
			texel = BANDS[1]
		"scale":
			material.uv1_offset = Vector3.ZERO
			material.uv1_scale = Vector3(1.0 + (2.0 / 3.0) / _front_u, 1, 1)
			texel = BANDS[2]
		"seam":
			# Sample exactly across the last and first texel at mip zero.
			var seam := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
			seam.fill_rect(Rect2i(0, 0, SIZE / 2, SIZE), Color.RED)
			seam.fill_rect(Rect2i(SIZE / 2, 0, SIZE / 2, SIZE), Color.BLUE)
			seam.generate_mipmaps()
			material.albedo_texture = ImageTexture.create_from_image(seam)
			material.uv1_scale = Vector3(0, 1, 1)
			texel = Color(0.5, 0.0, 0.5).linear_to_srgb()
		"tail":
			# Only the 1x1 tail is green. Force the footprint past the final level.
			var mips := _image([Color.RED])
			var bytes := mips.get_data()
			bytes[bytes.size() - 4] = 0
			bytes[bytes.size() - 3] = 255
			material.albedo_texture = ImageTexture.create_from_image(Image.create_from_data(SIZE, SIZE, true, Image.FORMAT_RGBA8, bytes))
			material.uv1_scale = Vector3(65536, 65536, 1)
			texel = Color.GREEN
		"update":
			material.albedo_texture = _stripes
			material.uv1_scale = Vector3.ONE
			_stripes.update(_image([UPDATED]))
			texel = UPDATED
		"swap":
			material.albedo_texture = _solid
			texel = SWAPPED
		"replace":
			material = StandardMaterial3D.new()
			material.albedo_color = REPLACEMENT
			material.albedo_texture = _solid
			_red.material_override = material
			texel = SWAPPED
		"absent":
			material.albedo_texture = null
		"restore":
			material.albedo_texture = _stripes
			texel = UPDATED
	var active := _flags == TEXTURED and material.albedo_texture != null
	_expected[mode] = material.albedo_color.srgb_to_linear() * texel.srgb_to_linear() if active else Color.WHITE
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)


func _capture(mode: String) -> void:
	super._capture(mode)
	if not _failed.is_empty():
		return
	var status: Dictionary = _report.captures.back().status
	var expected_count := 0 if mode in ["control", "absent", "disable"] else 1
	if int(status.get("textured_instances", -1)) != expected_count:
		_failed = "%s expected %d textured spans" % [mode, expected_count]


func _checks() -> Dictionary:
	var checks := {}
	var reference: PackedFloat32Array = _linear.results.control
	for mode: String in _modes:
		var measured: PackedFloat32Array = _linear.results[mode]
		var tint: Color = _expected[mode]
		var error := 0.0
		var stable := true
		for i in 3:
			if reference[i] < 0.01:
				return {"calibration": {"ok": false}}
			error = maxf(error, absf(measured[i] / reference[i] - tint[i]))
			stable = stable and absf(measured[4 + i] - reference[4 + i]) < 0.0005
		checks[mode] = {"ok": error < 0.01 and stable, "white_stable": stable,
				"expected_ratio": [tint.r, tint.g, tint.b], "max_error": error}
	return checks
