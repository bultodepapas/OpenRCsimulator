extends SceneTree

const Workshop := preload("res://ui/workshop.gd")
const SAMPLE_FRAMES := 12

func _initialize() -> void:
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func snap(v: SubViewport) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(v.get_texture().get_image().get_data())
	return h.finish().hex_encode()

func pixel(v: SubViewport) -> Color:
	var image := v.get_texture().get_image()
	return image.get_pixel(image.get_width()/2, image.get_height()/2)

func observe(v: SubViewport, marker: ColorRect) -> Dictionary:
	var changed := 0
	var color := pixel(v)
	var first := Engine.get_frames_drawn()
	for i in SAMPLE_FRAMES:
		await process_frame
		marker.color = Color.MAGENTA if (i%2)==0 else Color.GREEN
		await RenderingServer.frame_post_draw
		var next := pixel(v)
		if next != color:
			changed += 1
		color = next
	return {samples=SAMPLE_FRAMES,pixel_changes=changed,root_draws=Engine.get_frames_drawn()-first,mode=v.render_target_update_mode}

func run() -> void:
	root.size = Vector2i(1920,1080)
	var shop := Workshop.new()
	var library := "user://probe_preview_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	shop.initial_aircraft_id = "jensen-das-ugly-stik-60"
	shop.variants_root = library.path_join("variants")
	shop.creator_store_root = library.path_join("creator")
	root.add_child(shop)
	await frames(20)
	var preview := shop._preview
	var v := preview._viewport
	var orig_size := v.size
	var cam := preview._camera.transform
	var result := {engine = Engine.get_version_info().string, renderer = RenderingServer.get_current_rendering_method(), adapter = RenderingServer.get_video_adapter_name(), screen = DisplayServer.get_name(), root = str(root.get_visible_rect().size), target = str(v.size), hdr2d = v.use_hdr_2d, own_world = v.own_world_3d}
	shop.open_creator()
	await frames(8)
	result.hidden = shop.creator_active() and not preview.is_visible_in_tree() and v.render_target_update_mode==SubViewport.UPDATE_DISABLED
	shop.close_creator()
	await frames(20)
	result.same_camera = cam == preview._camera.transform
	result.same_size = orig_size == v.size
	result.revealed = preview.is_visible_in_tree()
	result.day = snap(v)
	var marker := ColorRect.new()
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.set_position(Vector2(v.size)*0.5 - Vector2(10,10))
	marker.size = Vector2(20,20)
	marker.color = Color.GREEN
	v.add_child(marker)
	result.still = await observe(v,marker)
	preview.toggle_playback()
	await frames(4)
	result.play = await observe(v,marker)
	preview.toggle_playback()
	marker.queue_free()
	await frames(2)
	preview.orbit_by(12.0,0.0)
	await frames(6)
	result.orbited=snap(v)
	preview.set_preview_night(true)
	await frames(6)
	result.night=snap(v)
	var ok: bool = result.revealed and result.hidden and result.same_size and result.same_camera and result.play.pixel_changes >= SAMPLE_FRAMES-1 and result.play.mode==SubViewport.UPDATE_ALWAYS and result.day!=result.orbited and result.orbited!=result.night
	print("WINDOWS_WORKSHOP_PROBE "+JSON.stringify(result))
	shop.queue_free()
	await frames(3)
	remove_dir(ProjectSettings.globalize_path(library))
	print("Windows Workshop observations complete" if ok else "Windows Workshop observations invalid")
	quit(0 if ok else 1)

func remove_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path): return
	for dir in DirAccess.get_directories_at(path): remove_dir(path.path_join(dir))
	for file in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
