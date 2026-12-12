# Scratch Home comparison for a native RD backend. Output path must be new.
extends SceneTree

const Timing := preload("res://render/render_timing_lease.gd")
const ColorPolicy := preload("res://render/viewport_color.gd")
const Prefs := preload("res://app_state/preferences.gd")
var app: Node
var child := SubViewport.new()
var layer := CanvasLayer.new()
var texture_rect := TextureRect.new()
var output := ""
var window_ms := 30000
var observations := {}
var timing := StampReader.new()
var token_root := 0
var token_child := 0

# RendererViewport::_draw_viewport emits these markers only on an actual draw.
class StampReader extends RefCounted:
	var lock := Mutex.new()
	var stats := {}
	var last_frame := -1
	var vp_names := {}
	func on_render_thread(phase: String) -> void:
		var rd := RenderingServer.get_rendering_device()
		if rd == null:
			return
		var fid := rd.get_captured_timestamps_frame()
		if fid == last_frame:
			return
		last_frame = fid
		var marks := {}
		for i in rd.get_captured_timestamps_count():
			var tag := rd.get_captured_timestamp_name(i)
			if vp_names.has(tag):
				marks[vp_names[tag]]=rd.get_captured_timestamp_gpu_time(i)
		lock.lock()
		var d: Dictionary=stats.get(phase,{captured=0,root_draws=0,child_draws=0,root_gpu_us=0.0,child_gpu_us=0.0})
		d.captured+=1
		for who in ["root","child"]:
			if marks.has(who+"begin") and marks.has(who+"end"):
				d[who+"_draws"]+=1
				d[who+"_gpu_us"]+=(marks[who+"end"]-marks[who+"begin"])/1000.0
		stats[phase]=d
		lock.unlock()
	func copy(phase: String) -> Dictionary:
		lock.lock()
		var result: Dictionary=stats.get(phase,{}).duplicate()
		lock.unlock()
		return result

func _initialize() -> void:
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame
		await RenderingServer.frame_post_draw

func setup_child() -> void:
	child.size=root.size
	child.world_3d=root.find_world_3d()
	child.audio_listener_enable_3d=false
	# Preserve the existing camera and root listener. Both renderer viewports see one world.
	# Root stops submitting its 3D pass only while displaying this same camera's target.
	for p in ["use_hdr_2d","use_debanding","msaa_3d","screen_space_aa","use_taa","scaling_3d_mode","scaling_3d_scale","fsr_sharpness","mesh_lod_threshold","positional_shadow_atlas_size","positional_shadow_atlas_16_bits","positional_shadow_atlas_quad_0","positional_shadow_atlas_quad_1","positional_shadow_atlas_quad_2","positional_shadow_atlas_quad_3"]:
		child.set(p,root.get(p))
	child.render_target_update_mode=SubViewport.UPDATE_DISABLED
	layer.layer=-1
	layer.visible=false
	root.add_child(layer)
	layer.add_child(texture_rect)
	texture_rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_rect.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_rect.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	root.add_child(child)
	texture_rect.texture=child.get_texture()
	var cam: Camera3D=app.home_scene.camera
	RenderingServer.viewport_attach_camera(child.get_viewport_rid(),cam.get_camera_rid())
	for who in ["root","child"]:
		var vp: Viewport=root if who=="root" else child
		for edge in ["begin","end"]:
			timing.vp_names["vp_"+edge+"_"+str(vp.get_viewport_rid().get_id())]=who+edge
	token_root=Timing.acquire(root,"retained-menu-probe")
	token_child=Timing.acquire(child,"retained-menu-probe")

func mode(name: String) -> void:
	if name=="native":
		layer.visible=false
		root.disable_3d=false
		child.render_target_update_mode=SubViewport.UPDATE_DISABLED
	else:
		# Draw before display, without reading the texture into main memory.
		child.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		await frames(8)
		layer.visible=true
		root.disable_3d=true
		if name=="retained":
			child.render_target_update_mode=SubViewport.UPDATE_DISABLED

