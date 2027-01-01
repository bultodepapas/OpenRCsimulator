## Render-only dirt-loop view. Contact heights and coverage come from the shared road sampler.
extends RefCounted

const GRAVEL_SHADER := preload("res://scenery/gravel.gdshader")
const PALETTE := preload("res://scenery/palette.gd")
const MeshKit := preload("res://scenery/mesh_kit.gd")
const MeshLods := preload("res://vehicles/ground/ground_mesh_lods.gd")
const GroundFeatures := preload("res://scenery/ground_features.gd")
const Scenery := preload("res://scenery/scenery.gd")
const TRACK_FURNITURE := preload("res://vehicles/ground/track_furniture.gd")
const TRACK_SERVICE := preload("res://vehicles/ground/track_service_detail.gd")
const MARK_PAINT := preload("res://vehicles/ground/track_mark_paint.gdshader")
const TRACK_VEGETATION := preload("res://vehicles/ground/track_vegetation.gd")
const SAFETY_PAINT := preload("res://vehicles/ground/track_safety_paint.gdshader")
const TRACK_BARRIER := preload("res://assets/landscape/track-barrier/concrete-road-barrier-lod2.glb")
const TRACK_TYRE := preload("res://assets/landscape/track-tyre/old-tyre-1k.glb")
const TRACK := preload("res://physics/ground_vehicle/airfield_track.gd")
const EXPOSURE := preload("res://render/world/exposure.gd")
const GRID_STEP_M := 0.10
## Extra samples keep the steep outer lip within the 8 mm drive-view tolerance.
const BANKED_GRID_STEP_M := 0.08
## The flight view keeps its coarser dirt grid and shares the same bridge batch.
const FLIGHT_GRID_STEP_M := 0.21
## RCV-52: the relief casts its shadow from a coarse copy sunk below the lit surface, so slopes never shade themselves.
const SHADOW_GRID_STEP_M := 0.32
const SHADOW_SINK_M := 0.04
## Flight profile visibility: fine hardware fades out by these camera distances (m); see _apply_flight_ranges.
const FLIGHT_FINE_RANGE_M := 30.0
const FLIGHT_LABEL_RANGE_M := 45.0
const FLIGHT_PROP_RANGE_M := 450.0
const FLIGHT_FINE_EXTENT_M := 0.3

# The authored road-contact AABBs are the authority. Cache fitted visual meshes
# by exact dimensions and orientation; the source UVs and PBR maps stay intact.
static var _fitted_barriers: Dictionary = {}
## Dirt meshes and their optional relief casters by caller key (flight: circuit, field surfaces and lake identities plus grid).
## The stock drive grid and relief need 9.6 MiB. Leave room for the coarser flight grid too.
## The cache owns at most two entries and at most 12 MiB of their uncompressed source-geometry
## proxy. This is not a measurement or hard limit of renderer/driver memory. Live scenes own
## their meshes independently. Only synchronous main-thread builders access the cache.
const SURFACE_CACHE_MAX_ENTRIES := 2
## The meshes also outlive the process (surface_store.gd), under the same terrain key and the scripts that compute them.
const SurfaceStore := preload("res://render/surface_store.gd")
const SURFACE_SOURCES: PackedStringArray = ["res://vehicles/ground/airfield_track_view.gd", "res://render/rc_track_field.gd",
	"res://physics/ground_vehicle/airfield_track.gd", "res://physics/ground_vehicle/vehicle_dynamics.gd",
	"res://physics/ground_terrain.gd", "res://physics/lake_surface.gd"]
const SURFACE_CACHE_MAX_GEOMETRY_BYTES := 12 * 1024 * 1024
const SURFACE_CACHE_MAX_KEY_CHARS := 128
static var _surface_cache: Dictionary = {}
static var _surface_cache_order: Array[String] = [] # least recent first
static var _surface_cache_geometry_bytes := 0


