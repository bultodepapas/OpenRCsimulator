## Rasterize the hand-drawn vector masters with the project's pinned SVG loader.
extends SceneTree

const FILMS := ["kingfisher_27", "scarlet_skipper", "silver_wake_51"]
const ALLOY := '<use xlink:href="#alloy"/>'


func _initialize() -> void:
	var check := "--check" in OS.get_cmdline_user_args()
	for id: String in FILMS:
		if not _rasterize(id, check):
			quit(1)
			return
	quit(0)


func _rasterize(id: String, check: bool) -> bool:
	var source: String = get_script().resource_path.get_base_dir().path_join(id + ".svg")
	var svg := FileAccess.get_file_as_string(source)
	var image := Image.new()
	if image.load_svg_from_string(svg) != OK or image.get_size() != Vector2i(2048, 1024) or image.detect_alpha() != Image.ALPHA_NONE:
		printerr(id, " requires an opaque 2048 x 1024 master")
		return false
	image.convert(Image.FORMAT_RGB8)
	if not _output(id, image, check):
		return false
	if id != "silver_wake_51":
		return true
	# Remove the substrate. Remaining alpha is paint coverage, including antialiased edges.
	var paint := Image.new()
	if svg.count(ALLOY) != 1 or paint.load_svg_from_string(svg.replace(ALLOY, ""), 0.5) != OK:
		printerr(id, " requires one alloy layer")
		return false
	paint.convert(Image.FORMAT_RGBA8)
	var rgba := paint.get_data()
	var mask := PackedByteArray()
	mask.resize(paint.get_width() * paint.get_height())
	# The upper 576 source rows contain the duller silver wings.
	for i in mask.size():
		var metal := 0.45 if i < 288 * paint.get_width() else 0.62
		mask[i] = roundi((255 - rgba[4 * i + 3]) * metal)
	var metallic := Image.create_from_data(paint.get_width(), paint.get_height(), false, Image.FORMAT_L8, mask)
	return _output(id + "_metallic", metallic, check)


func _output(id: String, image: Image, check: bool) -> bool:
	var film := "res://assets/vehicle-paints/heron-110/" + id + ".png"
	if check:
		var saved := Image.new()
		if saved.load_png_from_buffer(FileAccess.get_file_as_bytes(film)) != OK \
				or saved.get_size() != image.get_size() or saved.get_data() != image.get_data():
			printerr("Rebuild ", film)
			return false
		print(id, " matches the vector master")
		return true
	return image.save_png(film) == OK
