## LGT-43: soft contact on every renderer. A vehicle, a person or a parked aircraft hides part of the sky from the ground
## under it. Without that, everything floats as soon as clouds take the sun shadow away. This is missing light of the
## sky only: its strength is the sky's share of the light, so it is faint beside a sun shadow and full under overcast.
## Part of natural light (sky_light.gd); with it off nothing is built. Presentation only: it reads the drawn pose.
extends MeshInstance3D

const Atmosphere := preload("res://render/atmosphere.gd")
const Projected := preload("res://render/projected_shadow.gd")
const PropBreak := preload("res://render/crash/prop_break.gd")
const ParkedAircraft := preload("res://scenery/parked_aircraft.gd")
const Population := preload("res://scenery/population.gd")
const SHADER := preload("res://render/contact_patch.gdshader")

const PLATES := 10
const FEET := 4 # of the plates at most, for wheels and other small parts that stand on the ground
const CELLS := 28 # across the longer side of the plan view
const MESH_SAMPLES := 300 # triangles read per mesh; finer meshes are read in even steps
const STANDING := 0.8 # height of the plate that stands for a wheel, in half lengths of the wheel (estimate)
const LEVELS := 5 # heights tried for each plate
const LAYERS := 16 # of height in which a cell's area is counted
const UNDERSIDE := 0.25 # covered share of a cell, from below, that makes its underside: a strut does not hide the wing
const SOLID := 0.12 # smallest covered share of a cell that counts
const CLEARANCE_M := 0.012 # of the patch over the ground, like the other ground cues
const LOWEST_M := 0.004
## Light that reaches the ground from the vehicle's own underside instead of the hidden sky (estimate).
const DEPTH := 0.9
## High also darkens contacts in screen space, from the same missing light (estimate).
const BESIDE_SSAO := 0.6
## Above this many times its own size a vehicle hides less than 2% of the sky from any point below.
const FADE_SIZES := 2.0

var vehicle: Node3D
var ground := Callable() ## render x, z -> terrain y; invalid means level ground at 0
var plates: Array[Dictionary] = []
var _size := 1.0
var _drawn := []
var _baked := false # one mesh for things that do not move, with no vehicle to follow

static var _share := 0.0
static var _share_frame := -1000


## Follow `model` (nose -Z, up +Y). Returns null while natural light is off.
static func follow(parent: Node, model: Node3D, ground_height := Callable()) -> MeshInstance3D:
	if not Atmosphere.SkyLight.enabled:
		return null
	var patch := new()
	patch.name = "ContactPatch"
	patch.process_priority = 101 # after the owner drew this frame's pose
	patch._make(1.0)
	patch.ground = ground_height
	parent.add_child(patch)
	patch.set_vehicle(model)
	return patch


## The one patch of `host`, whose shadow has just been bound to `model`. `host` may offer `_ground_height(x, z)`.
static func bind(host: Node, model: Node3D, ground_height := Callable()) -> void:
	if host == null or model == null or not Atmosphere.SkyLight.enabled:
		return
	var patch := host.get_node_or_null(^"ContactPatch")
	if patch == null:
		if not ground_height.is_valid() and host.has_method(&"_ground_height"):
			ground_height = Callable(host, &"_ground_height")
		follow(host, model, ground_height)
	elif patch.vehicle != model: # a new covering keeps the shape
		patch.set_vehicle(model)


