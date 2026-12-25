## LGT-24, LGT-26: puts the cloud shade lookup (cloud_shade.gdshaderinc) into the renderer's copy of the game's lit
## shaders. The materials, their shaders and the files stay as they are. cloud_shade.gd finds the materials of a world.
##
## A driver needs seconds of processor time for each shader, once per install or update. What the game must avoid is to
## let it build a shader first and then again with the lookup, which doubled the first wait of a new player. Two ways:
##   cloud_shade_primer.gd  while the brand intro plays, and before the models load, the shaders that every world
##            needs (data/gpu/cloud_shade_shaders.json) get the longer text. Models then build their pipelines from it.
##   dress()  a shader that no list names. The renderer builds a new shader on all processor cores, but one whose text
##            changes later on the drawing thread alone, while the picture stands still. So its first materials get a
##            new shader with the longer text, and the original gets that text later, for materials still to come.
## tests/benchmark_first_start.gd measures the wait and records the list.
extends RefCounted

const SkyLight := preload("res://render/world/sky_light.gd")
const INCLUDE := "res://render/world/cloud_shade.gdshaderinc"
const FIELD := "res://render/cloud_field.gdshaderinc"
const SUM := "res://render/world/sun_blend.gdshaderinc"
const KNOWN := "res://data/gpu/cloud_shade_shaders.json"
## Comments, and the engine's @@ marks around expanded includes: one left without a line end hangs its parser.
const COMMENTS := "@@[^\\n]*|//[^\\n]*|/\\*[\\s\\S]*?\\*/"
## Frames drawn after the last new shader, before the originals get its text one by one.
const SETTLE := 30
## Words that mean a light model which the include does not repeat.
const OTHER_MODELS: PackedStringArray = ["RIM", "ANISOTROPY", "SSS_STRENGTH", "SSS_TRANSMITTANCE_COLOR", "LIGHT_VERTEX"]
const OTHER_MODES: PackedStringArray = ["unshaded", "vertex_lighting", "shadow_to_opacity", "diffuse_toon", "specular_toon"]

## No shade: the value of openrc_shade_sun without a ground that draws clouds.
const OFF := Vector4(0.0, 1.0, 0.0, 0.0)

## Off only for a comparison capture (tests/capture_lighting.gd --shade=0). Set it before a world is built.
static var enabled := true

static var _registered := false
static var _endings: Dictionary = {}
static var _patterns: Dictionary = {}

## Shaders already handled: RID -> "shaded", or why not. Kept between worlds, because the renderer's copies are too.
static var handled: Dictionary = {}
## Shader RID -> {copy: with cloud shade, users: weak references to the materials that draw with it}. The renderer does not
## keep a shader for its materials, so a copy stays until the last of them is gone (release()).
static var _copies: Dictionary = {}
## Shaders with a copy that do not have the new text yet: RID -> {copy, keep, dressed}.
static var _due: Dictionary = {}
static var _due_from := 0
## What the primer prepared. The engine frees a built-in shader with its last material, and the work would be lost.
static var kept: Array[Resource] = []


## Learns the shader of a built-in material. inspect_native_shader_code() is the engine's only public way to it. It
## answers later in the same frame, to every node of one group. A node that is in that group only while it asks, and
## queues the material behind each answer, knows which answer belongs to which material.
class Ear extends Node:
	const GROUP := &"_native_shader_source_visualizer"
	signal answered(material: Material, shader: RID)
	var _shader := RID()

	func ask(material: Material) -> void:
		add_to_group(GROUP)
		material.inspect_native_shader_code()
		remove_from_group(GROUP)
		_answer.call_deferred(material)

	func _inspect_shader(shader: RID) -> void:
		_shader = shader

	func _answer(material: Material) -> void:
		var shader := _shader
		_shader = RID()
		if shader.is_valid():
			answered.emit(material, shader)


static func register() -> void:
	if _registered:
		return
	_registered = true
	RenderingServer.global_shader_parameter_add(&"openrc_shade_sun", RenderingServer.GLOBAL_VAR_TYPE_VEC4, OFF)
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
	var own := _find("\\bvoid\\s+light\\s*\\(\\s*\\)\\s*\\{", text)
	if own != null:
		return _summed(text, own)
	for word: String in OTHER_MODELS:
		if _find("\\b%s\\b" % word, text) != null:
			return {why = word}
	var fragment := _find("\\bvoid\\s+fragment\\s*\\(\\s*\\)\\s*\\{", text)
	if fragment == null:
		return {why = "no fragment()"}
	var end := _body_end(text, fragment)
	if end < 0:
		return {why = "unclosed fragment()"}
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
	# LGT-45: Compatibility dims reflections by the raw level of ambient light, which is near zero from sunset on, so bare
	# metal turned black in the dusk. The project setting would also take it from High, where it follows the traced
	# occlusion of corners.
	if RenderingServer.get_current_rendering_method() == "gl_compatibility" and not "specular_occlusion_disabled" in mode:
		var at_mode := modes.get_end(1) if modes != null else _find("\\bshader_type\\s+spatial\\s*;", text).get_end()
		var words := ", specular_occlusion_disabled" if modes != null else "\nrender_mode specular_occlusion_disabled;"
		text = text.insert(at_mode, words)
		end += words.length()
		fragment = _find("\\bvoid\\s+fragment\\s*\\(\\s*\\)\\s*\\{", text)
	var ending := _ending(defines)
	var start := _head_end(text)
	if _find("\\bcloud_field_value_noise\\b", text) != null: # it already has the noise functions: go after them
		ending = ending.replace(_expand("#include \"%s\"\n" % FIELD), "")
		start = fragment.get_start()
	var at := ending.find("void light()")
	return {code = text.substr(0, start) + "\n" + ending.substr(0, at) + text.substr(start, end - 1 - start) + store \
		+ text.substr(end - 1) + "\n" + ending.substr(at)}


