## Exercise the population shader on a MultiMesh with the foliage ray mask off.
## Copy population_person.gdshader and vertex_color_linear.gdshaderinc from
## app/scenery into res://scenery of the isolated fixture project.
extends "h5_solid_probe.gd"

var _person := ShaderMaterial.new()
var _atlas: ImageTexture


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-H5 population shader"
	_modes.assign(["direct", "blocked_direct", "blocked_open", "blocked_cut", "blocked_update",
			"blocked_no_texture", "blocked_repeat", "blocked_withdraw"])


func _build_scene() -> void:
	RenderingServer.global_shader_parameter_add(&"sim_clock", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	RenderingServer.global_shader_parameter_add(&"wind_vec", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
	super._build_scene()
	_person.shader = load("res://scenery/population_person.gdshader")
	_person.set_shader_parameter("base_color", Color.WHITE)
	_atlas = ImageTexture.create_from_image(_alpha(0.2))
	_person.set_shader_parameter("base_texture", _atlas)
	_person.set_shader_parameter("has_texture", true)
	(_batch.mesh as BoxMesh).material = _person


func _alpha(value: float) -> Image:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, value))
	image.generate_mipmaps()
	return image


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if mode == "off":
		return
	_person.set_shader_parameter("has_texture", mode != "blocked_no_texture")
	if mode == "blocked_cut":
		_person.set_shader_parameter("alpha_cut", 0.1)
	if mode == "blocked_update":
		_person.set_shader_parameter("alpha_cut", 0.3)
		_atlas.update(_alpha(0.4))
	if mode == "blocked_no_texture":
		_atlas.update(_alpha(0.2))
