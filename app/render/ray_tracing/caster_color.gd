## VQ-RT-R0 / lane patch 0010: one representative sRGB colour per ray-traced caster, for the reflections that hit it
## (RenderingServer.instance_set_openrc_rt_caster_color). Pure functions: no engine call, no scene change.
## The colour is that of the caster's largest casting surface (triangle count as the area proxy): the active
## material's albedo colour times the average colour of its albedo texture, averaged in linear space and returned as
## sRGB with alpha 1. A texture is averaged once (cached per texture RID). Rendering only.
extends RefCounted

const Projected := preload("res://render/projected_shadow.gd")
const Mustang := preload("res://aircraft/p51d_finish.gd")

## Shown when the caster has no readable material (the engine's own unset grey is linear 0.35 as well).
const FALLBACK := Color(0.35, 0.35, 0.35)
## A caster never decodes as "unset": a colour whose brightest channel is below this becomes this grey.
const MIN_CHANNEL := 0.02
## The ShaderMaterial parameter names read, in order: the first Color / texture parameter that the shader declares.
## openrc_paint_factor / openrc_paint_texture: procedural_skin.paint() on the Extra and P-51 shaders;
## paint_factor / paint_texture: the Timber foam shader (procedural_skin.gd TIMBER_SHADER);
## albedo_color / albedo_texture: scenery shaders; base_color: scenery and ground shaders;
## white: the dominant livery colour of the Extra 300S, P-51 and Twin Porter finish shaders.
## base_texture: the outfit atlas of the people's shader (scenery/population_person.gdshader, VQ-RT-M1a).
const COLOR_PARAMETERS: Array[StringName] = [&"openrc_paint_factor", &"paint_factor", &"albedo_color", &"base_color",
	&"white"]
const TEXTURE_PARAMETERS: Array[StringName] = [&"openrc_paint_texture", &"paint_texture", &"albedo_texture",
	&"base_texture"]
const CACHE_LIMIT := 256

## Texture RID -> average linear Color, or null for an unreadable texture.
static var _cache := {}
## Test hook: textures averaged since the last clear_cache().
static var averages_computed := 0


static func clear_cache() -> void:
	_cache.clear()
	averages_computed = 0


static func for_mesh_instance(node: MeshInstance3D) -> Color:
	return resolve(node).color


static func for_multimesh(node: MultiMeshInstance3D) -> Color:
	return resolve(node).color


## {color, surface (index of the chosen surface or -1), material (instance id of its active material or 0),
## fallback (no usable material: the colour is FALLBACK)} of a MeshInstance3D or MultiMeshInstance3D.
static func resolve(node: GeometryInstance3D) -> Dictionary:
	var surface := main_surface(node)
	var material := active_material(node, surface)
	var result := {"color": FALLBACK, "surface": surface, "material": material.get_instance_id() if material != null else 0,
		"fallback": true}
	if material == null:
		return result
	var derived: Variant = _material_color(material)
	if derived == null:
		return result
	result.color = _finish(derived as Color)
	result.fallback = false
	return result


## The casting surface with the most triangles (lowest index on a tie), or -1. Only triangle surfaces count; for a
## mesh instance, surfaces the engine would not trace (blended glass) are skipped unless nothing else is left.
static func main_surface(node: GeometryInstance3D) -> int:
	var mesh := _mesh(node)
	if mesh == null:
		return -1
	var best := -1
	var best_count := -1
	var best_any := -1
	var best_any_count := -1
	for surface in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var triangles := _surface_triangles(mesh, surface)
		if triangles > best_any_count:
			best_any = surface
			best_any_count = triangles
		if node is MeshInstance3D and not Projected.surface_casts(node as MeshInstance3D, surface):
			continue
		if triangles > best_count:
			best = surface
			best_count = triangles
	return best if best >= 0 else best_any


## The material the engine draws `surface` with: a mesh instance's active material (override, mesh material,
## material_override); a MultiMesh batch's node material_override, else the mesh's surface material.
static func active_material(node: GeometryInstance3D, surface: int) -> Material:
	if node == null or surface < 0:
		return null
	if node is MeshInstance3D:
		return (node as MeshInstance3D).get_active_material(surface)
	if node.material_override != null:
		return node.material_override
	var mesh := _mesh(node)
	return mesh.surface_get_material(surface) if mesh != null and surface < mesh.get_surface_count() else null


static func _mesh(node: GeometryInstance3D) -> Mesh:
	if node is MeshInstance3D:
		return (node as MeshInstance3D).mesh
	if node is MultiMeshInstance3D:
		var batch := node as MultiMeshInstance3D
		return batch.multimesh.mesh if batch.multimesh != null else null
	return null


static func _surface_triangles(mesh: Mesh, surface: int) -> int:
	if not mesh is ArrayMesh:
		return 1 # a primitive mesh has one surface; its size does not matter
	var indices := (mesh as ArrayMesh).surface_get_array_index_len(surface)
	return (indices if indices > 0 else (mesh as ArrayMesh).surface_get_array_len(surface)) / 3


