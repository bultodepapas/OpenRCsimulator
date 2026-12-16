## Pack the expanded triangles for MeshKit.append_arrays. Run after bake_home_shelf.py.
extends SceneTree

const Shelf := preload("res://ui/home_shelf.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not FileAccess.file_exists(args[0]):
		printerr("Pass the path to the baked Home shelf buffer.")
		quit(1)
		return
	var stream := FileAccess.open(args[0], FileAccess.READ)
	if stream == null or stream.get_length() % 84 != 0 or stream.get_length() == 0:
		quit(1)
		return
	var count := stream.get_length() / 28
	var shelf := Shelf.new()
	shelf.positions = stream.get_buffer(count * 12).to_vector3_array()
	shelf.normals = stream.get_buffer(count * 12).to_vector3_array()
	var bounds := AABB(shelf.positions[0], Vector3.ZERO)
	for point in shelf.positions:
		bounds = bounds.expand(point)
		shelf.colors.append(Color8(stream.get_8(), stream.get_8(), stream.get_8(), stream.get_8()))
	print("Home shelf ", count / 3, " triangles, bounds ", bounds)
	quit(0 if ResourceSaver.save(shelf, Shelf.PATH, ResourceSaver.FLAG_COMPRESS) == OK else 1)
