## Pairing and capture geometry only. The wind comparison needs a real renderer.
extends SceneTree

const WindPan := preload("s2_wind_probe.gd").WindPan


func _initialize() -> void:
	var count := 0
	for shot: String in WindPan.SHOTS + ["edge"]:
		var box := WindPan.crop_for(shot)
		if box.size != Vector2i(960, 720) or not Rect2i(0, 0, 1920, 1080).encloses(box):
			quit(1)
			return
		for index in WindPan.DRAWS:
			var step := WindPan.STEPS - absi(WindPan.STEPS - index)
			var frame := {"shot": shot, "step": step, "tick": WindPan.START + WindPan.STRIDE * count,
				"pose": "camera, sun and clock", "state": "accepted", "instances": 400, "wheels": "support"}
			var source: Dictionary = JSON.parse_string(JSON.stringify(frame))
			if not WindPan.match_frame(source, frame.merged({"lit": 100})).is_empty():
				quit(1)
				return
			for key in frame:
				var changed := frame.duplicate()
				changed[key] = null
				if WindPan.match_frame(source, changed).is_empty():
					quit(1)
					return
			count += 1
	print("S2 wind pairs checked: ", count)
	quit(0 if count == 150 else 1)
