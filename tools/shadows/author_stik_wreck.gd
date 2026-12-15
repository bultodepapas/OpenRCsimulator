extends SceneTree

## Offline ownership and reveal geometry for the installed Stik. The flying
## asset keeps its original surface order, including both propeller rosters.
const Model := preload("res://aircraft/ugly_stik_model.gd")
const WreckController := preload("res://render/crash/wreck.gd")
const Splitter := preload("res://render/crash/section_splitter.gd")
const Director := preload("res://render/crash/director.gd")
const Scenarios := preload("res://sim/scenarios.gd")
const VISUAL := "res://data/aircraft_models/jensen-das-ugly-stik-60.json"
const SOURCE := &"stik_source_path"

var stream := StreamPeerBuffer.new()
var members := {}
var twins := {}
var triggers := {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0].is_absolute_path() or not args[1].is_absolute_path() or FileAccess.file_exists(args[1]):
		quit(2)
		return
	var inventory: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("stik.json")))
	var digest := FileAccess.get_sha256(args[0].path_join("stik.asset"))
	if digest.is_empty() or digest != inventory.sha256 or inventory.engine != Engine.get_version_info().hash:
		quit(1)
		return
	var repo := ProjectSettings.globalize_path("res://").path_join("..")
	for source: String in inventory.sources:
		if FileAccess.get_sha256(repo.path_join(source)) != inventory.sources[source]:
			printerr("Stale Stik authoring input ", source)
			quit(1)
			return
	var plane: Node3D = Model.build().root
	root.add_child(plane)
	var wreck := WreckController.new()
	root.add_child(wreck)
	wreck.set_process(false)
	# Followers can change parents during preparation. Preserve source paths
	# through duplication. The section splitter replaces mapped nodes entirely.
	for node in plane.find_children("*", "MeshInstance3D", true, false):
		node.set_meta(SOURCE, str(plane.get_path_to(node)))
	var ok := wreck.prepare(plane) and _write(wreck, plane, inventory)
	wreck.free()
	plane.free()
	if not ok:
		quit(1)
		return
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	if file == null or not file.store_buffer(stream.data_array):
		quit(1)
		return
	file.close()
	print("STIK WRECK ", FileAccess.get_sha256(args[1]), " bytes=", stream.data_array.size())
	quit()