## One mesh for everything on the field that does not move: people, cars and parked aircraft. The hidden share is
## worked out here once and kept in the vertices. Null while natural light is off or nothing stands there.
static func attach_field(field_node: Node3D) -> MeshInstance3D:
	var scenery := field_node.get_node_or_null("Scenery") as Node3D
	if not Atmosphere.SkyLight.enabled or scenery == null:
		return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	var population := scenery.get_node_or_null("Population")
	var seen := {}
	for batch: Node in population.get_children() if population != null else []:
		var pose := str(batch.get_meta("source_asset", ""))
		for placement: Dictionary in batch.get_meta("placements", []):
			var place: Transform3D = placement.transform
			if seen.has(place.origin):
				continue # another part of the same car or person
			seen[place.origin] = true
			var size: Vector3 = placement.size
			_add(surface, place, _person() if pose in Population.HUMAN_POSES else _car(size))
			count += 1
	var parked := scenery.get_node_or_null("ParkedAircraft")
	for batch: Node in parked.get_children() if parked != null else []:
		var multimesh := (batch as MultiMeshInstance3D).multimesh if batch is MultiMeshInstance3D else null
		if multimesh == null or multimesh.mesh == null:
			continue
		var parts: Array[Dictionary] = [{mesh = multimesh.mesh, to_model = Transform3D.IDENTITY}]
		var shape := plates_from(parts)
		for placement: Dictionary in batch.get_meta("placements", []):
			_add(surface, ParkedAircraft.transform_for(placement), shape)
			count += 1
	if count == 0:
		return null
	var patch := new()
	patch.name = "ContactPatches"
	patch._make(1.0)
	patch._baked = true
	patch.mesh = surface.commit()
	patch.set_meta("contacts", count)
	field_node.add_child(patch)
	return patch


## Estimates: shoulders, and the legs.
static func _person() -> Array[Dictionary]:
	return [{centre = Vector3(0.0, 0.85, 0.0), half = Vector2(0.23, 0.13), solid = 0.9},
		{centre = Vector3(0.0, 0.12, 0.0), half = Vector2(0.17, 0.13), solid = 0.7}]


## Estimates: a floor 0.18 m up, and four tyres.
static func _car(size: Vector3) -> Array[Dictionary]:
	var half := Vector2(size.x, size.z) * 0.5
	var out: Array[Dictionary] = [{centre = Vector3(0.0, 0.18, 0.0), half = half * 0.95, solid = 1.0}]
	var long_x := half.x > half.y
	for side: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var at := side * half * (Vector2(0.62, 0.85) if long_x else Vector2(0.85, 0.62))
		out.append({centre = Vector3(at.x, 0.1, at.y), half = Vector2(0.14, 0.1) if long_x else Vector2(0.1, 0.14), solid = 1.0})
	return out


## A level grid at the thing's foot with the hidden share at each point.
static func _add(surface: SurfaceTool, place: Transform3D, shape: Array[Dictionary]) -> void:
	const HALF := 8
	var reach := Vector2.ZERO
	for plate: Dictionary in shape:
		var centre: Vector3 = plate.centre
		reach = reach.max(Vector2(absf(centre.x), absf(centre.z)) + (plate.half as Vector2) + Vector2.ONE * (0.12 + 1.2 * minf(centre.y, 0.5)))
	var points := PackedVector3Array()
	var shares := PackedFloat32Array()
	for j in range(-HALF, HALF + 1):
		for i in range(-HALF, HALF + 1):
			var at := Vector2(i, j) / HALF * reach
			var edge := maxf(absf(i), absf(j)) / HALF
			points.append(place * Vector3(at.x, CLEARANCE_M, at.y))
			shares.append(hidden(shape, at) * (1.0 - smoothstep(0.7, 1.0, edge)))
	var row := HALF * 2 + 1
	for j in HALF * 2:
		for i in HALF * 2:
			var n := j * row + i
			if maxf(maxf(shares[n], shares[n + 1]), maxf(shares[n + row], shares[n + row + 1])) < 0.004:
				continue
			for k: int in [n, n + 1, n + row, n + 1, n + row + 1, n + row]:
				surface.set_color(Color(0.0, 0.0, 0.0, shares[k]))
				surface.add_vertex(points[k])


func set_vehicle(model: Node3D) -> void:
	vehicle = model
	plates = plates_of(model)
	_drawn = []
	_size = 0.1
	for plate: Dictionary in plates:
		var centre: Vector3 = plate.centre
		var half: Vector2 = plate.half
		_size = maxf(_size, maxf(absf(centre.x) + half.x, absf(centre.z) + half.y))
	visible = false