## `options`: {profile = "flight"} selects the airplane-field build (coarser grid, merged paint, instanced
## tyres, distance-limited fine hardware); grid_step_m overrides the grid; cache_key reuses a dirt mesh.
## Set track_bands only when the road's coverage comes from TRACK.sample.
static func build(course: Dictionary, road: Callable, ground_material: ShaderMaterial = null,
		options: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "RCObstacleTrack"
	var value: Variant = course.get("track", {})
	if typeof(value) != TYPE_DICTIONARY or value.is_empty() or not road.is_valid():
		return root
	var track: Dictionary = value
	var gallery := _tunnel_parts(track)
	var flight := str(options.get("profile", "")) == "flight"
	var drive_step := BANKED_GRID_STEP_M if track.has("east_lip_m") else GRID_STEP_M
	var step := float(options.get("grid_step_m", FLIGHT_GRID_STEP_M if flight else drive_step))
	var cache_key := str(options.get("cache_key", ""))
	var road_finish: ShaderMaterial
	var mesh := _dirt_mesh_for_key(track, road, step, cache_key, bool(options.get("track_bands", false)))
	if mesh != null:
		var material := ShaderMaterial.new()
		material.shader = GRAVEL_SHADER
		material.set_shader_parameter("detail_strength", 0.72)
		if ground_material != null:
			material = ground_material.duplicate() as ShaderMaterial
			road_finish = material
			for ramp: Dictionary in track.get("ramps", []):
				if ramp.id in ["quarry_takeoff", "quarry_return"]:
					# The north approach runs opposite the ramp's increasing axis.
					var face_m: float = ramp.descent_m if ramp.id == "quarry_takeoff" else ramp.approach_m
					material.set_shader_parameter("rc_" + str(ramp.id), Vector4(
						ramp.east_m, -ramp.north_m, ramp.width_m * 0.5, face_m + 0.5 * ramp.deck_m))
			material.set_shader_parameter("rc_track_surface", true)
			material.set_shader_parameter("rc_figure_eight", TRACK.is_eight(track))
			material.set_shader_parameter("rc_grass_slalom", track.get("infield_line") == "grass_slalom")
			material.set_shader_parameter("rc_access_east", float(track.access.east_m))
			if track.has("bridge"):
				material.set_shader_parameter("rc_bridge_half_span", float(track.bridge.half_span_m))
			material.set_shader_parameter("rc_track_shape", Vector4(
				float(track.center_east_m), -float(track.center_north_m),
				float(track.half_straight_m), float(track.radius_m)))
			material.set_shader_parameter("rc_track_lane_half_width_m", float(track.lane_width_m) * 0.5)
			# The physical road already supplied geometric normals, including micro-relief.
			material.set_shader_parameter("rc_edge_relief", ground_material.get_shader_parameter("terrain_relief_enabled") == true)
			material.set_shader_parameter("terrain_relief_enabled", false)
		var surface := MeshInstance3D.new()
		surface.name = "DirtLoopSurface"
		surface.mesh = mesh
		surface.material_override = material
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(surface)
		if TRACK.sculpted(track):
			_add_relief_shadow(root, track, road, cache_key)
	# The eight carries its flush rubber edging and start grid in the road material.
	if not TRACK.is_eight(track):
		if flight:
			_add_merged_marks(root, track, road)
		else:
			_add_start_line(root, track, road)
			_add_arrows(root, track, road)
	_add_walls(root, track, gallery)
	if not gallery.is_empty():
		_add_tunnel(root, [gallery.quarry_outer, gallery.quarry_inner, gallery.quarry_roof], road_finish)
	if track.has("bridge"):
		_add_bridge(root, track)
	if flight:
		_add_instanced_tyre_stacks(root, track, road)
	else:
		_add_tyre_stacks(root, track, road)
	TRACK_FURNITURE.add(root, track, road)
	TRACK_SERVICE.add(root, track, road)
	if flight:
		_apply_flight_ranges(root)
	if TRACK.is_eight(track):
		_add_infield_contacts(root, track, road)
	TRACK_VEGETATION.add(root, track, road, cache_key)
	return root


## Each Blender export contains a single mesh in the local road frame.
## Keep the imported LODs and part colours. Load only for matching layouts.
static func _structure_mesh(path: String) -> Mesh:
	var scene := load(path) as PackedScene
	if scene == null: return null
	var instance := scene.instantiate()
	var node := instance.find_child("*", true, false) as MeshInstance3D
	var mesh := node.mesh if node != null else null
	instance.free()
	return mesh


## One batch for both wheel stops and the span. Local X follows the upper
## lane, Y is measured from the rolling surface, Z spans the planks.
static func _add_bridge(root: Node3D, track: Dictionary) -> void:
	var parts := TRACK.bridge_parts(track)
	var deck := parts[0]
	var top := float(deck.up) + float(deck.height)
	var bridge := MeshInstance3D.new()
	bridge.name = "TrackBridge"
	bridge.position = Vector3(deck.east, top, -deck.north)
	bridge.rotation.y = -deg_to_rad(deck.heading_deg)
	if is_equal_approx(deck.width, 8.6) and is_equal_approx(deck.length, 3.44) \
			and is_equal_approx(deck.height, 0.18) and is_equal_approx(parts[1].height, 0.19):
		bridge.mesh = _structure_mesh("res://assets/landscape/track-structures/ClubBridge.glb")
	if bridge.mesh == null:
		# Edited layouts keep all three authored contact envelopes.
		var kit := MeshKit.new()
		var local := bridge.transform.affine_inverse()
		for part: Dictionary in parts:
			var centre := local * Vector3(part.east, part.up + 0.5 * part.height, -part.north)
			kit.box(Vector3(part.width, part.height, part.length), centre,
				Color.BLACK if part.part == "bridge_deck" else Color.YELLOW, true)
		bridge.mesh = kit.to_mesh(null)
	var finish := ShaderMaterial.new()
	finish.shader = load("res://vehicles/ground/track_bridge.gdshader")
	finish.set_shader_parameter("timber", load("res://assets/landscape/pilot-station/Wood050_1K-JPG_Color.jpg"))
	finish.set_shader_parameter("lane_half_width", float(track.lane_width_m) * 0.5)
	finish.set_shader_parameter("half_span", float(deck.width) * 0.5)
	bridge.material_override = finish
	root.add_child(bridge)


## Soft occlusion where the tyres and barriers press into the infield.
## One short-range batch in both views, independent of directional shadows.
static func _add_infield_contacts(root: Node3D, track: Dictionary, road: Callable) -> void:
	var kit := MeshKit.new()
	for item: Dictionary in TRACK.dressing(track):
		if str(item.id).begins_with("rc_track:wall:quarry_"): continue
		if item.part != "tyre_stack" and item.part != "barrier":
			continue
		var sample := _sample(road, item.east, item.north)
		if not _valid_height(sample) or _coverage(sample) > 0.0:
			continue
		# Place the scenery contact fan on the sampled grass instead of its
		# usual elevated scenery layer. Allow a soft fringe beyond the base.
		kit.xf.origin = Vector3(item.east, float(sample.height_m) + 0.004 - GroundFeatures.LIFT_SHADOW, -item.north)
		var extent := Vector3(item.width + 0.36, 0.0, item.length + 0.36)
		GroundFeatures.contact_shadow(kit, Transform3D.IDENTITY, extent, "pit_contact", Vector3.ZERO)
	if kit.is_empty():
		return
	var contacts := MeshInstance3D.new()
	contacts.name = "TrackInfieldContacts"
	contacts.mesh = kit.to_mesh(Scenery.shadow_material())
	contacts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contacts.visibility_range_end = FLIGHT_FINE_RANGE_M
	contacts.visibility_range_end_margin = 2.0
	root.add_child(contacts)


## Release only this cache's references; meshes still used by scenes remain valid.
static func clear_surface_cache() -> void:
	_surface_cache.clear()
	_surface_cache_order.clear()
	_surface_cache_geometry_bytes = 0


static func _dirt_mesh_for_key(track: Dictionary, road: Callable, step: float, cache_key: String,
		track_bands := false) -> ArrayMesh:
	var cacheable_key := not cache_key.is_empty() and cache_key.length() <= SURFACE_CACHE_MAX_KEY_CHARS
	if cacheable_key and _surface_cache.has(cache_key):
		_surface_cache_order.erase(cache_key)
		_surface_cache_order.append(cache_key)
		return _surface_cache[cache_key].mesh as ArrayMesh
	if cacheable_key:
		var stored := SurfaceStore.fetch("dirt", cache_key, SURFACE_SOURCES)
		var stored_bytes := _source_geometry_bytes(stored)
		if stored_bytes > 0:
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stored)
			_retain_surface(cache_key, mesh, stored_bytes)
			return mesh
	return _dirt_mesh(track, road, step, cache_key if cacheable_key else "", track_bands)


