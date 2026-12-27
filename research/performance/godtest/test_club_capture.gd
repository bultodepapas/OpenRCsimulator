extends SceneTree
## Exercise both encoder inputs without a display, the file boundary and shutdown.

const Capture := preload("club_capture.gd")
const Views := preload("club_views.gd")
const CollisionWorld := preload("res://scenery/collision_world.gd")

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

	func shown_view() -> String: return "firework"
	func available_views() -> Array: return ["pilot", "chase", "fpv", "flyby"]

	func set_view(value: String) -> bool:
		view = value
		selected.append(value)
		return true

	func zoom(value: float) -> void: flyby.zoom = value
	func queue_history_reset(_reason: String) -> void: pass


# Stand in for the GPU in a headless run. Release individual tickets by hand
# so one job can outlive every subsequent photo window without a wall sleep.
class Observer extends "fireworks.gd":
	func _start_writer(sample: Dictionary) -> Capture:
		var job := Capture.new()
		job.sample = sample
		job._path = _config.output_dir.path_join(sample.file)
		if not job._fits(1920, 1080, _queued_bytes()): return job
		sample.width = 1920
		sample.height = 1080
		sample.capture = {}
		job._ticket = {received = false}
		return job


class Toy extends Node3D:
	var body: Node3D = self
	var _slot := 0
	var velocity := Vector3.FORWARD
	var size_factor := 1.0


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
	_run.call_deferred()


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--test-output="): directory = argument.trim_prefix("--test-output=")
	if directory.is_empty() or DirAccess.make_dir_absolute(directory) != OK:
		printerr("Provide a fresh --test-output directory")
		quit(2)
		return
	_camera_sequence(false)
	_camera_sequence(true)
	_firework_photos()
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


func _observer() -> Observer:
	var observer := Observer.new()
	observer._config = {output_dir = directory}
	root.add_child(observer)
	observer._flight = Flight.new()
	observer.add_child(observer._flight)
	observer._camera = Camera3D.new()
	observer.add_child(observer._camera)
	return observer


func _draw(observer: Observer) -> void:
	_check(RenderingServer.frame_post_draw.is_connected(observer._drawn), "missing firework draw")
	if not RenderingServer.frame_post_draw.is_connected(observer._drawn): return
	RenderingServer.frame_post_draw.disconnect(observer._drawn)
	observer._drawn()
	_check(observer._original.current, "pilot camera must be restored immediately after the draw")


func _firework_photos() -> void:
	var pilot := Camera3D.new()
	root.add_child(pilot)
	pilot.make_current()
	var toy := Toy.new()
	root.add_child(toy)
	var observer := _observer()
	var target := Vector3.FORWARD * 10.0
	var body := MeshInstance3D.new()
	body.mesh = BoxMesh.new()
	body.position = target
	observer.add_child(body)
	var view := observer._player_view(target, body)
	_check(view.view == "firework", "record the active temporary view")
	_check(view.origin_in_frustum and view.bounds_in_frustum and view.proxy_occluded == null,
		"unmeasured occlusion must remain unknown")
	body.position = Vector3.BACK
	body.custom_aabb = AABB(-Vector3.ONE * 2.0, Vector3.ONE * 4.0)
	view = observer._player_view(body.position, body)
	_check(not view.origin_in_frustum and view.bounds_in_frustum, "offscreen origin with overlapping bounds")
	body.position = target
	var proxies: Array[Dictionary] = []
	CollisionWorld._add_box_at_down(proxies, "post", "building", "post", "solid", 5, 0, 0, 1, 3, 1, 0)
	observer._obstacles = {proxies = proxies, bins = CollisionWorld._build_bins(proxies)}
	_check(not observer._player_view(target * 0.1, null).proxy_occluded, "clear proxy ray")
	for stage: String in ["launch", "impact"]:
		var now := 0.12 if stage == "launch" else 2.85
		toy._slot = 0
		observer._photo("bomb", stage, toy, now)
		view = observer._player_view(target, body)
		_check(view.eye_m == [0.0, 0.0, 0.0] and view.proxy_occluded and view.proxy_id == "post",
			"use the pilot camera while another rack owns this draw")
		toy._slot = 2
		observer._photo("rocket", stage, toy, now)
		_check(observer._scheduled.slot == 0, "only one camera override per draw")
		_draw(observer)
		toy._slot = 3
		observer._photo("rocket", stage, toy, now + 0.01)
		_check(observer._scheduled.is_empty(), "salvo cannot steal the reserved rack")
		toy._slot = 2
		observer._photo("rocket", stage, toy, now + 0.01)
		_draw(observer)
		observer._collect(false)
	_check(observer.reason.is_empty() and observer._writers.size() == 4, "all four 1080p draws pending")
	if observer._writers.size() == 4:
		_check(observer._queued_bytes() == 4 * 1920 * 1080 * 8, "account for all pending images")
		var image := Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
		image.fill(Color.CORNFLOWER_BLUE)
		var first := observer._writers[0]
		var last := observer._writers[3]
		for i in [3, 2, 1]:
			Capture._received(image.get_data(), observer._writers[i]._ticket)
		observer._collect(false)
		_check(last._ticket.is_empty() and not first._ticket.is_empty(), "later encoders run during first delay")
		Capture._received(image.get_data(), first._ticket)
		observer._collect(true)
		var files: Array[String] = []
		for sample: Dictionary in observer.receipt.photos:
			files.append(sample.file)
			var path := directory.path_join(sample.file)
			_check(sample.get("sha256") == FileAccess.get_sha256(path), "hash after delayed firework encode")
			DirAccess.remove_absolute(path)
		_check(files == ["firework-bomb-launch.jpg", "firework-rocket-launch.jpg",
			"firework-bomb-impact.jpg", "firework-rocket-impact.jpg"], "retain draw order after late join")
	_check(observer._writers.is_empty() and observer.reason.is_empty(), "clean firework drain")
	observer.stop()

	observer = _observer()
	observer._photo("rocket", "launch", toy, 0.12)
	_draw(observer)
	var job := observer._writers[0]
	job.sample.width = 3840
	job.sample.height = 2160
	observer._photo("rocket", "impact", toy, 2.85)
	_check(pilot.current and observer._scheduled.is_empty(), "full queue cannot take the camera")
	_check(observer._expired({kind = "rocket", slot = 2}, "impact", 5.3)
		and observer.receipt.photo_error.blocked_by == "raw image queue", "explain a missed window")
	var ticket := job._ticket
	observer.stop()
	Capture._received(PackedByteArray(), ticket)
	_check(observer._writers.is_empty() and not job.error.is_empty(), "retire unresolved firework readback")

	observer = _observer()
	observer._photo("rocket", "launch", toy, 0.12)
	observer.stop()
	_check(pilot.current and not RenderingServer.frame_post_draw.is_connected(observer._drawn)
		and not observer.reason.is_empty(), "cancellation before draw must disarm the camera")
	toy.free()
	pilot.free()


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
