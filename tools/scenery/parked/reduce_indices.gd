## Exchange packed positions, the selected vertex attributes and indices with meshoptimizer.
extends RefCounted

static func run(reducer: String, mode: String, arrays: Array) -> bool:
	var src := FileAccess.create_temp(FileAccess.WRITE, "club-fittings", "bin", true)
	if not src: return false
	var input := src.get_path()
	var output := input + ".idx"
	src.store_32(arrays[Mesh.ARRAY_VERTEX].size())
	src.store_32(arrays[Mesh.ARRAY_INDEX].size())
	var attributes := Mesh.ARRAY_COLOR
	if mode == "--engine": attributes = Mesh.ARRAY_TEX_UV
	if mode == "--exhaust": attributes = Mesh.ARRAY_NORMAL
	for slot in [Mesh.ARRAY_VERTEX, attributes, Mesh.ARRAY_INDEX]:
		src.store_buffer(arrays[slot].to_byte_array())
	src.close()
	var status := OS.execute(reducer, [mode, input, output])
	DirAccess.remove_absolute(input)
	if not FileAccess.file_exists(output): return false
	var bytes := FileAccess.get_file_as_bytes(output)
	DirAccess.remove_absolute(output)
	if status != 0: return false
	if bytes.is_empty() or bytes.size() % 12 != 0: return false
	arrays[Mesh.ARRAY_INDEX] = bytes.to_int32_array()
	return true