## Count the generated input arrays before upload. The source has float32 position/normal
## (12 bytes each), Color (16), and int32 indices (4). Godot may pack those differently and
## drivers can add allocations. Unexpected source attributes are not cached; if the builder
## gains blend shapes or LODs, update this accounting before retaining them too.
static func _source_geometry_bytes(arrays: Array) -> int:
	if arrays.size() != Mesh.ARRAY_MAX:
		return -1
	for index in arrays.size():
		if index not in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX] \
				and arrays[index] != null:
			return -1
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array \
			or not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array \
			or not arrays[Mesh.ARRAY_COLOR] is PackedColorArray \
			or not arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		return -1
	var vertices: int = arrays[Mesh.ARRAY_VERTEX].size()
	var indices: int = arrays[Mesh.ARRAY_INDEX].size()
	if vertices <= 0 or indices <= 0 or arrays[Mesh.ARRAY_NORMAL].size() != vertices \
			or arrays[Mesh.ARRAY_COLOR].size() != vertices:
		return -1
	return 40 * vertices + 4 * indices


static func _retain_surface(key: String, mesh: ArrayMesh, geometry_bytes: int) -> void:
	if key.is_empty() or key.length() > SURFACE_CACHE_MAX_KEY_CHARS or mesh == null:
		return
	if geometry_bytes < 0 or geometry_bytes > SURFACE_CACHE_MAX_GEOMETRY_BYTES:
		return
	if _surface_cache.has(key):
		_surface_cache_geometry_bytes -= int(_surface_cache[key].geometry_bytes)
		_surface_cache.erase(key)
		_surface_cache_order.erase(key)
	while _surface_cache_order.size() >= SURFACE_CACHE_MAX_ENTRIES \
			or _surface_cache_geometry_bytes + geometry_bytes > SURFACE_CACHE_MAX_GEOMETRY_BYTES:
		var oldest: String = _surface_cache_order.pop_front()
		_surface_cache_geometry_bytes -= int(_surface_cache[oldest].geometry_bytes)
		_surface_cache.erase(oldest)
	_surface_cache[key] = {mesh = mesh, geometry_bytes = geometry_bytes}
	_surface_cache_order.append(key)
	_surface_cache_geometry_bytes += geometry_bytes


static func _tunnel_parts(track: Dictionary) -> Dictionary:
	var parts := {}
	for wall: Dictionary in track.get("walls", []):
		if wall.get("id") in ["quarry_outer", "quarry_inner", "quarry_roof"]:
			parts[wall.id] = wall
	# Older or edited layouts may have independent walls. Only combine
	# matching piers and a roof that covers both of them.
	if parts.size() != 3: return {}
	var roof: Dictionary = parts.quarry_roof
	for pier: Dictionary in [parts.quarry_outer, parts.quarry_inner]:
		if pier.north_min_m != roof.north_min_m or pier.north_max_m != roof.north_max_m \
				or pier.top_up_m != roof.bottom_up_m:
			return {}
	if parts.quarry_outer.east_min_m != roof.east_min_m or parts.quarry_inner.east_max_m != roof.east_max_m:
		return {}
	return parts