## The sRGB colour of a material, or null when its kind or shader is not understood.
static func _material_color(material: Material) -> Variant:
	if material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		return _tinted(base.albedo_color, base.albedo_texture)
	if material is ShaderMaterial:
		var shader_material := material as ShaderMaterial
		if shader_material.shader == null:
			return null
		var declared := {}
		for uniform: Dictionary in shader_material.shader.get_shader_uniform_list():
			declared[StringName(uniform.name)] = true
		var tint: Variant = null
		for parameter: StringName in COLOR_PARAMETERS:
			if declared.has(parameter):
				tint = _color_value(shader_material, parameter)
				if tint != null:
					break
		var texture: Texture2D = null
		for parameter: StringName in TEXTURE_PARAMETERS:
			if declared.has(parameter):
				texture = _parameter(shader_material, parameter) as Texture2D
				if texture != null:
					break
		if tint == null and texture == null:
			# A mixed procedural surface can supply one representative sRGB swatch.
			if shader_material.has_meta(&"openrc_rt_albedo"):
				var swatch: Variant = shader_material.get_meta(&"openrc_rt_albedo")
				if swatch is Color:
					return swatch
			# A projected atlas can mix different woods on every part. Its last mip
			# averages the entire atlas. Prefer the artist's sRGB swatch for this part.
			if declared.has(&"part") and shader_material.has_meta(&"openrc_rt_part_colors"):
				var swatches: Variant = shader_material.get_meta(&"openrc_rt_part_colors")
				var part: Variant = _parameter(shader_material, &"part")
				if swatches is PackedColorArray and part is int and part >= 0 and part < swatches.size():
					return swatches[part]
			if declared.has(&"aluminium") and declared.has(&"part") and not declared.has(&"camo"):
				return _mustang_color(shader_material, declared)
			return null
		return _tinted(tint if tint != null else Color.WHITE, texture)
	return null


## The Mustang shaders share a sheet colour even on painted parts. Use it only for
## the dominant silver surfaces, after any explicit livery tint or player texture.
static func _mustang_color(material: ShaderMaterial, declared: Dictionary) -> Variant:
	var part: Variant = _parameter(material, &"part")
	if part in [Mustang.TAIL_H, Mustang.TAIL_V, Mustang.ELEVATOR, Mustang.RUDDER]:
		# Red Tail paints both stabilizers and their controls.
		return _color_value(material, &"red" if declared.has(&"red") else &"aluminium")
	if part in [Mustang.FUSELAGE, Mustang.WING, Mustang.CONTROL]:
		return _color_value(material, &"aluminium")
	return null


static func _parameter(material: ShaderMaterial, parameter: StringName) -> Variant:
	var value: Variant = material.get_shader_parameter(parameter)
	if value == null:
		value = RenderingServer.shader_get_parameter_default(material.shader.get_rid(), parameter)
	return value


static func _color_value(material: ShaderMaterial, parameter: StringName) -> Variant:
	var value: Variant = _parameter(material, parameter)
	if value is Color:
		return value
	if value is Vector3:
		return Color(value.x, value.y, value.z)
	if value is Vector4:
		return Color(value.x, value.y, value.z, value.w)
	return null


## `tint` (sRGB) times the texture's average colour, in linear space; returns sRGB.
static func _tinted(tint: Color, texture: Texture2D) -> Color:
	var linear := Color(tint.srgb_to_linear(), 1.0)
	if texture != null:
		var average: Variant = _average(texture)
		if average != null:
			var texels := average as Color
			linear = Color(linear.r * texels.r, linear.g * texels.g, linear.b * texels.b, 1.0)
	return linear.linear_to_srgb()


static func _finish(color: Color) -> Color:
	var peak := maxf(color.r, maxf(color.g, color.b))
	if peak < MIN_CHANNEL:
		return Color(MIN_CHANNEL, MIN_CHANNEL, MIN_CHANNEL, 1.0)
	return Color(color.r, color.g, color.b, 1.0)


## The average linear colour of a texture, once per texture RID; null when its image cannot be read.
static func _average(texture: Texture2D) -> Variant:
	var key := texture.get_rid()
	if _cache.has(key):
		return _cache[key]
	var result: Variant = _compute_average(texture)
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
	_cache[key] = result
	averages_computed += 1
	return result


static func _compute_average(texture: Texture2D) -> Variant:
	return _image_average(texture.get_image())


static func _image_average(source: Image) -> Variant:
	if source == null or source.is_empty():
		return null
	# Extract the exact same last mip before decompression. A 4K BC texture
	# then needs a single decoded block instead of a full RGBA mip chain.
	var small: Image
	var mips := source.get_mipmap_count()
	if mips > 0:
		var width := maxi(1, source.get_width() >> mips)
		var height := maxi(1, source.get_height() >> mips)
		var data := source.get_data().slice(source.get_mipmap_offset(mips))
		small = Image.create_from_data(width, height, false, source.get_format(), data)
	else:
		small = source.duplicate() as Image
	if small == null or small.is_empty():
		return null
	if small.is_compressed() and small.decompress() != OK:
		return null
	if small.get_width() > 4 or small.get_height() > 4:
		small.resize(mini(small.get_width(), 4), mini(small.get_height(), 4), Image.INTERPOLATE_BILINEAR)
	var sum := Vector3.ZERO
	var count := 0
	for y in small.get_height():
		for x in small.get_width():
			var texel := small.get_pixel(x, y).srgb_to_linear()
			sum += Vector3(texel.r, texel.g, texel.b)
			count += 1
	if count == 0:
		return null
	sum /= float(count)
	return Color(sum.x, sum.y, sum.z, 1.0)
