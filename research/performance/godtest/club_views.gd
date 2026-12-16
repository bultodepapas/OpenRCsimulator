extends RefCounted
## Presentation only. A view never supplies feedback to the club pilot.
## Record a few real draws for inspection. Projection alone cannot prove visibility.

var flight: Node
var output: String
var previous: Dictionary
var shot := ""
var shot_tick := 0
var samples: Array[Dictionary] = []
var reason := ""
var crossing := 0
var detail_ticks := 0
var longest_detail := 0
var last_tick := -1
var captured := {}

func start(activity: Node, directory: String) -> void:
	flight = activity
	output = directory
	var rig = flight._rig
	previous = {view = rig.view, look = rig.look, auto_zoom = rig.auto_zoom, zoom = rig.flyby.zoom, height = rig.look_height}
	if "fpv" not in rig.available_views():
		reason = "club views require the installed FPV mount"
		return
	RenderingServer.frame_post_draw.connect(_drawn)


func update(leg: String, tick: int, east_m: float) -> void:
	if not reason.is_empty(): return
	var next := "departure"
	match leg:
		"turn": next = "bank"
		"return": next = "fpv" if east_m > 62.0 else "club"
		"entry", "overhead": next = "crossing"
		"exit", "complete":
			next = "recovery" if shot == "recovery" or (shot == "detail" and tick - shot_tick >= 5 * 240) else "detail"
	if shot == next: return
	shot = next
	shot_tick = tick
	var rig = flight._rig
	rig.look = Vector2(NAN, NAN)
	rig.look_height = previous.height
	var view := "pilot"
	match shot:
		"bank": view = "chase"
		"fpv": view = "fpv"
		"club", "crossing":
			# Elevated landscape inspection clears the light pole and keeps
			# the roof and the aircraft in the same fixed south-facing view.
			rig.look_height = 52.0
			rig.look = Vector2(180.0, -52.0)
		"detail": view = "flyby"
	if not rig.set_view(view):
		reason = "club view refused: " + view
		return
	rig.auto_zoom = true
	if shot == "detail": rig.zoom(7.0)
	rig.queue_history_reset("club_shot")


func _drawn() -> void:
	if shot.is_empty() or not reason.is_empty() or not is_instance_valid(flight): return
	var tick: int = flight.session.sim.tick
	if tick <= shot_tick or tick <= last_tick: return
	var viewport := flight.get_viewport()
	var camera := viewport.get_camera_3d()
	if camera == null or flight._last_render_pose.is_empty(): return
	var target: Vector3 = flight._last_render_pose.pos
	var size := viewport.get_visible_rect().size
	if size.x <= 0 or size.y <= 0: return
	var uv := Vector2.ZERO if shot == "fpv" else camera.unproject_position(target) / size
	var inside := shot != "fpv" and not camera.is_position_behind(target) and Rect2(0, 0, 1, 1).has_point(uv)
	var age := tick - shot_tick
	var label := ""
	if shot == "crossing":
		if not inside: return
		if crossing == 0 and 0.15 < uv.x and uv.x < 0.33:
			label = "left"
			crossing = 1
		elif crossing == 1 and absf(uv.x - 0.5) < 0.02:
			label = "center"
			crossing = 2
		elif crossing == 2 and uv.x > 0.78:
			label = "right"
			crossing = 3
	elif shot == "detail":
		if not inside or tick - last_tick > 60:
			detail_ticks = 0
		else:
			detail_ticks += tick - maxi(last_tick, shot_tick)
		longest_detail = maxi(longest_detail, detail_ticks)
		if age >= 2 * 240: label = "detail"
		if age >= 3 * 240: label = "profile"
	elif age >= (6 * 240 if shot == "departure" else 120):
		label = shot
	last_tick = tick
	if label.is_empty() or captured.has(label): return
	var image := viewport.get_texture().get_image()
	var file := "club-" + label + ".jpg"
	var path := output.path_join(file)
	if image == null or image.is_empty() or FileAccess.file_exists(path) or image.save_jpg(path, 0.9) != OK:
		reason = "club capture failed: " + file
		return
	captured[label] = true
	var pose := camera.global_transform
	samples.append({shot = label, tick = tick, view = flight._rig.view, fov_deg = camera.fov,
		frame = Engine.get_frames_drawn(), camera_pose = [pose.origin.x, pose.origin.y, pose.origin.z,
			pose.basis.x.x, pose.basis.x.y, pose.basis.x.z, pose.basis.y.x, pose.basis.y.y, pose.basis.y.z],
		x = null if shot == "fpv" else uv.x, y = null if shot == "fpv" else uv.y,
		in_frame = inside, width = image.get_width(), height = image.get_height(),
		fixed_look = not is_nan(flight._rig.look.x), file = file, sha256 = FileAccess.get_sha256(path)})


func stop() -> void:
	if RenderingServer.frame_post_draw.is_connected(_drawn):
		RenderingServer.frame_post_draw.disconnect(_drawn)
	if is_instance_valid(flight) and flight._rig != null:
		var rig = flight._rig
		rig.look = previous.look
		rig.look_height = previous.height
		rig.auto_zoom = previous.auto_zoom
		rig.flyby.zoom = previous.zoom
		rig.set_view(previous.view)
	flight = null