func measure(tag: String) -> Dictionary:
	await frames(12)
	var begin:=Time.get_ticks_usec()
	var frame_count:=0
	var start_epoch:=Time.get_unix_time_from_system()
	var intervals:=PackedFloat64Array()
	var draws:=PackedInt32Array()
	var last:=begin
	while Time.get_ticks_usec()-begin < window_ms*1000:
		await process_frame
		await RenderingServer.frame_post_draw
		RenderingServer.call_on_render_thread(timing.on_render_thread.bind(tag))
		var now:=Time.get_ticks_usec()
		frame_count+=1
		intervals.append((now-last)/1000.0)
		draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		last=now
	var elapsed:=(Time.get_ticks_usec()-begin)/1000000.0
	var end_epoch:=Time.get_unix_time_from_system()
	await frames(3)
	var d:=timing.copy(tag)
	d["wall_s"]=elapsed
	d["frames"]=frame_count
	d["start_epoch"]=start_epoch
	d["end_epoch"]=end_epoch
	intervals.sort()
	draws.sort()
	d["p50_ms"]=intervals[intervals.size()/2]
	d["p95_ms"]=intervals[ceili(intervals.size()*0.95)-1]
	d["median_global_draws"]=draws[draws.size()/2]
	d["viewport_size"]=str(root.size)
	d["window_focus"]=root.has_focus()
	d["rid_root"]=root.get_viewport_rid().get_id()
	d["rid_child"]=child.get_viewport_rid().get_id()
	return d

# Readback only between timed windows. Sample unobstructed background, plane and runway.
func crop(vp: Viewport, name: String) -> Image:
	var img:=vp.get_texture().get_image()
	var rect:=Rect2i(img.get_width()*43/100,img.get_height()*16/100,img.get_width()*49/100,img.get_height()*61/100)
	var sample:=img.get_region(rect)
	if sample.get_format() in [Image.FORMAT_RGBH,Image.FORMAT_RGBAH,Image.FORMAT_RGBF,Image.FORMAT_RGBAF]:
		sample=ColorPolicy.display_image(sample,true)
	sample.convert(Image.FORMAT_RGB8)
	sample.save_png(output+"."+name+".png")
	return sample

func compare(a: Image,b: Image) -> Dictionary:
	var peak:=0
	var sq:=0.0
	var over:=0
	var count:=0
	if a.get_size()!=b.get_size():
		return {size_changed=true}
	for y in range(0,a.get_height(),2):
		for x in range(0,a.get_width(),2):
			var ac:=a.get_pixel(x,y)
			var bc:=b.get_pixel(x,y)
			var r:=absi(ac.r8-bc.r8)
			var g:=absi(ac.g8-bc.g8)
			var bl:=absi(ac.b8-bc.b8)
			var diff:=maxi(maxi(r,g),bl)
			peak=maxi(peak,diff)
			sq+=r*r+g*g+bl*bl
			over+=int(diff>2)
			count+=1
	return {samples=count,rmse_8bit=sqrt(sq/(3*count)),max_abs_8bit=peak,pixels_over_2=over}

func keyboard_feedback() -> Dictionary:
	var prior:=root.gui_get_focus_owner()
	if prior==null:
		return {changed=false,reason="no focus owner"}
	var key:=InputEventKey.new()
	key.keycode=KEY_TAB
	key.physical_keycode=KEY_TAB
	key.pressed=true
	var t:=Time.get_ticks_usec()
	root.push_input(key)
	key=key.duplicate()
	key.pressed=false
	root.push_input(key)
	await frames(1)
	var now:=Time.get_ticks_usec()
	var next:=root.gui_get_focus_owner()
	var result:={changed=next!=null and next!=prior,from=str(prior.get_path()),to=str(next.get_path()) if next!=null else "",dispatch_to_postdraw_us=now-t}
	prior.grab_focus()
	await frames(2)
	return result