## Only covered grid points become vertices, so the buffer holds no unused rows and the AABB is the dirt's own.
static func _dirt_mesh(track: Dictionary, road: Callable, step: float, cache_key: String = "",
		track_bands := false) -> ArrayMesh:
	var bounds := _bounds(track)
	var norths := _coordinates(bounds.north_min_m, bounds.north_max_m, step)
	var easts := _coordinates(bounds.east_min_m, bounds.east_max_m, step)
	var columns := easts.size()
	var remap := PackedInt32Array()
	remap.resize(norths.size() * columns)
	remap.fill(-1)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	# Reject only points outside all three support bands in TRACK.sample.
	# Precompute the column terms once. Keep the exact road sampler for every
	# candidate, including the shoulders of the access and technical lanes.
	var shoulder := float(track.shoulder_m)
	var radius := float(track.radius_m)
	var margin := float(track.lane_width_m) * 0.5 + shoulder
	var inner := maxf(0.0, radius - margin)
	var outer := radius + margin
	var technical := float(track.technical_width_m) * 0.5 + shoulder
	var access_reach := float(track.access.width_m) * 0.5 + shoulder
	var access_min := float(track.access.north_min_m) - shoulder
	var access_max := float(track.access.north_max_m) + shoulder
	var eight := TRACK.is_eight(track)
	var grass_slalom: bool = track.get("infield_line") == "grass_slalom"
	var length := float(track.half_straight_m)
	var sine := radius / length if eight else 0.0
	var cosine := sqrt(1.0 - sine * sine)
	# RCV-52: grassed relief joins the mesh although it carries no dirt coverage.
	var sculpted := TRACK.sculpted(track) and TRACK.is_eight(track)
	var mounds := _mound_cells(track, norths, easts) if sculpted else PackedByteArray()
	var turn_start := float(track.half_straight_m) - 2.0
	var lip := radius + float(track.lane_width_m) * 0.5
	var foot := lip + float(track.get("berm_back_m", 0.0))
	var columns_e := PackedFloat64Array()
	var end_squared := PackedFloat64Array()
	var access_column := PackedByteArray()
	for east in easts:
		var x := absf(east - float(track.center_east_m))
		columns_e.append(x)
		var excess := x - length if eight else maxf(0.0, x - length)
		end_squared.append(excess * excess)
		access_column.append(int(absf(east - float(track.access.east_m)) <= access_reach))
	for ni in range(norths.size()):
		var n := norths[ni] - float(track.center_north_m)
		var in_access := norths[ni] >= access_min and norths[ni] <= access_max
		var in_technical := absf(n) <= technical
		# An S-shaped pair of worn wheel paths skirts the eastern tyre stack
		# and slalom barrier. The grass retains its sampled height and grip.
		var trail_e := INF
		var trail_scale := 1.0
		var wear := 0.0
		if grass_slalom and absf(n) < radius:
			var phase := (n + 1.1) * 0.55
			trail_e = float(track.center_east_m) + length - 0.10 + 2.2 * sin(phase)
			var slope := 1.21 * cos(phase)
			trail_scale = 1.0 / sqrt(1.0 + slope * slope)
			wear = 1.0 - smoothstep(radius - 1.5, radius, absf(n))
		var low := inner * inner - n * n
		var high := outer * outer - n * n
		for ei in range(columns):
			var from_trail := absf(easts[ei] - trail_e) * trail_scale if wear > 0.0 else INF
			var raised := false
			if sculpted:
				raised = mounds[ni * columns + ei] == 1
				if not raised and columns_e[ei] > turn_start:
					# Distance across the outer embankment, on the tangent or on the arc.
					if columns_e[ei] * cosine + absf(n) * sine < length * cosine:
						var beyond := absf(n) * cosine - columns_e[ei] * sine + radius
						raised = beyond > lip and beyond < foot
					else:
						var squared := end_squared[ei] + n * n
						raised = squared > lip * lip and squared < foot * foot
			if track_bands and not raised and from_trail > 0.88 and not (in_access and access_column[ei]):
				if eight and columns_e[ei] * cosine + absf(n) * sine < length * cosine:
					if absf(absf(n) * cosine - columns_e[ei] * sine) > margin:
						continue
				elif (eight or not in_technical) and (end_squared[ei] < low or end_squared[ei] > high):
					continue
			var sample := _sample(road, easts[ei], norths[ni])
			var coverage := _coverage(sample)
			if from_trail < 0.88:
				var rut := 1.0 - smoothstep(0.045, 0.20, absf(from_trail - 0.245))
				var scuff := 1.0 - smoothstep(0.27, 0.88, from_trail)
				coverage = maxf(coverage, wear * (0.51 * scuff + 0.37 * rut))
			if (coverage <= 0.0001 and not raised) or not _valid_height(sample):
				continue
			remap[ni * columns + ei] = vertices.size()
			vertices.append(Vector3(easts[ei], float(sample.height_m) + 0.002, -norths[ni]))
			normals.append(_normal(sample))
			colors.append(_dirt_color(coverage))
	var indices := PackedInt32Array()
	# Each retained vertex starts at most one quad. Fill a single index
	# buffer rather than constructing a packed array for each pair of faces.
	indices.resize(vertices.size() * 6)
	var cursor := 0
	for ni in range(norths.size() - 1):
		for ei in range(columns - 1):
			var a := remap[ni * columns + ei]
			var b := remap[ni * columns + ei + 1]
			var c := remap[(ni + 1) * columns + ei]
			var d := remap[(ni + 1) * columns + ei + 1]
			if a < 0 or b < 0 or c < 0 or d < 0:
				continue
			# E grows toward +X while N grows toward -Z; use an upward-facing winding.
			# Split along the closest contour on the steep lip and approach
			# ramps. This reduces chord error without increasing the grid.
			var flip := track.has("east_lip_m") and absf(vertices[a].y - vertices[d].y) < absf(vertices[b].y - vertices[c].y)
			indices[cursor] = a
			indices[cursor + 1] = c
			indices[cursor + 2] = d if flip else b
			indices[cursor + 3] = b
			indices[cursor + 4] = a if flip else c
			indices[cursor + 5] = d
			cursor += 6
	indices.resize(cursor)
	if indices.is_empty():
		return null
	if sculpted:
		# A thin mound rim can hold single points that close no quad. Drop them from the buffer.
		var used := PackedInt32Array()
		used.resize(vertices.size())
		for index in indices: used[index] = 1
		var kept := 0
		for index in vertices.size():
			if used[index] == 0: continue
			vertices[kept] = vertices[index]
			normals[kept] = normals[index]
			colors[kept] = colors[index]
			used[index] = kept
			kept += 1
		for index in indices.size(): indices[index] = used[indices[index]]
		vertices.resize(kept)
		normals.resize(kept)
		colors.resize(kept)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var geometry_bytes := _source_geometry_bytes(arrays) if not cache_key.is_empty() else -1
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if not cache_key.is_empty():
		_retain_surface(cache_key, mesh, geometry_bytes)
		if geometry_bytes > 0:
			SurfaceStore.keep("dirt", cache_key, SURFACE_SOURCES, arrays)
	return mesh


## Grid points inside a mound, plus one step so its flat rim closes on the surrounding turf.
static func _mound_cells(track: Dictionary, norths: Array[float], easts: Array[float]) -> PackedByteArray:
	var cells := PackedByteArray()
	cells.resize(norths.size() * easts.size())
	var step_n := norths[1] - norths[0]
	var step_e := easts[1] - easts[0]
	var rim := maxf(step_n, step_e)
	for mound: Dictionary in track.get("mounds", []):
		var along := float(mound.along_m)
		var across := float(mound.across_m)
		var reach := along + rim
		for ni in range(maxi(0, ceili((mound.north_m - reach - norths[0]) / step_n)),
				mini(norths.size() - 1, floori((mound.north_m + reach - norths[0]) / step_n)) + 1):
			var dn := norths[ni] - float(mound.north_m)
			for ei in range(maxi(0, ceili((mound.east_m - reach - easts[0]) / step_e)),
					mini(easts.size() - 1, floori((mound.east_m + reach - easts[0]) / step_e)) + 1):
				var de := easts[ei] - float(mound.east_m)
				var a := (dn * float(mound.dir_north) + de * float(mound.dir_east)) / (along + rim)
				var b := (de * float(mound.dir_north) - dn * float(mound.dir_east)) / (across + rim)
				if a * a + b * b < 1.0:
					cells[ni * easts.size() + ei] = 1
	return cells


## Low-cost caster for the banks and hills. It holds only cells that stand clear of the field.
static func _add_relief_shadow(root: Node3D, track: Dictionary, road: Callable, cache_key: String) -> void:
	# Use the dirt surface's exact terrain key and lifetime.
	var entry: Dictionary = _surface_cache.get(cache_key, {})
	var mesh := entry.get("relief") as ArrayMesh
	if mesh == null:
		mesh = _relief_mesh(track, road, cache_key)
		if mesh == null:
			return
		if not entry.is_empty():
			var cost := 12 * mesh.surface_get_array_len(0) + 4 * mesh.surface_get_array_index_len(0)
			if _surface_cache_geometry_bytes + cost <= SURFACE_CACHE_MAX_GEOMETRY_BYTES:
				entry.relief = mesh
				entry.geometry_bytes += cost
				_surface_cache_geometry_bytes += cost
	var caster := MeshInstance3D.new()
	caster.name = "ReliefShadow"
	caster.mesh = mesh
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	caster.material_override = material
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	root.add_child(caster)


