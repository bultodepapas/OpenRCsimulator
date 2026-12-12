## Rebuild the Stik covering from the authored ribs, spars and sag.
extends SceneTree

const Finish := preload("res://aircraft/ugly_stik_finish.gd")


func _initialize() -> void:
	var image := Finish.generate_normal_map_image()
	var error := ResourceSaver.save(image, Finish.NORMAL_MAP_PATH, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		printerr("Cannot save Stik film normals: ", error_string(error))
		quit(1)
		return
	print("Generated ", Finish.NORMAL_MAP_PATH)
	quit(0)