func _make(side: float) -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * side
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material_override = material


func _process(_delta: float) -> void:
	if _baked:
		_set_strength()
		return
	if not is_instance_valid(vehicle) or plates.is_empty() or not Atmosphere.natural_light() \
			or not vehicle.is_inside_tree() or not vehicle.is_visible_in_tree():
		visible = false
		return
	var pose := vehicle.global_transform
	var scale_now := pose.basis.y.length()
	var here := _ground_at(pose.origin.x, pose.origin.z)
	var fade := 1.0 - smoothstep(FADE_SIZES * 0.5, FADE_SIZES, (pose.origin.y - here) / (_size * scale_now))
	visible = fade > 0.0
	if not visible:
		return
	_set_strength(fade)
	if _drawn == [pose, here]:
		return # parked
	_drawn = [pose, here]
	_place(pose, here, _size * scale_now)


## The patch lies on the ground's slope below the vehicle; each plate keeps its own height over that plane.
func _place(pose: Transform3D, here: float, size: float) -> void:
	var step := size * 0.5
	var x := Vector3(step, _ground_at(pose.origin.x + step, pose.origin.z) - here, 0.0).normalized()
	var z := Vector3(0.0, _ground_at(pose.origin.x, pose.origin.z + step) - here, step).normalized()
	var up := z.cross(x).normalized()
	z = x.cross(up)
	global_transform = Transform3D(Basis(x, up, z), Vector3(pose.origin.x, here, pose.origin.z) + up * CLEARANCE_M)
	var local := global_transform.affine_inverse() * pose
	var along := Vector2(local.basis.x.x, local.basis.x.z)
	if along.length_squared() < 0.25 * local.basis.y.length_squared(): # on a wing tip: take the heading from the tail
		along = Vector2(local.basis.z.z, -local.basis.z.x)
	along = along.normalized() if along.length_squared() > 1.0e-8 else Vector2.RIGHT
	var across := Vector2(-along.y, along.x)
	var areas := PackedVector4Array()
	var lifts := PackedVector2Array()
	var reach := size
	for plate: Dictionary in plates:
		var centre := local * (plate.centre as Vector3)
		var half: Vector2 = plate.half
		var side := Vector2(local.basis.x.x, local.basis.x.z) * half.x
		var back := Vector2(local.basis.z.x, local.basis.z.z) * half.y
		areas.append(Vector4(centre.x, centre.z, absf(side.dot(along)) + absf(back.dot(along)) + 1.0e-3,
			absf(side.dot(across)) + absf(back.dot(across)) + 1.0e-3))
		lifts.append(Vector2(maxf(centre.y + CLEARANCE_M, LOWEST_M), plate.solid))
		reach = maxf(reach, maxf(absf(centre.x), absf(centre.z)) + maxf(half.x, half.y) + 1.5 * centre.y)
	areas.resize(PLATES)
	lifts.resize(PLATES)
	var material := material_override as ShaderMaterial
	material.set_shader_parameter(&"count", plates.size())
	material.set_shader_parameter(&"plate", areas)
	material.set_shader_parameter(&"lift", lifts)
	material.set_shader_parameter(&"heading", along)
	material.set_shader_parameter(&"reach", reach)
	custom_aabb = AABB(Vector3(-reach, -0.05, -reach), Vector3(2.0 * reach, 0.1, 2.0 * reach))


func _ground_at(x: float, z: float) -> float:
	var y: float = ground.call(x, z) if ground.is_valid() else 0.0
	return y if is_finite(y) else 0.0


func _set_strength(fade := 1.0) -> void:
	var material := material_override as ShaderMaterial
	var strength := snappedf(sky_share() * fade, 0.002)
	if material.get_shader_parameter(&"strength") != strength:
		material.set_shader_parameter(&"strength", strength)
	# Visibility can change while a parked model and its share of skylight stay fixed.
	var beta := Atmosphere.visual_beta()
	if material.get_shader_parameter(&"beta") != beta:
		material.set_shader_parameter(&"beta", beta)


