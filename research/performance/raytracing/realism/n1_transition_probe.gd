## N1. Check the seven native disc transition weights and both endpoints.
extends "n1_range_probe.gd"

const Controller = preload("res://render/ray_tracing/controller.gd")


func _run() -> void:
	await process_frame
	_report.step = "VQ-RTL-N1 disc transition"
	if not RenderingServer.has_method(&"openrc_rt_get_status") or not RenderingServer.call(&"openrc_rt_get_status").get("light_disc_transition",false):
		_report.errors.append("Missing N1 disc transition")
		_finish()
		return
	_build_lamp_scene()
	await _arm("clear",[],[],[],[],0)
	await _arm("near",_ids,[0,0],[0.4,0.4],[4,4],2)
	await _arm("far",_ids,[0,0],[0.4,0.4],[1,4],2)
	await _arm("illegal",_ids,[0,0],[0.4,0.4],[9,Policy.DISC_TRANSITION_TOKEN+8],0)
	await _arm("empty",_ids,[0,0],[0.0,0.0],[Policy.DISC_TRANSITION_TOKEN+1,Policy.DISC_TRANSITION_TOKEN+2],0)
	var controller := Controller.new()
	controller._lamp_api = true
	controller._sun = DirectionalLight3D.new()
	controller.request_lamp_apertures = true
	var trial := "OPENRC_RT_DISC_TRANSITION"
	var present := OS.has_environment(trial)
	var original := OS.get_environment(trial)
	OS.unset_environment(trial)
	controller._read_light_limit()
	_report.checks.default = {"ok":controller._lamp_apertures and not controller._disc_transition}
	OS.set_environment(trial,"1")
	controller._read_light_limit()
	_report.checks.enabled = {"ok":controller._disc_transition}
	if present:
		OS.set_environment(trial,original)
	else:
		OS.unset_environment(trial)
	var hashes := PackedStringArray()
	var previous: Image = _raw.near
	for index in 9:
		await _draw_at(controller,11.0+index*0.25)
		var frame := root.get_texture().get_image()
		var row := _measure_step(frame,previous,index)
		_report.checks["step"+str(index)] = row
		hashes.append(_hash_frame(frame))
		previous = frame
	# Oscillate by one millimetre about each rounding boundary.
	for index in 8:
		var matches := 0
		for offset: int in [-1,1,-1,1]:
			await _draw_at(controller,11.125+index*0.25+offset*0.001)
			var reference := hashes[index+int(offset>0)]
			matches += int(_hash_frame(root.get_texture().get_image()) == reference)
		_report.checks["cross"+str(index)] = {"ok":matches == 4, "matches":matches}
	controller._sun.free()
	controller.free()
	RenderingServer.call(&"openrc_rt_set_light_sources",PackedInt64Array(),PackedFloat32Array(),1)
	_finish()


func _hash_frame(frame: Image) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(frame.get_data())
	return digest.finish().hex_encode()


func _draw_at(controller: Node, distance: float) -> void:
	var lamp := {"distance":distance,"radius_m":0.4,"position":Vector3.ZERO,"kind":Policy.Kind.FIELD,
		"stop":0.0,"base_id":_ids[0]}
	var step := Policy.disc_transition(lamp,null)
	lamp.rays = Policy.aperture_samples(lamp,null)
	if step != 0:
		lamp.disc_step = step
		lamp.rays = 5
	var packed: Array = controller._lamp_arguments([lamp,{"stop":0.0,"radius_m":0.4,"base_id":_ids[1],"rays":4}],4)
	RenderingServer.callv(&"openrc_rt_set_light_sources",packed)
	RenderingServer.call(&"openrc_rt_set_scene",RID(),Vector3.UP,0.0,1,PackedVector4Array(),0)
	await RenderingServer.frame_post_draw


func _measure_step(frame: Image, previous: Image, index: int) -> Dictionary:
	var matched: int = RenderingServer.call(&"openrc_rt_get_status").lights_matched
	var fixed: bool = frame.get_region(BEAM).get_data() == _raw.near.get_region(BEAM).get_data()
	var exact := true
	if index == 0 or index == 8:
		exact = frame.get_data() == (_raw.near if index == 0 else _raw.far).get_data()
	var peak := 0.0
	var squares := 0.0
	var errors := 0.0
	var changed := 0
	for y in range(EDGE.position.y,EDGE.end.y):
		for x in range(EDGE.position.x,EDGE.end.x):
			var base: float = _raw.clear.get_pixel(x,y).srgb_to_linear().r
			if base <= 0.02 or base >= 0.99:
				return {"ok":false}
			var value := frame.get_pixel(x,y).srgb_to_linear().r
			var expected := lerpf(_raw.near.get_pixel(x,y).srgb_to_linear().r,_raw.far.get_pixel(x,y).srgb_to_linear().r,index/8.0)
			var delta := absf(value-previous.get_pixel(x,y).srgb_to_linear().r)/base
			squares += delta*delta
			errors += pow((value-expected)/base,2)
			peak = maxf(peak,delta)
			changed += int(delta > 0.1)
	var rms := sqrt(squares/EDGE.get_area())
	var error := sqrt(errors/EDGE.get_area())
	return {"ok":fixed and exact and matched == 2 and error < 0.02 and rms < 0.04 and (index == 0 or rms > 0.0),
		"rms":rms,"peak":peak,"above_tenth":changed,"interpolation_rmse":error}
