## Static visual river, lake drainage creek, gravel bank skirts and road bridges for Club Field.
## Reads deterministic geometry baked by tools/scenery/bake_river.py. No process callbacks or physics.
extends RefCounted

const Atmosphere := preload("res://render/atmosphere.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const MeshKit := preload("res://scenery/mesh_kit.gd")
const WATER_SHADER := preload("res://render/landscape_upgrade/river.gdshader")
const BANK_SHADER := preload("res://render/landscape_upgrade/river_bank.gdshader")
const GRAVEL_PATH := "res://assets/landscape/airfield_detail/river_small_rocks/river_small_rocks_Diffuse_2k.jpg"
const SOIL_PATH := "res://assets/landscape/rc-ground/dirt-albedo.jpg"
const DATA_PATH := "res://data/scenery/river.json"

static var _cached: Dictionary = {}


static func _load() -> bool:
	if not FileAccess.file_exists(DATA_PATH):
		push_error("River: missing baked data at " + DATA_PATH)
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not raw is Dictionary or raw.get("format") != "openrc-river v1":
		push_error("River: invalid format")
		return false
	var water_arrays := _mesh_arrays(raw.get("water", {}))
	var bank_arrays := _mesh_arrays(raw.get("banks", {}))
	if water_arrays.is_empty() or bank_arrays.is_empty():
		push_error("River: invalid ribbon arrays")
		return false
	_cached = {
		water = water_arrays,
		banks = bank_arrays,
		bridges = raw.get("bridges", []).duplicate(true),
		stats = {
			water_triangles = int(raw.get("water_triangles", 0)),
			bank_triangles = int(raw.get("bank_triangles", 0)),
			bridges = raw.get("bridges", []).size(),
		},
	}
	return true


static func _mesh_arrays(part: Dictionary) -> Array:
	var raw_verts: Variant = part.get("vertices")
	var raw_indices: Variant = part.get("indices")
	if not raw_verts is Array or not raw_indices is Array or raw_indices.size() % 3 != 0 or raw_verts.is_empty():
		return []
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for v: Variant in raw_verts:
		if not v is Array or v.size() != 5:
			return []
		vertices.append(Vector3(v[0], v[1], v[2]))
		normals.append(Vector3.UP)
		uvs.append(Vector2(v[3], v[4]))
	var indices := PackedInt32Array()
	for idx: Variant in raw_indices:
		indices.append(int(idx))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func build(lighting: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "River"
	if _cached.is_empty() and not _load():
		return root
	ShaderClock.register()
	var gravel: Texture2D = load(GRAVEL_PATH)
	var soil: Texture2D = load(SOIL_PATH)

	var water_mat := ShaderMaterial.new()
	water_mat.shader = WATER_SHADER
	water_mat.render_priority = 2
	water_mat.set_shader_parameter("gravel_tex", gravel)
	Atmosphere.update_ground_material(water_mat, lighting)

	var bank_mat := ShaderMaterial.new()
	bank_mat.shader = BANK_SHADER
	bank_mat.render_priority = 1
	bank_mat.set_shader_parameter("gravel_tex", gravel)
	bank_mat.set_shader_parameter("soil_tex", soil)
	Atmosphere.update_ground_material(bank_mat, lighting)

	var banks := _make_mesh_instance("Banks", _cached.banks, bank_mat)
	root.add_child(banks)

	var water := _make_mesh_instance("Water", _cached.water, water_mat)
	root.add_child(water)

	var bridges := _build_bridges(_cached.bridges)
	if bridges != null:
		root.add_child(bridges)

	var mats: Array[ShaderMaterial] = [water_mat, bank_mat]
	root.set_meta("lighting_materials", mats)
	root.set_meta("lighting_material", water_mat)
	root.set_meta("stats", _cached.stats.duplicate(true))
	return root


static func _make_mesh_instance(node_name: String, arrays: Array, mat: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func _build_bridges(bridges: Array) -> MeshInstance3D:
	if bridges.is_empty():
		return null
	var kit := MeshKit.new()
	var concrete := Color(0.56, 0.54, 0.49)
	var concrete_dark := Color(0.39, 0.37, 0.34)
	var asphalt := Color(0.28, 0.29, 0.29)
	var rail := Color(0.68, 0.67, 0.63)
	for entry: Dictionary in bridges:
		var north := float(entry.get("north_m", 0.0))
		var east := float(entry.get("east_m", 0.0))
		var elev := float(entry.get("elevation_m", 0.0))
		var heading := float(entry.get("heading_deg", 0.0))
		var width := float(entry.get("width_m", 6.0))
		var span := float(entry.get("span_m", 28.0))
		var highway := str(entry.get("style", "")) == "highway"
		var deck_h := 1.45 if highway else 1.05
		kit.xf = Transform3D(Basis(Vector3.UP, -deg_to_rad(heading)), Vector3(east, elev, -north))
		# Bridge deck aligned along local -Z (north at heading 0).
		kit.block(Vector3(width + 0.8, 0.45, span), Vector3(0.0, deck_h - 0.30, 0.0), concrete)
		kit.block(Vector3(width, 0.14, span + 1.0), Vector3(0.0, deck_h + 0.08, 0.0), asphalt)
		# Approach ramps meeting the flat valley road smoothly.
		var ramp_len := 14.0 if highway else 9.0
		for side: float in [-1.0, 1.0]:
			var z0 := side * (span * 0.5 + 0.2)
			var z1 := side * (span * 0.5 + ramp_len)
			var hw := width * 0.5
			var y_top := deck_h + 0.10
			var y_bot := 0.12
			var p0 := Vector3(-hw, y_top, z0)
			var p1 := Vector3(hw, y_top, z0)
			var p2 := Vector3(hw, y_bot, z1)
			var p3 := Vector3(-hw, y_bot, z1)
			if side > 0.0:
				kit.quad(p0, p3, p2, p1, asphalt)
			else:
				kit.quad(p0, p1, p2, p3, asphalt)
			# Concrete abutments under each end of the deck.
			kit.block(Vector3(width + 1.8, deck_h + 0.2, 2.2), Vector3(0.0, -0.05, z0 - side * 0.8), concrete_dark)
		# Parapets / guardrails along both sides.
		var parapet_h := 0.95 if highway else 0.85
		var parapet_w := 0.45 if highway else 0.32
		for side: float in [-1.0, 1.0]:
			kit.block(Vector3(parapet_w, parapet_h, span + 0.6),
				Vector3(side * (width * 0.5 + parapet_w * 0.35), deck_h + 0.12, 0.0), rail)
		if highway:
			# Subtle median barrier matching the divided highway.
			kit.block(Vector3(0.65, 0.72, span + 0.2), Vector3(0.0, deck_h + 0.12, 0.0), concrete)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	var instance := MeshInstance3D.new()
	instance.name = "Bridges"
	instance.mesh = kit.to_mesh(mat)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