## How dark a point becomes when it loses all of the sky: the sky's share of the light on level ground, refreshed a few
## times a second. At night the lamps, which are not counted here, give most of the light, so it fades out with dusk.
static func sky_share() -> float:
	var frame := Engine.get_process_frames()
	if frame - _share_frame < 10 and _share_frame <= frame:
		return _share
	_share_frame = frame
	_share = 0.0
	if Atmosphere.natural_light():
		var fill := Atmosphere.natural_fill().dot(Atmosphere.Daylight.LUMA)
		var direct := Atmosphere.sun_linear().dot(Atmosphere.Daylight.LUMA) / (PI * Atmosphere.shadow_blend()) \
			* maxf(Atmosphere.sun_direction().y, 0.0)
		var sun := float(Atmosphere.state.get("sun_elevation_deg", 45.0))
		_share = DEPTH * fill / maxf(fill + direct, 1.0e-12) * lerpf(0.3, 1.0, smoothstep(-8.0, -3.0, sun))
		if RenderingServer.get_current_rendering_method() == "forward_plus":
			_share *= BESIDE_SSAO
	return _share


## The hidden share of the sky at `at` (x, z from the plates' origin), as the shader draws it.
static func hidden(from_plates: Array[Dictionary], at: Vector2) -> float:
	var open := 1.0
	for plate: Dictionary in from_plates:
		var centre: Vector3 = plate.centre
		var half: Vector2 = plate.half
		var h := maxf(centre.y, LOWEST_M)
		var low := (Vector2(centre.x, centre.z) - half - at) / h
		var high := (Vector2(centre.x, centre.z) + half - at) / h
		open *= 1.0 - float(plate.solid) * clampf(_corner(high.x, high.y) - _corner(low.x, high.y)
			- _corner(high.x, low.y) + _corner(low.x, low.y), 0.0, 1.0)
	return 1.0 - open


static func _corner(x: float, y: float) -> float:
	var a := 1.0 / sqrt(1.0 + x * x)
	var b := 1.0 / sqrt(1.0 + y * y)
	return (x * a * atan(y * a) + y * b * atan(x * b)) / TAU


## A model seen from below as a few level plates {centre, half, solid}, in the model's own frame.
static func plates_of(model: Node3D) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	for entry: Dictionary in Projected.mesh_entries(model):
		var instance := entry.instance as MeshInstance3D
		# These static plates already include the intact blades. Never bake their replacement on top.
		if instance.has_meta(PropBreak.STUBS_META) and bool(instance.get_meta(Projected.ROTOR_META, false)):
			continue
		parts.append({mesh = instance.mesh, to_model = entry.to_model})
	return plates_from(parts)


