extends SceneTree
## Exercise both encoder inputs without a display, the file boundary and shutdown.

const Capture := preload("club_capture.gd")
const Views := preload("club_views.gd")

var failed := false
var directory := ""


class Flight extends Node:
	var _rig = self
	var view := "pilot"
	var look := Vector2.ZERO
	var look_height := 0.0
	var auto_zoom := false
	var flyby := {zoom = 1.0}
	var selected: Array[String] = []

	func available_views() -> Array: return ["pilot", "chase", "fpv", "flyby"]

	func set_view(value: String) -> bool:
		view = value
		selected.append(value)
		return true

	func zoom(value: float) -> void: flyby.zoom = value
	func queue_history_reset(_reason: String) -> void: pass


func _camera_sequence(save_images: bool) -> void:
	var activity := Flight.new()
	var views := Views.new()
	views.start(activity, directory, save_images)
	_check(RenderingServer.frame_post_draw.is_connected(views._drawn) == save_images, "draw hook follows switch")
	views.update("outbound", 0, 0)
	views.update("turn", 2500, 110)
	views.update("return", 5200, 150)
	views.update("return", 6900, 60)
	views.update("entry", 7400, 32)
	views.update("exit", 8240, -24)
	views.update("exit", 9440, -90)
	_check(activity.selected == ["pilot", "chase", "fpv", "pilot", "pilot", "flyby", "pilot"], "camera sequence")
	views.stop()
	_check(not RenderingServer.frame_post_draw.is_connected(views._drawn), "draw hook removed")
	_check(activity.flyby.zoom == 1.0 and not activity.auto_zoom, "camera restored")
	activity.free()


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		failed = true


func _job(name: String) -> Capture:
	var job := Capture.new()
	job._path = directory.path_join(name)
	job.sample = {file = name, width = 32, height = 16, capture = {}}
	return job


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--test-output="): directory = argument.trim_prefix("--test-output=")
	if directory.is_empty() or DirAccess.make_dir_absolute(directory) != OK:
		printerr("Provide a fresh --test-output directory")
		quit(2)
		return
	_camera_sequence(false)
	_camera_sequence(true)
	for hdr in [false, true]:
		_compare(hdr)
	_check(Capture.new()._fits(7680, 4320, 0), "one 8K payload")
	_check(not Capture.new()._fits(8192, 8192, 0), "oversized first payload")
	_check(not Capture.new()._fits(3840, 2160, 4096 * 1024), "oversized queue")
	var broken := _job("broken.jpg")
	broken._ticket = {received = false}
	_check(not broken.finish(false), "must wait for callback")
	Capture._received(PackedByteArray([1]), broken._ticket)
	_check(broken.finish(true) and not broken.error.is_empty(), "truncated readback")
	var late := _job("late.jpg")
	var ticket := {received = false}
	late._ticket = ticket
	var views := Views.new()
	views.pending.append(late)
	_check(views.draining(), "pending readback must keep the render loop alive")
	views.stop()
	Capture._received(PackedByteArray(), ticket)
	_check(not views.reason.is_empty() and views.samples.is_empty(), "unresolved capture must fail")
	_check(DirAccess.remove_absolute(directory) == OK, "unexpected files")
	if not failed: print("GOD-17 club capture OK")
	quit(1 if failed else 0)


func _compare(hdr: bool) -> void:
	var image := Image.create(32, 16, false, Image.FORMAT_RGBAH if hdr else Image.FORMAT_RGBA8)
	image.fill(Color(0.1, 0.5, 0.8, 0.3))
	image.fill_rect(Rect2i(0, 0, 16, 8), Color(0.9, 0.2, 0.1))
	var gpu := _job("readback.jpg")
	gpu._hdr = hdr
	gpu._ticket = {received = false}
	Capture._received(image.get_data(), gpu._ticket)
	image.convert(Image.FORMAT_RGBH if hdr else Image.FORMAT_RGB8)
	var reference := image.save_jpg_to_buffer(0.9)
	var direct := _job("image.jpg")
	direct._submit(image)
	var views := Views.new()
	views.pending.append(gpu)
	views.pending.append(direct)
	views.stop()
	_check(views.reason.is_empty() and views.samples == [gpu.sample, direct.sample], "ordered drain")
	for job in [gpu, direct]:
		_check(FileAccess.get_file_as_bytes(job._path) == reference, "same JPEG as synchronous encoder")
		_check(job.sample.get("sha256") == FileAccess.get_sha256(job._path), "hash of saved bytes")
		_check(job.sample.capture.get("bytes") == reference.size(), "wrong JPEG size")
		var occupied := _job(job.sample.file)
		occupied.start(null, directory, {file = job.sample.file})
		_check(not occupied.error.is_empty(), "occupied destination")
		DirAccess.remove_absolute(job._path)
