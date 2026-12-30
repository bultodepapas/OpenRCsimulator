# D1 visual model. Coordinates/provenance live in generated ugly_stik_geometry.gd.
# Native Godot geometry: no glTF axis conversion or importer is involved.
extends RefCounted

const Geometry := preload("res://aircraft/ugly_stik_geometry.gd")
const Controls := preload("res://aircraft/ugly_stik_controls.gd")
const Equipment := preload("res://aircraft/ugly_stik_equipment.gd")
const Finish := preload("res://aircraft/ugly_stik_finish.gd")
const Fracture := preload("res://aircraft/ugly_stik_fracture.gd")
const D: Dictionary = Geometry.DATA
const RED := Finish.RED
const CREAM := Color("f7eedb")
const UNDER := Color("242b35")
const METAL := Color("878e95")
const TIRE := Color("191b20")
# US-V16: F1's front face is the epoxy-sealed 1/4 in birch-ply firewall the radial mount bolts to; colour from the
# owner's engine-mount delivery (M_Plywood_Firewall, linear 0.80/0.66/0.46), gloss from the existing varnish profile.
const FIREWALL := Color("e7d5b5")
static func material(color: Color) -> StandardMaterial3D:
	var profile := "skin"
	if color == METAL: profile = "aluminum"
	elif color == TIRE: profile = "rubber"
	elif color == UNDER: profile = "plastic"
	return Finish.material(color, profile)


# Godot uses clockwise front faces; normals are explicit and face outwards.
static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, region := "") -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(outward) < 0.0: normal = -normal
	var vertices := [a, b, c] if (c - a).cross(b - a).dot(normal) >= 0 else [a, c, b]
	for point in vertices:
		st.set_normal(normal)
		if not region.is_empty(): st.set_uv(Finish.uv(point, region))
		st.add_vertex(point)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, region := "") -> void:
	_triangle(st, a, b, c, normal, region)
	_triangle(st, a, c, d, normal, region)


static func _surface(color: Color, textured := false) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(Finish.covering() if textured else material(color))
	return st


