## L7 mesh topology, committed profile integrity and atmosphere presets. Visual-only: no simulation dependencies.
extends SceneTree

const Horizon = preload("res://render/horizon.gd")
const Atmosphere = preload("res://render/atmosphere.gd")
const Ground = preload("res://render/ground.gd")
var failures: int = 0
var checks: int = 0


func check(label: String, valid: bool) -> void:
	checks += 1
	if not valid:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	var profile: Dictionary = Horizon.profile()
	check("committed profile checksum and format accepted", not profile.is_empty())
	if profile.is_empty():
		quit(1)
		return
	var start: int = Time.get_ticks_usec()
	var mesh: ArrayMesh = Horizon.mesh()
	print("horizon build ms: ", (Time.get_ticks_usec() - start) / 1000.0)
	check("one surface/draw replaces rough plane", mesh.get_surface_count() == 1)
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check("bounded mesh budget", vertices.size() < 65536 and indices.size() / 3 < 90000)
	check("original 40 km square footprint", mesh.get_aabb().position == Vector3(-20000.0, 0.0, -20000.0)
		and mesh.get_aabb().size.x == 40000.0 and mesh.get_aabb().size.z == 40000.0)
	var flat: bool = true
	var exact: bool = true
	var unit_normals: bool = true
	var edges: Dictionary = {}
	var winding: bool = true
	for i: int in vertices.size():
		var v: Vector3 = vertices[i]
		if Vector2(v.x, v.z).length() <= 1500.01 and v.y != 0.0:
			flat = false
		unit_normals = unit_normals and normals[i].y > 0.0 and absf(normals[i].length() - 1.0) < 1e-6
	for row: int in Horizon.ROWS:
		for col: int in Horizon.SAMPLES:
			var v: Vector3 = vertices[1 + (row + Horizon.INNER_RADII.size()) * Horizon.SAMPLES + col]
			exact = exact and v.y == float(profile.heights_q[row][col]) / 256.0
	for i: int in range(0, indices.size(), 3):
		var tri: Array[int] = [indices[i], indices[i + 1], indices[i + 2]]
		winding = winding and (vertices[tri[1]] - vertices[tri[0]]).cross(vertices[tri[2]] - vertices[tri[0]]).y < 0.0
		for j: int in 3:
			var a: int = mini(tri[j], tri[(j + 1) % 3])
			var b: int = maxi(tri[j], tri[(j + 1) % 3])
			var key: int = a * vertices.size() + b
			edges[key] = int(edges.get(key, 0)) + 1
	var manifold: bool = true
	var boundary_count: int = 0
	var last_ring: int = vertices.size() - Horizon.SAMPLES
	for key: int in edges:
		var count: int = edges[key]
		if count == 1:
			boundary_count += 1
			@warning_ignore("integer_division")
			var a: int = key / vertices.size()
			var b: int = key % vertices.size()
			manifold = manifold and a >= last_ring and b >= last_ring
		else:
			manifold = manifold and count == 2
	check("flat flight area through 1500 m", flat)
	check("every committed quantized height survives mesh readback exactly", exact)
	check("smooth upward unit normals", unit_normals)
	check("all triangles face up, no zero-area poles", winding)
	check("no cracks at radial joins or periodic seam; only outer border open", manifold and boundary_count == Horizon.SAMPLES)
	print("horizon vertices=", vertices.size(), " triangles=", indices.size() / 3, " boundary=", boundary_count)
	_check_split(vertices, normals, indices)
	_check_cooked_contract()
	# Corrupt only a temporary user file; never mutate the repository profile.
	var scratch: String = "user://test_horizon_corrupt.json"
	profile.heights_q[12][17] += 1
	var file: FileAccess = FileAccess.open(scratch, FileAccess.WRITE)
	file.store_string(JSON.stringify(profile))
	file.close()
	check("changed payload rejected by SHA", Horizon.profile(scratch).is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	var original_visibility: float = Atmosphere.visibility_m
	for preset: String in Atmosphere.VISIBILITY_PRESETS:
		Atmosphere.visibility_m = Atmosphere.VISIBILITY_PRESETS[preset]
		var env: Environment = Atmosphere.environment()
		var ground: ShaderMaterial = Ground.grass_material()
		var sky: ShaderMaterial = env.sky.sky_material
		check("fog density shared at " + preset, absf(ground.get_shader_parameter("beta") - env.fog_density) < 1e-9)
		check("sky and ground haze shared at " + preset, ground.get_shader_parameter("haze_lin") == sky.get_shader_parameter("haze_lin")
			and ground.get_shader_parameter("sun_lin") == sky.get_shader_parameter("sun_lin"))
		check("Koschmieder density at " + preset, absf(Atmosphere.beta() - 3.912 / Atmosphere.visibility_m) < 1e-12)
	Atmosphere.visibility_m = original_visibility
	print("%d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


## 2026-12-10: the flight field draws the horizon as a near disc plus far azimuth sectors so frustum culling can skip the
## sectors behind the pilot camera. The pieces must hold exactly the source triangles, with unchanged positions and normals.
func _check_split(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array) -> void:
	var pieces: Dictionary = Horizon.split_far(800.0, 16)
	check("split returns a near disc and far sectors", not pieces.is_empty() and pieces.inner != null
		and pieces.sectors.size() > 1 and pieces.sectors.size() <= 16)
	if pieces.is_empty():
		return
	var expected := {}
	for i: int in range(0, indices.size(), 3):
		var key := var_to_bytes([vertices[indices[i]], vertices[indices[i + 1]], vertices[indices[i + 2]],
			normals[indices[i]], normals[indices[i + 1]], normals[indices[i + 2]]])
		expected[key] = int(expected.get(key, 0)) + 1
	var seen := {}
	var near_inside := true
	var far_outside := true
	var all: Array = [pieces.inner]
	all.append_array(pieces.sectors)
	for piece_index: int in all.size():
		var piece: ArrayMesh = all[piece_index]
		var arrays: Array = piece.surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var x: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i: int in range(0, x.size(), 3):
			var key := var_to_bytes([v[x[i]], v[x[i + 1]], v[x[i + 2]], n[x[i]], n[x[i + 1]], n[x[i + 2]]])
			seen[key] = int(seen.get(key, 0)) + 1
			var centroid := (v[x[i]] + v[x[i + 1]] + v[x[i + 2]]) / 3.0
			var radius := Vector2(centroid.x, centroid.z).length()
			if piece_index == 0:
				near_inside = near_inside and radius < 800.0
			else:
				far_outside = far_outside and radius >= 800.0
	check("split pieces hold exactly the source triangles, positions and normals", seen == expected)
	check("the near disc stays within 800 m and every sector beyond it", near_inside and far_outside)
	check("far sectors exclude the origin, so they can be culled", pieces.sectors.all(
		func(piece: ArrayMesh) -> bool: return not piece.get_aabb().grow(1.0).has_point(Vector3.ZERO)))
	check("invalid input is refused", Horizon.split_far(800.0, 0).is_empty() and Horizon.split_far(NAN, 16).is_empty())

func _check_cooked_contract() -> void:
	var pack := load(Horizon.COOKED_PATH)
	var source_hash := FileAccess.get_sha256(Horizon.PATH)
	check("committed LOD pack matches the profile", not Horizon._cooked_pieces(pack, source_hash).is_empty())
	check("a stale or missing profile selects the generator",
		Horizon._cooked_pieces(pack, "stale").is_empty() and Horizon._cooked_pieces(pack, "").is_empty())
	var bad := Resource.new()
	bad.set_meta("profile_sha256", source_hash)
	check("obsolete recipe is rejected", Horizon._cooked_pieces(bad, source_hash).is_empty())
	bad.set_meta("recipe", Horizon.COOKED_RECIPE)
	bad.set_meta("inner", pack.get_meta("inner"))
	bad.set_meta("sectors", "invalid")
	check("malformed sector metadata is rejected", Horizon._cooked_pieces(bad, source_hash).is_empty())
	var custom := Horizon.split_far(400.0, 8)
	check("custom partition still uses generated geometry", custom.sectors.size() == 8
		and custom.inner != pack.get_meta("inner"))
	var sector: ArrayMesh = pack.get_meta("sectors")[0]
	var full := sector.surface_get_arrays(0)
	var vertices: PackedVector3Array = full[Mesh.ARRAY_VERTEX]
	var middle := vertices[vertices.size() / 2]
	var centre := Vector2(middle.x, middle.z)
	var perimeter := PackedVector2Array()
	for offset: Vector2 in [Vector2(-3, -3), Vector2(3, -3), Vector2(3, 3), Vector2(-3, 3)]:
		perimeter.append(centre + offset)
	var cut := Horizon.with_hole(sector, perimeter) as ArrayMesh
	check("lake cut rebuilds a cooked sector without its uncut LOD indices", cut != null
		and cut != sector and cut.get_surface_count() == 1 and cut.get("_surfaces")[0].get("lods", []).is_empty())
	var opposite: ArrayMesh = pack.get_meta("sectors")[8]
	check("sector outside the lake retains its LOD buffers", Horizon.with_hole(opposite, perimeter) == opposite
		and not opposite.get("_surfaces")[0].get("lods", []).is_empty())