static func _relief_mesh(track: Dictionary, road: Callable, cache_key := "") -> ArrayMesh:
	var stored := SurfaceStore.fetch("relief", cache_key, SURFACE_SOURCES)
	if not stored.is_empty():
		var kept := ArrayMesh.new()
		kept.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stored)
		return kept
	var bounds := _bounds(track)
	var norths := _coordinates(bounds.north_min_m, bounds.north_max_m, SHADOW_GRID_STEP_M)
	var easts := _coordinates(bounds.east_min_m, bounds.east_max_m, SHADOW_GRID_STEP_M)
	var vertices := PackedVector3Array()
	var highest := PackedFloat32Array()
	for north in norths:
		for east in easts:
			var sample := _sample(road, east, north)
			var height := float(sample.height_m) if _valid_height(sample) else 0.0
			vertices.append(Vector3(east, height - SHADOW_SINK_M, -north))
			highest.append(height)
	var indices := PackedInt32Array()
	var columns := easts.size()
	# A chord across a hollow lies above the ground. Sink each point by its local curvature.
	for ni in range(1, norths.size() - 1):
		for ei in range(1, columns - 1):
			var at := ni * columns + ei
			var bend := 0.0
			for step: int in [1, columns, columns + 1, columns - 1]:
				bend = maxf(bend, absf(highest[at + step] - 2.0 * highest[at] + highest[at - step]))
			vertices[at].y -= 0.5 * bend
	for ni in range(norths.size() - 1):
		for ei in range(columns - 1):
			var a := ni * columns + ei
			var c := a + columns
			if minf(minf(highest[a], highest[a + 1]), minf(highest[c], highest[c + 1])) < 0.14:
				continue
			indices.append_array(PackedInt32Array([a, c, a + 1, a + 1, c, c + 1]))
	if indices.is_empty(): return null
	# Drop the unused grid points, so the caster's bounds stay tight.
	var new_index := {}
	var packed := PackedVector3Array()
	for i in indices.size():
		var old := indices[i]
		if not new_index.has(old):
			new_index[old] = packed.size()
			packed.append(vertices[old])
		indices[i] = new_index[old]
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = packed
	arrays[Mesh.ARRAY_INDEX] = indices
	SurfaceStore.keep("relief", cache_key, SURFACE_SOURCES, arrays)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _bounds(track: Dictionary) -> Dictionary:
	var cn := float(track.get("center_north_m", 45.0))
	var ce := float(track.get("center_east_m", 0.0))
	var radius := float(track.get("radius_m", 6.0))
	var half := float(track.get("half_straight_m", 12.0))
	var margin := float(track.get("lane_width_m", 3.2)) * 0.5 + float(track.get("shoulder_m", 1.2))
	var nmin := cn - radius - margin
	var nmax := cn + radius + margin
	var emin := ce - half - radius - margin
	var emax := ce + half + radius + margin
	var relief := TRACK.bounds_ne(track) if TRACK.sculpted(track) else PackedFloat64Array()
	var access: Variant = track.get("access", {})
	if typeof(access) == TYPE_DICTIONARY:
		nmin = minf(nmin, float(access.get("north_min_m", cn)) - margin)
		nmax = maxf(nmax, float(access.get("north_max_m", cn)) + margin)
		var ae := float(access.get("east_m", ce))
		var aw := float(access.get("width_m", 0.0)) * 0.5 + margin
		emin = minf(emin, ae - aw)
		emax = maxf(emax, ae + aw)
	var technical := float(track.get("technical_width_m", 3.8)) * 0.5 + float(track.get("shoulder_m", 1.2))
	nmin = minf(nmin, cn - technical)
	nmax = maxf(nmax, cn + technical)
	if not relief.is_empty():
		return {
			"north_min_m": maxf(20.0, minf(nmin, relief[0])),
			"north_max_m": maxf(nmax, relief[1]),
			"east_min_m": minf(emin, relief[2]),
			"east_max_m": maxf(emax, relief[3]),
		}
	return {
		"north_min_m": maxf(20.0, nmin),
		"north_max_m": minf(55.0, nmax),
		"east_min_m": maxf(-22.0, emin),
		"east_max_m": minf(22.0, emax),
	}


static func _coordinates(low: float, high: float, step: float = GRID_STEP_M) -> Array[float]:
	var result: Array[float] = []
	var segments := maxi(1, ceili((high - low) / step))
	for i in range(segments + 1):
		result.append(lerpf(low, high, float(i) / float(segments)))
	return result


static func _sample(road: Callable, east: float, north: float) -> Dictionary:
	var value: Variant = road.call(north, east)
	return value if typeof(value) == TYPE_DICTIONARY else {}


static func _valid_height(sample: Dictionary) -> bool:
	var value: Variant = sample.get("height_m")
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _coverage(sample: Dictionary) -> float:
	var value: Variant = sample.get("track_coverage", sample.get("coverage", 0.0))
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
		return 0.0
	return clampf(float(value), 0.0, 1.0)


static func _normal(sample: Dictionary) -> Vector3:
	var ned: Variant = sample.get("normal_ned")
	if not (ned is PackedFloat64Array or ned is PackedFloat32Array or ned is Array) or ned.size() < 3:
		return Vector3.UP
	var value := Vector3(float(ned[1]), -float(ned[2]), -float(ned[0]))
	return value.normalized() if value.length_squared() > 0.000001 else Vector3.UP


static func _dirt_color(coverage: float) -> Color:
	var blend := coverage * coverage * (3.0 - 2.0 * coverage)
	var color: Color = PALETTE.col("worn_grass").lerp(PALETTE.col("dirt"), blend)
	return Color(color.r, color.g, color.b, 1.0 - coverage)