static func _instance(label: String, mesh: Mesh, parent: Node3D, position := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.position = position
	parent.add_child(node)
	return node


static func _box(label: String, size: Vector3, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material(color)
	return _instance(label, mesh, parent, pos)


static func _cylinder(label: String, radius: float, length: float, pos: Vector3, color: Color, parent: Node3D, segments := 16) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = segments
	mesh.rings = 1
	mesh.material = material(color)
	return _instance(label, mesh, parent, pos)


static func _strut(label: String, a: Vector3, b: Vector3, radius: float, parent: Node3D) -> void:
	var rod := _cylinder(label, radius, (b - a).length(), (a + b) * 0.5, METAL, parent, 8)
	rod.quaternion = Quaternion(Vector3.UP, (b - a).normalized())


# Extrude an arbitrary x/z outline; vertical maps outline x to height and thickness to x.
# Edges lying on the relieved hinge line (both ends at gap_offset) get the hinge-gap finish (US-V09a).
# US-V15 form pass: the tail sheets (1/4 in fin, rudder and elevator, sheeted stab, 3/16 in ventral) are sanded round.
# Each outer edge becomes a half round of the sheet's half thickness: the faces are inset by that radius and a band
# turns from face to face through the traced outline, so the planform is unchanged. Hinge lines and edges glued to
# the fuselage (flat_edges; index i is the edge from point i to i + 1, -1 the closing edge) stay square, and the
# rounding tapers to nothing at their ends.
const EDGE_ROUND_STEPS := 6

## uv_points: where each corner samples the atlas (the outline point under it, so the band carries the edge's colour).
static func _band_quad(st: SurfaceTool, points: Array, normals: Array, outward: Vector3, region: String, uv_points: Array) -> void:
	for indices in [[0, 1, 2], [0, 2, 3]]:
		var face: Vector3 = (points[indices[2]] - points[indices[0]]).cross(points[indices[1]] - points[indices[0]])
		if face.dot(outward) < 0:
			indices = [indices[0], indices[2], indices[1]]
			face = -face
		# Where the round tapers to a square hinge end the band stands on edge; shade that sliver flat.
		var smooth: Vector3 = normals[indices[0]] + normals[indices[1]] + normals[indices[2]]
		var flat := face.dot(smooth) <= 0.2 * face.length() * smooth.length()
		for index in indices:
			st.set_normal(face.normalized() if flat else normals[index])
			if not region.is_empty(): st.set_uv(Finish.uv(uv_points[index], region))
			st.add_vertex(points[index])


static func _prism(label: String, outline: Array, thickness: float, color: Color, parent: Node3D, vertical := false, gap_offset := NAN, flat_edges: Array = []) -> MeshInstance3D:
	var polygon := PackedVector2Array()
	for point in outline:
		polygon.append(Vector2(point[0], point[1]))
	var count := polygon.size()
	var clockwise := Geometry2D.is_polygon_clockwise(polygon)
	var half := thickness / 2
	var to_3d := func(p: Vector2, height: float) -> Vector3:
		return Vector3(height, p.x, p.y) if vertical else Vector3(p.x, height, p.y)
	var up: Vector3 = Vector3.RIGHT if vertical else Vector3.UP
	# Square edges: hinge lines and the explicit fuselage joints.
	var flat: Array[bool] = []
	var outward: Array[Vector2] = []
	for i in count:
		var p := polygon[i]
		var q := polygon[(i + 1) % count]
		var edge := q - p
		outward.append((Vector2(edge.y, -edge.x) * (-1.0 if clockwise else 1.0)).normalized())
		flat.append((absf(p.y - gap_offset) < 1e-7 and absf(q.y - gap_offset) < 1e-7) or flat_edges.has(i) or flat_edges.has(i - count))
	# Inset each vertex along its mitred outward direction so both adjacent faces lie one radius inside the outline.
	var inset := PackedVector2Array()
	for i in count:
		var before := outward[(i - 1 + count) % count]
		var after := outward[i]
		var radius := 0.0 if flat[i] or flat[(i - 1 + count) % count] else half
		var mitre := (before + after).normalized()
		inset.append(polygon[i] - mitre * radius / maxf(mitre.dot(after), 0.5))
	var triangles := Geometry2D.triangulate_polygon(inset)
	assert(not triangles.is_empty(), "Invalid model outline: " + label)
	var textured := label == "fin" or label == "rudder"
	# US-V09f: the stabiliser and elevator use the covering atlas too; only their undersides map to a painted region.
	var stab := label == "stab" or label == "elevator_part"
	var st := _surface(color, textured or stab)
	var gap := SurfaceTool.new()
	gap.begin(Mesh.PRIMITIVE_TRIANGLES)
	gap.set_material(Finish.hinge_gap())
	var has_gap := false
	for side in [-1.0, 1.0]:
		var normal: Vector3 = up * side
		for i in range(0, triangles.size(), 3):
			var points: Array[Vector3] = []
			for k in 3:
				points.append(to_3d.call(inset[triangles[i + k]], side * half))
			_triangle(st, points[0], points[1], points[2], normal, "fin" if textured else ("stab_under" if side < 0.0 else "red") if stab else "")
	for i in count:
		var j := (i + 1) % count
		var n2 := outward[i]
		var n := to_3d.call(n2, 0.0) as Vector3
		var on_hinge := absf(polygon[i].y - gap_offset) < 1e-7 and absf(polygon[j].y - gap_offset) < 1e-7
		has_gap = has_gap or on_hinge
		var region := "white" if textured else "red" if on_hinge or stab else ""
		if flat[i]:
			# Share the round band's height samples at both ends. One tall
			# quad would leave T-junctions at every intermediate ring.
			for k in EDGE_ROUND_STEPS:
				var h0 := half * cos(PI * k / EDGE_ROUND_STEPS)
				var h1 := half * cos(PI * (k + 1) / EDGE_ROUND_STEPS)
				_quad(gap if on_hinge else st, to_3d.call(polygon[i], h0), to_3d.call(polygon[i], h1),
					to_3d.call(polygon[j], h1), to_3d.call(polygon[j], h0), n, region)
			continue
		var rings: Array = [] # per end vertex: [points over the half round, normals]
		for v in [i, j]:
			var reach: Vector2 = polygon[v] - inset[v]
			var depth := reach.length()
			var side_dir: Vector2 = reach / depth if depth > 1e-9 else (outward[(v - 1 + count) % count] + outward[v]).normalized()
			var points: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for k in EDGE_ROUND_STEPS + 1:
				var angle := PI * float(k) / EDGE_ROUND_STEPS
				points.append(to_3d.call(inset[v] + reach * sin(angle), half * cos(angle)))
				# Ellipse normal (depth × half); a vertex on a square edge keeps the outward edge normal.
				var lateral := to_3d.call(side_dir * half * sin(angle), 0.0) as Vector3
				normals.append((lateral + up * depth * cos(angle)).normalized() if depth > 1e-9 else to_3d.call(side_dir, 0.0))
			rings.append([points, normals])
		for k in EDGE_ROUND_STEPS:
			# US-V09f: the stab's lower half samples its painted underside rows like the bottom face.
			var band_region := "stab_under" if stab and k >= EDGE_ROUND_STEPS / 2 else region
			var under_i := to_3d.call(polygon[i], 0.0) as Vector3
			var under_j := to_3d.call(polygon[j], 0.0) as Vector3
			_band_quad(st, [rings[0][0][k], rings[0][0][k + 1], rings[1][0][k + 1], rings[1][0][k]],
				[rings[0][1][k], rings[0][1][k + 1], rings[1][1][k + 1], rings[1][1][k]], n, band_region, [under_i, under_i, under_j, under_j])
	if textured or stab: st.generate_tangents()
	var mesh := st.commit()
	if has_gap: gap.commit(mesh)
	return _instance(label, mesh, parent)


static func _smooth_quad(st: SurfaceTool, points: Array, normals: Array, outward: Vector3, region: String, uvs: Array = []) -> void:
	for indices in [[0, 1, 2], [0, 2, 3]]:
		if (points[indices[2]] - points[indices[0]]).cross(points[indices[1]] - points[indices[0]]).dot(outward) < 0:
			indices = [indices[0], indices[2], indices[1]]
		for index in indices:
			st.set_normal(normals[index])
			st.set_uv(uvs[index] if not uvs.is_empty() else Finish.uv(points[index], region))
			st.add_vertex(points[index])


# US-V09a: sanded balsa-box corners. Each bevel becomes a quarter arc tangent to both flat sides at the old chamfer
# ends, so the measured half-width, top and bottom stay the envelope. Normals are smooth around the section and
# per bay along the fuselage, keeping the straight-sheet creases at every measured station.
const FUSELAGE_CORNER_SEGMENTS := 4
const FUSELAGE_BREAK_STATION := 5 # z = 0.317 m, first measured station aft of the wing trailing edge (0.190 m)

static func _fuselage(root: Node3D) -> void:
	var rings: Array = []
	var directions: Array = [] # cross-section outward normals, shared by every station
	for station in D.fuselage_stations:
		var z: float = station[0]
		var w: float = station[1]
		var top: float = station[2]
		var bottom: float = station[3]
		var bevel := minf(w * 0.16, (top - bottom) * 0.12)
		var ring: Array = []
		directions.clear()
		for corner in [[w - bevel, top - bevel, 90.0], [w - bevel, bottom + bevel, 0.0], [-w + bevel, bottom + bevel, -90.0], [-w + bevel, top - bevel, -180.0]]:
			for k in FUSELAGE_CORNER_SEGMENTS + 1:
				var angle := deg_to_rad(float(corner[2]) - 90.0 * k / FUSELAGE_CORNER_SEGMENTS)
				var n := Vector3(cos(angle), sin(angle), 0)
				ring.append(Vector3(corner[0], corner[1], z) + n * bevel)
				directions.append(n)
		rings.append(ring)
	var count: int = directions.size()
	# US-V09e unwrap: arc length from each ring's start (top-right edge of the flat top), then measured from the belly
	# centre line, the middle of the flat bottom (between the last bottom-right and first bottom-left arc points).
	var arcs: Array = []
	for ring in rings:
		var cumulative := [0.0]
		for k in range(1, count): cumulative.append(cumulative[k - 1] + (ring[k] - ring[k - 1]).length())
		var bottom_right := 2 * (FUSELAGE_CORNER_SEGMENTS + 1) - 1
		var centre: float = cumulative[bottom_right] + 0.5 * (ring[bottom_right + 1] - ring[bottom_right]).length()
		var arc: Array = []
		for k in count: arc.append(centre - cumulative[k])
		arcs.append(arc)
	var st := _surface(RED, true)
	for i in range(rings.size() - 1):
		for j in count:
			var k := (j + 1) % count
			var points := [rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]]
			var normals: Array = []
			for corner in [[i, j], [i, k], [i + 1, k], [i + 1, j]]:
				var n2: Vector3 = directions[corner[1]]
				var along: Vector3 = rings[i + 1][corner[1]] - rings[i][corner[1]]
				var n: Vector3 = Vector3(-n2.y, n2.x, 0).cross(along).normalized()
				normals.append(n if n.dot(n2) > 0.0 else -n)
			var outward: Vector3 = (directions[j] + directions[k]).normalized()
			var top_flat: bool = directions[j].y > 0.999 and directions[k].y > 0.999
			if top_flat:
				# The first bay is exactly the plan's hatch (rear seam at station 1, Appearance.hatch).
				_smooth_quad(st, points, normals, outward, "hatch" if i == 0 else "dorsal")
			else:
				var uvs: Array = []
				for corner in [[i, j], [i, k], [i + 1, k], [i + 1, j]]:
					uvs.append(Finish.fuselage_uv(rings[corner[0]][corner[1]].z, arcs[corner[0]][corner[1]]))
				_smooth_quad(st, points, normals, outward, "", uvs)
	var firewall := SurfaceTool.new()
	firewall.begin(Mesh.PRIMITIVE_TRIANGLES)
	firewall.set_material(Finish.material(FIREWALL, "varnished_wood"))
	for end in [rings.size() - 1, 0]:
		var center := Vector3.ZERO
		for p in rings[end]: center += p
		center /= float(count)
		for j in count:
			if end == 0: _triangle(firewall, center, rings[end][j], rings[end][(j + 1) % count], Vector3(0, 0, -1))
			else: _triangle(st, center, rings[end][j], rings[end][(j + 1) % count], Vector3(0, 0, 1), "red")
	st.generate_tangents()
	var mesh := st.commit()
	firewall.commit(mesh)
	# CR-09f: raw balsa inside the box (Jensen sheet 1: 1/4 in sides, 1/8 in top, 3/32 in bottom), facing the cavity:
	# the same rounded section shrunk by each wall's sheet, with a smaller corner radius. A separate mesh, so the skin
	# stays the closed solid the clearance tools probe; enclosed in flight and seen only where the wreck breaks it open.
	var inner := SurfaceTool.new()
	inner.begin(Mesh.PRIMITIVE_TRIANGLES)
	inner.set_material(Finish.material(Fracture.BALSA, "wood"))
	var inner_rings: Array = []
	for station in D.fuselage_stations:
		var wi: float = float(station[1]) - Fracture.SIDE_SHEET_M
		var top_i: float = float(station[2]) - Fracture.TOP_SHEET_M
		var bottom_i: float = float(station[3]) + Fracture.BOTTOM_SHEET_M
		var radius := clampf(minf(float(station[1]) * 0.16, (float(station[2]) - float(station[3])) * 0.12) - 0.003, 0.0004, 0.45 * minf(wi, top_i - bottom_i))
		var ring: Array = []
		for corner in [[wi - radius, top_i - radius, 90.0], [wi - radius, bottom_i + radius, 0.0], [-wi + radius, bottom_i + radius, -90.0], [-wi + radius, top_i - radius, -180.0]]:
			for k in FUSELAGE_CORNER_SEGMENTS + 1:
				var angle := deg_to_rad(float(corner[2]) - 90.0 * k / FUSELAGE_CORNER_SEGMENTS)
				ring.append(Vector3(corner[0], corner[1], float(station[0])) + Vector3(cos(angle), sin(angle), 0) * radius)
		inner_rings.append(ring)
	for i in range(inner_rings.size() - 1):
		for j in count:
			var k := (j + 1) % count
			var points := [inner_rings[i][j], inner_rings[i][k], inner_rings[i + 1][k], inner_rings[i + 1][j]]
			var normals := [-directions[j], -directions[k], -directions[k], -directions[j]]
			_smooth_quad(inner, points, normals, -(directions[j] + directions[k]).normalized(), "")
	var lining := _instance("fuselage_lining", inner.commit(), root)
	var fuselage := _instance("fuselage", mesh, root)
	# CR-09e: in a heavy crash the boom snaps at the first station aft of the wing trailing edge (estimate: where the
	# Stik's fuselage starts to taper behind the saddle). The map follows the triangle order above: bays, then the rear
	# cap; the firewall face (US-V16) is its own surface. Only the wreck's twin is split (render/crash/section_splitter.gd).
	var bay_triangles := 2 * count
	var bays := rings.size() - 1
	fuselage.set_meta("crash_section_map", {format = "openrc-crash-sections v1", sections = ["core", "tail_boom"],
		surfaces = [[0, FUSELAGE_BREAK_STATION * bay_triangles, 1, (bays - FUSELAGE_BREAK_STATION) * bay_triangles, 1, count], [0, count]]})
	lining.set_meta("crash_section_map", {format = "openrc-crash-sections v1", sections = ["core", "tail_boom"],
		surfaces = [[0, FUSELAGE_BREAK_STATION * bay_triangles, 1, (bays - FUSELAGE_BREAK_STATION) * bay_triangles]]})


# A traced tip tapers spanwise toward the leading edge, preserving nominal maximum span.
# Jensen's cut-outs are shallow arcs with a point between them. Include
# each valley and cusp explicitly, independent of the panel tessellation.
const ARC_STEPS := 8


static func _scallop(t: float, depth: float) -> float:
	return 4.0 * depth * t * (1.0 - t)


# span_offset maps a moving panel's local coordinates back to its fixed wing frame.
static func _wing_vertex(x: float, point: Array, z_offset: float, span_offset: float, chord_origin: float) -> Vector3:
	var w: Dictionary = D.wing
	var span_x := x + span_offset
	var u: float = point[0] + chord_origin
	if absf(span_x) > w.tip_start:
		var t: float = (absf(span_x) - w.tip_start) / (w.span / 2.0 - w.tip_start)
		var edge_x: float = lerpf(w.tip_le_span, w.span / 2.0, clampf(u, 0.0, 1.0))
		span_x = signf(span_x) * lerpf(w.tip_start, edge_x, t)
	var scallop := 0.0
	if u > 0.999 and not is_zero_approx(span_offset):
		var arcs: Dictionary = Finish.Appearance.DATA.scallops
		var phase: float = (absf(x + span_offset) - w.aileron_inner - w.inboard_gap) / arcs.pitch_m
		if phase > 0.0 and phase < arcs.count:
			scallop = _scallop(fposmod(phase, 1.0), arcs.depth_m)
	return Vector3(span_x - span_offset, point[1] * w.chord, point[0] * w.chord + z_offset - scallop)


static func _section_normal(section: Array, index: int, face_normal: Vector3) -> Vector3:
	var before: Array = section[(index - 1 + section.size()) % section.size()]
	var point: Array = section[index]
	var after: Array = section[(index + 1) % section.size()]
	var a := Vector3(0, point[0] - before[0], before[1] - point[1]).normalized()
	var b := Vector3(0, after[0] - point[0], point[1] - after[1]).normalized()
	# Preserve the hinge's sharp closing face; smooth only adjacent skin segments.
	return (a + b).normalized() if a.dot(b) > 0.35 else face_normal


# US-V09a follow-up: a skin segment narrower than BEVEL_SHADE_MAX_CHORD that ends on a hinge-gap face (the traced
# 4 mm, 25° bevel ahead of the aileron) is sub-pixel at flight distance; with glossy film its sun glint aliased into a
# dashed white line. It keeps its geometry but shades with the adjacent skin segment's face normal. ZERO = not a bevel.
const BEVEL_SHADE_MAX_CHORD := 0.03

static func _narrow_bevel_normal(section: Array, i: int, j: int) -> Vector3:
	var n := section.size()
	var a: Array = section[i]
	var b: Array = section[j]
	if is_equal_approx(float(a[0]), float(b[0])) or Vector2(b[0] - a[0], b[1] - a[1]).length() > BEVEL_SHADE_MAX_CHORD: return Vector3.ZERO
	var neighbour: Array
	if is_equal_approx(float(b[0]), float(section[(j + 1) % n][0])): neighbour = [section[(i - 1 + n) % n], a]
	elif is_equal_approx(float(a[0]), float(section[(i - 1 + n) % n][0])): neighbour = [b, section[(j + 1) % n]]
	else: return Vector3.ZERO
	var p: Array = neighbour[0]
	var q: Array = neighbour[1]
	return Vector3(0, q[0] - p[0], p[1] - q[1]).normalized()


static func _wing_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, normal_a: Vector3, normal_b: Vector3, uv_offset: Vector3) -> void:
	var vertices := [a, b, c, d]
	var normals := [normal_a, normal_a, normal_b, normal_b]
	for indices in [[0, 1, 2], [0, 2, 3]]:
		if (vertices[indices[2]] - vertices[indices[0]]).cross(vertices[indices[1]] - vertices[indices[0]]).dot(outward) < 0:
			indices = [indices[0], indices[2], indices[1]]
		for index in indices:
			st.set_normal(normals[index])
			st.set_uv(Finish.uv(vertices[index] + uv_offset, "wing"))
			st.add_vertex(vertices[index])