func _write(wreck: Node3D, plane: Node3D, inventory: Dictionary) -> bool:
	stream.put_data("ORCWRCK3".to_ascii_buffer())
	stream.put_data(String(inventory.sha256).hex_decode())
	for path in ["res://render/crash/wreck.gd", "res://render/crash/section_splitter.gd",
			Scenarios.AIRCRAFT, VISUAL, "res://render/crash/director.gd", "res://render/frames.gd"]:
		stream.put_data(FileAccess.get_sha256(path).hex_decode())
	# Preserve the installation inputs. C++ computes the overlap shares,
	# section floors and carried mass independently of the observer.
	var stock: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Scenarios.AIRCRAFT))
	var visual: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VISUAL))
	var datum := Vector2(visual.datum.model_z_le, visual.datum.model_y_thrust)
	stream.put_u32(stock.inventory.size())
	for item: Dictionary in stock.inventory:
		var entry := Director.inventory_box(item, datum)
		stream.put_double(entry.mass)
		stream.put_data(PackedVector3Array([entry.center, entry.size]).to_byte_array())
	var groups: Array = wreck._prepared_groups
	stream.put_u32(groups.size())
	for i in groups.size():
		var group: Dictionary = groups[i]
		var key := String(group.get("key", group.kind))
		stream.put_utf8_string(key)
		stream.put_double(float(WreckController.GROUP_DELAYS_S.get(group.kind, 0.10)))
		stream.put_double(wreck._group_weight(key))
		var box: AABB = group.bounds
		stream.put_data(PackedVector3Array([box.position, box.end]).to_byte_array())
		var regions: Array = group.get("member_bounds", [])
		stream.put_u32(regions.size())
		for region: AABB in regions:
			stream.put_data(PackedVector3Array([region.position, region.size]).to_byte_array())
		for node in group.members:
			if members.has(node):
				return false
			members[node] = i
		triggers[group.kind] = int(triggers.get(group.kind, 0)) | (1 << i)
		print("group ", i, " ", key, " members=", group.members.size())
	var twin: Node3D = wreck._twin
	var extras: Array[MeshInstance3D] = []
	var covered := {}
	var seen := {}
	for node: MeshInstance3D in twin.find_children("*", "MeshInstance3D", true, false):
		if node.has_meta(SOURCE):
			var path: String = node.get_meta(SOURCE)
			if twins.has(path):
				return false
			twins[path] = node
		if _trigger(node, twin) != 0:
			extras.append(node)
	stream.put_u32(inventory.parts.size())
	for part: Dictionary in inventory.parts:
		var original := plane.get_node(part.path) as MeshInstance3D
		var surface := int(part.surface)
		if original == null or seen.has([part.path, surface]):
			return false
		seen[[part.path, surface]] = true
		var runs: Array = []
		if original.has_meta(Splitter.META):
			var map: Dictionary = original.get_meta(Splitter.META)
			if not Splitter.validate(original.mesh, map).ok:
				return false
			var sections: Array = map.surfaces[surface]
			for i in range(0, sections.size(), 2):
				var sibling := "%s_section_%s" % [part.path, map.sections[sections[i]]]
				runs.append([twin.get_node(sibling), int(sections[i+1])])
		else:
			runs.append([twins.get(part.path), int(part.indices) / 3])
		stream.put_u32(runs.size())
		var count := 0
		for run: Array in runs:
			var node: MeshInstance3D = run[0]
			if node == null or _trigger(node, twin) != 0:
				return false
			stream.put_u32(_owners(node, twin))
			stream.put_u32(run[1])
			count += int(run[1])
			covered[node] = int(covered.get(node, 0)) + int(run[1])
		if count * 3 != int(part.indices):
			return false
	var extra_count := 0
	for node: MeshInstance3D in twin.find_children("*", "MeshInstance3D", true, false):
		if node in extras:
			continue
		# Maintenance geometry remains hidden on the twin. The replacement
		# stubs are also hidden but already have a neutral roster binding.
		if not covered.has(node) and _hidden(node, twin):
			continue
		var actual := 0
		for s in node.mesh.get_surface_count():
			var arrays := node.mesh.surface_get_arrays(s)
			actual += arrays[Mesh.ARRAY_VERTEX].size() if arrays[Mesh.ARRAY_INDEX] == null else arrays[Mesh.ARRAY_INDEX].size()
		if int(covered.get(node, 0))*3 != actual:
			printerr("Unmatched prepared geometry ", twin.get_path_to(node))
			return false
	for node in extras:
		extra_count += node.mesh.get_surface_count()
	stream.put_u32(extra_count)
	for node in extras:
		for s in node.mesh.get_surface_count():
			if not _extra(node, twin, s):
				printerr("Invalid reveal surface ", node.name)
				return false
	print("surfaces=", seen.size(), " reveal=", extra_count, " pose_sources=", wreck._pose_sources.size())
	return true


# Five bits per selected root, nearest first. A nested wheel can ride with
# its released leg until it actually leaves the axle.
func _owners(node: Node3D, twin: Node3D) -> int:
	var chain := 0
	var shift := 0
	while node != twin:
		if members.has(node):
			if shift >= 30:
				push_error("Stik ownership chain too deep")
				return 0
			chain |= int(members[node]) << shift
			shift += 5
		node = node.get_parent_node_3d()
	return chain


func _hidden(node: Node3D, twin: Node3D) -> bool:
	while node != twin:
		if not node.visible:
			return true
		node = node.get_parent_node_3d()
	return false


func _trigger(node: Node3D, twin: Node3D) -> int:
	while node != twin:
		if node.has_meta(WreckController.REVEAL_META):
			return triggers[node.get_meta(WreckController.REVEAL_META)]
		node = node.get_parent_node_3d()
	return 0


func _extra(node: MeshInstance3D, twin: Node3D, s: int) -> bool:
	var mat := node.get_active_material(s) as StandardMaterial3D
	if mat == null or mat.cull_mode not in [0, 2] or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
			or node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
			or node.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
		return false
	var arrays := node.mesh.surface_get_arrays(s)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	var frame := twin.global_transform.affine_inverse() * node.global_transform
	for n in [_owners(node, twin), _trigger(node, twin), mat.cull_mode, indices.size()]:
		stream.put_u32(n)
	for index in indices:
		stream.put_data(PackedVector3Array([frame * points[index]]).to_byte_array())
	return true
