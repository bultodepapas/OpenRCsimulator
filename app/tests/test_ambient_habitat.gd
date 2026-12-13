## SC-FIREFLY / SC-RAINBOW scene packet and depth-resource consumer regression.
extends SceneTree

const Habitat := preload("res://scenery/ambient/habitat.gd")
const Layer := preload("res://scenery/ambient/layers.gd").PRIMARY
const Exposure := preload("res://render/world/exposure.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
var _failed := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		_failed += 1


func _test() -> void:
	Exposure.set_value(1.0)
	LightingPolicy.register()
	var owner := Node3D.new()
	root.add_child(owner)
	var camera := Camera3D.new()
	owner.add_child(camera)
	camera.make_current()
	var habitat := Habitat.new()
	owner.add_child(habitat)
	habitat.setup(Layer)
	var anchors := habitat.survey(owner)
	_check(anchors.size()==5 and not anchors[0].is_finite() and not anchors[4].is_finite(),
		"stripped scene has no supported emitters")
	var row := PackedFloat64Array()
	row.resize(Habitat.PACKET_SIZE)
	habitat.present(row,camera)
	_check(habitat.get_child_count()==0,"empty first packet allocates no geometry")
	row[0]=1
	row[51]=0
	row[52]=0
	row[53]=-6
	row[54]=0.9
	row[1]=1
	row[4]=sin(deg_to_rad(41.7))
	row[5]=cos(deg_to_rad(41.7))
	row[6]=1
	row[7]=1
	row[8]=1
	row[11]=-15.0
	row[12]=4.0
	row[13]=3.0
	row[14]=2.0
	row[15]=1
	row[16]=1
	row[2]=1
	row[17]=-0.6
	row[18]=-1
	row[19]=-5
	row[20]=1
	for j in 8:
		var age := j/7.0
		row[21+j*3]=1.2*age
		row[22+j*3]=0.45+1.8*sin(age*PI)
		row[23+j*3]=-3.0*age
	habitat.present(row,camera)
	var insects := habitat.get_node_or_null("Fireflies") as MultiMeshInstance3D
	var rain := habitat.get_node_or_null("RainSpectrum") as MeshInstance3D
	var spray := habitat.get_node_or_null("IrrigationSpray") as MeshInstance3D
	_check(insects!=null and insects.visible and insects.multimesh.visible_instance_count==1,
		"positive insect compacts into one visible batch")
	_check(rain!=null and rain.visible and spray!=null and spray.visible,
		"both finite water proxies accept bounded positive records")
	for item: GeometryInstance3D in [insects,rain,spray]:
		_check(item!=null and item.layers==Layer and item.gi_mode==GeometryInstance3D.GI_MODE_DISABLED \
			and item.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"primary-only layer, GI and shadow exclusion")
	if rain!=null:
		var lut: Texture2D = (rain.material_override as ShaderMaterial).get_shader_parameter(&"bow_lut")
		_check(lut!=null and lut.get_width()==2048 and lut.get_height()==1,"spectral data texture width")
	# Let the real GPU compile both paths when this script runs on a rendered lane.
	await process_frame
	await process_frame
	var output := OS.get_environment("OPENRC_HABITAT_CAPTURES")
	if not output.is_empty():
		await _capture_controls(owner,habitat,camera,row.duplicate(),output)
	row[51]=NAN
	habitat.present(row,camera)
	_check(not insects.visible and not rain.visible and not spray.visible,"malformed packet hides all")
	row[51]=0
	row[0]=0
	row[1]=0
	row[2]=0
	habitat.present(row,camera)
	_check(insects.multimesh.visible_instance_count==0,"shorter packet clears previous fireflies")
	owner.free()
	print("ambient habitat regression: %d failed" % _failed)
	quit(1 if _failed else 0)


func _capture_controls(owner: Node3D, habitat: Habitat, camera: Camera3D, row: PackedFloat64Array,
		directory: String) -> void:
	if DisplayServer.get_name()=="headless" or DirAccess.make_dir_recursive_absolute(directory)!=OK:
		_check(false,"rendered output and writable capture directory required")
		return
	root.size = Vector2i(1920,1080)
	var lighting := WorldEnvironment.new()
	lighting.environment = Environment.new()
	lighting.environment.background_mode = Environment.BG_COLOR
	lighting.environment.background_color = Color("#21242a")
	lighting.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	owner.add_child(lighting)
	camera.fov=41.0
	camera.far=5000.0
	# Full metric drop volume and known direct Sun, detached from in-flight weather.
	row[0]=0
	row[1]=1
	row[2]=0
	row[11]=-2500
	row[12]=540
	row[13]=380
	row[14]=350
	habitat.present(row,camera)
	var lit := await _image(directory,"daylight-rain")
	row[1]=0
	habitat.present(row,camera)
	var baseline := await _image(directory,"dry")
	var whole := Rect2i(Vector2i.ZERO,baseline.get_size())
	_check(_max_delta(lit,baseline,whole,8)>0.025,"known daylight rain produces resolved spectral light")
	row[1]=1
	row[15]=0
	habitat.present(row,camera)
	var shade := await _image(directory,"shaded-rain")
	_check(_max_delta(shade,baseline,whole,8)<0.008,"shaded drops leave baseline radiance")
	# A foreground opaque surface covers the center of the known-positive ray bundle.
	var wing := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size=Vector3(2.0,0.25,0.12)
	wing.mesh=box
	wing.position=Vector3(0,0,-3)
	var wing_material := StandardMaterial3D.new()
	wing_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	wing_material.albedo_color=Color("#625954")
	wing.material_override=wing_material
	owner.add_child(wing)
	row[15]=1
	habitat.present(row,camera)
	var crossed := await _image(directory,"daylight-rain-foreground")
	row[1]=0
	habitat.present(row,camera)
	var covered := await _image(directory,"dry-foreground")
	var middle := baseline.get_size()/2
	var mask := Rect2i(middle-Vector2i(35,6),Vector2i(70,12))
	_check(_max_delta(lit,baseline,mask,2)>0.025,"foreground mask overlaps positive rain")
	_check(_max_delta(crossed,covered,mask,2)<0.008,"foreground suppresses all optical light")
	wing.hide()
	row[2]=1
	row[20]=1
	habitat.present(row,camera)
	var spray_lit := await _image(directory,"daylight-spray")
	row[20]=0
	habitat.present(row,camera)
	var spray_dark := await _image(directory,"shaded-spray")
	_check(_max_delta(spray_dark,baseline,whole,4)>0.01,"shaded spray retains neutral water")
	_check(_max_delta(spray_lit,spray_dark,whole,4)>0.01,"illuminated spray adds a local spectrum")
	# Every interior knot in the known wet path must have neutral water. Coarse
	# stratification across the empty bounding proxy used to lose the crest.
	var smallest_knot := 1.0
	for j in range(1,7):
		var idx := 21+3*j
		var at := Vector3(row[17]+row[idx],row[18]+row[idx+1],row[19]+row[idx+2])
		var pixel := Vector2i(camera.unproject_position(at))
		var difference := _max_delta(spray_dark,baseline,Rect2i(pixel,Vector2i.ONE),1)
		smallest_knot=minf(smallest_knot,difference)
	_check(smallest_knot>0.012,"continuous spray from nozzle to landing point")
	row[0]=2
	row[2]=0
	row[51]=0.13
	row[52]=-0.09
	row[53]=-3.6
	row[54]=0.84
	row[55]=-0.25
	row[56]=-0.30
	row[57]=-4.5
	row[58]=-0.47
	habitat.present(row,camera)
	var lanterns := await _image(directory,"dusk-lanterns")
	LightingPolicy.apply({"aircraft_lighting_reduced_flashes":true})
	var quiet := await _image(directory,"reduced-flashes")
	LightingPolicy.apply({"aircraft_lighting_reduced_flashes":false})
	var lantern_peak := 0.0
	for j in 2:
		var idx := 51+4*j
		var pixel := Vector2i(camera.unproject_position(Vector3(row[idx],row[idx+1],row[idx+2])))
		var region := Rect2i(pixel-Vector2i(5,5),Vector2i(11,11))
		var difference := _max_delta(lanterns,quiet,region,1)
		lantern_peak=maxf(lantern_peak,difference)
		_check(difference>0.012,"resolved lantern at projected emitter "+str(j))
		_check(_max_delta(quiet,baseline,region,1)<0.008,"reduced flashes removes emitter "+str(j))
	var record := FileAccess.open(directory.path_join("capture.json"),FileAccess.WRITE)
	if record!=null:
		record.store_string(JSON.stringify({renderer=RenderingServer.get_current_rendering_method(),
			adapter=RenderingServer.get_video_adapter_name(),width=baseline.get_width(),height=baseline.get_height(),
			engine=Engine.get_version_info().string,fixture="finite optical volume, fixed Sun and primary camera",
			daylight_peak=_max_delta(lit,baseline,whole,8),shade_peak=_max_delta(shade,baseline,whole,8),
			foreground_peak=_max_delta(crossed,covered,mask,2),spray_color_peak=_max_delta(spray_lit,spray_dark,whole,4),
			min_wet_knot=smallest_knot,lantern_peak=lantern_peak,failures=_failed}, "  ")+"\n")


func _image(directory: String, stem: String) -> Image:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image!=null and image.save_png(directory.path_join(stem+".png"))==OK,"write "+stem)
	return image


static func _max_delta(a: Image, b: Image, area: Rect2i, stride: int) -> float:
	var largest := 0.0
	for y in range(area.position.y,area.end.y,stride):
		for x in range(area.position.x,area.end.x,stride):
			var p := a.get_pixel(x,y)
			var q := b.get_pixel(x,y)
			largest=maxf(largest,maxf(absf(p.r-q.r),maxf(absf(p.g-q.g),absf(p.b-q.b))))
	return largest