# US-V15 form pass: the wing ends in a 1/4 in sheet tip, sanded round (Jensen sheet 2). Over the last TIP_ROUND_M of
# span the section closes toward its chord line along a quarter ellipse, to TIP_CAP_SCALE of its height at the cap, so the
# skin turns into the tip instead of meeting it at 90°. The planform outline is unchanged. The cap lies in the raked plane
# of the tip edge (leading edge 62 mm inboard of the trailing edge), so its normal is that plane's, not ±X.
const TIP_ROUND_M := 0.0064
const TIP_ROUND_RINGS := 4
const TIP_CAP_SCALE := 0.35


static func _tip_scale(s: float) -> float:
	return TIP_CAP_SCALE + (1.0 - TIP_CAP_SCALE) * sqrt(maxf(1.0 - s * s, 0.0))


## Point `inset` metres inboard of the raked tip edge, with the section height scaled by `scale`.
static func _tip_vertex(x_tip: float, point: Array, inset: float, scale: float, z_offset: float, span_offset: float, chord_origin: float) -> Vector3:
	var v := _wing_vertex(x_tip, [point[0], float(point[1]) * scale], z_offset, span_offset, chord_origin)
	v.x -= signf(x_tip + span_offset) * inset
	return v


static func _wing_quad_normals(st: SurfaceTool, vertices: Array, normals: Array, outward: Vector3, uv_offset: Vector3) -> void:
	for indices in [[0, 1, 2], [0, 2, 3]]:
		if (vertices[indices[2]] - vertices[indices[0]]).cross(vertices[indices[1]] - vertices[indices[0]]).dot(outward) < 0:
			indices = [indices[0], indices[2], indices[1]]
		for index in indices:
			st.set_normal(normals[index])
			st.set_uv(Finish.uv(vertices[index] + uv_offset, "wing"))
			st.add_vertex(vertices[index])


