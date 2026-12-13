extends SceneTree
## VQ-RT-M1b: the foliage coverage measure for the engine's partially covering casters (render/ray_tracing/
## foliage_coverage.gd). Headless, no GPU: synthetic images with known alpha fractions (plain, scaled, hashed, through
## the mip chain), the clamp, the cache, the fallback for an unreadable texture, a real block-compressed leaf texture,
## the cell rule and the median triangle edge.

const FoliageCoverage := preload("res://render/ray_tracing/foliage_coverage.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	FoliageCoverage.clear()
	_test_fractions()
	_test_coverage()
	_test_mips()
	_test_real_texture()
	_test_cells()
	FoliageCoverage.clear()
	print("RT foliage coverage: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func check(label: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label, (" " + detail) if detail != "" else "")


## A `size` x `size` RGBA8 image whose first `opaque_rows` rows have alpha `alpha` and the rest alpha 0.
func _rows(size: int, opaque_rows: int, alpha: int = 255) -> Image:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	for y in size:
		for x in size:
			var at := (y * size + x) * 4
			data[at] = 40
			data[at + 1] = 120
			data[at + 2] = 30
			data[at + 3] = alpha if y < opaque_rows else 0
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data)


func _texture(image: Image) -> ImageTexture:
	return ImageTexture.create_from_image(image)


func _test_fractions() -> void:
	var quarter := FoliageCoverage.sample(_rows(64, 16))
	check("fraction: a quarter of the rows opaque", is_equal_approx(FoliageCoverage.image_fraction(quarter, 0.5), 0.25))
	var mid := FoliageCoverage.sample(_rows(64, 32, 128))
	check("fraction: alpha 128/255 passes a 0.5 cut (discard below)", is_equal_approx(FoliageCoverage.image_fraction(mid, 0.5), 0.5))
	check("fraction: and fails a 0.51 cut", is_zero_approx(FoliageCoverage.image_fraction(mid, 0.51)))
	check("fraction: an alpha scale of 0.5 halves the alpha before the cut",
		is_zero_approx(FoliageCoverage.image_fraction(FoliageCoverage.sample(_rows(64, 32)), 0.6, 0.5))
		and is_equal_approx(FoliageCoverage.image_fraction(FoliageCoverage.sample(_rows(64, 32)), 0.4, 0.5), 0.5))
	check("fraction: alpha hash takes the mean alpha", is_equal_approx(FoliageCoverage.image_fraction(mid, 0.5, 1.0, true),
		0.5 * 128.0 / 255.0))
	check("fraction: no image is -1", FoliageCoverage.image_fraction(null, 0.5) < 0.0)
	var large := FoliageCoverage.sample(_rows(512, 128))
	check("sample: a large image is point-sampled to SAMPLE_PX", large.get_width() == FoliageCoverage.SAMPLE_PX
		and is_equal_approx(FoliageCoverage.image_fraction(large, 0.5), 0.25), str(large.get_size()))
	var rgb := Image.create(16, 16, false, Image.FORMAT_RGB8)
	check("sample: an image without alpha is fully covered", is_equal_approx(FoliageCoverage.image_fraction(
		FoliageCoverage.sample(rgb), 0.5), 1.0))


func _test_coverage() -> void:
	FoliageCoverage.clear()
	var leaves := _texture(_rows(64, 24))
	var measured := FoliageCoverage.texture_coverage(leaves, 0.5)
	check("coverage: the measured fraction, unclamped inside the range", is_equal_approx(float(measured.coverage), 0.375)
		and is_equal_approx(float(measured.fraction), 0.375) and not bool(measured.fallback), str(measured))
	check("coverage: cached per texture, cut and scale", is_same(FoliageCoverage.texture_coverage(leaves, 0.5), measured))
	var soft := _texture(_rows(64, 32, 128))
	check("coverage: another cut of one texture is measured apart", is_equal_approx(float(FoliageCoverage.texture_coverage(
		soft, 0.5).coverage), 0.5) and is_equal_approx(float(FoliageCoverage.texture_coverage(soft, 0.51).coverage),
		FoliageCoverage.MIN_COVERAGE))
	check("coverage: clamped to MIN_COVERAGE", is_equal_approx(float(FoliageCoverage.texture_coverage(_texture(_rows(64, 0)),
		0.5).coverage), FoliageCoverage.MIN_COVERAGE))
	var unreadable := FoliageCoverage.texture_coverage(ImageTexture.new(), 0.5)
	check("coverage: an unreadable texture falls back and is counted", bool(unreadable.fallback)
		and is_equal_approx(float(unreadable.coverage), FoliageCoverage.FALLBACK) and float(unreadable.fraction) < 0.0
		and int(FoliageCoverage.stats().fallback) == 1, str(unreadable))
	check("coverage: no texture uses the alpha scale alone", is_equal_approx(float(FoliageCoverage.texture_coverage(null, 0.5,
		0.8).coverage), FoliageCoverage.MAX_COVERAGE) and is_equal_approx(float(FoliageCoverage.texture_coverage(null, 0.5,
		0.3).coverage), FoliageCoverage.MIN_COVERAGE) and not bool(FoliageCoverage.texture_coverage(null, 0.5, 0.3).fallback))
	var stats := FoliageCoverage.stats()
	check("coverage: stats list the measured textures", int(stats.measured) == 7 and (stats.textures as Dictionary).size() >= 2,
		str(stats))


## The mip chain: the largest level within SOURCE_MAX_PX is used, so the cut applies to (box-filtered) texels of that
## level; left-half columns opaque keep an exact half at every level.
func _test_mips() -> void:
	var data := PackedByteArray()
	data.resize(1024 * 1024 * 4)
	for y in 1024:
		for x in 512:
			data[(y * 1024 + x) * 4 + 3] = 255
	var image := Image.create_from_data(1024, 1024, false, Image.FORMAT_RGBA8, data)
	image.generate_mipmaps()
	var sampled := FoliageCoverage.sample(image)
	check("mips: a level within SOURCE_MAX_PX, point-sampled", sampled != null and sampled.get_width() == FoliageCoverage.SAMPLE_PX
		and not sampled.has_mipmaps() and is_equal_approx(FoliageCoverage.image_fraction(sampled, 0.5), 0.5),
		str(sampled.get_size()) if sampled != null else "null")
	check("mips: the source image is not modified", image.has_mipmaps() and image.get_width() == 1024)


## A real leaf texture of the imported trees (block-compressed, with mipmaps): readable headless and measured.
func _test_real_texture() -> void:
	FoliageCoverage.clear()
	var path := "res://assets/landscape/vegetation/models/landscapelab_tree_2026/quercus/quercus_Image_4.png"
	var texture := load(path) as Texture2D if ResourceLoader.exists(path) else null
	check("real: the quercus leaf texture loads", texture != null)
	if texture == null:
		return
	var image := texture.get_image()
	check("real: its image is block-compressed with mipmaps", image != null and image.is_compressed() and image.has_mipmaps())
	var measured := FoliageCoverage.texture_coverage(texture, 0.5)
	check("real: measured, not the fallback, strictly inside the clamp", not bool(measured.fallback)
		and float(measured.fraction) > 0.05 and float(measured.fraction) < 0.95, str(measured))
	print("RT foliage coverage: quercus_Image_4 fraction %.3f" % float(measured.fraction))


func _test_cells() -> void:
	check("cells: about one per CELL_M of the median edge", FoliageCoverage.cells_for_edge(0.6) == 6
		and FoliageCoverage.cells_for_edge(0.05) == FoliageCoverage.MIN_CELLS
		and FoliageCoverage.cells_for_edge(5.0) == FoliageCoverage.MAX_CELLS)
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	# Three right triangles with legs 1, 1 and 2 (mean edges 1.138, 1.138, 2.276): median 1.138.
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0),
		Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(0, 0, 2), Vector3(2, 0, 2), Vector3(0, 2, 2)])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var expected := (2.0 + sqrt(2.0)) / 3.0
	check("edge: the median of the triangles' mean edge, unindexed", is_equal_approx(FoliageCoverage.median_edge(mesh, 0),
		expected), str(FoliageCoverage.median_edge(mesh, 0)))
	var indexed := ArrayMesh.new()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7, 8])
	indexed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	check("edge: indexed the same", is_equal_approx(FoliageCoverage.median_edge(indexed, 0), expected))
