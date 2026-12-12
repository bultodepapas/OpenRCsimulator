## DT-11a: the generated covering image must match the procedural film on every mip.
extends SceneTree

const Finish := preload("res://aircraft/ugly_stik_finish.gd")


func _initialize() -> void:
	var baked := load(Finish.NORMAL_MAP_PATH) as Image
	var reference := Finish.generate_normal_map_image()
	if baked == null or baked.get_size() != reference.get_size() or baked.get_format() != reference.get_format() \
			or not baked.has_mipmaps() or baked.get_mipmap_count() != reference.get_mipmap_count() \
			or baked.get_data() != reference.get_data():
		printerr("Stale Stik film normals. Regenerate with assets/aircraft/ugly-stik-60/bake_film_normals.gd")
		quit(1)
		return
	var texture := Finish.normal_map()
	var material := Finish.covering()
	if texture != Finish.normal_map() or material.normal_texture != texture or not material.normal_enabled \
			or not is_equal_approx(material.normal_scale, 1.0 / Finish.NORMAL_MAP_GAIN):
		printerr("The covering did not retain the generated normal map and its authored scale")
		quit(1)
		return
	print("Stik covering matches the procedural RGB8 image and all ", baked.get_mipmap_count(), " mips")
	quit(0)
