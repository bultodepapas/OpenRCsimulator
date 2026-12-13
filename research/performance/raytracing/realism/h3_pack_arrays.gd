## Offline only. Build immutable two-layer arrays with colour and data mip chains.
extends SceneTree

const Finish := preload("res://aircraft/ugly_stik_finish.gd")
const ROLES := ["albedo", "normal", "roughness"]
const SOURCES := {
	"carbon": "res://assets/vehicle-paints/shared/carbon_twill_%s.jpg",
	"grass": "res://assets/landscape/rc-ground/grass-%s.jpg",
	"dirt": "res://assets/landscape/rc-ground/dirt-%s.jpg",
}
var _out := ""
var _manifest := {"format": 1, "layers": [], "arrays": []}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if _out.is_empty() or DirAccess.dir_exists_absolute(_out) or DirAccess.make_dir_recursive_absolute(_out) != OK:
		printerr("Expected --out=<new directory>")
		quit(2)
		return
	for size in [512, 256]:
		var names := ["stik", "carbon"] if size == 512 else ["grass", "dirt"]
		for role: String in ROLES:
			var group := {"size": size, "role": role, "names": names}
			for name: String in names:
				var layer := _bake(name, role, size)
				if layer.is_empty():
					printerr("Could not bake ", name, " ", role)
					quit(2)
					return
				_manifest.layers.append(layer)
			_manifest.arrays.append(group)
	var file := FileAccess.open(_out.path_join("arrays.json"), FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(_manifest, "  ") + "\n")
	file.close()
	print("H3 packed ", _manifest.layers.size(), " layers")
	quit()


func _source(name: String, role: String) -> Image:
	if name != "stik":
		return Image.load_from_file(ProjectSettings.globalize_path(SOURCES[name] % role))
	if role == "albedo":
		var image := Image.new()
		if image.load_svg_from_string(Finish.Appearance.SVG_SOURCE) != OK:
			return null
		return image
	if role == "normal":
		return (load(Finish.NORMAL_MAP_PATH) as Image).duplicate()
	var scalar := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	scalar.fill(Color(0.2, 0.2, 0.2))
	return scalar


func _bake(name: String, role: String, size: int) -> Dictionary:
	var image := _source(name, role)
	if image == null or image.is_empty():
		return {}
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var source_size := image.get_size()
	var input := _digest(image.get_data())
	if role == "albedo":
		# Float filtering avoids quantizing dark linear samples before sRGB storage.
		image.convert(Image.FORMAT_RGBAF)
		for y in image.get_height():
			for x in image.get_width():
				image.set_pixel(x, y, image.get_pixel(x, y).srgb_to_linear())
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	if role == "normal":
		for y in size:
			for x in size:
				var c := image.get_pixel(x, y)
				var n := (Vector3(c.r, c.g, c.b) * 2.0 - Vector3.ONE).normalized() * 0.5 + Vector3.ONE * 0.5
				image.set_pixel(x, y, Color(n.x, n.y, n.z))
	if image.generate_mipmaps(role == "normal") != OK:
		return {}
	if role == "albedo":
		var bytes := PackedByteArray()
		var linear := image.get_data()
		for level in image.get_mipmap_count() + 1:
			var width := size >> level
			var start := image.get_mipmap_offset(level)
			var mip := Image.create_from_data(width, width, false, Image.FORMAT_RGBAF, linear.slice(start, start + 16 * width * width))
			for y in mip.get_height():
				for x in mip.get_width():
					mip.set_pixel(x, y, mip.get_pixel(x, y).linear_to_srgb())
			mip.convert(Image.FORMAT_RGBA8)
			bytes.append_array(mip.get_data())
		image = Image.create_from_data(size, size, true, Image.FORMAT_RGBA8, bytes)
	var record := {"name": name, "role": role, "size": size, "source_size": str(source_size),
		"source_rgba8": input, "levels": image.get_mipmap_count() + 1}
	for format_name in ["rgba8", "bc7"]:
		if format_name == "bc7" and (image.compress(Image.COMPRESS_BPTC) != OK or image.get_format() != Image.FORMAT_BPTC_RGBA):
			return {}
		var filename := "%s_%s.%s" % [name, role, format_name]
		var data := image.get_data()
		var file := FileAccess.open(_out.path_join(filename), FileAccess.WRITE)
		if file == null or not file.store_buffer(data):
			return {}
		file.close()
		record[format_name] = {"sha256": _digest(data), "bytes": data.size()}
	return record


func _digest(data: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data)
	return hash.finish().hex_encode()