# Section points are [chord fraction, height/chord].
static func _wing_panel(label: String, x0: float, x1: float, section: Array, color: Color, parent: Node3D, z_offset := 0.0, span_offset := 0.0, chord_origin := 0.0) -> void:
	var st := _surface(color, true)
	# US-V09a: the hinge-gap closing faces sit in a shadowed slot; with glossy film they otherwise mirror the sky as a
	# bright aliased line. They keep the atlas colour but get the occluded gap finish.
	var gap := SurfaceTool.new()
	gap.begin(Mesh.PRIMITIVE_TRIANGLES)
	gap.set_material(Finish.hinge_gap())
	var stations: Array[float] = [x0, x1]
	if not is_zero_approx(span_offset):
		var arcs: Dictionary = Finish.Appearance.DATA.scallops
		var inner := x0 if span_offset > 0 else x1
		for step in range(1, int(arcs.count) * ARC_STEPS + 1):
			stations.append(inner + signf(span_offset) * step * float(arcs.pitch_m) / ARC_STEPS)
		stations.append(signf(span_offset) * float(D.wing.tip_start) - span_offset)
		stations.sort()
	var uv_offset := Vector3(span_offset, 0, chord_origin * float(D.wing.chord) - z_offset)
	var half_span: float = float(D.wing.span) / 2.0
	var tip_x := x1 if is_equal_approx(absf(x1 + span_offset), half_span) else (x0 if is_equal_approx(absf(x0 + span_offset), half_span) else NAN)
	var ring := func(x: float, point: Array) -> Vector3:
		if is_finite(tip_x) and is_equal_approx(x, tip_x):
			return _tip_vertex(tip_x, point, TIP_ROUND_M, 1.0, z_offset, span_offset, chord_origin)
		var v := _wing_vertex(x, point, z_offset, span_offset, chord_origin)
		# Mitre both W1 faces to the centre plane after the dihedral rotation.
		if is_zero_approx(x + span_offset):
			v.x = v.y * tan(parent.rotation.z)
		return v
	for span_i in stations.size() - 1:
		var lo := stations[span_i]
		var hi := stations[span_i + 1]
		for i in section.size():
			var j := (i + 1) % section.size()
			var p := Vector3(0, section[i][1] * D.wing.chord, section[i][0] * D.wing.chord + z_offset)
			var q := Vector3(0, section[j][1] * D.wing.chord, section[j][0] * D.wing.chord + z_offset)
			var n := Vector3(0, q.z - p.z, p.y - q.y).normalized()
			var closing := is_equal_approx(float(section[i][0]), float(section[j][0]))
			var na := _section_normal(section, i, n)
			var nb := _section_normal(section, j, n)
			var bevel := _narrow_bevel_normal(section, i, j)
			if bevel != Vector3.ZERO:
				na = bevel
				nb = bevel
			_wing_quad(gap if closing else st, ring.call(lo, section[i]), ring.call(hi, section[i]), ring.call(hi, section[j]), ring.call(lo, section[j]), n, na, nb, uv_offset)
	var polygon := PackedVector2Array()
	for p in section: polygon.append(Vector2(p[0] * D.wing.chord + z_offset, p[1] * D.wing.chord))
	var triangles := Geometry2D.triangulate_polygon(polygon)
	# CR-09f: the cap on the centre line is the 1/4 in balsa root rib (W1), hidden against the other half in flight and
	# bare wood once the wreck tears the half off.
	var rib := SurfaceTool.new()
	rib.begin(Mesh.PRIMITIVE_TRIANGLES)
	rib.set_material(Finish.material(Fracture.BALSA, "wood"))
	var cap_normal := Vector3.ZERO
	if is_finite(tip_x):
		var side := signf(tip_x + span_offset)
		var rings: Array = []
		for k in TIP_ROUND_RINGS + 1:
			var s := float(k) / TIP_ROUND_RINGS
			var points: Array[Vector3] = []
			for point in section: points.append(_tip_vertex(tip_x, point, TIP_ROUND_M * (1.0 - s), _tip_scale(s), z_offset, span_offset, chord_origin))
			rings.append(points)
		# The raked tip plane holds the vertical and the leading-to-trailing edge line.
		var leading: Vector3 = rings[TIP_ROUND_RINGS][0]
		var trailing: Vector3 = leading
		for point: Vector3 in rings[TIP_ROUND_RINGS]:
			if point.z > trailing.z: trailing = point
		cap_normal = Vector3(trailing.x - leading.x, 0, trailing.z - leading.z).cross(Vector3.UP).normalized()
		if signf(cap_normal.x) != side: cap_normal = -cap_normal
		for k in TIP_ROUND_RINGS:
			for i in section.size():
				var j := (i + 1) % section.size()
				var closing := is_equal_approx(float(section[i][0]), float(section[j][0]))
				var face := Vector3(0, float(section[j][0] - section[i][0]), float(section[i][1] - section[j][1])).normalized()
				var quad := [rings[k][i], rings[k + 1][i], rings[k + 1][j], rings[k][j]]
				var bevel := _narrow_bevel_normal(section, i, j)
				var normals: Array = []
				for corner in [[k, i], [k + 1, i], [k + 1, j], [k, j]]:
					var r: int = corner[0]
					var p: int = corner[1]
					var body := bevel if bevel != Vector3.ZERO else _section_normal(section, p, face)
					var s := float(r) / TIP_ROUND_RINGS
					if closing:
						normals.append(face) # hinge-gap faces stay in their constant-z plane
					elif r == 0:
						normals.append(body)
					elif r == TIP_ROUND_RINGS:
						normals.append(cap_normal)
					else:
						# Smooth across the ring like the skin (sharp section corners keep this quad's own edge).
						var along_section: Vector3 = rings[r][(p + 1) % section.size()] - rings[r][(p - 1 + section.size()) % section.size()] if body != face else rings[r][j] - rings[r][i]
						var normal: Vector3 = along_section.cross(rings[r + 1][p] - rings[r - 1][p]).normalized()
						if normal.dot(body * (1.0 - s) + cap_normal * s) < 0.0: normal = -normal
						normals.append(normal)
				var outward := face + cap_normal * (float(k) + 0.5) / TIP_ROUND_RINGS
				_wing_quad_normals(gap if closing else st, quad, normals, outward, uv_offset)
	for x in [x0, x1]:
		var root_rib := is_zero_approx(x + span_offset)
		var target := rib if root_rib else st
		var tip_cap := is_finite(tip_x) and is_equal_approx(x, tip_x)
		for i in range(0, triangles.size(), 3):
			# Closed caps use the same planar atlas and winding as the adjacent skin.
			var vertices: Array[Vector3] = []
			for k in 3:
				var sample: Array = section[triangles[i + k]]
				vertices.append(_tip_vertex(tip_x, sample, 0.0, TIP_CAP_SCALE, z_offset, span_offset, chord_origin) if tip_cap else ring.call(x, sample))
			var n := cap_normal if tip_cap else Vector3(-1 if x == x0 else 1, 0, 0)
			if root_rib: n = n.rotated(Vector3.BACK, -parent.rotation.z)
			if (vertices[2] - vertices[0]).cross(vertices[1] - vertices[0]).dot(n) < 0: vertices.reverse()
			for point in vertices:
				target.set_normal(n)
				target.set_uv(Finish.uv(point + uv_offset, "wing"))
				target.add_vertex(point)
	st.generate_tangents() # US-V09b: the covering's film-structure normal map needs a tangent frame
	var mesh := st.commit()
	var gap_vertices: Variant = gap.commit_to_arrays()[Mesh.ARRAY_VERTEX]
	if gap_vertices != null and not gap_vertices.is_empty(): gap.commit(mesh)
	var rib_vertices: Variant = rib.commit_to_arrays()[Mesh.ARRAY_VERTEX]
	if rib_vertices != null and not rib_vertices.is_empty(): rib.commit(mesh)
	_instance(label, mesh, parent)