## A shader with its own light(), like smoke, keeps it. On Compatibility it still needs one sum of sun and sky
## (sun_blend.gdshaderinc), unless it already ends with it.
static func _summed(text: String, light: RegExMatch) -> Dictionary:
	var end := _body_end(text, light)
	if RenderingServer.get_current_rendering_method() != "gl_compatibility" or end < 0 or text.contains("openrc_sun_share") \
			or text.contains("openrc_cloud_shade") or _find("\\breturn\\b", text.substr(light.get_end(), end - light.get_end())) != null:
		return {why = "own light()"}
	if not _endings.has(SUM):
		_endings[SUM] = _expand("#include \"%s\"\nvoid light() {\nOPENRC_SUN_BLEND\n}" % SUM)
	var ending: String = _endings[SUM]
	var at := _find("\\bvoid\\s+light\\s*\\(\\s*\\)\\s*\\{", ending)
	if at == null:
		return {why = "own light()"}
	var start := _head_end(text)
	return {code = text.substr(0, start) + "\n" + ending.substr(0, at.get_start()) + text.substr(start, end - 1 - start) \
		+ ending.substr(at.get_end(), ending.rfind("}") - at.get_end()) + text.substr(end - 1)}


## Where the body that `opened` starts has its closing brace, plus one. -1: it has none.
static func _body_end(text: String, opened: RegExMatch) -> int:
	var end := opened.get_end()
	var depth := 1
	while depth > 0:
		var brace := _find("[{}]", text, end)
		if brace == null:
			return -1
		depth += 1 if brace.get_string() == "{" else -1
		end = brace.get_end()
	return end


## After the lines that must come first. New functions go here, so that no name in the shader can clash with theirs.
static func _head_end(text: String) -> int:
	var start := 0
	for head: RegExMatch in _pattern("\\b(shader_type|render_mode|stencil_mode)\\b[^;]*;").search_all(text):
		start = maxi(start, head.get_end())
	return start


## Gives a shader the new text now. The next draw waits for it.
static func shade(shader: RID) -> void:
	if not shader.is_valid() or handled.has(shader):
		return
	var out := shaded(RenderingServer.shader_get_code(shader))
	handled[shader] = out.get("why", "shaded")
	if out.has("code"):
		_set_text(shader, out.code)


static func _set_text(shader: RID, code: String) -> void:
	# RenderingDevice drops the old version when some thread next needs the new one, and a pipeline worker may not
	# free it. Empty code first drops it here, on the render thread.
	if RenderingServer.get_rendering_device() != null:
		RenderingServer.shader_set_code(shader, "")
	RenderingServer.shader_set_code(shader, code)


## Lets `material` draw with cloud shade. `shader` is the one the game or the engine gave it.
static func dress(material: Material, shader: RID) -> void:
	if not shader.is_valid():
		return
	if not handled.has(shader):
		var out := shaded(RenderingServer.shader_get_code(shader))
		handled[shader] = out.get("why", "shaded")
		if out.has("code"):
			var copy := Shader.new()
			copy.code = out.code
			_copies[shader] = {copy = copy, users = []}
			# The engine frees a built-in shader with its last material. A second one keeps it until its turn, and a
			# new material takes its shader only when someone asks for its RID.
			var keep: Resource = material.shader if material is ShaderMaterial else material.duplicate()
			if keep is Material:
				keep.get_rid()
			_due[shader] = {copy = copy, keep = keep, dressed = {}}
			_due_from = Engine.get_frames_drawn() + SETTLE
	var due: Dictionary = _due.get(shader, {})
	if not due.is_empty() and not due.dressed.has(material.get_instance_id()):
		due.dressed[material.get_instance_id()] = true
		_copies[shader].users.append(weakref(material))
		RenderingServer.material_set_shader(material.get_rid(), due.copy.get_rid())


## Gives the originals of dress() their new text: one in each call, once the first materials have been drawn, or `all`.
static func catch_up(all := false) -> void:
	if _due.is_empty() or (not all and Engine.get_frames_drawn() < _due_from):
		return
	for shader: RID in _due.keys():
		_set_text(shader, _due[shader].copy.code)
		_due.erase(shader)
		if not all:
			return


## Frees the copies that no material draws with any more. Call it when a new world starts: by then the last one is gone.
static func release() -> void:
	for shader: RID in _copies.keys():
		var users: Array = _copies[shader].users
		if not _due.has(shader) and not users.any(func(user: WeakRef) -> bool: return user.get_ref() != null):
			_copies.erase(shader)


## {shaders: paths, materials: the settings of built-in materials that differ from a new one}
static func known() -> Dictionary:
	var out: Variant = JSON.parse_string(FileAccess.get_file_as_string(KNOWN))
	return out if out is Dictionary else {}


static func known_material(settings: Dictionary) -> BaseMaterial3D:
	var material: BaseMaterial3D = ORMMaterial3D.new() if settings.get("orm", false) else StandardMaterial3D.new()
	for key: String in settings:
		if key != "orm":
			material.set(key, settings[key] if settings[key] is bool else int(settings[key]))
	return material
