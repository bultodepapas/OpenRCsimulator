extends RefCounted


## Fitted barriers and dented shells keep vertex order. Restore the imported
## triangle LODs in the {edge length: indices} format of add_surface_from_arrays.
static func read_surface(mesh: Mesh, surface: int) -> Dictionary:
	var data: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var count := int(data.get("index_count", 0))
	var main_bytes: PackedByteArray = data.get("index_data", PackedByteArray())
	if count <= 0 or main_bytes.is_empty():
		return {}
	var wide := main_bytes.size() >= count * 4
	var lods := {}
	for lod: Dictionary in data.get("lods", []):
		var bytes: PackedByteArray = lod.get("index_data", PackedByteArray())
		var indices := PackedInt32Array()
		if wide:
			indices = bytes.to_int32_array()
		else:
			indices.resize(bytes.size() / 2)
			for index in indices.size():
				indices[index] = bytes.decode_u16(index * 2)
		if indices.size() >= 3 and indices.size() % 3 == 0:
			lods[float(lod.get("edge_length", 0.0))] = indices
	return lods