static func _hinge(label: String, parent: Node3D, pos: Vector3, hinges: Dictionary) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = label + "_hinge"
	pivot.position = pos
	# CR-09f: each hinged surface can tear off its hinges as its own wreck part (render/crash/wreck.gd CARRIERS).
	pivot.set_meta("crash_section", label)
	parent.add_child(pivot)
	hinges[label] = pivot
	return pivot


static func _wings(root: Node3D, hinges: Dictionary) -> void:
	var w: Dictionary = D.wing
	# Split at hinge, retaining the semisymmetric section and separate moving trailing edge.
	var fixed: Array = []
	var hinge_heights: Array[float] = []
	var trailing_height := 0.0
	for p in w.section:
		if p[0] <= w.hinge_fraction:
			var q: Array = p.duplicate()
			if is_equal_approx(p[0], w.hinge_fraction): q[0] -= w.hinge_gap / (2.0 * w.chord)
			fixed.append(q)
		if is_equal_approx(p[0], w.hinge_fraction): hinge_heights.append(p[1])
		if is_equal_approx(p[0], 1.0): trailing_height = p[1]
	assert(hinge_heights.size() == 2, "Section needs upper/lower hinge samples")
	var gap_fraction: float = w.hinge_gap / (2.0 * w.chord)
	var moving := [[gap_fraction, hinge_heights[0]], [1.0 - w.hinge_fraction, trailing_height], [gap_fraction, hinge_heights[1]]]
	var fixed_trailing := [[-gap_fraction, hinge_heights[0]], [1.0 - w.hinge_fraction, trailing_height], [-gap_fraction, hinge_heights[1]]]
	for sign in [-1.0, 1.0]:
		var suffix := "right" if sign > 0 else "left"
		var frame := Node3D.new()
		frame.name = "wing_frame_" + suffix
		frame.position = Vector3(0, w.root_y, w.leading_z)
		frame.rotation.z = sign * deg_to_rad(w.dihedral_deg)
		root.add_child(frame)
		var stops := [0.0, 0.47, 0.54, w.tip_start, w.span / 2.0]
		for i in range(stops.size() - 1):
			var color := RED
			var a: float = sign * stops[i]
			var b: float = sign * stops[i + 1]
			_wing_panel("wing_%s_%d" % [suffix, i], minf(a,b), maxf(a,b), fixed, color, frame)
		# Full trailing edge around the movable span closes root and tip gaps.
		for interval in [[0.0, w.aileron_inner], [w.aileron_outer, w.span / 2.0]]:
			if interval[1] - interval[0] <= 0.000001: continue
			var a: float = sign * interval[0]
			var b: float = sign * interval[1]
			_wing_panel("fixed_te_%s_%s" % [suffix, str(interval[0])], minf(a,b), maxf(a,b), fixed_trailing, RED, frame, w.hinge_fraction * w.chord, 0.0, w.hinge_fraction)
		var pivot := _hinge("aileron_" + suffix, frame, Vector3(sign * (w.aileron_inner + w.aileron_outer) / 2, 0, w.hinge_fraction * w.chord), hinges)
		var half: float = (w.aileron_outer - w.aileron_inner) / 2
		_wing_panel("aileron_" + suffix, -half + (w.inboard_gap if sign > 0 else 0.0), half - (w.inboard_gap if sign < 0 else 0.0), moving, RED, pivot, 0.0, sign * (w.aileron_inner + w.aileron_outer) / 2, w.hinge_fraction)


