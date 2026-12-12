## VQ-RT-M1b: how much of a foliage surface blocks light, for the engine's partially covering casters (lane patch 0015,
## docs/plans/optional-ray-tracing.md §4.2). The fraction of a texture's texels whose alpha passes a material's cut,
## measured once per texture, alpha scale and threshold on the CPU and kept for the session; the pattern cell count from
## the surface's triangle size. Main thread, at flight load (static_casters.gd collect); rendering only.
##
## The image is the texture's own mip chain: the largest level no wider than SOURCE_MAX_PX is decompressed alone, then
## point-sampled to at most SAMPLE_PX per side, so the cut is applied to texels rather than to filtered alpha. A
## texture whose image cannot be read or decompressed takes FALLBACK, counted in stats().
extends RefCounted

const SOURCE_MAX_PX := 512
const SAMPLE_PX := 128
const MIN_COVERAGE := 0.15
const MAX_COVERAGE := 0.95
const FALLBACK := 0.5
## Pattern cells per triangle edge: about one cell per CELL_M of the median foliage triangle edge, within the engine's
## 1-16 and at least MIN_CELLS.
const CELL_M := 0.1
const MIN_CELLS := 2
const MAX_CELLS := 16

## key -> {coverage, fraction, fallback, name}
static var _textures := {}
## "<mesh id>:<surface>" -> median triangle edge in mesh units.
static var _edges := {}


## The coverage of a surface whose alpha is `alpha_scale` times the texture's alpha, cut at `threshold` (alpha below it
## is discarded). `hashed`: alpha hash, whose expected coverage is the mean alpha. Returns {coverage (clamped to
## [MIN_COVERAGE, MAX_COVERAGE]), fraction (measured, -1 for the fallback), fallback, name}.
static func texture_coverage(texture: Texture2D, threshold: float, alpha_scale: float = 1.0, hashed: bool = false) -> Dictionary:
	var name := texture_name(texture)
	var key := "%s|%.4f|%.4f|%s" % [name, threshold, alpha_scale, hashed]
	if _textures.has(key):
		return _textures[key]
	# Without a texture the alpha is `alpha_scale` everywhere.
	var fraction := (clampf(alpha_scale, 0.0, 1.0) if hashed else (1.0 if alpha_scale >= threshold else 0.0)) \
		if texture == null else image_fraction(sample(texture.get_image()), threshold, alpha_scale, hashed)
	var fallback := fraction < 0.0
	var result := {"coverage": clampf(FALLBACK if fallback else fraction, MIN_COVERAGE, MAX_COVERAGE),
		"fraction": fraction, "fallback": fallback, "name": name}
	_textures[key] = result
	return result


## The texture's resource path, or its RID for a texture made at run time.
static func texture_name(texture: Texture2D) -> String:
	if texture == null:
		return "<none>"
	return texture.resource_path if not texture.resource_path.is_empty() else "rid:%d" % texture.get_rid().get_id()


## An uncompressed RGBA8 copy of `image` at most SAMPLE_PX per side (nearest texels), or null when it cannot be read.
static func sample(image: Image) -> Image:
	if image == null or image.is_empty():
		return null
	var level := image.duplicate() as Image
	if level.has_mipmaps():
		level = _mip_level(level)
		if level == null:
			return null
	if level.is_compressed() and level.decompress() != OK:
		return null
	if level.is_compressed():
		return null
	level.convert(Image.FORMAT_RGBA8)
	var width := level.get_width()
	var height := level.get_height()
	var scale := minf(1.0, float(SAMPLE_PX) / float(maxi(width, height)))
	if scale < 1.0:
		level.resize(maxi(1, roundi(width * scale)), maxi(1, roundi(height * scale)), Image.INTERPOLATE_NEAREST)
	return level


## The largest mip of `image` no wider or taller than SOURCE_MAX_PX, as an image of its own (no mipmaps), or level 0.
static func _mip_level(image: Image) -> Image:
	var width := image.get_width()
	var height := image.get_height()
	var level := 0
	while maxi(width >> level, height >> level) > SOURCE_MAX_PX and level < image.get_mipmap_count():
		level += 1
	var data := image.get_data()
	var start := image.get_mipmap_offset(level)
	var end := image.get_mipmap_offset(level + 1) if level < image.get_mipmap_count() else data.size()
	var mip_width := maxi(1, width >> level)
	var mip_height := maxi(1, height >> level)
	if mip_width < 4 or mip_height < 4 or end <= start:
		return null
	return Image.create_from_data(mip_width, mip_height, false, image.get_format(), data.slice(start, end))


## The fraction of the texels of `image` (RGBA8, from `sample`) whose alpha times `alpha_scale` is at least
## `threshold`, or the mean alpha for `hashed`; -1 for no image.
static func image_fraction(image: Image, threshold: float, alpha_scale: float = 1.0, hashed: bool = false) -> float:
	if image == null or image.is_empty() or image.get_format() != Image.FORMAT_RGBA8:
		return -1.0
	var data := image.get_data()
	var texels := data.size() / 4
	if texels == 0:
		return -1.0
	var total := 0.0
	# Alpha bytes at or above this pass the cut (alpha < threshold is discarded).
	var cut := ceili(threshold / maxf(alpha_scale, 0.000001) * 255.0 - 0.0001)
	for index in range(3, data.size(), 4):
		if hashed:
			total += data[index]
		elif data[index] >= cut:
			total += 1.0
	return clampf(total * alpha_scale / (255.0 * texels), 0.0, 1.0) if hashed else total / texels


## Pattern cells per triangle edge for a surface whose median triangle edge is `edge_m` metres.
static func cells_for_edge(edge_m: float) -> int:
	return clampi(roundi(edge_m / CELL_M), MIN_CELLS, MAX_CELLS)


## The median of the mean edge length of the triangles of one surface, in mesh units; cached per mesh and surface.
static func median_edge(mesh: Mesh, surface: int) -> float:
	var key := "%d:%d" % [mesh.get_instance_id(), surface]
	if _edges.has(key):
		return _edges[key]
	var arrays := mesh.surface_get_arrays(surface)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var count := indices.size() if not indices.is_empty() else vertices.size()
	var edges := PackedFloat32Array()
	edges.resize(count / 3)
	for first in range(0, count - 2, 3):
		var a := vertices[indices[first] if not indices.is_empty() else first]
		var b := vertices[indices[first + 1] if not indices.is_empty() else first + 1]
		var c := vertices[indices[first + 2] if not indices.is_empty() else first + 2]
		edges[first / 3] = (a.distance_to(b) + b.distance_to(c) + c.distance_to(a)) / 3.0
	edges.sort()
	var median := edges[edges.size() / 2] if not edges.is_empty() else 0.0
	_edges[key] = median
	return median


## The textures measured so far: {measured, fallback, textures: {name (file name or rid): coverage}}.
static func stats() -> Dictionary:
	var textures := {}
	var fallback := 0
	for entry: Dictionary in _textures.values():
		textures[str(entry.name).get_file()] = snappedf(float(entry.coverage), 0.01)
		fallback += 1 if bool(entry.fallback) else 0
	return {"measured": _textures.size(), "fallback": fallback, "textures": textures}


## Forgets every measurement (tests).
static func clear() -> void:
	_textures.clear()
	_edges.clear()
