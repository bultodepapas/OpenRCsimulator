extends RefCounted
## One draw. Only the main thread owns the receipt and the task handle.
## The encoder owns a detached image and publishes its result through the join.

const QUALITY := 0.9
# Raw inputs, allowing eight bytes per pixel for RGBAH. Keep a single
# large window (up to 8K UHD) possible without stacking large images.
const MAX_PARALLEL_BYTES := 64 * 1024 * 1024
const MAX_SINGLE_BYTES := 256 * 1024 * 1024

var sample: Dictionary
var error := ""
var _hdr := false
var _task := -1
var _result := {}
var _ticket := {}
var _path := ""


func start(viewport: Viewport, directory: String, metadata: Dictionary, queued_bytes := 0) -> void:
	var begin := Time.get_ticks_usec()
	sample = metadata
	_path = directory.path_join(sample.file)
	if FileAccess.file_exists(_path):
		error = "destination exists"
		return
	var texture := viewport.get_texture()
	sample.capture = {method = "image_worker", start_usec = begin}
	# Window and texture sizes can differ under content scaling.
	var size := Vector2i(texture.get_size())
	if viewport is Window: size = size.max((viewport as Window).size)
	if not _fits(size.x, size.y, queued_bytes): return
	var fallback := _request(texture, viewport, queued_bytes)
	if not error.is_empty(): return
	if fallback.is_empty():
		sample.capture.method = "rd_worker"
	else:
		# Only fall back on this draw. A later draw would falsify the receipt.
		sample.capture.fallback = fallback
		var image := texture.get_image()
		if image == null or image.is_empty():
			error = "empty viewport image"
			return
		sample.width = image.get_width()
		sample.height = image.get_height()
		if not _fits(sample.width, sample.height, queued_bytes): return
		sample.capture.ready_usec = Time.get_ticks_usec()
		_submit(image)
	sample.capture.submit_usec = Time.get_ticks_usec() - begin


func _fits(width: int, height: int, queued_bytes: int) -> bool:
	var limit := MAX_SINGLE_BYTES if queued_bytes == 0 else MAX_PARALLEL_BYTES
	if queued_bytes + width * height * 8 <= limit: return true
	error = "raw image queue exceeds %d MiB" % (limit >> 20)
	return false


func _request(texture: Texture2D, viewport: Viewport, queued_bytes: int) -> String:
	if not RenderingServer.is_on_render_thread(): return "separate_renderer"
	var rd := RenderingServer.get_rendering_device()
	if rd == null: return "no_device"
	if viewport.transparent_bg or viewport.use_xr: return "viewport"
	var rid := RenderingServer.texture_get_rd_texture(texture.get_rid())
	if not rid.is_valid() or not rd.texture_is_valid(rid): return "texture"
	var fmt := rd.texture_get_format(rid)
	if (fmt.texture_type != RenderingDevice.TEXTURE_TYPE_2D or fmt.array_layers != 1
			or fmt.mipmaps != 1 or fmt.samples != RenderingDevice.TEXTURE_SAMPLES_1
			or not (fmt.usage_bits & RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT)):
		return "layout"
	_hdr = viewport.use_hdr_2d
	if _hdr:
		if fmt.format != RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT: return "hdr_format_%d" % fmt.format
	elif fmt.format not in [RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB]:
		return "format_%d" % fmt.format
	# ViewportTexture reports logical coordinates under content scaling.
	if fmt.width <= 0 or fmt.height <= 0: return "size"
	# Allow for partial tiles and leave headroom for other downloads. Larger
	# viewports and custom staging layouts keep the engine's image path.
	const STAGING := "rendering/rendering_device/staging_buffer/"
	if (ProjectSettings.get_setting_with_override(STAGING + "texture_download_region_size_px") != 64
			or ProjectSettings.get_setting_with_override(STAGING + "block_size_kb") != 256
			or ProjectSettings.get_setting_with_override(STAGING + "max_size_mb") < 128):
		return "staging"
	if ceili(fmt.width / 64.0) * ceili(fmt.height / 64.0) > 1024: return "large_image"
	if not _fits(fmt.width, fmt.height, queued_bytes): return "capacity"
	var ticket := {received = false}
	if rd.texture_get_data_async(rid, 0, Callable(get_script(), "_received").bind(ticket)) != OK:
		return "request"
	sample.width = fmt.width
	sample.height = fmt.height
	_ticket = ticket
	return ""


static func _received(pixels: PackedByteArray, ticket: Dictionary) -> void:
	# A late callback after a failed phase owns no scene, path or task handle.
	ticket.received = true
	ticket.pixels = pixels
	ticket.ready_usec = Time.get_ticks_usec()


func _submit(image: Image, pixels := PackedByteArray()) -> void:
	var work := Callable(get_script(), "_encode").bind(image, pixels, sample.width, sample.height, _hdr, _path, _result)
	_task = WorkerThreadPool.add_task(work, false, "GOD TEST club JPEG")
	if _task < 0:
		error = "cannot start JPEG worker"


static func _encode(image: Image, pixels: PackedByteArray, width: int, height: int, hdr: bool, path: String, result: Dictionary) -> void:
	var begin := Time.get_ticks_usec()
	if image == null:
		image = Image.create_from_data(width, height, false, Image.FORMAT_RGBAH if hdr else Image.FORMAT_RGBA8, pixels)
	var bytes := image.save_jpg_to_buffer(QUALITY)
	var encoded := Time.get_ticks_usec()
	if bytes.is_empty():
		result.error = "JPEG encoding failed"
		return
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(bytes) != OK:
		result.error = "JPEG hash failed"
		return
	var digest := hash.finish()
	if digest.size() != 32 or FileAccess.file_exists(path):
		result.error = "invalid hash or occupied destination"
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		result.error = "cannot create JPEG"
		return
	var stored := file.store_buffer(bytes)
	file.flush()
	var status := file.get_error()
	file.close()
	if not stored or status != OK:
		DirAccess.remove_absolute(path)
		result.error = "JPEG write failed"
		return
	result.sha256 = digest.hex_encode()
	result.timing = {worker_start_usec = begin, encode_usec = encoded - begin,
		store_usec = Time.get_ticks_usec() - encoded, bytes = bytes.size()}


func finish(wait: bool) -> bool:
	if not _ticket.is_empty():
		if not _ticket.received:
			if not wait: return false
			error = "readback unfinished at shutdown"
			_ticket = {}
			return true
		var pixels: PackedByteArray = _ticket.pixels
		sample.capture.ready_usec = _ticket.ready_usec
		_ticket = {}
		if pixels.size() != sample.width * sample.height * (8 if _hdr else 4):
			error = "invalid readback size"
			return true
		_submit(null, pixels)
	if _task < 0:
		return true
	if not wait and not WorkerThreadPool.is_task_completed(_task):
		return false
	var status := WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if status != OK or not _result.has("sha256"):
		error = _result.get("error", "JPEG worker failed")
	else:
		sample.sha256 = _result.sha256
		sample.capture.merge(_result.timing)
	return true
