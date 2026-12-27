## SC-26: draws the club's own land (scenery/club_property.gd): hedges, fences, gates, the lane, the near fields, the
## power line and the road sign. Trees and bales go through the scenery builder. Render only.
## Every quality shows every solid; the quality sets how far the separate leaves, grass and wires reach. All of it is
## merged or instanced in cells at build time, with no work per frame.
extends RefCounted

const Property := preload("res://scenery/club_property.gd")
const FenceParts := preload("res://scenery/fence_parts.gd")
const HedgeKit := preload("res://render/property/hedge_kit.gd")
const Meadow := preload("res://render/property/meadow.gd")
const MeshKit := preload("res://scenery/mesh_kit.gd")
const Palette := preload("res://scenery/palette.gd")
const Prefabs := preload("res://scenery/prefabs.gd")
const DamageBatches := preload("res://scenery/damage_batches.gd")
const Countryside := preload("res://render/landscape_upgrade/countryside.gd")
const GrassMask := preload("res://render/landscape_upgrade/scenery_grass_mask.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Scenery := preload("res://scenery/scenery.gd")

const SHADERS := "res://render/property/"
const GROUND := "res://assets/landscape/rc-ground/"
const WOOD := "res://assets/landscape/flightline/weathered_rails_color.jpg"
const GRAVEL := "res://assets/landscape/airfield_detail/river_small_rocks/river_small_rocks_Diffuse_2k.jpg"
const FENCE_CELL_M := 128.0
const STRIP_CELL_M := 320.0
## How far posts and wires show (m).
const POST_RANGE_M := {"low": 260.0, "balanced": 400.0, "high": 560.0}
const WIRE_RANGE_M := {"low": 40.0, "balanced": 80.0, "high": 130.0}
const NET_BOTTOM_M := 0.03
const NET_TOP_M := 0.88
const WIRE_TOP_M := 1.20
const POLE_H := 7.9
const LANE_LIFT_M := 0.035
const MARGIN_LIFT_M := 0.028
const FIELD_LIFT_M := 0.022
const FIELD_STEP_M := 24.0
## Uncut grass beside a hedge (m), beyond its own half width.
const HEDGE_MARGIN_M := 1.9
## Ragged edge that a strip may add outside its half width (m).
const FRAY_M := 1.1
## Uncut grass along a fence that has no hedge or meadow beside it (m), and the worn ground on each side of a gateway.
const FENCE_MARGIN_M := {"rail": 1.0, "stock": 0.7}
const TRACK_M := 9.0
## Cover -> kind in countryside_surface.gdshader (tools/scenery/bake_countryside.py KINDS).
const COVERS := {"crop": 0, "soil": 1, "wheat": 0, "maize": 6, "pasture": 7, "stubble": 8, "wheat_harvest": 9}

static var _shapes := {}


## The property's node, or null (with a warning) when its data is refused. `material`: the countryside's, if it stands.
static func build(installed: Dictionary, quality: String, lighting: Dictionary, material: ShaderMaterial = null) -> Node3D:
	if installed.is_empty():
		return null
	var loaded := Property.load_version(int(installed.version))
	if not loaded.ok:
		push_warning("Club property not drawn: " + "; ".join(loaded.errors))
		return null
	ShaderClock.register()
	var property: Dictionary = loaded.property
	var root := Node3D.new()
	root.name = "ClubProperty"
	_fields(root, property, lighting, material)
	_ground_strips(root, property)
	root.add_child(Meadow.build(property.meadow, quality, load(GROUND + "dirt-albedo.jpg"), load(GROUND + "grass-albedo.jpg")))
	root.add_child(_hedges(property, quality))
	_fences(root, property, quality)
	return root


## Kept clear of the runway meadow and the near grass: the lane.
static func grass_exclusions(installed: Dictionary) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var loaded: Dictionary = Property.load_version(int(installed.version)) if not installed.is_empty() else {ok = false}
	if not loaded.ok:
		return records
	var lane: Array = loaded.property.lane
	for i in lane.size() - 1:
		var a := Vector2(lane[i][0], lane[i][1])
		var b := Vector2(lane[i + 1][0], lane[i + 1][1])
		if a.length() > 260.0:
			break
		var side := (b - a).normalized().orthogonal() * float(lane[i][2])
		records.append(GrassMask._record("property-lane-%03d" % i, "property", PackedVector2Array([a - side, b - side, b + side, a + side])))
	return records


static func _render(point: Vector2, up := 0.0) -> Vector3:
	return Vector3(point.y, up, -point.x)


# ---------------- hedges ----------------

static func _hedges(property: Dictionary, quality: String) -> Node3D:
	var kit := HedgeKit.new(quality)
	for hedge: Dictionary in property.hedges:
		kit.add_hedge(hedge)
	for hedge: Dictionary in property.outer_hedges:
		kit.add_outer(hedge)
	for shrub: Dictionary in property.shrubs:
		kit.add_shrub(shrub)
	for fence: Dictionary in property.fences:
		if _bare(property, fence):
			kit.add_verge(fence.points)
	for verge: Dictionary in property.verges:
		if verge.kind == "tall":
			kit.add_verge(verge.points)
	var node := kit.finish()
	node.set_meta("stats", kit.stats)
	return node


## Does this fence stand by itself in short grass? The stock fences of the boundary share the hedge's margin and the meadow.
static func _bare(property: Dictionary, fence: Dictionary) -> bool:
	var middle: Vector2 = fence.points[0].lerp(fence.points[1], 0.5)
	return fence.style == "rail" or Meadow.distance(property.meadow, middle) < -1.0


# ---------------- fences, gates and poles ----------------

static func _fences(root: Node3D, property: Dictionary, quality: String) -> void:
	var timber := {}
	var wires := {}
	var lines := {}
	for fence: Dictionary in property.fences:
		_pieces(timber, wires, "property-fence-" + str(fence.id), fence.points, Property.CONTACT_STYLE[fence.style], Property.seed_of(fence.id))
	for gate: Dictionary in property.gates:
		_pieces(timber, wires, "property-gate-" + str(gate.id), Property.gate_line(gate), "gate_" + str(gate.style), 0)
	_pieces(lines, wires, "property-line", property.poles, "power", 0)
	for index: int in property.poles.size():
		_pole(_kit(timber, property.poles[index]), property.poles, index)
	var wood := ShaderMaterial.new()
	wood.shader = load(SHADERS + "timber.gdshader")
	wood.set_shader_parameter("wood", load(WOOD))
	var wire := ShaderMaterial.new()
	wire.shader = load(SHADERS + "wire.gdshader")
	for cell: Vector2i in timber:
		_cell_node(root, timber[cell], wood, "Fences", cell, POST_RANGE_M.get(quality, POST_RANGE_M.high))
	var conductor := ShaderMaterial.new()
	conductor.shader = load(SHADERS + "line.gdshader")
	for cell: Vector2i in lines:
		var node := _cell_node(root, lines[cell], conductor, "PowerLine", cell, POST_RANGE_M.get(quality, POST_RANGE_M.high))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin = 0.5 # the shader widens a distant wire to a pixel
	for cell: Vector2i in wires:
		var node := _cell_node(root, wires[cell], wire, "Wires", cell, WIRE_RANGE_M.get(quality, WIRE_RANGE_M.high))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var board := MeshKit.new()
	var sign: Dictionary = property.sign
	board.xf = Transform3D(Basis(Vector3.UP, -deg_to_rad(sign.heading_deg)), _render(Vector2(sign.north_m, sign.east_m)))
	Prefabs.build("club_sign", board, 1, "temperate")
	board.tag_damage(0, "prop:property-sign:00")
	_cell_node(root, board, Scenery.opaque_material(), "RoadSign", Vector2i.ZERO, POST_RANGE_M.high)


static func _cell_node(root: Node3D, kit: MeshKit, material: Material, label: String, cell: Vector2i, reach: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "%s_%d_%d" % [label, cell.x, cell.y]
	node.mesh = kit.to_mesh(material)
	node.visibility_range_end = reach + 0.5 * FENCE_CELL_M
	DamageBatches.capture(node, kit.damage_ranges)
	root.add_child(node)
	return node


static func _kit(cells: Dictionary, at: Vector2) -> MeshKit:
	var cell := Vector2i((at / FENCE_CELL_M).floor())
	if not cells.has(cell):
		cells[cell] = MeshKit.new()
	return cells[cell]


static func _pieces(timber: Dictionary, wires: Dictionary, group_id: String, points: PackedVector2Array, style: String, seed_value: int) -> void:
	var line := PackedVector2Array()
	for point in points:
		line.append(Vector2(point.y, -point.x))
	var gate := style.begins_with("gate_")
	for piece: Dictionary in FenceParts.build(line, style, seed_value):
		var a: Vector3 = piece.a
		var b: Vector3 = piece.b
		var middle := (a + b) * 0.5
		var net: bool = piece.part == "wire" and style == "stock"
		var kit := _kit(wires if net else timber, Vector2(-middle.z, middle.x))
		var first := kit.verts.size()
		if net:
			_net(kit, a, b, NET_BOTTOM_M if piece.level == 0 else NET_TOP_M, NET_TOP_M if piece.level == 0 else WIRE_TOP_M)
		elif piece.part == "post":
			_post(kit, a, b, piece.width, piece.color, piece.get("strainer", false))
			if piece.has("strut"):
				var foot := a + Vector3(piece.strut.x, 0.0, piece.strut.y) * 1.55
				_bar(kit, foot, a.lerp(b, 0.72), 0.085, 0.085, piece.color)
		else:
			if piece.has("hangs"):
				a.y = piece.hangs.x
				b.y = piece.hangs.y
			if style == "power":
				_strand(kit, a, b, piece.width * 0.5)
				kit.tag_damage(first, "fence:%s:%s" % [group_id, piece.id])
				kit.damage_ranges.back()["beam"] = piece
				continue
			var metal: bool = piece.profile != "wood"
			_bar(kit, a, b, piece.width * (1.0 if metal else 1.25), piece.width * (1.0 if metal else 0.42), piece.color, metal)
			if gate and piece.level == 0:
				_gate_frame(kit, a, b, metal, piece.color)
		kit.tag_damage(first, "fence:%s:%s" % [group_id, piece.id])
		kit.damage_ranges.back()["beam"] = piece


## The uprights and the brace that make bars a gate, with the bottom bar's damage.
static func _gate_frame(kit: MeshKit, a: Vector3, b: Vector3, metal: bool, color: Color) -> void:
	var along := (b - a).normalized()
	var length := a.distance_to(b)
	var top := (1.06 if metal else 1.18) + 0.03
	var thick := 0.045 if metal else 0.07
	var foot := Vector3(a.x, 0.18, a.z)
	for at: float in [0.02, 0.5, 0.98]:
		var p := foot + along * length * at
		_bar(kit, p, p + Vector3.UP * (top - 0.18 + (0.10 if at < 0.1 and not metal else 0.0)), thick, 0.4 * thick if at == 0.5 else thick, color, metal)
	_bar(kit, foot + along * length * 0.03 + Vector3.UP * 0.06, foot + along * length * (0.52 if metal else 0.94) + Vector3.UP * (top - 0.26), thick, 0.4 * thick, color, metal)


static func _pole(kit: MeshKit, points: PackedVector2Array, index: int) -> void:
	var foot := _render(points[index])
	var first := kit.verts.size()
	var dark := Palette.col("wood").darkened(0.42)
	_post(kit, foot, foot + Vector3.UP * POLE_H, 0.24, dark, true)
	var ends: Array[Vector3] = []
	for side in 2:
		ends.append(_render(FenceParts.conductor(points, index, side), FenceParts.LINE.arm))
	var reach := (ends[0] - ends[1]) * 0.12
	_bar(kit, ends[0] + reach, ends[1] - reach, 0.11, 0.09, dark)
	for end: Vector3 in ends:
		_bar(kit, end, end + Vector3.UP * 0.15, 0.06, 0.06, Color("#6f5b4c"), true)
	for brace: Vector3 in ends:
		_bar(kit, brace.lerp(foot + Vector3.UP * brace.y, 0.25) , foot + Vector3.UP * (FenceParts.LINE.arm - 0.62), 0.035, 0.012, Palette.col("steel_dark"), true)
	if index == 0:
		# The club's own supply starts here: a small transformer and the guard over the cable that goes underground.
		var beside := reach.normalized() * 0.34
		var tank := MeshKit.new()
		tank.cylinder(0.21, 0.21, 0.62, 10, Vector3.ZERO, Color.WHITE)
		tank.cylinder(0.05, 0.03, 0.20, 6, Vector3(0.09, 0.62, 0.0), Color.WHITE)
		_add(kit, tank, Transform3D(Basis.IDENTITY, foot + beside + Vector3.UP * 5.35), Color(0.50, 0.53, 0.52, 0.02))
		_bar(kit, foot - beside * 0.42, foot - beside * 0.42 + Vector3.UP * 2.6, 0.07, 0.05, Palette.col("steel_dark"), true)
	kit.tag_damage(first, "prop:property-poles:%02d" % index)


## A round post with a slightly narrower, cut top. One unit shape per finish is transformed, which keeps this fast.
static func _post(kit: MeshKit, a: Vector3, b: Vector3, width: float, color: Color, squared: bool) -> void:
	var key := "strainer" if squared else "post"
	if not _shapes.has(key):
		var unit := MeshKit.new()
		unit.cylinder(0.5, 0.44 if squared else 0.40, 1.0, 8 if squared else 6, Vector3.ZERO, Color.WHITE)
		_shapes[key] = unit
	var up := b - a
	var side := up.cross(Vector3.FORWARD).normalized()
	_add(kit, _shapes[key], Transform3D(Basis(side * width, up, side.cross(up.normalized()) * width), a), Color(color, 1.0))


static func _bar(kit: MeshKit, a: Vector3, b: Vector3, tall: float, thick: float, color: Color, metal := false) -> void:
	if not _shapes.has("bar"):
		var unit := MeshKit.new()
		unit.box(Vector3.ONE, Vector3(0.5, 0, 0), Color.WHITE, true)
		_shapes.bar = unit
	var along := b - a
	var across := along.cross(Vector3.UP if absf(along.normalized().y) < 0.95 else Vector3.RIGHT).normalized()
	var up := across.cross(along).normalized()
	var surface := 1.0
	if metal:
		surface = 0.02
	elif absf(along.normalized().y) < 0.95:
		surface = 0.1 + 0.5 * fposmod(atan2(along.z, along.x), PI) / PI * 0.99
	_add(kit, _shapes.bar, Transform3D(Basis(along, up * tall, across * thick), a), Color(color, surface))


## A three-sided wire whose normals point out of its corners, so that line.gdshader can thicken it.
static func _strand(kit: MeshKit, a: Vector3, b: Vector3, half: float) -> void:
	var side := (b - a).cross(Vector3.UP).normalized()
	var up := side.cross(b - a).normalized()
	var out: Array[Vector3] = []
	for i in 3:
		out.append(side * cos(TAU * i / 3.0) + up * sin(TAU * i / 3.0))
	for i in 3:
		var p := out[i]
		var q := out[(i + 1) % 3]
		kit.verts.append_array([a + p * half, b + q * half, b + p * half, a + p * half, a + q * half, b + q * half])
		kit.norms.append_array([p, q, p, p, q, q])
		for corner in 6:
			kit.cols.append(Color.BLACK)


static func _add(kit: MeshKit, unit: MeshKit, xf: Transform3D, color: Color) -> void:
	var colors := PackedColorArray()
	colors.resize(unit.verts.size())
	colors.fill(color)
	var first := kit.norms.size()
	kit.append_arrays(unit.verts, unit.norms, colors, xf)
	# append_arrays turns the normals with an orthonormal frame, which is exact for these axis-aligned shapes.
	assert(kit.norms.size() == first + unit.norms.size())


static func _net(kit: MeshKit, a: Vector3, b: Vector3, bottom: float, top: float) -> void:
	kit.quad(Vector3(a.x, bottom, a.z), Vector3(b.x, bottom, b.z), Vector3(b.x, top, b.z), Vector3(a.x, top, a.z), Color.WHITE)


# ---------------- lane, margins and fields ----------------

class Strip:
	extends RefCounted
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func mesh(material: Material) -> ArrayMesh:
		var normals := PackedVector3Array()
		normals.resize(vertices.size())
		normals.fill(Vector3.UP)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(0, material)
		return result


## stations: [Vector2 at, half width, crown, loose gravel, faded]. Mitred joints, so a bend neither gapes nor overlaps.
static func _ribbon(strip: Strip, stations: Array, kind: float, lift: float) -> void:
	var along := 0.0
	var base := strip.vertices.size()
	for i in stations.size():
		var at: Vector2 = stations[i][0]
		var before: Vector2 = stations[maxi(i - 1, 0)][0]
		var after: Vector2 = stations[mini(i + 1, stations.size() - 1)][0]
		var into := (at - before).normalized() if i > 0 else (after - at).normalized()
		var out := (after - at).normalized() if i < stations.size() - 1 else into
		var side := (into + out).normalized().orthogonal()
		side /= maxf(0.5, side.dot(into.orthogonal()))
		along += before.distance_to(at)
		var reach: float = stations[i][1] + FRAY_M
		for column in 3:
			var x := (column - 1) * reach
			strip.vertices.append(_render(at + side * x, lift))
			strip.uv.append(Vector2(x, along))
			strip.uv2.append(Vector2(stations[i][1], kind))
			strip.colors.append(Color(stations[i][2], stations[i][3], stations[i][4]))
		if i > 0:
			for column in 2:
				var v := base + (i - 1) * 3 + column
				strip.indices.append_array([v, v + 1, v + 4, v, v + 4, v + 3])


static func _ground_strips(root: Node3D, property: Dictionary) -> void:
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + "ground_strip.gdshader")
	material.set_shader_parameter("gravel_tex", load(GRAVEL))
	material.set_shader_parameter("soil_tex", load(GROUND + "dirt-albedo.jpg"))
	material.set_shader_parameter("grass_tex", load(GROUND + "grass-albedo.jpg"))
	material.render_priority = -4 # below the painted shadows (scenery.gd shadow_material)
	var margins := {}
	for hedge: Dictionary in property.hedges:
		_margin(margins, hedge.points, 0.5 * float(hedge.width_m) + HEDGE_MARGIN_M)
	for fence: Dictionary in property.fences:
		if _bare(property, fence):
			_margin(margins, fence.points, FENCE_MARGIN_M[fence.style], 1.0, 1.0)
	for verge: Dictionary in property.verges:
		_margin(margins, verge.points, verge.half_m, 1.0 if verge.kind == "tall" else 2.0, 1.0)
	for shrub: Dictionary in property.shrubs:
		var at := Vector2(shrub.north_m, shrub.east_m)
		_margin(margins, PackedVector2Array([at - Vector2(0.6, 0), at + Vector2(0.6, 0)]), float(shrub.width_m) * 0.5 + 0.5)
	for cell: Vector2i in margins:
		_flat_node(root, margins[cell].mesh(material), "Margin_%d_%d" % [cell.x, cell.y])
	var lane := Strip.new()
	var stations: Array = property.lane.map(func(row: Array) -> Array: return [Vector2(row[0], row[1]), row[2], row[3], row[4], 0.0])
	_ribbon(lane, stations, 0.0, LANE_LIFT_M)
	for track: Array in property.tracks:
		var at := Vector2(track[0], track[1])
		var along := Vector2.from_angle(deg_to_rad(track[2]))
		var worn: Array = []
		for step: float in [-1.0, -0.6, -0.25, 0.25, 0.6, 1.0]:
			worn.append([at + along * TRACK_M * step + along.orthogonal() * 0.8 * sin(3.0 * step), track[3], 0.35 + 0.5 * absf(step), 0.0, absf(step) ** 2])
		_ribbon(lane, worn, 0.0, LANE_LIFT_M)
	var over := material.duplicate() as ShaderMaterial
	over.render_priority = -3
	_flat_node(root, lane.mesh(over), "Lane")


static func _margin(cells: Dictionary, points: PackedVector2Array, half: float, kind := 1.0, open := 0.0) -> void:
	var cell := Vector2i(((points[0] + points[points.size() - 1]) * 0.5 / STRIP_CELL_M).floor())
	if not cells.has(cell):
		cells[cell] = Strip.new()
	var line := Property.divided(points, 12.0)
	var stations: Array = []
	for point in line:
		stations.append([point, half, open, 0.0, 0.0])
	_ribbon(cells[cell], stations, kind, MARGIN_LIFT_M)


static func _flat_node(root: Node3D, mesh: ArrayMesh, label: String) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


## The near fields use the countryside's shader. Its rows run beside the straighter long side; the other side cuts them.
static func _fields(root: Node3D, property: Dictionary, lighting: Dictionary, shared: ShaderMaterial) -> void:
	var material := shared if shared != null else Countryside.surface_material(lighting)
	if material == null:
		return
	if shared == null:
		root.set_meta("lighting_material", material)
	var strip := Strip.new()
	for parcel: Dictionary in property.parcels:
		var straight: PackedVector2Array = parcel.right
		var other: PackedVector2Array = parcel.left
		if _wander(other) < _wander(straight):
			straight = parcel.left
			other = parcel.right
		var length := _length(straight)
		var rows := maxi(2, ceili(length / FIELD_STEP_M))
		var widest := 0.0
		for i in rows + 1:
			widest = maxf(widest, _at(straight, float(i) / rows).distance_to(_at(other, float(i) / rows)))
		var columns := maxi(1, ceili(widest / FIELD_STEP_M))
		var base := strip.vertices.size()
		var mirrored := _clockwise(straight, other)
		for i in rows + 1:
			var a := _at(straight, float(i) / rows)
			var b := _at(other, float(i) / rows)
			# The shader finds the far edge by the width at each point.
			var tint := Color(parcel.color[0], parcel.color[1], parcel.color[2], minf(a.distance_to(b), 255.0) / 255.0)
			for column in columns + 1:
				var p := a.lerp(b, float(column) / columns)
				strip.vertices.append(_render(p, FIELD_LIFT_M))
				strip.uv.append(Vector2(a.distance_to(p), length * i / rows))
				strip.uv2.append(Vector2(COVERS[parcel.cover], length))
				strip.colors.append(tint)
				if i < rows and column < columns:
					var v := base + i * (columns + 1) + column
					var w := v + columns + 1
					strip.indices.append_array([v, v + 1, w + 1, v, w + 1, w] if not mirrored else [v, w + 1, v + 1, v, w, w + 1])
	_flat_node(root, strip.mesh(material), "NearFields")


static func _length(line: PackedVector2Array) -> float:
	var total := 0.0
	for i in line.size() - 1:
		total += line[i].distance_to(line[i + 1])
	return total


static func _wander(line: PackedVector2Array) -> float:
	return _length(line) / maxf(line[0].distance_to(line[line.size() - 1]), 0.001)


static func _at(line: PackedVector2Array, share: float) -> Vector2:
	var left := _length(line) * share
	for i in line.size() - 1:
		var leg := line[i].distance_to(line[i + 1])
		if left <= leg or i == line.size() - 2:
			return line[i].lerp(line[i + 1], minf(left / maxf(leg, 1.0e-6), 1.0))
		left -= leg
	return line[0]


## Whether walking along `straight` with `other` beside it turns the way that shows the back of a [v, v+1, w+1] triangle.
static func _clockwise(straight: PackedVector2Array, other: PackedVector2Array) -> bool:
	var along := _render(straight[straight.size() - 1]) - _render(straight[0])
	var across := _render(other[0]) - _render(straight[0])
	return across.cross(along).y > 0.0
