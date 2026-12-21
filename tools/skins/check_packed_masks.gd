## VQ-02-SK4. Compare the installed masks with a desktop packing trial.
## Operates in memory. No stock files, import settings or player skins change.
extends SceneTree

const Paint := preload("res://render/vehicle_paint.gd")
const Builder := preload("res://render/airplane.gd")
const Quality := preload("res://render/skin_quality.gd")
const STIK := "jensen-das-ugly-stik-60"
const HELI := "xcell-60-research"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Use a renderer for imported texture readback")
		quit(2)
		return
	print("Mask comparison: ", Engine.get_version_info().string, " ", RenderingServer.get_current_rendering_method(),
		" ", RenderingServer.get_video_adapter_name())
	Paint._vehicles()
	var stock := Paint._data
	Paint._data = stock.duplicate(true)
	var previous := Quality.mode
	Quality.mode = "high"
	var tail: Dictionary = Paint._skin(HELI, "escualo_negro").nodes["Pala_Cola_?"].Pala_Carbono
	var film: Dictionary = Paint._skin(STIK, "silver_ace").materials["classic-covering-v4"]
	var ok := _trial(HELI, "escualo_negro", tail) and _trial(STIK, "silver_ace", film)
	Quality.mode = previous
	Paint._data = stock
	print("Packed mask comparison: ", "complete" if ok else "failed")
	quit(0 if ok else 1)


# Start with the two lossless masters. Recompressing a texture readback
# would charge an extra lossy encode to the packed candidate.
func _source(path: String) -> Image:
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK or image.get_format() != Image.FORMAT_L8:
		return null
	return image


func _trial(id: String, skin: String, binding: Dictionary) -> bool:
	var rough := _source(binding.roughness_texture)
	var metal := _source(binding.metallic_texture)
	if rough == null or metal == null or rough.get_size() != metal.get_size(): return false
	var r := rough.get_data()
	var m := metal.get_data()
	var rgb := PackedByteArray()
	rgb.resize(3 * r.size())
	for i in r.size():
		rgb[3 * i] = 255
		rgb[3 * i + 1] = r[i]
		rgb[3 * i + 2] = m[i]
	var packed := Image.create_from_data(rough.get_width(), rough.get_height(), false, Image.FORMAT_RGB8, rgb)
	var roughness_map := load(binding.roughness_texture) as Texture2D
	var metallic_map := load(binding.metallic_texture) as Texture2D
	if roughness_map == null or metallic_map == null: return false
	var a := roughness_map.get_image()
	var b := metallic_map.get_image()
	if a == null or b == null or a.get_format() != b.get_format() or a.get_size() != packed.get_size() \
			or b.get_size() != packed.get_size() or not a.has_mipmaps() or not b.has_mipmaps(): return false
	var format := a.get_format()
	if format not in [Image.FORMAT_DXT1, Image.FORMAT_BPTC_RGBA]: return false
	var codec := Image.COMPRESS_S3TC if format == Image.FORMAT_DXT1 else Image.COMPRESS_BPTC
	if packed.generate_mipmaps() != OK or packed.compress(codec) != OK or packed.get_format() != format \
			or packed.get_mipmap_count() != a.get_mipmap_count() or packed.get_mipmap_count() != b.get_mipmap_count():
		return false
	print(id, "/", skin, " ", packed.get_size(), " ", "BC1" if format == Image.FORMAT_DXT1 else "BC7",
		" mip levels=", 1 + packed.get_mipmap_count(), " image bytes separate=", a.get_data_size() + b.get_data_size(),
		" packed=", packed.get_data_size())
	var texture := ImageTexture.create_from_image(packed)
	var path := "res://trial_%s_rm.png" % skin
	texture.take_over_path(path)
	binding.packed_rm_texture = path
	var built := Builder.build(id, NAN, {}, skin)
	if not built.get("root") is Node3D: return false
	var matches := 0
	for node: MeshInstance3D in built.root.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null: continue
		for index in node.mesh.get_surface_count():
			var mat := node.get_active_material(index) as StandardMaterial3D
			if mat != null and mat.metallic_texture == texture and mat.roughness_texture == texture \
					and mat.metallic_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_BLUE \
					and mat.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN:
				matches += 1
	built.root.free()
	binding.erase("packed_rm_texture")
	texture.resource_path = ""
	print("  matched surfaces=", matches)
	if matches == 0 or a.decompress() != OK or b.decompress() != OK or packed.decompress() != OK: return false
	packed.convert(Image.FORMAT_RGB8)
	var decoded := packed.get_data()
	_compare("roughness", r, a, decoded, 1)
	_compare("metallic", m, b, decoded, 2)
	return true


func _compare(name: String, source: PackedByteArray, installed: Image, packed: PackedByteArray, channel: int) -> void:
	# Evaluate the top mip against its own master, in 8-bit mask values.
	installed.convert(Image.FORMAT_L8)
	var separate := installed.get_data()
	var original_error := 0
	var original_worst := 0
	var packed_error := 0
	var worst := 0
	for i in source.size():
		var reference_error := absi(separate[i] - source[i])
		original_error += reference_error
		original_worst = maxi(original_worst, reference_error)
		var error := absi(packed[i * 3 + channel] - source[i])
		packed_error += error
		worst = maxi(worst, error)
	print("  %s MAE separate=%.4f packed=%.4f max separate=%d packed=%d" % [name,
		float(original_error) / source.size(), float(packed_error) / source.size(), original_worst, worst])
