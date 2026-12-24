## LGT-24: the ground's cloud shade on everything else the sun lights: trees, buildings, people, props and vehicles.
## Godot has no input for it. A second sun or a dimmed one would shade the whole field at once, so each lit surface needs
## the lookup in its own light(). The game has about 120 lit shaders and hundreds of StandardMaterial3Ds. This adds the
## lookup to the renderer's compiled copy of each shader and leaves the materials, their shaders and files as they are.
## Values come from the ground material just before each draw, so one cloud edge crosses grass, roof and wing together.
extends RefCounted

const SkyLight := preload("res://render/world/sky_light.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const INCLUDE := "res://render/world/cloud_shade.gdshaderinc"
const FIELD := "res://render/cloud_field.gdshaderinc"
## Comments, and the engine's @@ marks around expanded includes: one left without a line end hangs its parser.
const COMMENTS := "@@[^\\n]*|//[^\\n]*|/\\*[\\s\\S]*?\\*/"
## Known objects looked at again in each frame. It finds new materials on old nodes within a few seconds.
const REVISIT := 8
## Words that mean a light model which the include does not repeat.
const OTHER_MODELS: PackedStringArray = ["RIM", "ANISOTROPY", "SSS_STRENGTH", "SSS_TRANSMITTANCE_COLOR", "LIGHT_VERTEX"]
const OTHER_MODES: PackedStringArray = ["unshaded", "vertex_lighting", "shadow_to_opacity", "diffuse_toon", "specular_toon"]

## Off only for a comparison capture (tests/capture_lighting.gd --shade=0). Set it before a world is built.
static var enabled := true

static var _registered := false
static var _endings: Dictionary = {}
static var _patterns: Dictionary = {}
static var _off := Vector4(0.0, 1.0, 0.0, 0.0)

## Shaders already handled: RID -> "shaded", or why not. Kept between worlds, because the renderer's copies are too.
static var handled: Dictionary = {}

var _owner: WeakRef
var _ground: WeakRef
var _new: Array[int] = []
var _known: Array[int] = []
var _next := 0
var _ear: Ear

## The values are global: what was sent last, and by which world. While one world replaces another both are here, and the
## one that leaves, or has no ground yet, must not switch off the other's shade.
static var _sent: Dictionary = {}
static var _holder := 0


## Receives the shader of a built-in material. inspect_native_shader_code() is the engine's only public way to it.
class Ear extends Node:
	var heard: Array[RID] = []

	func _init() -> void:
		add_to_group(&"_native_shader_source_visualizer")

	func _inspect_shader(shader: RID) -> void:
		heard.append(shader)


static func register() -> void:
	if _registered:
		return
	_registered = true
	RenderingServer.global_shader_parameter_add(&"openrc_shade_sun", RenderingServer.GLOBAL_VAR_TYPE_VEC4, _off)
	RenderingServer.global_shader_parameter_add(&"openrc_shade_deck", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4.ZERO)
	RenderingServer.global_shader_parameter_add(&"openrc_shade_look", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4.ZERO)
	RenderingServer.global_shader_parameter_add(&"openrc_shade_seed", RenderingServer.GLOBAL_VAR_TYPE_UINT, 0)
	RenderingServer.global_shader_parameter_add(&"openrc_shade_tile", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, null)


static func _pattern(pattern: String) -> RegEx:
	if not _patterns.has(pattern):
		_patterns[pattern] = RegEx.create_from_string(pattern)
	return _patterns[pattern]


static func _find(pattern: String, text: String, from := 0) -> RegExMatch:
	return _pattern(pattern).search(text, from)


## The include with these features, as the renderer wants it: without preprocessor lines.
static func _ending(defines: PackedStringArray) -> String:
	var key := " ".join(defines)
	if not _endings.has(key):
		var head := ""
		for define: String in defines:
			head += "#define %s\n" % define
		_endings[key] = _expand("%s#include \"%s\"\n" % [head, INCLUDE])
	return _endings[key]


static func _expand(source: String) -> String:
	var shader := Shader.new()
	shader.code = "shader_type spatial;\n" + source
	var text := _pattern(COMMENTS).sub(RenderingServer.shader_get_code(shader.get_rid()), "", true)
	return text.replace("shader_type spatial;", "").strip_edges()


## `code` with cloud shade as {code}, or {why} it is left alone. `code` is a compiled copy: includes already expanded.
static func shaded(code: String) -> Dictionary:
	var text := _pattern(COMMENTS).sub(code, "", true)
	if _find("\\bshader_type\\s+spatial\\b", text) == null:
		return {why = "not a surface"}
	var modes := _find("\\brender_mode\\b([^;]*);", text)
	var mode := modes.get_string(1) if modes != null else ""
	for word: String in OTHER_MODES:
		if word in mode:
			return {why = word}
	if _find("\\bvoid\\s+light\\s*\\(", text) != null:
		return {why = "own light()"}
	for word: String in OTHER_MODELS:
		if _find("\\b%s\\b" % word, text) != null:
			return {why = word}
	var fragment := _find("\\bvoid\\s+fragment\\s*\\(\\s*\\)\\s*\\{", text)
	if fragment == null:
		return {why = "no fragment()"}
	var end := fragment.get_end()
	var depth := 1
	while depth > 0:
		var brace := _find("[{}]", text, end)
		if brace == null:
			return {why = "unclosed fragment()"}
		depth += 1 if brace.get_string() == "{" else -1
		end = brace.get_end()
	var defines := PackedStringArray()
	var coat := _find("\\bCLEARCOAT\\b", text) != null
	if coat:
		defines.append("OPENRC_SHADE_COAT")
	if _find("\\bBACKLIGHT\\b", text) != null:
		defines.append("OPENRC_SHADE_BACKLIGHT")
	if "diffuse_lambert_wrap" in mode:
		defines.append("OPENRC_SHADE_WRAP")
	elif "diffuse_burley" in mode: # StandardMaterial3D asks for it; a shader that names no mode gets Lambert
		defines.append("OPENRC_SHADE_BURLEY")
	if "specular_disabled" in mode:
		defines.append("OPENRC_SHADE_NO_SPECULAR")
	# light() has neither the position nor SPECULAR.
	var store := "\n\topenrc_shade_point = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;\n\topenrc_shade_specular = SPECULAR;\n"
	if coat:
		store += "\topenrc_shade_coat = vec2(CLEARCOAT, CLEARCOAT_ROUGHNESS);\n\topenrc_shade_coat_normal = normalize(NORMAL);\n"
	var ending := _ending(defines)
	# The functions go first, so that no name in the shader can clash with theirs.
	var start := 0
	for head: RegExMatch in _pattern("\\b(shader_type|render_mode|stencil_mode)\\b[^;]*;").search_all(text):
		start = maxi(start, head.get_end())
	if _find("\\bcloud_field_value_noise\\b", text) != null: # it already has the noise functions: go after them
		ending = ending.replace(_expand("#include \"%s\"\n" % FIELD), "")
		start = fragment.get_start()
	var at := ending.find("void light()")
	return {code = text.substr(0, start) + "\n" + ending.substr(0, at) + text.substr(start, end - 1 - start) + store \
		+ text.substr(end - 1) + "\n" + ending.substr(at)}


static func shade(shader: RID) -> void:
	if not shader.is_valid() or handled.has(shader):
		return
	var out := shaded(RenderingServer.shader_get_code(shader))
	handled[shader] = out.get("why", "shaded")
	if out.has("code"):
		# RenderingDevice drops the old version when some thread next needs the new one, and a pipeline worker may not
		# free it. Empty code first drops it here, on the render thread.
		if RenderingServer.get_rendering_device() != null:
			RenderingServer.shader_set_code(shader, "")
		RenderingServer.shader_set_code(shader, out.code)


func attach(owner: WorldEnvironment) -> void:
	if not enabled or not SkyLight.enabled or RenderingServer.frame_pre_draw.is_connected(_before_draw):
		return
	register()
	_owner = weakref(owner)
	_ear = Ear.new()
	owner.add_child(_ear, false, Node.INTERNAL_MODE_BACK)
	_add(owner.get_tree().root)
	for node: Node in owner.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		_add(node)
	owner.get_tree().node_added.connect(_add)
	RenderingServer.frame_pre_draw.connect(_before_draw)


func detach() -> void:
	if not RenderingServer.frame_pre_draw.is_connected(_before_draw):
		return
	RenderingServer.frame_pre_draw.disconnect(_before_draw)
	var owner := _owner.get_ref() as WorldEnvironment
	if owner != null and owner.get_tree().node_added.is_connected(_add):
		owner.get_tree().node_added.disconnect(_add)
	if is_instance_valid(_ear):
		_ear.queue_free()
	_new.clear()
	_known.clear()
	_ground = null
	_let_go()


func _add(node: Node) -> void:
	if node is GeometryInstance3D:
		_new.append(node.get_instance_id())


## Runs just before each draw, so an object and the ground under it use the same sky.
func _before_draw() -> void:
	for id: int in _new:
		_visit(id)
	_known.append_array(_new)
	_new.clear()
	for i in mini(REVISIT, _known.size()):
		_next = _next % _known.size()
		if _visit(_known[_next]):
			_next += 1
		else: # gone: the last one takes its place
			_known[_next] = _known[-1]
			_known.pop_back()
			if _known.is_empty():
				break
	if is_instance_valid(_ear):
		for shader: RID in _ear.heard:
			shade(shader)
		_ear.heard.clear()
	_follow_ground()


func _visit(id: int) -> bool:
	var node := instance_from_id(id) as GeometryInstance3D
	if node == null:
		return false
	if not node.is_inside_tree():
		return true
	_material(node.material_override)
	_material(node.material_overlay)
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = node.mesh
		for surface in node.get_surface_override_material_count():
			_material(node.get_surface_override_material(surface))
	elif node is MultiMeshInstance3D and node.multimesh != null:
		mesh = node.multimesh.mesh
	if mesh != null:
		for surface in mesh.get_surface_count():
			_material(mesh.surface_get_material(surface))
	return true


func _material(material: Material) -> void:
	while material != null:
		if material is ShaderMaterial:
			if material.shader != null:
				if material.shader == Atmosphere.GROUND_SHADER:
					_ground = weakref(material)
				shade(material.shader.get_rid())
		elif material is BaseMaterial3D and material.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL:
			material.inspect_native_shader_code() # answers through Ear, before the next draw
		material = material.next_pass


## Sends what the ground material holds, whoever set it: the sky card, the clock, or the Cloud shadows choice.
func _follow_ground() -> void:
	var ground := (_ground.get_ref() if _ground != null else null) as ShaderMaterial
	var values := values_of(ground) if ground != null else {}
	if values.is_empty():
		_let_go()
		return
	_holder = get_instance_id()
	for key: StringName in values:
		_send(key, values[key])


func _let_go() -> void:
	if _holder == get_instance_id():
		_holder = 0
		_send(&"openrc_shade_sun", _off)
		_send(&"openrc_shade_tile", null)


## Empty when the ground draws no cloud shade, or when its noise tile is not ready and only it can compute one.
static func values_of(ground: ShaderMaterial) -> Dictionary:
	var get_value := func(key: StringName, fallback: Variant) -> Variant:
		var value: Variant = ground.get_shader_parameter(key)
		return fallback if value == null else value
	var layered: bool = get_value.call(&"appearance_cloud_shadow", false)
	var strength: float = get_value.call(&"cloud_shadow_strength", 0.0)
	var sun: Vector3 = get_value.call(&"sun_dir", Vector3.ZERO)
	var seed_value: int = get_value.call(&"appearance_shadow_seed" if layered else &"cloud_seed", 1253)
	if strength <= 0.0 or sun.y <= 0.01 or float(get_value.call(&"cloud_coverage", 0.0)) <= 0.0 \
			or not get_value.call(&"cloud_shadow_map_enabled", false) or not get_value.call(&"cloud_shadow_map_ground_enabled", true) \
			or int(get_value.call(&"cloud_shadow_map_seed", 0)) != seed_value:
		return {}
	var height: float = get_value.call(&"cloud_deck_m", 1500.0)
	var per_metre: float = 1.0 / maxf(get_value.call(&"appearance_shadow_scale_m", 250.0), 1.0) if layered \
		else float(get_value.call(&"cloud_scale", 6.0)) / height
	var cover: float = get_value.call(&"appearance_shadow_coverage" if layered else &"cloud_coverage", 0.35)
	var clusters: float = get_value.call(&"appearance_shadow_cluster" if layered else &"cluster_strength", 0.0)
	var stratus: bool = layered and get_value.call(&"appearance_shadow_stratus", false)
	var density: float = get_value.call(&"appearance_shadow_density", 1.0) if layered else 1.0
	var drift := Atmosphere.last_cloud_offset + Vector2(Atmosphere.cloud_phase.x, Atmosphere.cloud_phase.y)
	return {
		&"openrc_shade_sun": Vector4(sun.x, sun.y, sun.z, strength),
		&"openrc_shade_deck": Vector4(height, per_metre, clampf(cover, 0.0, 1.0), clusters),
		&"openrc_shade_look": Vector4(drift.x, drift.y, 1.0 if stratus else 0.0, density),
		&"openrc_shade_seed": seed_value,
		&"openrc_shade_tile": get_value.call(&"cloud_shadow_map", null),
	}


static func _send(key: StringName, value: Variant) -> void:
	if not _sent.has(key) or _sent[key] != value:
		_sent[key] = value
		RenderingServer.global_shader_parameter_set(key, value.get_rid() if value is Texture2D else value)
