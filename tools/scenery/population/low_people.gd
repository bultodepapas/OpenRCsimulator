## Bake the Low people written by bake_people.py (<person>_low.json) into the unindexed, local-space arrays that
## scenery.gd appends to the static cells. Poses without a new file stay as they are.
##   godot --headless --path app --script "$PWD/tools/scenery/population/low_people.gd" -- /absolute/BAKED_DIR
extends SceneTree

const Crew := preload("res://scenery/club_pit_crew.gd")
const Population := preload("res://scenery/population.gd")
const Prefabs := preload("res://scenery/prefabs.gd")


func _initialize() -> void:
	quit(_run(OS.get_cmdline_user_args()))


func _run(args: PackedStringArray) -> int:
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		printerr("Pass the absolute path of the baked people")
		return 1
	var old := load(Crew.PATH) as Crew if ResourceLoader.exists(Crew.PATH) else null
	var crew := Crew.new()
	for asset: String in Population.human_assets():
		if asset.ends_with(Population.DETAILED):
			continue
		var pose := Population.pose_of(asset)
		var person := asset.get_slice("/", 1)
		var path := args[0].path_join((person if pose == "pilot" else person + "_" + pose) + "_low.json")
		if FileAccess.file_exists(path):
			crew.poses[asset] = _pose(JSON.parse_string(FileAccess.get_file_as_string(path)), Prefabs.CATALOG["person_" + pose].size)
		elif old != null and old.poses.has(asset):
			crew.poses[asset] = old.poses[asset]
		else:
			printerr("no Low mesh for ", asset)
			return 1
		print(asset, " ", crew.poses[asset].pos.size() / 3, " triangles")
	if ResourceSaver.save(crew, Crew.PATH, ResourceSaver.FLAG_COMPRESS) != OK:
		return 1
	print("LOW PEOPLE COMPLETE")
	return 0


func _pose(data: Dictionary, size: Vector3) -> Dictionary:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	var box := AABB(Vector3(data.pos[0], data.pos[1], data.pos[2]), Vector3.ZERO)
	for i in range(0, data.pos.size(), 3):
		box = box.expand(Vector3(data.pos[i], data.pos[i + 1], data.pos[i + 2]))
	# As Population.build: natural size, or the slight reduction that fits the collision envelope.
	var fit := minf(1.0, minf(size.y / box.size.y, minf(size.x / box.size.x, size.z / box.size.z)))
	var foot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	for triangle in range(0, data.pos.size(), 9):
		var corners: Array[Vector3] = []
		for c in 3:
			var i := triangle + c * 3
			corners.append((Vector3(data.pos[i], data.pos[i + 1], data.pos[i + 2]) - foot) * fit)
		var face := (corners[1] - corners[0]).cross(corners[2] - corners[0])
		if face.length_squared() < 1e-12:
			continue
		for c: int in [0, 2, 1]: # glTF is counter-clockwise, Godot cells are clockwise
			var i := triangle + c * 3
			var normal := Vector3(data.nrm[i], data.nrm[i + 1], data.nrm[i + 2]).normalized()
			# A collapse can move a smooth corner past the face horizon; cell normals must agree with the face.
			pos.append(corners[c])
			nrm.append(normal if face.dot(normal) > 0.0 else face.normalized())
			col.append(Color(data.col[i], data.col[i + 1], data.col[i + 2]))
	return {pos = pos, nrm = nrm, col = col}
