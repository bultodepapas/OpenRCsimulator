extends SceneTree
const Data := preload("res://physics/aircraft_data.gd")


func _initialize() -> void:
	for path in ["res://data/aircraft/guaro3d_twin_porter.json", "res://data/aircraft/battery/guaro3d_twin_porter_pack.json"]:
		var loaded: Dictionary = Data.load_file(path)
		if not loaded.ok:
			push_error("GTP data admission: " + str(loaded.errors))
			quit(1)
			return
		print("GTP_DATA_OK ", path, " mass=", loaded.model.mass_kg, " cg=", loaded.model.cg_le)
	print("GTP_PHYSICS_ADMISSION_OK")
	quit(0)