static func _add_start_line(root: Node3D, track: Dictionary, road: Callable) -> void:
	var width := float(track.lane_width_m)
	var n := float(track.center_north_m) - float(track.radius_m)
	var e := float(track.center_east_m) - float(track.half_straight_m) + 1.5
	for i in range(8):
		var mark_n := n - width * 0.5 + (float(i) + 0.5) * width / 8.0
		var sample := _sample(road, e, mark_n)
		var mark := MeshInstance3D.new()
		var paint := PlaneMesh.new()
		paint.size = Vector2(0.27, width / 8.0 * 0.97)
		mark.mesh = paint
		mark.material_override = _mark_material(Color("#d4c9b1") if i % 2 == 0 else Color("#383b38"))
		mark.position = Vector3(e, float(sample.get("height_m", 0.0)) + 0.004, -mark_n)
		mark.name = "StartGrid%02d" % i
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mark)


static func _add_arrows(root: Node3D, track: Dictionary, road: Callable) -> void:
	var ce := float(track.center_east_m)
	var cn := float(track.center_north_m)
	var r := float(track.radius_m)
	var access: Dictionary = track.get("access", {})
	var ae := float(access.get("east_m", ce))
	for north in [25.5, 31.5, 36.0]:
		_add_arrow(root, road, ae, float(north), Vector2(0.0, -1.0), "AccessArrow")
	_add_arrow(root, road, ce + 2.8, cn - r, Vector2(1.0, 0.0), "SouthLoopArrow")
	_add_arrow(root, road, ce + float(track.half_straight_m) - 3.0, cn + r, Vector2(-1.0, 0.0), "NorthLoopArrow")