static func _relieved_outline(outline: Array, offset: float) -> Array:
	var result: Array = []
	for point in outline:
		var p: Array = point.duplicate()
		if is_zero_approx(p[1]): p[1] = offset
		result.append(p)
	return result


# US-V09a: the fin and rudder are sanded curves traced as polylines. A centripetal Catmull-Rom spline passes through
# every traced point; the closing root line and the hinge line stay straight, and no point crosses the hinge.
const OUTLINE_SUBDIVISIONS := 4

static func _curved_outline(outline: Array) -> Array:
	var n := outline.size()
	var curved := func(i: int) -> bool:
		var a: Array = outline[posmod(i, n)]
		var b: Array = outline[posmod(i + 1, n)]
		return posmod(i, n) != n - 1 and not (absf(a[1]) < 1e-9 and absf(b[1]) < 1e-9)
	var result: Array = []
	for i in n:
		var p1 := Vector2(outline[i][0], outline[i][1])
		result.append([p1.x, p1.y])
		if not curved.call(i): continue
		var p2 := Vector2(outline[(i + 1) % n][0], outline[(i + 1) % n][1])
		var p0 := Vector2(outline[posmod(i - 1, n)][0], outline[posmod(i - 1, n)][1]) if curved.call(i - 1) else 2.0 * p1 - p2
		var p3 := Vector2(outline[(i + 2) % n][0], outline[(i + 2) % n][1]) if curved.call(i + 1) else 2.0 * p2 - p1
		var t1 := sqrt(p0.distance_to(p1))
		var t2 := t1 + sqrt(p1.distance_to(p2))
		var t3 := t2 + sqrt(p2.distance_to(p3))
		for k in range(1, OUTLINE_SUBDIVISIONS):
			var t := lerpf(t1, t2, float(k) / OUTLINE_SUBDIVISIONS)
			var a1 := p0.lerp(p1, (t - 0.0) / t1)
			var a2 := p1.lerp(p2, (t - t1) / (t2 - t1))
			var a3 := p2.lerp(p3, (t - t2) / (t3 - t2))
			var b1 := a1.lerp(a2, (t - 0.0) / t2)
			var b2 := a2.lerp(a3, (t - t1) / (t3 - t1))
			var c := b1.lerp(b2, (t - t1) / (t2 - t1))
			if p1.y <= 0.0 and p2.y <= 0.0: c.y = minf(c.y, 0.0)
			elif p1.y >= 0.0 and p2.y >= 0.0: c.y = maxf(c.y, 0.0)
			result.append([c.x, c.y])
	return result


