## H3. Validate an offline pack before uploading read-only array textures.
extends RefCounted


static func load_group(rd: RenderingDevice, directory: String, group: Dictionary, layers: Array, encoding: String) -> Dictionary:
	var width := int(group.size)
	var role := str(group.role)
	if width not in [256, 512] or role not in ["albedo", "normal", "roughness"] or group.names.size() != 2:
		return {}
	var levels := 10 if width == 512 else 9
	var colour := role == "albedo"
	var bc7 := encoding == "bc7"
	var format := RDTextureFormat.new()
	format.width = width
	format.height = width
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	format.array_layers = 2
	format.mipmaps = levels
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	format.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB if colour else RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	if bc7:
		format.format = RenderingDevice.DATA_FORMAT_BC7_SRGB_BLOCK if colour else RenderingDevice.DATA_FORMAT_BC7_UNORM_BLOCK
	if rd.limit_get(RenderingDevice.LIMIT_MAX_TEXTURE_ARRAY_LAYERS) < 2 or not rd.texture_is_format_supported_for_usage(format.format, format.usage_bits):
		return {}
	var buffers: Array[PackedByteArray] = []
	var names := ["stik", "carbon"] if width == 512 else ["grass", "dirt"]
	if group.names != names or encoding not in ["rgba8", "bc7"]:
		return {}
	for key: String in names:
		var path := directory.path_join("%s_%s.%s" % [key, role, encoding])
		var bytes := FileAccess.get_file_as_bytes(path)
		var found := false
		for layer in layers:
			if layer.name == key and layer.role == role and layer.size == width and layer.levels == levels:
				found = layer[encoding].sha256 == FileAccess.get_sha256(path) and layer[encoding].bytes == bytes.size()
				break
		var expected := Image.create(width, width, true, Image.FORMAT_BPTC_RGBA if bc7 else Image.FORMAT_RGBA8)
		if not found or bytes.size() != expected.get_data_size():
			return {}
		buffers.append(bytes)
	return {"format": format, "buffers": buffers}


## Offline test oracle only. Compressed samples are decoded before sRGB conversion.
static func decode(group: Dictionary) -> Array[Image]:
	var format: RDTextureFormat = group.format
	var compressed := format.format in [RenderingDevice.DATA_FORMAT_BC7_SRGB_BLOCK, RenderingDevice.DATA_FORMAT_BC7_UNORM_BLOCK]
	var images: Array[Image] = []
	for bytes: PackedByteArray in group.buffers:
		var image := Image.create_from_data(format.width, format.height, true, Image.FORMAT_BPTC_RGBA if compressed else Image.FORMAT_RGBA8, bytes)
		if image == null or (compressed and image.decompress() != OK) or image.get_mipmap_count() + 1 != format.mipmaps:
			return []
		image.convert(Image.FORMAT_RGBA8)
		images.append(image)
	return images