static func _add_arrow(root: Node3D, road: Callable, east: float, north: float, direction: Vector2, node_name: String) -> void:
	var heading := direction.normalized()
	var side := Vector2(-heading.y, heading.x)
	var shape: Array[Vector2] = [
		heading * 0.55, heading * 0.045 + side * 0.24, heading * 0.045 + side * 0.075,
		-heading * 0.40 + side * 0.075, -heading * 0.40 - side * 0.075,
		heading * 0.045 - side * 0.075, heading * 0.045 - side * 0.24,
	]
	var center := Vector2(east, -north)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var sample := _sample(road, east, north)
	vertices.append(Vector3(east, float(sample.get("height_m", 0.0)) + 0.016, -north))
	normals.append(_normal(sample))
	for offset in shape:
		var point := center + offset
		sample = _sample(road, point.x, -point.y)
		vertices.append(Vector3(point.x, float(sample.get("height_m", 0.0)) + 0.016, point.y))
		normals.append(_normal(sample))
	for i in range(shape.size()):
		indices.append_array(PackedInt32Array([0, i + 1, (i + 1) % shape.size() + 1]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var arrow_mesh := ArrayMesh.new()
	arrow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var arrow := MeshInstance3D.new()
	arrow.name = node_name
	arrow.mesh = arrow_mesh
	arrow.material_override = _mark_material(Color("#d4c9b1"))
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(arrow)


## The imported assets and cached barrier meshes are shared with the older course.
## Override only the new circuit's instances, retaining all three original maps.
static func _safety_paint(mesh: Mesh, concrete: bool, layer := -1) -> ShaderMaterial:
	if mesh.get_surface_count() != 1:
		return null
	var source := mesh.surface_get_material(0) as BaseMaterial3D
	if source == null or not source.albedo_texture or not source.normal_texture or not source.roughness_texture:
		return null
	var finish := ShaderMaterial.new()
	finish.shader = SAFETY_PAINT
	finish.set_shader_parameter("base_map", source.albedo_texture)
	finish.set_shader_parameter("normal_map", source.normal_texture)
	finish.set_shader_parameter("arm_map", source.roughness_texture)
	finish.set_shader_parameter("concrete", concrete)
	finish.set_shader_parameter("tyre_layer", float(layer))
	return finish


## Use the Blender gallery only when both piers and the slab still fit.
static func _add_tunnel(root: Node3D, walls: Array, ground: ShaderMaterial) -> void:
	var tunnel := MeshInstance3D.new()
	tunnel.name = "QuarryTunnel"
	var roof: Dictionary = walls[2]
	var length := float(roof.north_max_m) - float(roof.north_min_m)
	var width := float(roof.east_max_m) - float(roof.east_min_m)
	var half := 0.5 * length
	var soffit := float(roof.bottom_up_m)
	var depth := float(roof.top_up_m) - soffit
	tunnel.position = Vector3(roof.east_min_m + width * 0.5, 0.0, -roof.north_min_m - half)
	if ground != null:
		ground.set_shader_parameter("rc_tunnel", Vector4(tunnel.position.x, tunnel.position.z, width * 0.5, half))
	var stock := is_equal_approx(width, 5.46) and is_equal_approx(length, 6.0) \
		and is_equal_approx(soffit, 1.86) and is_equal_approx(depth, 0.3)
	for i in 2:
		var pier: Dictionary = walls[i]
		stock = stock and is_equal_approx(pier.bottom_up_m, -0.03) \
			and is_equal_approx(pier.east_max_m - pier.east_min_m, 0.42)
	if stock:
		tunnel.mesh = _structure_mesh("res://assets/landscape/track-structures/QuarryTunnel.glb")
	if tunnel.mesh == null:
		var kit := MeshKit.new()
		for wall: Dictionary in walls:
			var w := float(wall.east_max_m) - float(wall.east_min_m)
			var h := float(wall.top_up_m) - float(wall.bottom_up_m)
			var x := float(wall.east_min_m) + w * 0.5 - tunnel.position.x
			kit.box(Vector3(w, h, length), Vector3(x, wall.bottom_up_m + h * 0.5, 0),
				Color.GREEN if wall == roof else Color.BLACK, true)
		tunnel.mesh = kit.to_mesh(null)
	var material := ShaderMaterial.new()
	EXPOSURE.register() # before the tunnel lamps compile
	material.shader = load("res://vehicles/ground/track_tunnel.gdshader")
	material.set_shader_parameter("aggregate", load("res://assets/landscape/pilot-station/Concrete034_1K-JPG_Color.jpg"))
	material.set_shader_parameter("bounds", Vector3(width * 0.5, soffit, half))
	tunnel.material_override = material
	root.add_child(tunnel)


static func _add_walls(root: Node3D, track: Dictionary, gallery: Dictionary) -> void:
	var walls: Array = track.get("walls", [])
	for i in range(walls.size()):
		if typeof(walls[i]) != TYPE_DICTIONARY:
			continue
		var wall: Dictionary = walls[i]
		if gallery.has(wall.id): continue
		var nmin := float(wall.north_min_m)
		var nmax := float(wall.north_max_m)
		var emin := float(wall.east_min_m)
		var emax := float(wall.east_max_m)
		var bottom := float(wall.bottom_up_m)
		var top := float(wall.top_up_m)
		var size := Vector3(emax - emin, top - bottom, nmax - nmin)
		var barrier := MeshInstance3D.new()
		# Fit the CC0 barrier's actual vertices, including its worn edges and lifting
		# loops, to the physical box. Baked vertices keep get_aabb() exact as well.
		barrier.mesh = _fitted_barrier(size, i % 2 == 1)
		if TRACK.is_eight(track):
			barrier.material_override = _safety_paint(barrier.mesh, true)
		barrier.position = Vector3((emin + emax) * 0.5, (bottom + top) * 0.5, -(nmin + nmax) * 0.5)
		barrier.name = str(wall.get("id", "TrackWall"))
		root.add_child(barrier)


static func _add_tyre_stacks(root: Node3D, track: Dictionary, road: Callable) -> void:
	# Worn 0.6 m tyres sit beyond the road shoulder, not on the contact course.
	# CR-AUD-14: these stacks are solid for the car through the shared scenery world (RcTrack dressing), not here.
	var source := TRACK_TYRE.instantiate()
	var meshes := source.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		source.free()
		return
	var tyre_mesh := (meshes[0] as MeshInstance3D).mesh
	var finishes: Array[ShaderMaterial] = []
	var stacks := Node3D.new()
	stacks.name = "TrackTyreStacks"
	root.add_child(stacks)
	var placements := TRACK.tyre_stacks(track)
	for index in range(placements.size()):
		var placement: Dictionary = placements[index]
		var east := float(placement.east)
		var north := float(placement.north)
		var sample := _sample(road, east, north)
		if not _valid_height(sample):
			continue
		var stack := Node3D.new()
		stack.name = "OffCourseTyreStack%02d" % index
		stack.position = Vector3(east, float(sample.height_m), -north)
		stacks.add_child(stack)
		for layer in range(int(placement.count)):
			var tyre := MeshInstance3D.new()
			tyre.name = "WornTyre%02d" % layer
			tyre.mesh = tyre_mesh
			if TRACK.is_eight(track):
				if layer >= finishes.size():
					finishes.append(_safety_paint(tyre_mesh, false, layer))
				tyre.material_override = finishes[layer]
			tyre.rotation = Vector3(PI * 0.5, float(placement.yaw) + layer * 0.61, 0.0)
			tyre.position = Vector3(sin(float(layer) * 1.7) * 0.014,
				0.082237 + float(layer) * 0.165, cos(float(layer) * 1.3) * 0.012)
			stack.add_child(tyre)
	source.free()


static func _fitted_barrier(size: Vector3, turn_around: bool) -> ArrayMesh:
	var key := var_to_bytes([size, turn_around]).hex_encode()
	if _fitted_barriers.has(key):
		return _fitted_barriers[key]
	var asset := TRACK_BARRIER.instantiate()
	var instances := asset.find_children("*", "MeshInstance3D", true, false)
	if instances.is_empty():
		asset.free()
		return ArrayMesh.new()
	var instance := instances[0] as MeshInstance3D
	var source := instance.mesh
	var bounds := source.get_aabb()
	var along_x := size.x >= size.z
	var scales := Vector3(maxf(size.x, size.z) / bounds.size.x,
		size.y / bounds.size.y, minf(size.x, size.z) / bounds.size.z)
	var center := bounds.get_center()
	var fitted := ArrayMesh.new()
	for surface in range(source.get_surface_count()):
		var arrays := source.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		for vertex in range(positions.size()):
			var point := (positions[vertex] - center) * scales
			var normal := Vector3(normals[vertex].x / scales.x,
				normals[vertex].y / scales.y, normals[vertex].z / scales.z).normalized()
			if turn_around:
				point = Vector3(-point.x, point.y, -point.z)
				normal = Vector3(-normal.x, normal.y, -normal.z)
			if not along_x:
				point = Vector3(-point.z, point.y, point.x)
				normal = Vector3(-normal.z, normal.y, normal.x)
			positions[vertex] = point
			normals[vertex] = normal
			if tangents.size() == positions.size() * 4:
				var offset := vertex * 4
				var tangent := Vector3(tangents[offset] * scales.x,
					tangents[offset + 1] * scales.y, tangents[offset + 2] * scales.z)
				if turn_around:
					tangent = Vector3(-tangent.x, tangent.y, -tangent.z)
				if not along_x:
					tangent = Vector3(-tangent.z, tangent.y, tangent.x)
				tangent = (tangent - normal * normal.dot(tangent)).normalized()
				tangents[offset] = tangent.x
				tangents[offset + 1] = tangent.y
				tangents[offset + 2] = tangent.z
		arrays[Mesh.ARRAY_VERTEX] = positions
		arrays[Mesh.ARRAY_NORMAL] = normals
		if not tangents.is_empty():
			arrays[Mesh.ARRAY_TANGENT] = tangents
		# The fit keeps vertex order, so the importer's LOD index lists stay valid for the fitted vertices.
		fitted.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [],
			MeshLods.read_surface(source, surface))
		fitted.surface_set_material(surface, source.surface_get_material(surface))
	asset.free()
	_fitted_barriers[key] = fitted
	return fitted


## Flight profile: the start grid and every arrow as one mesh per pigment (two draws instead of thirteen).
## Same sampled vertices and pigments as _add_start_line and _add_arrows.
static func _add_merged_marks(root: Node3D, track: Dictionary, road: Callable) -> void:
	var light := SurfaceTool.new()
	var dark := SurfaceTool.new()
	light.begin(Mesh.PRIMITIVE_TRIANGLES)
	dark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := float(track.lane_width_m)
	var n := float(track.center_north_m) - float(track.radius_m)
	var e := float(track.center_east_m) - float(track.half_straight_m) + 1.5
	for i in range(8):
		var mark_n := n - width * 0.5 + (float(i) + 0.5) * width / 8.0
		var sample := _sample(road, e, mark_n)
		var y := float(sample.get("height_m", 0.0)) + 0.004
		var half := Vector2(0.27, width / 8.0 * 0.97) * 0.5
		var tool := light if i % 2 == 0 else dark
		var corners := [Vector3(e - half.x, y, -mark_n - half.y), Vector3(e + half.x, y, -mark_n - half.y),
			Vector3(e + half.x, y, -mark_n + half.y), Vector3(e - half.x, y, -mark_n + half.y)]
		for index: int in [0, 1, 2, 0, 2, 3]:
			tool.set_normal(Vector3.UP)
			tool.add_vertex(corners[index])
	var ce := float(track.center_east_m)
	var cn := float(track.center_north_m)
	var r := float(track.radius_m)
	var access: Dictionary = track.get("access", {})
	var ae := float(access.get("east_m", ce))
	var arrows: Array = []
	for north in [25.5, 31.5, 36.0]:
		arrows.append([ae, float(north), Vector2(0.0, -1.0)])
	arrows.append([ce + 2.8, cn - r, Vector2(1.0, 0.0)])
	arrows.append([ce + float(track.half_straight_m) - 3.0, cn + r, Vector2(-1.0, 0.0)])
	for arrow: Array in arrows:
		_append_arrow(light, road, float(arrow[0]), float(arrow[1]), arrow[2])
	for pair: Array in [[light, Color("#d4c9b1"), "TrackPaintLight"], [dark, Color("#383b38"), "TrackPaintDark"]]:
		var instance := MeshInstance3D.new()
		instance.name = str(pair[2])
		instance.mesh = (pair[0] as SurfaceTool).commit()
		instance.material_override = _mark_material(pair[1])
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(instance)


static func _append_arrow(tool: SurfaceTool, road: Callable, east: float, north: float, direction: Vector2) -> void:
	var heading := direction.normalized()
	var side := Vector2(-heading.y, heading.x)
	var shape: Array[Vector2] = [
		heading * 0.55, heading * 0.045 + side * 0.24, heading * 0.045 + side * 0.075,
		-heading * 0.40 + side * 0.075, -heading * 0.40 - side * 0.075,
		heading * 0.045 - side * 0.075, heading * 0.045 - side * 0.24,
	]
	var center := Vector2(east, -north)
	var sample := _sample(road, east, north)
	var hub := Vector3(east, float(sample.get("height_m", 0.0)) + 0.016, -north)
	var hub_normal := _normal(sample)
	var points: Array[Vector3] = []
	var point_normals: Array[Vector3] = []
	for offset in shape:
		var point := center + offset
		sample = _sample(road, point.x, -point.y)
		points.append(Vector3(point.x, float(sample.get("height_m", 0.0)) + 0.016, point.y))
		point_normals.append(_normal(sample))
	for i in range(shape.size()):
		var next := (i + 1) % shape.size()
		tool.set_normal(hub_normal)
		tool.add_vertex(hub)
		tool.set_normal(point_normals[i])
		tool.add_vertex(points[i])
		tool.set_normal(point_normals[next])
		tool.add_vertex(points[next])


## Flight profile: the eight worn tyres as one instanced draw per tyre surface, on the same placements.
static func _add_instanced_tyre_stacks(root: Node3D, track: Dictionary, road: Callable) -> void:
	var source := TRACK_TYRE.instantiate()
	var meshes := source.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		source.free()
		return
	var transforms: Array[Transform3D] = []
	var layers := PackedInt32Array()
	var painted := TRACK.is_eight(track)
	for placement: Dictionary in TRACK.tyre_stacks(track):
		var sample := _sample(road, float(placement.east), float(placement.north))
		if not _valid_height(sample):
			continue
		var base := Vector3(float(placement.east), float(sample.height_m), -float(placement.north))
		for layer in range(int(placement.count)):
			var basis := Basis.from_euler(Vector3(PI * 0.5, float(placement.yaw) + layer * 0.61, 0.0))
			var offset := Vector3(sin(float(layer) * 1.7) * 0.014, 0.082237 + float(layer) * 0.165,
				cos(float(layer) * 1.3) * 0.012)
			transforms.append(Transform3D(basis, base + offset))
			if painted:
				layers.append(layer)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = (meshes[0] as MeshInstance3D).mesh
	multimesh.use_custom_data = painted
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
		if painted:
			multimesh.set_instance_custom_data(index, Color(layers[index], 0.0, 0.0, 0.0))
	var instance := MultiMeshInstance3D.new()
	if painted:
		instance.material_override = _safety_paint(multimesh.mesh, false)
	instance.name = "TrackTyreStacks"
	instance.multimesh = multimesh
	root.add_child(instance)
	source.free()


## Flight profile: rivets, lenses, rails and fasteners (under FLIGHT_FINE_EXTENT_M) and the labels fade out with
## distance and cast no shadow; the larger props stop drawing where they fall below a few pixels at 1080p.
static func _apply_flight_ranges(root: Node3D) -> void:
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry.name == "DirtLoopSurface":
			continue
		var reach := FLIGHT_PROP_RANGE_M
		if geometry is Label3D:
			reach = FLIGHT_LABEL_RANGE_M
		elif geometry is MeshInstance3D and (geometry as MeshInstance3D).mesh != null \
				and _scaled_extent(geometry as MeshInstance3D) < FLIGHT_FINE_EXTENT_M:
			reach = FLIGHT_FINE_RANGE_M
		if reach < FLIGHT_PROP_RANGE_M:
			geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geometry.visibility_range_end = reach
		geometry.visibility_range_end_margin = reach * 0.1
		geometry.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


static func _scaled_extent(instance: MeshInstance3D) -> float:
	var size := instance.mesh.get_aabb().size
	var node: Node = instance
	var scale_factor := 1.0
	while node is Node3D:
		scale_factor *= (node as Node3D).scale.x
		node = node.get_parent()
	return maxf(size.x, maxf(size.y, size.z)) * scale_factor


static func _mark_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = MARK_PAINT
	material.set_shader_parameter("pigment", color)
	return material