## The same for meshes, each {mesh, to_model}. It reads the vertices: Mesh.get_faces() also builds a collision tree.
static func plates_from(parts: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var box := AABB()
	var found := false
	for part: Dictionary in parts:
		var bounds: AABB = (part.to_model as Transform3D) * (part.mesh as Mesh).get_aabb()
		box = box.merge(bounds) if found else bounds
		found = true
	if not found or maxf(box.size.x, box.size.z) <= 0.0:
		return out
	var cell := maxf(box.size.x, box.size.z) / CELLS
	var wide := clampi(ceili(box.size.x / cell), 1, CELLS)
	var deep := clampi(ceili(box.size.z / cell), 1, CELLS)
	var area := PackedFloat32Array() # plan area by cell and layer of height, and the same times the height
	var moment := PackedFloat32Array()
	area.resize(wide * deep * LAYERS)
	moment.resize(wide * deep * LAYERS)
	for part: Dictionary in parts:
		_read(part.mesh, part.to_model, box, cell, wide, deep, area, moment)
	var cover := PackedFloat32Array()
	var low := PackedFloat32Array()
	for n in wide * deep:
		var sum := 0.0
		var height := INF
		for k in range(n * LAYERS, (n + 1) * LAYERS):
			if area[k] > 0.0 and (sum < UNDERSIDE * cell * cell or height == INF):
				height = moment[k] / area[k]
			sum += area[k]
		cover.append(minf(sum / (cell * cell), 1.0))
		low.append(height)
	for foot: Rect2i in _feet(cover, low, wide, deep, box.position.y + 1.5 * cell):
		var half := Vector2(foot.size) * cell * 0.5
		var middle := Vector2(foot.position) * cell + half
		# A wheel is about as tall as it is long, so it also hides sky from the ground beside it.
		out.append({centre = Vector3(box.position.x + middle.x, box.position.y + STANDING * maxf(half.x, half.y), box.position.z + middle.y),
			half = half, solid = 1.0})
	while out.size() < PLATES:
		var best := _next_plate(cover, low, wide, deep, cell, box.position.y)
		if best.is_empty():
			break
		var spot: Rect2i = best.cells
		for z in range(spot.position.y, spot.end.y):
			for x in range(spot.position.x, spot.end.x):
				cover[z * wide + x] = 0.0
		var centre := Vector2(spot.position) + Vector2(spot.size) * 0.5
		out.append({centre = Vector3(box.position.x + centre.x * cell, best.height, box.position.z + centre.y * cell),
			half = Vector2(spot.size) * cell * 0.5, solid = best.solid})
	return out


static func _read(source: Mesh, to_model: Transform3D, box: AABB, cell: float, wide: int, deep: int,
		area: PackedFloat32Array, moment: PackedFloat32Array) -> void:
	for surface in source.get_surface_count():
		if source is ArrayMesh and (source as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := source.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var order := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			order = arrays[Mesh.ARRAY_INDEX]
		var indexed := not order.is_empty()
		var corners := order.size() if indexed else points.size()
		var stride := maxi(ceili(corners / 3.0 / MESH_SAMPLES), 1)
		for i in range(0, corners - 2, stride * 3):
			var a := to_model * points[order[i] if indexed else i]
			var b := to_model * points[order[i + 1] if indexed else i + 1]
			var c := to_model * points[order[i + 2] if indexed else i + 2]
			_spread(a, b, c, stride, box, cell, wide, deep, area, moment)


## Add a triangle's plan area to the cells it covers. A closed body shows every point twice, once from below.
static func _spread(a: Vector3, b: Vector3, c: Vector3, stride: int, box: AABB, cell: float, wide: int, deep: int,
		area: PackedFloat32Array, moment: PackedFloat32Array) -> void:
	var plan := 0.5 * absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x))
	if plan <= 0.0:
		return
	var longest := maxf(maxf(absf(b.x - a.x), absf(c.x - a.x)), maxf(absf(b.z - a.z), absf(c.z - a.z)))
	var points := 1 if longest < cell * 0.5 else clampi(ceili(12.0 * plan / (cell * cell)), 4, 600)
	var share := 0.5 * plan * stride / points
	for i in points:
		var u := fposmod(0.5 + 0.754877666 * i, 1.0) if points > 1 else 1.0 / 3.0
		var v := fposmod(0.5 + 0.569840291 * i, 1.0) if points > 1 else 1.0 / 3.0
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		var p := a + (b - a) * u + (c - a) * v - box.position
		var n := clampi(int(p.z / cell), 0, deep - 1) * wide + clampi(int(p.x / cell), 0, wide - 1)
		n = n * LAYERS + clampi(int(p.y / maxf(box.size.y, 1.0e-6) * LAYERS), 0, LAYERS - 1)
		area[n] += share
		moment[n] += share * (p.y + box.position.y)