# Keep one named mesh/hinge interface while relieving the elevator around the rudder sweep.
static func _elevator_mesh(outline: Array, t: Dictionary, parent: Node3D) -> void:
	var polygon := PackedVector2Array()
	for i in outline.size():
		var p := Vector2(outline[i][0], outline[i][1])
		polygon.append(p)
		var q: Array = outline[(i + 1) % outline.size()]
		if p.x >= 0 or q[0] <= 0: continue
		# Sheet 1. Mirror four arcs about the centre relief, leaving the
		# flared corners and the bridge ahead of the rudder notch intact.
		var arcs: Dictionary = t.elevator_scallops
		var steps := int(arcs.count_per_side) * ARC_STEPS
		for step in range(1, steps * 2 + 1):
			var sample := mini(step, steps * 2 + 1 - step)
			var x := p.x + sample * float(arcs.pitch_m) / ARC_STEPS
			var depth := _scallop(float(sample % ARC_STEPS) / ARC_STEPS, arcs.depth_m)
			polygon.append(Vector2(x if step <= steps else -x, p.y - depth))
	var combined := _surface(RED, true)
	var combined_gap := SurfaceTool.new()
	combined_gap.begin(Mesh.PRIMITIVE_TRIANGLES)
	combined_gap.set_material(Finish.hinge_gap())
	var width: float = t.elevator_cutout_half_width
	var start: float = t.elevator_cutout_start
	var notch := PackedVector2Array([Vector2(-width, start), Vector2(width, start), Vector2(width, 1), Vector2(-width, 1)])
	for contour in Geometry2D.clip_polygons(polygon, notch):
		var points: Array = []
		for point in contour: points.append([point.x, point.y])
		var part := _prism("elevator_part", points, t.thickness, RED, parent, false, t.hinge_gap / 2)
		combined.append_from(part.mesh, 0, Transform3D.IDENTITY)
		if part.mesh.get_surface_count() > 1: combined_gap.append_from(part.mesh, 1, Transform3D.IDENTITY)
		part.free()
	combined.generate_tangents()
	var mesh := combined.commit()
	combined_gap.commit(mesh)
	_instance("elevator", mesh, parent)


