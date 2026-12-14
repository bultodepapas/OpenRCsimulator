## N1. Hold the light and receiver fixed while the selection inputs cross 12 m.
extends "n1_aperture_probe.gd"

const Policy = preload("res://render/ray_tracing/light_selection.gd")
const EDGE := Rect2(580,440,160,200)
const BEAM := Rect2(1180,440,160,200)


func _run() -> void:
	await process_frame
	_report.step = "VQ-RTL-N1 range crossings"
	if not RenderingServer.has_method(&"openrc_rt_get_status") or not RenderingServer.call(&"openrc_rt_get_status").get("light_apertures",false):
		_report.errors.append("Missing aperture support")
		_finish()
		return
	_build_lamp_scene()
	await _arm("clear",[],[],[],[],0)
	await _arm("near",_ids,[0,0],[0.4,0.4],[4,4],2)
	await _arm("far",_ids,[0,0],[0.4,0.4],[1,4],2)
	await _arm("two",_ids,[0,0],[0.4,0.4],[2,4],2)
	await _arm("three",_ids,[0,0],[0.4,0.4],[3,4],2)
	if _report.errors.is_empty():
		_measure_steps()
		for subject: String in ["aircraft","pilot"]:
			var index := 0
			for distance: float in [12.01,12.0,11.99,12.0,12.01,12.0,12.01]:
				var pilot := Vector3.RIGHT * (distance if subject == "pilot" else 20.0)
				var lamp := {"distance":distance if subject == "aircraft" else 20.0,"radius_m":0.4,
					"position":Vector3.ZERO,"kind":Policy.Kind.FIELD}
				var field := Policy.aperture_samples(lamp,pilot)
				lamp.kind = Policy.Kind.LANDING
				var beam := Policy.aperture_samples(lamp,pilot)
				RenderingServer.call(&"openrc_rt_set_light_sources",_ids,PackedFloat32Array([0,0]),4,
						PackedFloat32Array([0.4,0.4]),PackedInt32Array([field,beam]))
				RenderingServer.call(&"openrc_rt_set_scene",RID(),Vector3.UP,0.0,1,PackedVector4Array(),0)
				await RenderingServer.frame_post_draw
				var frame := root.get_texture().get_image()
				var expected: Image = _raw.near if distance <= 12.0 else _raw.far
				var matched: int = RenderingServer.call(&"openrc_rt_get_status").lights_matched
				var exact := frame.get_data() == expected.get_data()
				_report.checks[subject+str(index)] = {"distance":distance,"field":field,"beam":beam,
					"ok":matched == 2 and beam == 4 and field == (4 if distance <= 12.0 else 1) and exact}
				index += 1
	RenderingServer.call(&"openrc_rt_set_light_sources",PackedInt64Array(),PackedFloat32Array(),1)
	_finish()


func _measure_steps() -> void:
	for pair in [["near","far"],["near","three"],["three","two"],["near","two"],["two","far"]]:
		var a: Image = _raw[pair[0]].get_region(EDGE)
		var b: Image = _raw[pair[1]].get_region(EDGE)
		var clear: Image = _raw.clear.get_region(EDGE)
		var squares := 0.0
		var changed := 0
		var peak := 0.0
		for y in a.get_height():
			for x in a.get_width():
				var base := clear.get_pixel(x,y).srgb_to_linear().r
				if base <= 0.02 or base >= 0.99:
					_report.errors.append("Invalid unblocked light")
					return
				var delta := absf(a.get_pixel(x,y).srgb_to_linear().r-b.get_pixel(x,y).srgb_to_linear().r)/base
				squares += delta*delta
				peak = maxf(peak,delta)
				changed += int(delta > 0.1)
		var fixed: bool = _raw[pair[0]].get_region(BEAM).get_data() == _raw[pair[1]].get_region(BEAM).get_data()
		_report.checks[pair[0]+"_"+pair[1]] = {"ok":fixed and changed > 0,
			"rms":sqrt(squares/EDGE.get_area()),"peak":peak,"above_tenth":changed}