func rung(phase: String,label: String) -> Image:
	await mode(phase)
	var data:=await measure(label)
	observations.windows[label]=data
	print("MENU_RETAIN_WINDOW "+label+" "+JSON.stringify(data))
	var picture:=crop(root,label)
	data["tab"]=await keyboard_feedback()
	return picture

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
		if arg.begins_with("--window-ms="): window_ms=int(arg.trim_prefix("--window-ms="))
	if output.is_empty() or FileAccess.file_exists(output) or FileAccess.file_exists(output+".cfg") or window_ms<1000 or DisplayServer.get_name()=="headless":
		push_error("Provide a new output path, drawable desktop and positive window")
		quit(1)
		return
	var prefs: Dictionary=Prefs.DEFAULTS.duplicate(true)
	prefs.first_flight_hint_seen=true
	prefs.language="en"
	prefs.aircraft="jensen-das-ugly-stik-60"
	Prefs.save_to(output+".cfg",prefs)
	app=load("res://app_root.tscn").instantiate()
	app.set("user_args",PackedStringArray())
	app.set("preferences_path",output+".cfg")
	app.set("home_flight_prefetch_mode","scene_trim")
	app.set("home_flight_prefetch_delay_msec",350)
	root.add_child(app)
	app.controllers.select_devices(-1,-1)
	await frames(15)
	var budget: Node=app.home_scene.get_node("HomeRenderBudget")
	budget.set_process(false)
	var ready_time:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<ready_time:
		await process_frame
	setup_child()
	observations={windows={},renderer=RenderingServer.get_current_rendering_method(),driver=RenderingServer.get_current_rendering_driver_name(),adapter=RenderingServer.get_video_adapter_name(),engine=Engine.get_version_info().string,display=str(root.size),hdr_root=root.use_hdr_2d,hdr_child=child.use_hdr_2d,scale=root.scaling_3d_scale,msaa=root.msaa_3d,listener=root.audio_listener_enable_3d,child_listener=child.audio_listener_enable_3d}
	var a:=await rung("native","root_A1")
	var b:=await rung("retained","retained_B1")
	var c:=await rung("retained","retained_B2")
	var d:=await rung("native","root_A2")
	var e:=await rung("live","child_live")
	observations.pixels={root_repeat=compare(a,d),root_to_retained=compare(a,b),retained_repeat=compare(b,c),root_to_live_child=compare(d,e)}
	await mode("retained")
	await frames(3)
	var freeze:=crop(child,"selection_before")
	var cam: Camera3D=app.home_scene.camera
	var selected: bool=app.set_aircraft("f4u-corsair-250")
	var deadline:=Time.get_ticks_msec()+45000
	while Time.get_ticks_msec()<deadline and (app.home_scene.preview_pending or app.home_scene.presentation_pending):
		await process_frame
	await frames(3)
	var stale:=crop(child,"selection_while_frozen")
	child.render_target_update_mode=SubViewport.UPDATE_ONCE
	await frames(6)
	var fresh:=crop(child,"selection_refreshed")
	observations.selection={accepted=selected,displayed=app.home_scene.airplane.get("aircraft_id",""),request=app.home_scene.requested_aircraft,settled=not (app.home_scene.preview_pending or app.home_scene.presentation_pending),same_listener_camera=root.get_camera_3d()==cam,stale_until_rearmed=compare(freeze,stale),refresh=compare(stale,fresh)}
	await mode("native")
	budget.set_process(true)
	Timing.release(token_child)
	Timing.release(token_root)
	layer.queue_free()
	child.queue_free()
	await app.shutdown_home_flight_preparation()
	app.queue_free()
	await frames(6)
	DirAccess.remove_absolute(output+".cfg")
	var file:=FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(observations,"\t"))
	file=null
	print("Home retained experiment complete")
	quit(0)