static func _tail(root: Node3D, hinges: Dictionary) -> void:
	var t: Dictionary = D.tail
	var fixed := _prism("stab", _relieved_outline(t.stab_outline, -t.hinge_gap / 2), t.thickness, RED, root, false, -t.hinge_gap / 2)
	fixed.position = Vector3(0, t.y, t.hinge_z)
	var elevator := _hinge("elevator", root, fixed.position, hinges)
	_elevator_mesh(_relieved_outline(t.elevator_outline, t.hinge_gap / 2), t, elevator)
	var fin := _prism("fin", _relieved_outline(_curved_outline(t.fin_outline), -t.hinge_gap / 2), t.fin_thickness, Finish.WHITE, root, true, -t.hinge_gap / 2, [-1])
	fin.position = Vector3(0, t.fin_y, t.rudder_hinge_z)
	var ventral := _prism("ventral_fin", t.ventral_outline, t.ventral_thickness, RED, root, true, NAN, [0])
	ventral.position = fin.position
	var skid_base: Vector3 = fin.position + Vector3(0, t.ventral_outline[2][0], t.ventral_outline[2][1])
	_strut("tail_skid", skid_base + Vector3(0, 0.018, -0.012), skid_base + Vector3(0, -0.003, 0.012), 0.0008, root)
	var rudder := _hinge("rudder", root, fin.position, hinges)
	_prism("rudder", _relieved_outline(_curved_outline(t.rudder_outline), t.hinge_gap / 2), t.fin_thickness, Finish.WHITE, rudder, true, t.hinge_gap / 2)


static func build() -> Dictionary:
	var root := Node3D.new()
	root.name = "airplane"
	root.set_meta("aircraft_id", D.id)
	root.set_meta("visual_revision", "jensen-61-classic-red-v4")
	root.set_meta("evidence", "visual geometry; measured/estimated fields recorded in geometry.json")
	var hinges := {}
	_fuselage(root)
	_wings(root, hinges)
	_tail(root, hinges)
	# CR-09e: hidden splinters, torn film and spar stubs, shown only when the wreck breaks these sections away.
	Fracture.build(root, FUSELAGE_BREAK_STATION, {left = root.get_node("wing_frame_left"), right = root.get_node("wing_frame_right")})
	Equipment.retainers(root)
	var gear := {}
	var propeller := Equipment.build(root, gear)
	var controls := Controls.build(root, hinges)
	return {root = root, propeller = propeller, hinges = hinges, gear = gear, controls = controls}