## Small separate groups of cells that reach down to `reach`, largest first. Their cells are taken out of `cover`.
static func _feet(cover: PackedFloat32Array, low: PackedFloat32Array, wide: int, deep: int, reach: float) -> Array[Rect2i]:
	var found: Array[Rect2i] = []
	var groups: Array[PackedInt32Array] = []
	var seen := PackedByteArray()
	seen.resize(cover.size())
	for start in cover.size():
		if seen[start] or cover[start] <= SOLID or low[start] > reach:
			continue
		var group := PackedInt32Array([start])
		var spot := Rect2i(start % wide, start / wide, 1, 1)
		seen[start] = 1
		var next := 0
		while next < group.size():
			var at := Vector2i(group[next] % wide, group[next] / wide)
			next += 1
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var to := at + step
				var n := to.y * wide + to.x
				if to.x < 0 or to.y < 0 or to.x >= wide or to.y >= deep or seen[n] or cover[n] <= SOLID or low[n] > reach:
					continue
				seen[n] = 1
				group.append(n)
				spot = spot.merge(Rect2i(to, Vector2i.ONE))
		if maxi(spot.size.x, spot.size.y) <= maxi(wide, deep) * 0.3: # larger: it lies on its belly, or on skids
			found.append(spot)
			groups.append(group)
	var order := range(found.size())
	order.sort_custom(func(a: int, b: int) -> bool: return groups[a].size() > groups[b].size())
	var out: Array[Rect2i] = []
	for index: int in order.slice(0, FEET):
		out.append(found[index])
		for n: int in groups[index]:
			cover[n] = 0.0
	return out


## The rectangle of cells at one height that matters most on the ground.
static func _next_plate(cover: PackedFloat32Array, low: PackedFloat32Array, wide: int, deep: int, cell: float,
		foot: float) -> Dictionary:
	var heights := PackedFloat32Array()
	for n in cover.size():
		if cover[n] > SOLID:
			heights.append(low[n])
	if heights.is_empty():
		return {}
	heights.sort()
	var best := {}
	var most := 0.0
	for level in LEVELS:
		var height := heights[int((heights.size() - 1) * float(level) / (LEVELS - 1))]
		var slack := maxf(0.75 * cell, 0.3 * (height - foot))
		var spot := _largest(cover, low, wide, deep, height - slack, height + slack)
		if spot.size.x == 0:
			continue
		var solid := 0.0
		var sum := 0.0
		for z in range(spot.position.y, spot.end.y):
			for x in range(spot.position.x, spot.end.x):
				solid += cover[z * wide + x]
				sum += low[z * wide + x] * cover[z * wide + x]
		var mean := sum / solid
		solid /= spot.get_area()
		var half := Vector2(spot.size) * cell * 0.5
		var under := maxf(mean - foot, LOWEST_M)
		var depth := solid * _corner(half.x / under, half.y / under)
		var weight := half.x * half.y * sqrt(depth) # the light lost, and how dark it gets
		if weight > most:
			most = weight
			best = {cells = spot, height = mean, solid = solid}
	return best


## Largest rectangle of covered cells whose lowest points lie between two heights (stack of column heights).
static func _largest(cover: PackedFloat32Array, low: PackedFloat32Array, wide: int, deep: int, from: float, to: float) -> Rect2i:
	var best := Rect2i()
	var tall := PackedInt32Array()
	tall.resize(wide + 1)
	for z in deep:
		var stack := PackedInt32Array()
		for x in wide + 1:
			var n := z * wide + x
			tall[x] = tall[x] + 1 if x < wide and cover[n] > SOLID and low[n] >= from and low[n] <= to else 0
			while not stack.is_empty() and tall[stack[-1]] >= tall[x]:
				var height := tall[stack[-1]]
				stack.remove_at(stack.size() - 1)
				var left := stack[-1] + 1 if not stack.is_empty() else 0
				if height * (x - left) > best.get_area():
					best = Rect2i(left, z - height + 1, x - left, height)
			stack.append(x)
	return best
