# FIELD-WORLD-PLAN FW-35: a night-flying kit for any catalog aircraft, placed from the model's own bounds, so no
# model team file, node name or hinge changes. Model frame: +x right wing, +y up, −z nose (render/frames.gd).
# - navigation lights: red left tip, green right tip, white tail (the full-size convention RC night kits copy);
#   seeing red on the right means the airplane is coming toward you or inverted, as for full-size traffic;
# - white anti-collision strobes on both tips, double flash every second (on sim_clock);
# - a red anti-collision beacon on the top of the fin (the highest skin in the symmetry plane aft), soft flash 45/min;
# - a forward landing light (one SpotLight3D, no shadows) that lights the runway on approach.
# - FW-62: cyan LED strips under both wings, traced on slices of the model's own triangles along the span (35–95 % of
#   the semispan, clear of the gear and tail; the longest-chord group is the wing), so colour seen means the belly is
#   seen: upright vs inverted at a glance (RC night practice).
# - FW-35b: warm-white strips on the wing tops (seen only from above) and a cyan belly strip along the fuselage
#   (traced on the model's own triangles in its symmetry plane), so white means the top is seen and cyan the belly;
#   the landing light sits in the left wing's leading edge, clear of the propeller disc it used to light up;
#   modes ALL / NAV (navigation and strobes only) / OFF via set_mode().
# Brightness is physical in scene units (sun irradiance = 1), so the time-of-day exposure decides what shows.
extends RefCounted

const SPRITE_SHADER := preload("res://render/world/light_sprite.gdshader")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")
const STRIP_SHADER := preload("res://render/world/led_strip.gdshader")
const Exposure := preload("res://render/world/exposure.gd")

## LED luminance as scene-linear radiance (estimate: ~3× a sunlit white surface, ~10⁴–10⁵ cd/m²).
const LED_RADIANCE := 2.5
const RETROFIT_DIAMETERS_M := [0.005, 0.003]
const NAV_SIZE_M := 0.025
## Smallest on-screen size and brightest on-screen value of a kit light (estimates, from night captures): 4 px and
## 2.5 keep red and green readable as colours at 100–200 m instead of white specks.
const NAV_MIN_PX := 4.0
const NAV_DISPLAY_CAP := 2.5
const STROBE := Vector4(1.0, 0.06, 0.16, 1.0) # 1 s period, 60 ms pulses, second pulse at 160 ms
## Red anti-collision beacon: a soft flash (swell 0.2 s, fade 0.35 s) 45 times a minute, the rate of an LED beacon such
## as the Whelen Orion and inside 14 CFR 25.1401's 40-100 per minute; free-running against the strobes, as real
## systems are. Period 1365/1024 s keeps the sim_clock wrap seamless.
const BEACON := Vector4(1365.0 / 1024.0, 0.2, 0.35, 2.0)
const BEACON_COLOR := Color(1.0, 0.045, 0.015)
const BEACON_SIZE_M := 0.012
## The fin-top beacon is sought in the aft part of the airframe, in its symmetry plane.
const FIN_SEARCH_FROM := 0.7
const STRIP_COLOR := Color("#20b8ff")
const TOP_STRIP_COLOR := Color("#fff1d6")
## Belly strip stations along the fuselage, between these fractions of the model's length (clear of the propeller,
## engine and tail wheel), and the largest step from one station's belly to the next (a gear leg is a bigger jump).
const BELLY_FROM := 0.14
const BELLY_TO := 0.80
const BELLY_STATIONS := 14
const BELLY_STEP_M := 0.03
## Landing light: in the left wing's leading edge at this share of the semispan (the RC kit position).
const LANDING_SPAN := 0.36 # its 16° beam then clears a propeller disc of up to ~40 % of the span
const MODES := ["all", "nav", "off"]
const GROUPS := ["navigation", "strobe", "landing", "orientation"]
## Existing imported RC lens material names; models can publish light_material_groups to extend/replace this map.
const MATERIAL_GROUPS := {light_red = "navigation", light_green = "navigation"}
## A diffuse LED strip's radiance in scene units (estimate: ~1,000–3,000 cd/m², a tenth of a bare LED).
const STRIP_RADIANCE := 0.25
const STRIP_WIDTH_M := 0.015
## Strip stations along each semispan (fractions) and the gap below the sampled underside.
const STRIP_FROM := 0.35
const STRIP_TO := 0.95
const STRIP_STATIONS := 9
const STRIP_GAP_M := 0.00015 # numerical surface bias, below the 1.2 mm tape backing
## FW-RGB-17: physical adhesive tape and small diffused LED packages, in local metres.
## One semantic mesh retains one animated material; its second surface is passive hardware.
const STRIP_THICKNESS_M := 0.0012
const LED_PITCH_M := 1.0 / 30.0
const MAX_STRIP_LEDS := 64
const SURFACE_STATION_M := 0.025
const MAX_SURFACE_STATIONS := 192
const SURFACE_SEARCH_M := 0.12
const LAMP_SEARCH_M := 0.18
const SURFACE_QUERY_SCALE := 1000.0 # TriangleMesh tolerances are in input units; RC triangles need mm.
## Estimated on-axis output for the whole fixed-wing installation, on the field's daylight scale.
const LANDING_PITCH_RAD := -6.0 * PI / 180.0
## A 3 W LED landing light behind a 15 deg lens: about 150 lm in 0.21 sr, so about 700 cd on axis (estimate; it was
## 2000 cd, which lit the whole field from 30 m, owner review 2026-12-13).
static var landing_lamp := LampTable.lamp("aircraft_landing")
## Neutral-white LED (about 4800 K): less blue than a cool-white 5700 K die, not yellow.
const LANDING_COLOR := Color(1.0, 0.878, 0.78)
static var LANDING_ENERGY := landing_lamp.base
const LANDING_RANGE_M := 80.0
const LANDING_ANGLE_DEG := 16.0
const AUTHORED_ANCHORS := ["nav_left", "nav_right", "nav_tail", "strobe_left", "strobe_right", "strobe_dorsal", "strobe_ventral", "landing", "landing_right"]
const AUTHORED_STRIPS := ["strip_left", "strip_right", "strip_top_left", "strip_top_right", "strip_belly"]


## FW-RGB-04: creator-only, node-local metres. Player lighting profiles never contain these paths.
static func empty_authored_layout() -> Dictionary:
	return {"version": 1, "anchors": [], "strips": []}


static func validate_authored_layout(raw: Variant) -> Dictionary:
	var errors := PackedStringArray()
	if not _layout_keys(raw, ["version", "anchors", "strips"]):
		return {"ok": false, "errors": PackedStringArray(["lighting layout fields are missing or unsupported"])}
	if typeof(raw.version) not in [TYPE_INT, TYPE_FLOAT] or float(raw.version) != 1.0:
		errors.append("lighting layout version is unsupported")
	if not raw.anchors is Array or raw.anchors.size() > AUTHORED_ANCHORS.size() or not raw.strips is Array or raw.strips.size() > AUTHORED_STRIPS.size():
		return {"ok": false, "errors": PackedStringArray(["lighting layout exceeds its anchor or strip limit"])}
	for group: String in ["anchors", "strips"]:
		var seen := {}
		for row: Variant in raw[group]:
			var fields := ["id", "node_path", "position_m", "gear_gated"] if group == "anchors" else ["id", "node_path", "points_m", "face", "width_m"]
			if not _layout_keys(row, fields):
				errors.append("lighting %s row fields are missing or unsupported" % group)
				continue
			var allowed: Array = AUTHORED_ANCHORS if group == "anchors" else AUTHORED_STRIPS
			if not row.id is String or row.id not in allowed or seen.has(row.id):
				errors.append("lighting %s id is unsupported or duplicated" % group)
				continue
			seen[row.id] = true
			if not _layout_path(row.node_path): errors.append("lighting host path is invalid")
			if group == "anchors":
				if not _layout_vector(row.position_m): errors.append("lighting anchor position is invalid")
				if typeof(row.gear_gated) != TYPE_BOOL or (row.gear_gated and row.id not in ["landing", "landing_right"]):
					errors.append("only landing anchors support gear gating")
			else:
				if not _layout_number(row.width_m, 0.001, 0.05): errors.append("lighting strip width must be in [0.001, 0.05] metres")
				if not _layout_vector(row.face) or not _layout_vector_unit(row.face):
					errors.append("lighting strip face must be a unit vector")
					continue
				if not row.points_m is Array or row.points_m.size() < 2 or row.points_m.size() > 32:
					errors.append("lighting strips require 2 to 32 points")
					continue
				var previous := Vector3.ZERO
				var previous_valid := false
				for point: Variant in row.points_m:
					if not _layout_vector(point):
						errors.append("lighting strip point is invalid")
						previous_valid = false
						continue
					var current := _layout_v3(point)
					if previous_valid:
						var segment := current - previous
						if segment.length() < 0.00001 or segment.normalized().cross(_layout_v3(row.face)).length() < 0.01:
							errors.append("lighting strip segment is collapsed or parallel to its face")
					previous = current
					previous_valid = true
	return {"ok": errors.is_empty(), "errors": errors}


static func _layout_keys(value: Variant, keys: Array) -> bool:
	if not value is Dictionary or value.size() != keys.size(): return false
	for key: String in keys:
		if not value.has(key): return false
	return true


static func _layout_number(value: Variant, minimum: float, maximum: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) >= minimum and float(value) <= maximum


static func _layout_vector(value: Variant) -> bool:
	if not value is Array or value.size() != 3: return false
	for part: Variant in value:
		if not _layout_number(part, -5.0, 5.0): return false
	return true


static func _layout_vector_unit(value: Array) -> bool:
	var length := _layout_v3(value).length()
	return length >= 0.999 and length <= 1.001


static func _layout_v3(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


static func _layout_path(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 160: return false
	if value == ".": return true
	var pattern := RegEx.new()
	pattern.compile("^[A-Za-z0-9_]+(/[A-Za-z0-9_]+)*$")
	return pattern.search(value) != null


# Relative volume accepts millimetre-scale meshes while rejecting
# collapsed axes and near-parallel columns before affine inversion.
static func _invertible_mount(basis: Basis) -> bool:
	var longest := maxf(basis.x.length(), maxf(basis.y.length(), basis.z.length()))
	var determinant := absf(basis.determinant())
	return is_finite(determinant) and determinant > 0.000001 * longest * longest * longest


## Resolve per instance, after cached geometry fitting, so paths and moving poses are never cached across roots.
static func resolve_authored_layout(root: Node3D) -> Dictionary:
	var result := {"anchors": {}, "strips": {}, "warnings": PackedStringArray()}
	var raw: Variant = root.get_meta("lighting_layout", empty_authored_layout())
	# Companion admission owns v2 skin validation. The geometric fitter consumes
	# only its unchanged anchor/strip contract; skin materials have a separate owner.
	if raw is Dictionary and raw.get("version") == 2 and _layout_keys(raw, ["version", "anchors", "strips", "skins"]) and raw.skins is Array:
		raw = {"version": 1, "anchors": raw.anchors, "strips": raw.strips}
	var checked := validate_authored_layout(raw)
	if not checked.ok:
		result.warnings.append_array(checked.errors)
		return result
	var existing: Dictionary = root.get_meta("light_anchors", {})
	for group: String in ["anchors", "strips"]:
		for row: Dictionary in raw[group]:
			if group == "anchors" and existing.has(row.id):
				result.warnings.append("%s already belongs to the aircraft builder; keeping that anchor" % row.id)
				continue
			var host := root if row.node_path == "." else root.get_node_or_null(NodePath(row.node_path)) as Node3D
			if host == null or (host != root and not root.is_ancestor_of(host)) or host.name == "NightKit":
				result.warnings.append("%s host is missing; keeping automatic fitting" % row.id)
				continue
			var transform := _root_local(host, root)
			if not transform.is_finite() or not _invertible_mount(transform.basis):
				result.warnings.append("%s host transform is invalid; keeping automatic fitting" % row.id)
				continue
			if group == "anchors":
				var offset := _layout_v3(row.position_m)
				result.anchors[row.id] = {"position": transform * offset, "follow": NodePath(row.node_path), "follow_offset": offset, "gear_gated": row.gear_gated}
			else:
				result.strips[row.id] = row.duplicate(true)
	return result


## The model's bounds in its root frame, and the widest mesh's (the wing's) bounds.
static func bounds(root: Node3D, mounts_only := false) -> Dictionary:
	var all := AABB()
	var wing := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or (mounts_only and not is_mount_surface(mi, root)):
			continue
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != root:
			if n is Node3D:
				t = (n as Node3D).transform * t
			n = n.get_parent()
		var b := t * mi.get_aabb()
		all = b if first else all.merge(b)
		if first or b.size.x > wing.size.x:
			wing = b
		first = false
	return {all = all, wing = wing}


## The model's vertices in its root frame (every MeshInstance3D surface, hinged parts included).
static func vertices(root: Node3D) -> PackedVector3Array:
	return _geometry_arrays(root, true, false).points


## The model's triangles in its root frame, three vertices each (triangle surfaces only).
static func triangles(root: Node3D) -> PackedVector3Array:
	return _geometry_arrays(root, false, true).triangles


## Collect both views from each transformed surface once. Single-view callers keep
## their original mesh/surface filters; arrays belong to this call, not the mesh.
static func _geometry_arrays(root: Node3D, collect_points := true, collect_faces := true, mounts_only := false) -> Dictionary:
	var points := PackedVector3Array()
	var faces := PackedVector3Array()
	var host_starts := {}
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	for host_index in meshes.size():
		var mi := meshes[host_index] as MeshInstance3D
		if mi.mesh == null or (mounts_only and not is_mount_surface(mi, root)):
			continue
		var include_points := collect_points and (mi.mesh is ArrayMesh or mi.mesh is PrimitiveMesh)
		if not include_points and not collect_faces:
			continue
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != root:
			if n is Node3D:
				t = (n as Node3D).transform * t
			n = n.get_parent()
		for i in mi.mesh.get_surface_count():
			var include_faces := collect_faces and not (mi.mesh is ArrayMesh and
				(mi.mesh as ArrayMesh).surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES)
			if not include_points and not include_faces:
				continue
			var arrays: Array = mi.mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = t * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			if include_points:
				points.append_array(verts)
			if include_faces:
				if mounts_only:
					host_starts[faces.size()] = host_index
				var idx: Variant = arrays[Mesh.ARRAY_INDEX]
				if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
					for k: int in idx:
						faces.append(verts[k])
				else:
					faces.append_array(verts)
	return {points = points, triangles = faces, host_starts = host_starts}


## Under-wing lines {left, right}: the model's triangles are sliced by vertical planes at STRIP_STATIONS span stations
## per side. Each sliced triangle gives a chord segment; overlapping segments (within 1 cm) form one piece, so low- and
## high-poly wings behave alike. At the tip the piece with the longest chord is the wing (only the wing reaches it);
## walking inward, the substantial piece (> 3 cm) nearest the previous station's mid chord continues it, so split
## flaps, struts, gear and tail surfaces never take the strip. It runs STRIP_GAP_M below the piece's lowest point.
static func underwing_lines(tris: PackedVector3Array, half: float, top := false) -> Dictionary:
	var sections := _wing_sections(tris, half)
	return _wing_lines_from_sections(sections, top)


## Trace both skins from one set of cuts; each result owns its output lines.
static func wing_skin_lines(tris: PackedVector3Array, half: float) -> Dictionary:
	var sections := _wing_sections(tris, half)
	return {lower = _wing_lines_from_sections(sections, false), upper = _wing_lines_from_sections(sections, true)}


static func _wing_sections(tris: PackedVector3Array, half: float) -> Dictionary:
	var xs := PackedFloat64Array() # tip to root on each side
	for side: float in [-1.0, 1.0]:
		for k in range(STRIP_STATIONS - 1, -1, -1):
			xs.append(side * half * lerpf(STRIP_FROM, STRIP_TO, float(k) / float(STRIP_STATIONS - 1)))
	# Search a sorted copy, but keep output stations in their original tip-to-root
	# order. Every station retains the original triangle order, including ties.
	var station_order: Array[int] = []
	for j in xs.size():
		station_order.append(j)
	var sorted_xs := xs.duplicate()
	var searchable := is_finite(half)
	if searchable:
		station_order.sort_custom(func(u: int, v: int) -> bool: return xs[u] < xs[v])
		for j in xs.size():
			sorted_xs[j] = xs[station_order[j]]
	var segments := [] # per station: Array of [z_min, z_max, y_min, y_max]
	for x in xs:
		segments.append([])
	for i in range(0, tris.size() - 2, 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var face_normal := (b - a).cross(c - a)
		if not _is_vertical_dominant_face_normal(face_normal):
			continue
		var lo := minf(a.x, minf(b.x, c.x))
		var hi := maxf(a.x, maxf(b.x, c.x))
		if hi - lo < 1e-6:
			continue
		var first := 0
		var stop := xs.size()
		if searchable and is_finite(lo) and is_finite(hi):
			first = sorted_xs.bsearch(lo)
			stop = sorted_xs.bsearch(hi, false)
		for ordered_index in range(first, stop):
			var j: int = station_order[ordered_index]
			var x := xs[j]
			if x < lo or x > hi:
				continue
			var z0 := INF
			var z1 := -INF
			var y0 := INF
			var y1 := -INF
			# Preserve AB, BC, CA order without temporary edge arrays.
			for edge in 3:
				var p: Vector3 = a if edge == 0 else (b if edge == 1 else c)
				var q: Vector3 = b if edge == 0 else (c if edge == 1 else a)
				if (p.x - x) * (q.x - x) <= 0.0 and absf(q.x - p.x) > 1e-9:
					var hit := p.lerp(q, (x - p.x) / (q.x - p.x))
					z0 = minf(z0, hit.z)
					z1 = maxf(z1, hit.z)
					y0 = minf(y0, hit.y)
					y1 = maxf(y1, hit.y)
			if z0 < INF:
				segments[j].append([z0, z1, y0, y1])
	# Sort once from the original triangle order, including equal-start segments.
	for segs: Array in segments:
		segs.sort_custom(func(u: Array, v: Array) -> bool: return u[0] < v[0])
	return {xs = xs, segments = segments}


static func _wing_lines_from_sections(sections: Dictionary, top: bool) -> Dictionary:
	var xs: PackedFloat64Array = sections.xs
	var segments: Array = sections.segments
	var height_index := 3 if top else 2
	var lines := {left = PackedVector3Array(), right = PackedVector3Array()}
	var previous_mid := {left = NAN, right = NAN}
	for j in xs.size():
		var key := "left" if xs[j] < 0.0 else "right"
		var segs: Array = segments[j]
		if segs.is_empty():
			continue
		var pieces := [] # [z_min, z_max, y_min]
		for seg: Array in segs:
			if not pieces.is_empty() and seg[0] <= pieces[-1][1] + 0.01:
				pieces[-1][1] = maxf(pieces[-1][1], seg[1])
				pieces[-1][2] = maxf(pieces[-1][2], seg[height_index]) if top else minf(pieces[-1][2], seg[height_index])
			else:
				pieces.append([seg[0], seg[1], seg[height_index]])
		var best: Array = []
		for piece: Array in pieces:
			var extent: float = piece[1] - piece[0]
			var mid: float = (piece[0] + piece[1]) / 2.0
			if is_nan(previous_mid[key]):
				if best.is_empty() or extent > best[1] - best[0]:
					best = piece
			elif extent > 0.03 and (best.is_empty() or absf(mid - previous_mid[key]) < absf((best[0] + best[1]) / 2.0 - previous_mid[key])):
				best = piece
		if best.is_empty():
			continue
		previous_mid[key] = (best[0] + best[1]) / 2.0
		var line: PackedVector3Array = lines[key] # packed arrays are values: append, then store back
		line.append(Vector3(xs[j], best[2] + (STRIP_GAP_M if top else -STRIP_GAP_M), previous_mid[key]))
		lines[key] = line
	for key: String in ["left", "right"]: # back to root-to-tip order
		var reordered := PackedVector3Array()
		var line: PackedVector3Array = lines[key]
		for n in range(line.size() - 1, -1, -1):
			reordered.append(line[n])
		lines[key] = reordered
	return lines


## Keep broad upper/lower wing faces (|normal.y| > horizontal normal magnitude, i.e. under 45° from vertical).
## Side-facing fences and zero-area/non-finite triangles do not define a wing skin station.
static func _is_vertical_dominant_face_normal(normal: Vector3) -> bool:
	if not is_finite(normal.x) or not is_finite(normal.y) or not is_finite(normal.z):
		return false
	var scale := maxf(absf(normal.x), maxf(absf(normal.y), absf(normal.z)))
	if scale <= 0.0:
		return false
	var vertical := absf(normal.y) / scale
	var horizontal_x := normal.x / scale
	var horizontal_z := normal.z / scale
	return vertical * vertical > horizontal_x * horizontal_x + horizontal_z * horizontal_z


## Each surface owns an index stream so adjacent lens triangles can share vertices.
class LedSurface extends SurfaceTool:
	var vertex_count := 0

	func push(point: Vector3) -> void:
		add_vertex(point)
		vertex_count += 1

	func triangle(a: int, b: int, c: int) -> void:
		add_index(a)
		add_index(b)
		add_index(c)


## Ribbon vertices lie on the centerline; NORMAL is across and UV.x is side.
## Authored ribbons store normalized host-local path distance in UV.y for RGB patterns.
static func strip(name: String, line: PackedVector3Array, color := STRIP_COLOR, face := Vector3.DOWN, authored_across := false,
		width_m := STRIP_WIDTH_M, surface_normals := PackedVector3Array()) -> MeshInstance3D:
	var st := LedSurface.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var distances := PackedFloat64Array()
	distances.resize(line.size())
	for i in range(1, line.size()):
		distances[i] = distances[i - 1] + line[i - 1].distance_to(line[i])
	var length := maxf(distances[-1], 0.00001) if not distances.is_empty() else 1.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var normal := _strip_normal(surface_normals, i, face)
		var across := (b - a).cross(normal if authored_across or not surface_normals.is_empty() else Vector3.UP).normalized()
		var u0 := distances[i] / length if authored_across else 0.0
		var u1 := distances[i + 1] / length if authored_across else 0.0
		for corner: Array in [[a, -1.0, u0], [b, -1.0, u1], [b, 1.0, u1], [a, -1.0, u0], [b, 1.0, u1], [a, 1.0, u0]]:
			st.set_normal(across)
			var station_normal := _strip_normal(surface_normals, i + (1 if corner[0] == b else 0), face)
			st.set_tangent(Plane(station_normal, 1.0)) # halo outward face, independent of its across-strip NORMAL
			st.set_uv(Vector2(corner[1], corner[2]))
			st.set_uv2(Vector2(0.0, 1.0)) # physical-kit halo, not a physical vertex
			st.set_color(Color.WHITE)
			st.add_index(st.vertex_count)
			st.push(corner[0])
	var hardware := LedSurface.new()
	hardware.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(line.size() - 1):
		_tape_segment(hardware, line[i], line[i + 1], _strip_normal(surface_normals, i, face),
			_strip_normal(surface_normals, i + 1, face), width_m)
	var axis := Vector3.BACK if name == "strip_belly" else Vector3.LEFT if name in ["strip_left", "strip_top_left"] else Vector3.RIGHT
	var axis_range := _line_axis_range(line, axis)
	var led_count := clampi(int(floor(length / LED_PITCH_M)) + 1, 2, MAX_STRIP_LEDS)
	for index in led_count:
		# Half a package clear of each end, even on a short authored path.
		var station := length * (float(index) + 0.5) / float(led_count)
		var segment := clampi(distances.bsearch(station) - 1, 0, line.size() - 2)
		var blend := (station - distances[segment]) / maxf(distances[segment + 1] - distances[segment], 0.00001)
		var normal := _strip_normal(surface_normals, segment, face).lerp(_strip_normal(surface_normals, segment + 1, face), blend).normalized()
		var tangent := (line[segment + 1] - line[segment]).normalized()
		var across := normal.cross(tangent).normalized()
		normal = tangent.cross(across).normalized()
		var basis := Basis(across, normal, tangent)
		var centre := line[segment].lerp(line[segment + 1], blend) + normal * STRIP_THICKNESS_M
		var radius := minf(width_m * 0.24, 0.0032)
		var height := minf(width_m * 0.16, 0.0024)
		var axial_u := clampf((centre.dot(axis) - axis_range.x) / axis_range.y, 0.0, 1.0)
		_dome(st, centre, basis, radius, height, station / length, Color(axial_u, 1.0, 1.0), true)
		_dome(hardware, centre, basis, radius * 0.97, height * 0.96, 0.0, Color(0.72, 0.76, 0.73), false)
		# Copper contacts and ceramic package stay visible between individual LEDs.
		for side: float in [-1.0, 1.0]:
			var pad := centre + across * width_m * 0.34 * side + normal * 0.00005
			_hardware_quad(hardware, pad - across * width_m * 0.07 - tangent * radius,
				pad + across * width_m * 0.07 - tangent * radius, pad + across * width_m * 0.07 + tangent * radius,
				pad - across * width_m * 0.07 + tangent * radius, normal, Color(0.64, 0.30, 0.09))
	var material := ShaderMaterial.new()
	material.shader = STRIP_SHADER
	material.set_shader_parameter("light_color", color)
	material.set_shader_parameter("face_dir", face)
	material.set_shader_parameter("radiance", STRIP_RADIANCE)
	material.set_shader_parameter("width_m", width_m)
	var mesh := st.commit()
	mesh.surface_set_material(0, material)
	hardware.commit(mesh)
	mesh.surface_set_material(1, _hardware_material())
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.set_meta("lighting_centerline", line.duplicate())
	mi.set_meta("lighting_face", face)
	if not surface_normals.is_empty():
		mi.set_meta("lighting_surface_normals", surface_normals.duplicate())
	mi.set_meta("lighting_width_m", width_m)
	mi.set_meta("lighting_axis_range", axis_range)
	mi.set_meta("lighting_led_count", led_count)
	mi.set_meta("lighting_physical", true)
	if authored_across:
		mi.set_meta("lighting_path_uv", true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0 # the ribbon widens with distance
	return mi


static func _strip_normal(normals: PackedVector3Array, index: int, fallback: Vector3) -> Vector3:
	return normals[index] if index >= 0 and index < normals.size() else fallback


static func _line_axis_range(line: PackedVector3Array, axis: Vector3) -> Vector2:
	var minimum := INF
	var maximum := -INF
	for point in line:
		minimum = minf(minimum, point.dot(axis))
		maximum = maxf(maximum, point.dot(axis))
	return Vector2(minimum, maxf(maximum - minimum, 0.00001))


static func _hardware_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.3
	material.metallic = 0.08
	material.clearcoat_enabled = true
	material.clearcoat = 0.6
	material.clearcoat_roughness = 0.18
	material.backlight_enabled = true
	material.backlight = Color(0.12, 0.12, 0.12)
	return material


static func _hardware_quad(st: LedSurface, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
	var base := st.vertex_count
	st.set_normal(normal)
	st.set_color(color)
	st.set_uv(Vector2.ZERO)
	st.set_uv2(Vector2.ZERO)
	for point: Vector3 in [a, b, c, d]:
		st.push(point)
	if (b - a).cross(c - a).dot(normal) <= 0.0:
		st.triangle(base, base + 1, base + 2)
		st.triangle(base, base + 2, base + 3)
	else:
		st.triangle(base, base + 2, base + 1)
		st.triangle(base, base + 3, base + 2)


static func _tape_segment(st: LedSurface, a: Vector3, b: Vector3, na: Vector3, nb: Vector3, width: float) -> void:
	var direction := (b - a).normalized()
	var sa := direction.cross(na).normalized() * width * 0.5
	var sb := direction.cross(nb).normalized() * width * 0.5
	var al := a - sa
	var ar := a + sa
	var bl := b - sb
	var br := b + sb
	var ah := na * STRIP_THICKNESS_M
	var bh := nb * STRIP_THICKNESS_M
	var normal := (na + nb).normalized()
	var tape := Color(0.58, 0.62, 0.55)
	_hardware_quad(st, al + ah, ar + ah, br + bh, bl + bh, normal, tape)
	_hardware_quad(st, ar, al, bl, br, -normal, Color(0.17, 0.18, 0.16))
	_hardware_quad(st, al, al + ah, bl + bh, bl, -sa.normalized(), tape)
	_hardware_quad(st, ar + ah, ar, br, br + bh, sa.normalized(), tape)
	_hardware_quad(st, al, ar, ar + ah, al + ah, -direction, tape)
	_hardware_quad(st, br, bl, bl + bh, br + bh, direction, tape)


## Physical vertices and halos share one material and therefore one clock/profile update.
## UV2.x distinguishes true metre-space vertices; UV2.y opts a halo into the near-detail fade.
static func _dome(st: LedSurface, centre: Vector3, basis: Basis, radius: float, height: float,
		arc: float, color: Color, emissive: bool) -> void:
	const RINGS := 4
	const SIDES := 10
	var pole := st.vertex_count
	var scale_m := Vector3(radius, height, radius)
	st.set_color(color)
	st.set_uv2(Vector2.ONE if emissive else Vector2.ZERO)
	st.set_uv(Vector2(color.r if emissive else 0.0, arc))
	st.set_normal(basis.y.normalized())
	st.push(centre + basis.y * height)
	for ring in range(1, RINGS + 1):
		var theta := float(ring) * PI * 0.5 / float(RINGS)
		var ring_radius := sin(theta)
		var ring_height := cos(theta)
		var start := st.vertex_count
		for side in SIDES:
			var phi := float(side) * TAU / float(SIDES)
			var radial := Vector3(ring_radius * cos(phi), ring_height, ring_radius * sin(phi))
			st.set_normal((basis * (radial / scale_m)).normalized())
			st.set_uv(Vector2(color.r if emissive else radial.x, arc))
			st.push(centre + basis * (radial * scale_m))
			var next := (side + 1) % SIDES
			if ring == 1:
				st.triangle(pole, start + side, start + next)
			else:
				st.triangle(start - SIDES + side, start + side, start + next)
				st.triangle(start - SIDES + side, start + next, start - SIDES + next)


static func _fitted_or_authored_strip(root: Node3D, id: String, fallback: PackedVector3Array, face: Vector3, authored: Dictionary,
		normals := PackedVector3Array()) -> MeshInstance3D:
	var color := TOP_STRIP_COLOR if id.begins_with("strip_top_") else STRIP_COLOR
	if not authored.has(id):
		return strip(id, fallback, color, face, false, STRIP_WIDTH_M, normals) if fallback.size() >= 2 else null
	var row: Dictionary = authored[id]
	var line := PackedVector3Array()
	for point: Array in row.points_m: line.append(_layout_v3(point))
	var mesh := strip(id, line, color, _layout_v3(row.face), true, float(row.width_m))
	mesh.set_meta("follow", NodePath(row.node_path))
	mesh.set_meta("follow_transform", true)
	var host := root.get_node_or_null(NodePath(row.node_path)) as Node3D
	mesh.transform = _root_local(host, root)
	return mesh


## FW-35b: the belly line in the symmetry plane (x = 0). Each station's plane z = const cuts the triangles into
## segments; where a segment crosses x = 0 the skin is there. Starting at the station nearest the wing (the model
## origin), the lowest crossing is the belly; walking fore and aft, the crossing nearest the previous belly height
## (within BELLY_STEP_M) continues it, so a gear leg or tail skid below the fuselage never takes the strip.
static func belly_line(tris: PackedVector3Array, all: AABB) -> PackedVector3Array:
	var zs := PackedFloat64Array()
	for k in BELLY_STATIONS:
		zs.append(all.position.z + all.size.z * lerpf(BELLY_FROM, BELLY_TO, float(k) / float(BELLY_STATIONS - 1)))
	# Binary bounds include both triangle endpoints and repeated stations. Retain
	# the scan for descending/non-finite caller bounds, where bsearch is invalid.
	var ordered := true
	for j in zs.size():
		ordered = ordered and is_finite(zs[j]) and (j == 0 or zs[j] >= zs[j - 1])
	var crossings: Array = []
	for z in zs:
		crossings.append(PackedFloat64Array())
	for i in range(0, tris.size() - 2, 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var lo := minf(a.z, minf(b.z, c.z))
		var hi := maxf(a.z, maxf(b.z, c.z))
		if hi - lo < 1e-9:
			continue
		var first := 0
		var stop := zs.size()
		if ordered and is_finite(lo) and is_finite(hi):
			first = zs.bsearch(lo)
			stop = zs.bsearch(hi, false)
		for j in range(first, stop):
			var z := zs[j]
			if z < lo or z > hi:
				continue
			var hits: Array[Vector3] = []
			# Preserve AB, BC, CA order without temporary edge arrays.
			for edge in 3:
				var p: Vector3 = a if edge == 0 else (b if edge == 1 else c)
				var q: Vector3 = b if edge == 0 else (c if edge == 1 else a)
				if (p.z - z) * (q.z - z) <= 0.0 and absf(q.z - p.z) > 1e-9:
					hits.append(p.lerp(q, (z - p.z) / (q.z - p.z)))
			if hits.size() >= 2 and hits[0].x * hits[1].x <= 0.0 and absf(hits[1].x - hits[0].x) > 1e-9:
				var y := lerpf(hits[0].y, hits[1].y, -hits[0].x / (hits[1].x - hits[0].x))
				var list: PackedFloat64Array = crossings[j]
				list.append(y)
				crossings[j] = list
	var start := 0
	for j in zs.size():
		if absf(zs[j]) < absf(zs[start]):
			start = j
	var ys := PackedFloat64Array()
	ys.resize(zs.size())
	ys.fill(NAN)
	var seed_list: PackedFloat64Array = crossings[start]
	if seed_list.is_empty():
		return PackedVector3Array()
	ys[start] = Array(seed_list).min()
	for direction in [-1, 1]:
		var j: int = start + direction
		var previous: float = ys[start]
		while j >= 0 and j < zs.size():
			var best := NAN
			for y: float in crossings[j]:
				if absf(y - previous) <= BELLY_STEP_M and (is_nan(best) or absf(y - previous) < absf(best - previous)):
					best = y
			if is_nan(best):
				break
			ys[j] = best
			previous = best
			j += direction
	var line := PackedVector3Array()
	for j in zs.size():
		if not is_nan(ys[j]):
			line.append(Vector3(0.0, ys[j] - STRIP_GAP_M, zs[j]))
	return line


## The top of the fin: the highest point where the skin crosses the symmetry plane (x = 0) in the aft
## 1 - FIN_SEARCH_FROM of the airframe (model frame: -z nose). INF when nothing crosses there.
static func fin_top(tris: PackedVector3Array, all: AABB) -> Vector3:
	var from_z := all.position.z + all.size.z * FIN_SEARCH_FROM
	var best := Vector3(INF, -INF, INF)
	for i in range(0, tris.size() - 2, 3):
		for edge in 3:
			var p := tris[i + edge]
			var q := tris[i + (edge + 1) % 3]
			if p.x * q.x > 0.0 or absf(q.x - p.x) < 1e-9:
				continue
			var hit := p.lerp(q, -p.x / (q.x - p.x))
			if hit.z >= from_z and hit.y > best.y:
				best = hit
	return best if is_finite(best.y) and is_finite(best.x) else Vector3(INF, INF, INF)


## The wing's chord piece at span station x: [leading z, trailing z, lowest y] (longest chord through x), or [].
static func wing_piece(tris: PackedVector3Array, x: float) -> Array:
	var segs: Array = []
	for i in range(0, tris.size() - 2, 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		if x < minf(a.x, minf(b.x, c.x)) or x > maxf(a.x, maxf(b.x, c.x)):
			continue
		var z0 := INF
		var z1 := -INF
		var y0 := INF
		# Preserve AB, BC, CA order without temporary edge arrays.
		for edge in 3:
			var p: Vector3 = a if edge == 0 else (b if edge == 1 else c)
			var q: Vector3 = b if edge == 0 else (c if edge == 1 else a)
			if (p.x - x) * (q.x - x) <= 0.0 and absf(q.x - p.x) > 1e-9:
				var hit := p.lerp(q, (x - p.x) / (q.x - p.x))
				z0 = minf(z0, hit.z)
				z1 = maxf(z1, hit.z)
				y0 = minf(y0, hit.y)
		if z0 < INF:
			segs.append([z0, z1, y0])
	segs.sort_custom(func(u: Array, v: Array) -> bool: return u[0] < v[0])
	var pieces: Array = []
	for seg: Array in segs:
		if not pieces.is_empty() and seg[0] <= pieces[-1][1] + 0.01:
			pieces[-1][1] = maxf(pieces[-1][1], seg[1])
			pieces[-1][2] = minf(pieces[-1][2], seg[2])
		else:
			pieces.append(seg.duplicate())
	var best: Array = []
	for piece: Array in pieces:
		if best.is_empty() or piece[1] - piece[0] > best[1] - best[0]:
			best = piece
	return best


## FW-35b: ALL shows every light, NAV only the navigation lights and strobes, OFF none.
static func set_mode(kit: Node3D, mode: String) -> void:
	if kit == null or mode not in MODES:
		return
	kit.visible = mode != "off" or kit.get_meta("installation", "legacy") == "fitted"
	var groups: Dictionary = kit.get_meta("light_bindings", {})
	var supported: Array = kit.get_meta("supported_light_groups", GROUPS)
	for group: String in groups:
		var enabled := mode != "off" and group in supported and (mode == "all" or group in ["navigation", "strobe"])
		for light: Variant in groups[group]:
			if is_instance_valid(light):
				light.visible = enabled and bool(light.get_meta("gate_open", true))
	kit.set_meta("mode", mode)


## Bind luminous presentation nodes (including emissive effects) once, relative to the kit or by reference.
## Unsupported groups stay dark. Reject invalid/duplicate references before changing accepted bindings.
static func bind_groups(kit: Node3D, bindings: Dictionary, supported: Array = GROUPS) -> bool:
	if kit == null or supported.any(func(group: Variant) -> bool: return group not in GROUPS):
		return false
	var resolved := {}
	var seen: Array[Node3D] = []
	for group: String in bindings:
		if group not in GROUPS or not bindings[group] is Array:
			return false
		var lights: Array[Node3D] = []
		for reference: Variant in bindings[group]:
			var light: Node3D = reference as Node3D if reference is Node3D else kit.get_node_or_null(NodePath(str(reference))) as Node3D
			if light == null or light == kit or light in seen:
				return false
			lights.append(light)
			seen.append(light)
		resolved[group] = lights
	set_mode(kit, "off")
	kit.set_meta("light_bindings", resolved)
	kit.set_meta("supported_light_groups", supported.duplicate())
	set_mode(kit, "off")
	return true


## Own only emission overrides, never the imported mesh or its shared material. Prepare before the first frame,
## even when no kit is fitted yet: an imported emissive lens must also be dark in automatic daylight/OFF.
static func prepare_emission(root: Node3D) -> Dictionary:
	if root.has_meta("aircraft_light_emission"):
		return root.get_meta("aircraft_light_emission")
	var names: Dictionary = root.get_meta("light_material_groups", MATERIAL_GROUPS)
	var private_materials := {}
	var bindings := {materials = [], mode = "", gain = -1.0, exposure = -1.0, supported = root.get_meta("light_groups", GROUPS)}
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null:
			continue
		for surface: int in (1 if node.material_override != null else node.mesh.get_surface_count()):
			var source := node.get_active_material(surface) as BaseMaterial3D
			if source == null or not source.emission_enabled or source.has_meta(&"driven_emission"):
				continue
			var group := str(names.get(source.resource_name, ""))
			if group.is_empty() and not _makes_light(source):
				continue
			if not group.is_empty() and group not in GROUPS:
				continue
			var id := source.get_instance_id()
			if not private_materials.has(id):
				var material := source.duplicate() as BaseMaterial3D
				private_materials[id] = material
				if group.is_empty():
					Exposure.hold_glow(material) # LGT-17: a glowing livery or display that no switch drives
				else:
					bindings.materials.append({material = material, group = group, energy = source.emission_energy_multiplier})
			if node.material_override != null:
				node.material_override = private_materials[id]
			else:
				node.set_surface_override_material(surface, private_materials[id])
	root.set_meta("aircraft_light_emission", bindings)
	return bindings


static func _makes_light(material: BaseMaterial3D) -> bool:
	return material.emission_energy_multiplier > 0.0 and (material.emission_texture != null
		or material.emission.r + material.emission.g + material.emission.b > 0.0)


static func set_emission_mode(bindings: Dictionary, mode: String, gain: float = 1.0) -> void:
	if mode not in MODES or (bindings.mode == mode and bindings.gain == gain and bindings.exposure == Exposure.last):
		return
	for binding: Dictionary in bindings.materials:
		var enabled: bool = mode != "off" and binding.group in bindings.supported and (mode == "all" or binding.group in ["navigation", "strobe"])
		var material: BaseMaterial3D = binding.material
		material.emission_enabled = enabled
		material.emission_energy_multiplier = Exposure.lens_energy(float(binding.energy) * gain) if enabled else 0.0
	bindings.mode = mode
	bindings.gain = gain
	bindings.exposure = Exposure.last


## P51-V13: the anchored position of one kit light, or the bounds-derived fallback.
static func _anchor_position(anchors: Dictionary, key: String, fallback: Vector3) -> Vector3:
	var anchor: Variant = anchors.get(key)
	return (anchor as Dictionary).position if anchor is Dictionary and (anchor as Dictionary).get("position") is Vector3 else fallback


## P51-V13: copy an anchor's follow node (path from the model root) and gear gate onto a kit light. The offset is in the
## followed node's frame so the light rides a moving part (a rudder, a lowering lamp).
static func _anchored(light: Node3D, anchors: Dictionary, key: String) -> Node3D:
	var anchor: Variant = anchors.get(key)
	if not anchor is Dictionary:
		return light
	if (anchor as Dictionary).has("follow"):
		light.set_meta("follow", NodePath(str(anchor.follow)))
		light.set_meta("follow_offset", Vector3(anchor.get("follow_offset", Vector3.ZERO)))
	if bool((anchor as Dictionary).get("gear_gated", false)):
		light.set_meta("gear_gated", true)
	return light


## P51-V13: per presented frame, move following lights onto their parts and open gear-gated lamps only with the gear
## down and locked (extension 1). Rendering only; kits without anchored lights are untouched.
static func update_dynamic(kit: Node3D, root: Node3D, gear_extension: float) -> void:
	if kit == null or not is_instance_valid(kit) or root == null or not bool(kit.get_meta("dynamic", false)):
		return
	var regate := false
	var explicit_installation: bool = kit.get_meta("installation", "legacy") != "legacy"
	for child in kit.get_children():
		var light := child as Node3D
		if light == null:
			continue
		var host_exposed := true
		if light.has_meta("follow"):
			var target := root.get_node_or_null(light.get_meta("follow")) as Node3D
			if explicit_installation:
				host_exposed = target != null
				var parent := target
				while host_exposed and parent != null and parent != root:
					host_exposed = parent.visible
					parent = parent.get_parent_node_3d()
			if target != null:
				if bool(light.get_meta("follow_transform", false)):
					light.transform = _root_local(target, root) * Transform3D(light.get_meta("follow_transform_offset", Transform3D.IDENTITY))
				else:
					light.position = _root_local(target, root) * Vector3(light.get_meta("follow_offset", Vector3.ZERO))
		if light.has_meta("gear_gated") or (explicit_installation and light.has_meta("follow")):
			var open := host_exposed and (not light.has_meta("gear_gated") or (is_finite(gear_extension) and gear_extension >= 1.0))
			if bool(light.get_meta("gate_open", true)) != open:
				light.set_meta("gate_open", open)
				regate = true
		if light.has_meta("passive_shell"):
			var shell := (light.get_meta("passive_shell") as WeakRef).get_ref() as MeshInstance3D
			if shell != null:
				shell.transform = light.transform
				shell.visible = bool(light.get_meta("gate_open", true))
	if regate:
		set_mode(kit, str(kit.get_meta("mode", "all")))


static func _root_local(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Half the wingspan from the model's vertices (the widest single mesh is not the wing on every model: the Extra's
## is its stabilizer, the P-51's wing is split by side).
static func span_half(points: PackedVector3Array) -> float:
	var half := 0.0
	for v: Vector3 in points:
		half = maxf(half, absf(v.x))
	return half


## The wing tip on one side (+1 right, −1 left): the outermost 4 % of the span; returns {centre, trailing} where
## centre is the middle of those vertices' height and chord and trailing sits at 75 % of the chord toward the tail.
static func tip(points: PackedVector3Array, half: float, side: float) -> Dictionary:
	var y_min := INF
	var y_max := -INF
	var z_min := INF
	var z_max := -INF
	for v: Vector3 in points:
		if side * v.x >= half * 0.96:
			y_min = minf(y_min, v.y)
			y_max = maxf(y_max, v.y)
			z_min = minf(z_min, v.z)
			z_max = maxf(z_max, v.z)
	var y := (y_min + y_max) / 2.0
	var x := side * (half + 0.01)
	return {centre = Vector3(x, y, (z_min + z_max) / 2.0), trailing = Vector3(x, y, lerpf(z_min, z_max, 0.75)),
		leading_z = z_min}


## A self-luminous point (render/world/light_sprite.gdshader) with the current exposure.
static func sprite(name: String, color: Color, position: Vector3, size_m: float, radiance := LED_RADIANCE,
		flash := Vector4(1.0, 0.0, 0.0, 0.0), min_px := NAV_MIN_PX, display_cap := NAV_DISPLAY_CAP) -> MeshInstance3D:
	Exposure.register() # before the shader compiles
	LightingPolicy.register()
	var material := ShaderMaterial.new()
	material.shader = SPRITE_SHADER
	material.set_shader_parameter("aircraft_emitter", true)
	material.set_shader_parameter("light_color", color)
	material.set_shader_parameter("radiance", radiance)
	material.set_shader_parameter("size_m", size_m)
	material.set_shader_parameter("flash", flash)
	material.set_shader_parameter("min_px", min_px)
	material.set_shader_parameter("display_cap", display_cap)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = quad
	mi.position = position
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16.0 # the billboard grows with distance
	return mi


## A fixed-wing bulb keeps the same semantic node and surface-zero material as its halo.
## Generic field/rotor sprites retain their existing geometry and rendering contract.
static func bulb(name: String, color: Color, position: Vector3, size_m: float, radiance := LED_RADIANCE,
		flash := Vector4(1.0, 0.0, 0.0, 0.0), min_px := NAV_MIN_PX, display_cap := NAV_DISPLAY_CAP,
		clear_package := false) -> MeshInstance3D:
	var light := sprite(name, color, position, size_m, radiance, flash, min_px, display_cap)
	var material := light.mesh.surface_get_material(0)
	var st := LedSurface.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector2 in [Vector2(-0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, -0.5),
			Vector2(-0.5, 0.5), Vector2(0.5, -0.5), Vector2(-0.5, -0.5)]:
		st.set_normal(Vector3.BACK)
		st.set_color(Color.WHITE)
		st.set_uv(corner + Vector2(0.5, 0.5))
		st.set_uv2(Vector2(0.0, 1.0))
		st.add_index(st.vertex_count)
		st.push(Vector3(corner.x, corner.y, 0.0))
	var lens_centre := Vector3.UP * size_m * (0.25 if clear_package else 0.06)
	var dome_height := size_m * (0.42 if clear_package else 0.48)
	_dome(st, lens_centre, Basis.IDENTITY, size_m * 0.42, dome_height, 0.0, Color.WHITE, true)
	var mesh := st.commit()
	mesh.surface_set_material(0, material)
	var hardware := LedSurface.new()
	hardware.begin(Mesh.PRIMITIVE_TRIANGLES)
	_dome(hardware, Vector3.ZERO, Basis.IDENTITY, size_m * 0.54, size_m * 0.10, 0.0, Color(0.12, 0.14, 0.15), false)
	# A dark passive diffuser leaves room for colored emission at night exposure;
	# a pale opaque core adds white over the entire lens and erases navigation hue.
	if clear_package:
		_dome(hardware, Vector3.UP * size_m * 0.10, Basis.IDENTITY, size_m * 0.16, size_m * 0.09,
			0.0, Color(0.42, 0.39, 0.31), false)
	else:
		_dome(hardware, lens_centre, Basis.IDENTITY, size_m * 0.41, size_m * 0.46, 0.0, Color(0.025, 0.03, 0.03), false)
	hardware.commit(mesh)
	mesh.surface_set_material(1, _hardware_material())
	if clear_package:
		var cover := LedSurface.new()
		cover.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lower := Vector3.UP * size_m * 0.085
		for segment in 10:
			var theta := TAU * segment / 10.0
			var next := TAU * (segment + 1) / 10.0
			var a := size_m * 0.42 * Vector3(cos(theta), 0, sin(theta))
			var b := size_m * 0.42 * Vector3(cos(next), 0, sin(next))
			_hardware_quad(cover, lower + a, lower + b, lens_centre + b, lens_centre + a,
				(a + b).normalized(), Color.WHITE)
		_dome(cover, lens_centre, Basis.IDENTITY, size_m * 0.42, dome_height, 0.0, Color.WHITE, false)
		cover.commit(mesh)
		var resin := StandardMaterial3D.new()
		resin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		resin.albedo_color = Color(0.78, 0.83, 0.86, 0.19)
		resin.roughness = 0.14
		resin.clearcoat_enabled = true
		resin.clearcoat = 0.8
		resin.clearcoat_roughness = 0.12
		mesh.surface_set_material(2, resin)
	light.mesh = mesh
	light.custom_aabb = AABB(Vector3(-size_m, -size_m * 0.1, -size_m), Vector3(size_m * 2.0, size_m * 1.2, size_m * 2.0))
	light.set_meta("lighting_physical", true)
	return light


## Native Godot TriangleMesh builds a CPU BVH and performs finite segment queries.
## It is local to this value-only fitting job, never retained or attached to the scene.
static func _surface_bvh(tris: PackedVector3Array, wing_only := false, host_starts: Dictionary = {}) -> TriangleMesh:
	var faces := PackedVector3Array()
	var face_hosts := PackedInt32Array()
	var host_index := -1
	for index in range(0, tris.size() - 2, 3):
		if host_starts.has(index):
			host_index = host_starts[index]
		var a := tris[index]
		var b := tris[index + 1]
		var c := tris[index + 2]
		if not a.is_finite() or not b.is_finite() or not c.is_finite():
			continue
		var normal := (b - a).cross(c - a)
		if normal.length_squared() <= 1.0e-16 or (wing_only and not _is_vertical_dominant_face_normal(normal)):
			continue
		faces.append(a * SURFACE_QUERY_SCALE)
		faces.append(b * SURFACE_QUERY_SCALE)
		faces.append(c * SURFACE_QUERY_SCALE)
		if not host_starts.is_empty():
			face_hosts.append(host_index)
	if faces.is_empty():
		return null
	var bvh := TriangleMesh.new()
	if not face_hosts.is_empty():
		bvh.set_meta("face_hosts", face_hosts)
	return bvh if bvh.create_from_faces(faces) else null


## Test the rendered backing's two edges at both endpoints and its center and
## edges halfway along the segment. A mesh's far skin is outside this short ray.
static func _supported_tape_segment(bvh: TriangleMesh, hosts: PackedInt32Array, host: int,
		a: Vector3, b: Vector3, na: Vector3, nb: Vector3, width: float) -> bool:
	const MAX_GAP_M := 0.0005
	const MAX_PENETRATION_M := 0.00015
	var tangent := (b - a).normalized()
	var side_a := tangent.cross(na).normalized() * (width * 0.5)
	var side_b := tangent.cross(nb).normalized() * (width * 0.5)
	if side_a.is_zero_approx() or side_b.is_zero_approx() or side_a.dot(side_b) <= 0.0:
		return false
	for row in 3:
		var weight := float(row) * 0.5
		var normal := na.lerp(nb, weight).normalized()
		var center := a.lerp(b, weight)
		var side := side_a.lerp(side_b, weight)
		for column in range(-1, 2):
			if column == 0 and row != 1:
				continue # These two center hits were used to fit the endpoints.
			var point := center + side * float(column)
			var hit := bvh.intersect_segment((point + normal * MAX_PENETRATION_M) * SURFACE_QUERY_SCALE,
				(point - normal * MAX_GAP_M) * SURFACE_QUERY_SCALE)
			if hit.is_empty() or Vector3(hit.normal).dot(normal) < 0.35:
				return false
			if not hosts.is_empty() and hosts[int(hit.face_index)] != host:
				return false
	return true


static func _fit_surface_line(line: PackedVector3Array, bvh: TriangleMesh, face: Vector3, width := 0.0) -> Dictionary:
	var fitted := PackedVector3Array()
	var normals := PackedVector3Array()
	if line.size() < 2 or bvh == null:
		return {line = fitted, normals = normals, host_index = -1}
	var hosts: PackedInt32Array = bvh.get_meta("face_hosts", PackedInt32Array())
	var host := -1
	var runs: Array[Dictionary] = []
	var tested := 0
	for segment in range(line.size() - 1):
		var count := maxi(1, int(ceil(line[segment].distance_to(line[segment + 1]) / SURFACE_STATION_M)))
		for station in range(count + (1 if segment == line.size() - 2 else 0)):
			if tested >= MAX_SURFACE_STATIONS:
				return {line = PackedVector3Array(), normals = PackedVector3Array(), host_index = -1}
			tested += 1
			var point := line[segment].lerp(line[segment + 1], float(station) / float(count))
			# Start outside the entire local search envelope: an interpolated coarse
			# station can lie inside a concave skin. Starting there would hit the far skin;
			# TriangleMesh orients hit normals toward the ray, so its normal cannot detect that error.
			var hit := bvh.intersect_segment((point + face * SURFACE_SEARCH_M) * SURFACE_QUERY_SCALE,
				(point - face * SURFACE_SEARCH_M) * SURFACE_QUERY_SCALE)
			var normal: Vector3 = hit.get("normal", Vector3.ZERO)
			if normal.dot(face) < 0.0:
				normal = -normal
			if hit.is_empty() or normal.dot(face) < 0.35:
				if fitted.size() >= 2: runs.append({line = fitted, normals = normals, host_index = host})
				fitted = PackedVector3Array()
				normals = PackedVector3Array()
				continue
			var next_host := hosts[int(hit.face_index)] if not hosts.is_empty() else -1
			var contact := Vector3(hit.position) / SURFACE_QUERY_SCALE + normal * STRIP_GAP_M
			if not fitted.is_empty() and (next_host != host or (width > 0.0 and not
					_supported_tape_segment(bvh, hosts, host, fitted[-1], contact, normals[-1], normal, width))):
				if fitted.size() >= 2: runs.append({line = fitted, normals = normals, host_index = host})
				fitted = PackedVector3Array()
				normals = PackedVector3Array()
			host = next_host
			fitted.append(contact)
			normals.append(normal)
	if fitted.size() >= 2: runs.append({line = fitted, normals = normals, host_index = host})
	# A winglet, cutout or disconnected tip must not erase the useful wing run or
	# produce tape spanning empty air. Keep the longest continuous contacted run.
	var best := {line = PackedVector3Array(), normals = PackedVector3Array(), host_index = -1}
	var longest := 0.0
	for run: Dictionary in runs:
		var length := 0.0
		var points: PackedVector3Array = run.line
		for index in range(1, points.size()): length += points[index - 1].distance_to(points[index])
		if length > longest:
			longest = length
			best = run
	return best


## Compact model-local measurements, made before attaching any kit. No scene nodes,
## meshes, materials or full triangle buffers survive in this result.
static func prepare_layout(root: Node3D) -> Dictionary:
	var all: AABB = bounds(root, true).all
	return layout_from_geometry(_geometry_arrays(root, true, true, true), all, not (root.get_meta("light_anchors", {}) as Dictionary).has("landing"))


## Pure value geometry: safe for an owned Home worker, never touches Nodes or GPU resources.
static func layout_from_geometry(geometry: Dictionary, all: AABB, needs_landing: bool) -> Dictionary:
	var points: PackedVector3Array = geometry.points
	var half := span_half(points)
	if points.is_empty() or not all.is_finite() or not is_finite(half) or half <= 0.00001:
		return {"valid": false, "bounds": all}
	var tris: PackedVector3Array = geometry.triangles
	var skins := wing_skin_lines(tris, half)
	var host_starts: Dictionary = geometry.get("host_starts", {})
	var wing_bvh := _surface_bvh(tris, true, host_starts)
	var strip_hosts := {}
	var skin_normals := {lower = {}, upper = {}}
	for layer: String in ["lower", "upper"]:
		for side: String in ["left", "right"]:
			var fitted := _fit_surface_line(skins[layer][side], wing_bvh, Vector3.DOWN if layer == "lower" else Vector3.UP, STRIP_WIDTH_M)
			skins[layer][side] = fitted.line
			skin_normals[layer][side] = fitted.normals
			strip_hosts[("strip_" if layer == "lower" else "strip_top_") + side] = fitted.host_index
	var belly := _fit_surface_line(belly_line(tris, all), _surface_bvh(tris, false, host_starts), Vector3.DOWN, STRIP_WIDTH_M)
	strip_hosts["strip_belly"] = belly.host_index
	var left := tip(points, half, -1.0)
	var right := tip(points, half, 1.0)
	# A bounds-height guess can float above a tapered tail. Start from actual aft
	# center-body geometry; creator/builder anchors still override this fallback.
	var tail := Vector3(0.0, all.position.y + all.size.y * 0.6, all.end.z)
	var aft := -INF
	for point: Vector3 in points:
		if absf(point.x) <= half * 0.25 and point.z > aft:
			aft = point.z
			tail = point
	tail += Vector3.BACK * 0.001
	var landing := Vector3.ZERO
	if needs_landing:
		var piece := wing_piece(tris, -LANDING_SPAN * half)
		landing = Vector3(0.0, (left.centre.y + right.centre.y) / 2.0, minf(left.leading_z, right.leading_z)) if piece.is_empty() else Vector3(-LANDING_SPAN * half, float(piece[2]) - 0.003, float(piece[0]) + 0.01)
	return {bounds = all, skins = skins, skin_normals = skin_normals, strip_hosts = strip_hosts, left = left, right = right, tail = tail,
		belly = belly.line, belly_normals = belly.normals, landing = landing, fin_top = fin_top(tris, all)}


## Adds an independent kit. A caller may reuse measurements only for the same
## validated geometry and local pose; authored anchors and crash hosts stay local.
static func attach(root: Node3D, prepared_layout: Dictionary = {}, installation := "legacy") -> Node3D:
	var model_basis := Basis.IDENTITY
	if installation == "fitted":
		model_basis = root.global_basis if root.is_inside_tree() else _root_local(root, null).basis
	# The Gram matrix tracks physical scale and shear independently of aircraft attitude.
	var metric := model_basis.transposed() * model_basis
	var mirrored := model_basis.determinant() < 0.0
	var existing := root.get_node_or_null("NightKit") as Node3D
	if existing != null:
		if not existing.has_meta("installation"):
			return existing
		if str(existing.get_meta("installation")) == installation and (installation != "fitted"
				or ((existing.get_meta("installation_metric", Basis.IDENTITY) as Basis).is_equal_approx(metric)
				and bool(existing.get_meta("installation_mirrored", false)) == mirrored)):
			return existing
		root.remove_child(existing)
		existing.free()
	var kit := Node3D.new()
	kit.name = "NightKit"
	kit.set_meta("installation", installation)
	if installation == "fitted":
		kit.set_meta("installation_metric", metric)
		kit.set_meta("installation_mirrored", mirrored)
	if installation == "none":
		return _attach_factory_lights(root, kit)
	var layout := prepare_layout(root) if prepared_layout.is_empty() else prepared_layout
	kit.set_meta("geometry_layout", layout)
	if not bool(layout.get("valid", true)) or (installation == "fitted" and
		(not model_basis.is_finite() or absf(model_basis.determinant()) < 1e-18)):
		kit.set_meta("layout_warnings", PackedStringArray(["Aircraft geometry has no usable span; lighting fitting was skipped"]))
		root.add_child(kit)
		bind_groups(kit, {}, [])
		return kit
	var all: AABB = layout.bounds
	var lines: Dictionary = layout.skins.lower
	var left: Dictionary = layout.left
	var right: Dictionary = layout.right
	# P51-V13 (optional): a model may publish "light_anchors" (model-local positions of its own lenses, an optional node to
	# follow, a gear gate for a lamp that only works with the gear down and locked); absent keeps the bounds-derived kit.
	var authored := resolve_authored_layout(root)
	kit.set_meta("layout_warnings", authored.warnings)
	for layer: String in ["lower", "upper"]:
		for side: String in ["left", "right"]:
			var id := ("strip_" if layer == "lower" else "strip_top_") + side
			if (layout.skins[layer][side] as PackedVector3Array).size() < 2 and not authored.strips.has(id):
				var warnings: PackedStringArray = kit.get_meta("layout_warnings")
				warnings.append("%s has no continuous skin contact; automatic tape fitting was skipped" % id)
				kit.set_meta("layout_warnings", warnings)
	var anchors: Dictionary = (root.get_meta("light_anchors", {}) as Dictionary).duplicate(true)
	anchors.merge(authored.anchors)
	kit.add_child(_anchored(bulb("nav_left", Color(1.0, 0.06, 0.04), _anchor_position(anchors, "nav_left", left.centre), NAV_SIZE_M), anchors, "nav_left"))
	kit.add_child(_anchored(bulb("nav_right", Color(0.08, 1.0, 0.25), _anchor_position(anchors, "nav_right", right.centre), NAV_SIZE_M), anchors, "nav_right"))
	kit.add_child(_anchored(bulb("nav_tail", Color(1.0, 1.0, 1.0), _anchor_position(anchors, "nav_tail", layout.get("tail", Vector3(0.0, all.position.y + all.size.y * 0.6, all.end.z + 0.01))), NAV_SIZE_M), anchors, "nav_tail"))
	kit.add_child(_anchored(bulb("strobe_left", Color(1.0, 1.0, 1.0), _anchor_position(anchors, "strobe_left", left.trailing), NAV_SIZE_M * 1.4, LED_RADIANCE, STROBE), anchors, "strobe_left"))
	kit.add_child(_anchored(bulb("strobe_right", Color(1.0, 1.0, 1.0), _anchor_position(anchors, "strobe_right", right.trailing), NAV_SIZE_M * 1.4, LED_RADIANCE, STROBE), anchors, "strobe_right"))
	# Authored beacon seats use the same light state and simulation clock; without one, the beacon sits on the fin top.
	for key: String in ["strobe_dorsal", "strobe_ventral"]:
		if anchors.has(key):
			kit.add_child(_anchored(bulb(key, BEACON_COLOR, _anchor_position(anchors, key, Vector3.ZERO), BEACON_SIZE_M, LED_RADIANCE, BEACON), anchors, key))
	var fin: Vector3 = layout.get("fin_top", Vector3(INF, INF, INF))
	if not anchors.has("strobe_dorsal") and fin.is_finite():
		var beacon := bulb("strobe_dorsal", BEACON_COLOR, fin + Vector3.UP * STRIP_GAP_M, BEACON_SIZE_M, LED_RADIANCE, BEACON)
		beacon.basis = _mount_basis(Vector3.UP)
		kit.add_child(beacon)
	Exposure.register()
	var top_lines: Dictionary = layout.skins.upper
	for key: String in ["left", "right"]:
		var line: PackedVector3Array = lines[key]
		var lower_strip := _fitted_or_authored_strip(root, "strip_" + key, line, Vector3.DOWN, authored.strips, (layout.get("skin_normals", {}).get("lower", {}) as Dictionary).get(key, PackedVector3Array()))
		if lower_strip != null: kit.add_child(lower_strip)
		var top_line: PackedVector3Array = top_lines[key]
		var upper_strip := _fitted_or_authored_strip(root, "strip_top_" + key, top_line, Vector3.UP, authored.strips, (layout.get("skin_normals", {}).get("upper", {}) as Dictionary).get(key, PackedVector3Array()))
		if upper_strip != null: kit.add_child(upper_strip)
	var belly: PackedVector3Array = layout.belly
	var belly_strip := _fitted_or_authored_strip(root, "strip_belly", belly, Vector3.DOWN, authored.strips, layout.get("belly_normals", PackedVector3Array()))
	if belly_strip != null: kit.add_child(belly_strip)
	# An authored anchor is the lens face. The legacy bounds fallback is inside the leading edge.
	var landing := _landing_beam("landing_light", _anchor_position(anchors, "landing", layout.landing))
	var lamp_ahead := Vector3.ZERO if anchors.has("landing") else Vector3(0, 0, -0.012)
	kit.add_child(_anchored(bulb("landing_lamp", landing.light_color, landing.position + lamp_ahead, NAV_SIZE_M), anchors, "landing"))
	kit.add_child(_anchored(landing, anchors, "landing"))
	if anchors.has("landing_right"):
		var companion := _landing_beam("landing_light_right", _anchor_position(anchors, "landing_right", landing.position))
		kit.add_child(_anchored(companion, anchors, "landing_right"))
		kit.add_child(_anchored(bulb("landing_lamp_right", companion.light_color, companion.position, NAV_SIZE_M), anchors, "landing_right"))
	if installation == "fitted":
		_fit_removable_bulbs(root, kit, anchors, model_basis)
	else:
		_seat_bulbs(root, kit, anchors)
	_mark_hosts(root, kit, layout.get("strip_hosts", {}))
	if not anchors.is_empty() or not authored.strips.is_empty() or bool(kit.get_meta("dynamic", false)):
		kit.set_meta("dynamic", true) # update_dynamic() has following or gated lights to serve
	root.add_child(kit)
	var bindings := {navigation = [], strobe = [], landing = [], orientation = []}
	for child: Node3D in kit.get_children():
		var label := str(child.name)
		var anchor_role := label.replace("landing_lamp", "landing").replace("landing_light", "landing")
		if anchors.has(anchor_role) and not anchors[anchor_role].get("enabled", true):
			child.visible = false
			continue
		var group := "navigation" if label.begins_with("nav_") else "strobe" if label.begins_with("strobe_") else "landing" if label.begins_with("landing_") else "orientation"
		bindings[group].append(child)
	_configure_landing_pairs(bindings.landing)
	if installation == "fitted":
		_split_passive_hardware(kit, bindings, root.get_meta("light_groups", GROUPS))
	bind_groups(kit, bindings, root.get_meta("light_groups", GROUPS))
	set_mode(kit, "all")
	return kit


## A factory-only build pays no geometry-fit cost. Factory lens covers already belong to the airframe.
static func _attach_factory_lights(root: Node3D, kit: Node3D) -> Node3D:
	var anchors: Dictionary = root.get_meta("light_anchors", {})
	var groups := {navigation = [], strobe = [], landing = []}
	for id: String in AUTHORED_ANCHORS:
		var anchor: Dictionary = anchors.get(id, {})
		if not anchor.get("enabled", true) or not anchor.get("position") is Vector3:
			continue
		var is_landing := id.begins_with("landing")
		var is_strobe := id.begins_with("strobe")
		var group := "landing" if is_landing else "strobe" if is_strobe else "navigation"
		var label := id.replace("landing", "landing_lamp") if is_landing else id
		var color := _factory_color(id)
		var lamp := sprite(label, color, anchor.position, NAV_SIZE_M, LED_RADIANCE,
			(BEACON if id in ["strobe_dorsal", "strobe_ventral"] else STROBE) if is_strobe else Vector4(1, 0, 0, 0), NAV_MIN_PX, NAV_DISPLAY_CAP)
		lamp.basis = _factory_basis(id, anchor)
		kit.add_child(_anchored(lamp, anchors, id))
		groups[group].append(lamp)
		if is_landing:
			var beam := _landing_beam(id.replace("landing", "landing_light"), anchor.position)
			kit.add_child(_anchored(beam, anchors, id))
			groups[group].append(beam)
	_configure_landing_pairs(groups.landing)
	if kit.get_child_count() > 0:
		_mark_hosts(root, kit)
	root.add_child(kit)
	bind_groups(kit, groups, root.get_meta("light_groups", GROUPS))
	set_mode(kit, "all")
	return kit


static func _landing_beam(label: String, aperture: Vector3) -> SpotLight3D:
	var beam := SpotLight3D.new()
	beam.name = label
	beam.position = aperture
	beam.rotation.x = LANDING_PITCH_RAD
	beam.light_color = _factory_color("landing")
	beam.light_energy = LANDING_ENERGY
	beam.spot_range = LANDING_RANGE_M
	beam.spot_angle = LANDING_ANGLE_DEG
	landing_lamp.apply_falloff(beam)
	beam.spot_angle_attenuation = 1.0
	return beam


## Split the rated output once, after unsupported seats and disabled anchors have been excluded.
static func _configure_landing_pairs(group: Array) -> void:
	var beams := group.filter(func(node: Node3D) -> bool: return node is SpotLight3D)
	for beam: SpotLight3D in beams:
		beam.light_energy = LANDING_ENERGY / beams.size()
		# Keep the halo aligned with the seated beam even when its host moves with the gear.
		var label := str(beam.name).replace("landing_light", "landing_lamp")
		var lamp := beam.get_parent().get_node(NodePath(label)) as MeshInstance3D
		var material := lamp.get_active_material(0) as ShaderMaterial
		var axis := (lamp.basis.inverse() * -beam.basis.z).normalized()
		material.set_shader_parameter("landing_cone", Vector4(axis.x, axis.y, axis.z, cos(deg_to_rad(beam.spot_angle))))


static func _factory_basis(id: String, anchor: Dictionary) -> Basis:
	var axis := Vector3.UP
	if id.begins_with("landing"): axis = Vector3.FORWARD.rotated(Vector3.RIGHT, LANDING_PITCH_RAD)
	elif id.ends_with("_left"): axis = Vector3.LEFT
	elif id.ends_with("_right"): axis = Vector3.RIGHT
	elif id == "nav_tail": axis = Vector3.BACK
	elif id == "strobe_ventral": axis = Vector3.DOWN
	var declared: Variant = anchor.get("normal")
	if declared is Vector3 and declared.is_finite() and declared.length_squared() > 0.000001:
		axis = declared.normalized()
	return _mount_basis(axis)


static func _factory_color(id: String) -> Color:
	match id:
		"nav_left": return Color(1.0, 0.06, 0.04)
		"nav_right": return Color(0.08, 1.0, 0.25)
		"strobe_dorsal", "strobe_ventral": return Color(1.0, 0.045, 0.015)
	return LANDING_COLOR if id.begins_with("landing") else Color.WHITE


static func _fit_removable_bulbs(root: Node3D, kit: Node3D, anchors: Dictionary, model_basis: Basis) -> void:
	var factory: Dictionary = root.get_meta("light_anchors", {})
	# A factory lens already has a cover. Its sprite supplies the optical signal only.
	for id: String in anchors:
		var label := id.replace("landing", "landing_lamp") if id.begins_with("landing") else id
		var lamp := kit.get_node_or_null(NodePath(label)) as MeshInstance3D
		if lamp == null or not anchors[id].get("enabled", true): continue
		if factory.has(id):
			var quad := QuadMesh.new()
			quad.size = Vector2.ONE
			quad.material = lamp.mesh.surface_get_material(0)
			lamp.mesh = quad
			lamp.basis = _factory_basis(id, factory[id])
			lamp.remove_meta("lighting_physical")
	_seat_bulbs(root, kit, anchors, true, model_basis)
	for id: String in ["landing", "landing_right"]:
		if factory.has(id): continue
		var lamp := kit.get_node_or_null(NodePath(id.replace("landing", "landing_lamp"))) as MeshInstance3D
		if lamp == null: continue
		_aim_landing_socket(lamp)
		var beam := kit.get_node(NodePath(id.replace("landing", "landing_light"))) as SpotLight3D
		beam.position = lamp.position + lamp.basis.y * float(lamp.get_meta("lamp_aperture_offset_m"))
		beam.basis = Basis(lamp.basis.x, lamp.basis.z, -lamp.basis.y)
		beam.set_meta("lighting_surface_host", lamp.get_meta("lighting_surface_host"))
		beam.set_meta("follow", lamp.get_meta("lighting_surface_host"))


## Join the verified skin footprint to the tilted lens flange. Both end rings clear
## the opposite plane, even on an underside mount. All dimensions are in socket metres.
static func _aim_landing_socket(lamp: MeshInstance3D) -> void:
	var seat := lamp.transform
	var axis := (seat.basis.inverse() * Vector3.FORWARD.rotated(Vector3.RIGHT, LANDING_PITCH_RAD)).normalized()
	if axis.is_equal_approx(Vector3.UP): return
	var radius := float(lamp.get_meta("lamp_diameter_m")) * 0.54 / 0.84
	var tilt := Basis(Quaternion(Vector3.UP, axis))
	var rise := radius * (Vector3.UP.cross(axis).length() + 0.1)
	var optic := Transform3D(tilt, (Vector3.UP + axis) * rise / (1.0 + axis.y))
	var foot := optic.affine_inverse()
	var housing := LedSurface.new()
	housing.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 10:
		var angle := TAU * side / 10.0
		var next := TAU * (side + 1) / 10.0
		var a := Vector3(cos(angle), 0, sin(angle)) * radius
		var b := Vector3(cos(next), 0, sin(next)) * radius
		var outward := ((a + b) + foot.basis * (a + b)).normalized()
		_hardware_quad(housing, foot * a, foot * b, b, a, outward, Color(0.12, 0.14, 0.15))
	var mesh := lamp.mesh as ArrayMesh
	housing.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mesh.surface_get_material(1))
	lamp.transform = seat * optic


static func _resize_retrofit_bulb(lamp: MeshInstance3D, diameter: float) -> void:
	var mat := lamp.mesh.surface_get_material(0) as ShaderMaterial
	var nominal := diameter / 0.84
	var replacement := bulb(str(lamp.name), mat.get_shader_parameter("light_color"), lamp.position,
		nominal, mat.get_shader_parameter("radiance"), mat.get_shader_parameter("flash"),
		mat.get_shader_parameter("min_px"), mat.get_shader_parameter("display_cap"), true)
	lamp.mesh = replacement.mesh
	lamp.custom_aabb = replacement.custom_aabb
	replacement.free()
	var fitted_material := lamp.mesh.surface_get_material(0) as ShaderMaterial
	fitted_material.set_shader_parameter("halo_reference_m", NAV_SIZE_M * (1.4 if str(lamp.name).begins_with("strobe") else 1.0))
	lamp.set_meta("lamp_aperture_offset_m", nominal * 0.67)
	lamp.set_meta("lamp_diameter_m", diameter)


static func _split_passive_hardware(kit: Node3D, bindings: Dictionary, supported: Array) -> void:
	var passive := Node3D.new()
	passive.name = "PassiveHardware"
	kit.add_child(passive)
	for group: String in supported:
		for node: Node3D in bindings.get(group, []):
			if not node is MeshInstance3D or not node.mesh is ArrayMesh or node.mesh.get_surface_count() < 2:
				continue
			var source := node.mesh as ArrayMesh
			var shell := MeshInstance3D.new()
			shell.name = node.name
			var hardware := ArrayMesh.new()
			for index in range(1, source.get_surface_count()):
				hardware.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(index))
				hardware.surface_set_material(index - 1, source.surface_get_material(index))
			shell.mesh = hardware
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shell.transform = node.transform
			shell.set_meta("crash_no_bounds", true)
			if node.has_meta("crash_follow"):
				shell.set_meta("crash_follow", node.get_meta("crash_follow"))
			passive.add_child(shell)
			node.set_meta("passive_shell", weakref(shell))
			while source.get_surface_count() > 1:
				source.surface_remove(source.get_surface_count() - 1)


## A socket's whole decagonal base must be supported by one connected skin patch.
## Project into millimetres to keep the clipping tolerance below seat detail. Limit work
## on pathological imported meshes and decline the seat when coverage is uncertain.
static func _fit_package(hit: Dictionary) -> float:
	if hit.is_empty(): return 0.0
	var host := hit.host as MeshInstance3D
	var seat := Transform3D(_metric_mount_basis(hit.normal, hit.get("model_basis", Basis.IDENTITY)), hit.position)
	var to_seat := seat.affine_inverse() * (hit.host_inverse as Transform3D).affine_inverse()
	var faces := host.mesh.get_faces()
	var radius := float(RETROFIT_DIAMETERS_M[0]) * 0.54 / 0.84 * 1000.0
	var local_box := to_seat.affine_inverse() * AABB(Vector3(-radius, -0.5, -radius) * 0.001,
		Vector3(radius * 2.0, 0.65, radius * 2.0) * 0.001)
	var patches: Array[PackedVector2Array] = []
	var edges := {}
	var neighbors: Array[Array] = []
	var center := -1
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var bounds := AABB(a, Vector3.ZERO).expand(b).expand(c)
		if not local_box.intersects(bounds): continue
		var points := PackedVector3Array([to_seat * a * 1000.0, to_seat * b * 1000.0, to_seat * c * 1000.0])
		points = Geometry3D.clip_polygon(points, Plane(Vector3.UP, 0.15))
		if points.size() < 3: continue
		points = Geometry3D.clip_polygon(points, Plane(Vector3.DOWN, 0.5))
		if points.size() < 3: continue
		var projected := PackedVector2Array()
		for point in points: projected.append(Vector2(point.x, point.z))
		var id := patches.size()
		if id >= 256: return 0.0
		patches.append(projected)
		neighbors.append([])
		if center < 0 and Geometry2D.is_point_in_polygon(Vector2.ZERO, projected):
			center = id
		for edge in [[a,b], [b,c], [c,a]]:
			if edge[1] < edge[0]: edge.reverse()
			var previous: Array = edges.get(edge, [])
			for other: int in previous:
				neighbors[id].append(other)
				neighbors[other].append(id)
			previous.append(id)
			edges[edge] = previous
	if center < 0: return 0.0
	var connected: Array[int] = [center]
	var visited := {center: true}
	for i in patches.size():
		if i >= connected.size(): break
		for id: int in neighbors[connected[i]]:
			if not visited.has(id):
				visited[id] = true
				connected.append(id)
	for diameter: float in RETROFIT_DIAMETERS_M:
		var rim := PackedVector2Array()
		for i in 10:
			rim.append(Vector2.from_angle(TAU * i / 10.0) * diameter * 1000.0 * 0.54 / 0.84)
		# Subtract each convex support polygon from the uncovered region. Preserve
		# holes by partitioning against its edge half-planes (disjoint convex tiles).
		var gaps: Array[PackedVector2Array] = [rim]
		for id: int in connected:
			gaps = _subtract_socket_support(gaps, patches[id])
			if gaps.is_empty(): return diameter
			if gaps.size() > 256: break
	return 0.0


static func _subtract_socket_support(gaps: Array[PackedVector2Array], support: PackedVector2Array) -> Array[PackedVector2Array]:
	if Geometry2D.is_polygon_clockwise(support): support.reverse()
	var next: Array[PackedVector2Array] = []
	for gap: PackedVector2Array in gaps:
		var inside := gap
		for i in support.size():
			if inside.size() < 3: break
			var a := support[i]
			var edge := support[(i + 1) % support.size()] - a
			var rest := PackedVector2Array()
			var outside := PackedVector2Array()
			for j in inside.size():
				var p := inside[j]
				var q := inside[(j + 1) % inside.size()]
				var dp := edge.cross(p - a)
				var dq := edge.cross(q - a)
				if dp >= 0.0: rest.append(p)
				else: outside.append(p)
				if (dp > 0.0 and dq < 0.0) or (dp < 0.0 and dq > 0.0):
					var crossing := p.lerp(q, dp / (dp - dq))
					rest.append(crossing)
					outside.append(crossing)
				elif dp == 0.0: outside.append(p)
			# A shared boundary is zero area, and roundoff can create a tiny sliver.
			if outside.size() >= 3:
				var twice_area := 0.0
				for j in outside.size():
					twice_area += outside[j].cross(outside[(j+1) % outside.size()])
				if absf(twice_area) > 0.0001: next.append(outside)
			inside = rest
	return next


static func _mount_basis(normal: Vector3) -> Basis:
	var tangent := Vector3.BACK if absf(normal.dot(Vector3.BACK)) < 0.9 else Vector3.RIGHT
	var across := normal.cross(tangent).normalized()
	return Basis(across, normal, across.cross(normal).normalized())


## Express a one-metre world frame in model coordinates. A scaled or mirrored
## model can move the socket but must not enlarge, flatten or invert its package.
static func _metric_mount_basis(normal: Vector3, model_basis: Basis) -> Basis:
	var inverse := model_basis.inverse()
	var outward := (inverse.transposed() * normal).normalized()
	var tangent := (model_basis * _mount_basis(normal).x).normalized()
	return inverse * Basis(tangent, outward, tangent.cross(outward).normalized())


## Visible aircraft skin only. Detached/hidden preview roots remain valid, but
## hidden descendants and damage-only helpers cannot become attachment surfaces.
static func is_mount_surface(mesh: MeshInstance3D, root: Node3D) -> bool:
	var node: Node = mesh
	while node != null and node != root:
		if node is Node3D and not (node as Node3D).visible:
			return false
		if node.has_meta("crash_reveal") or bool(node.get_meta("crash_no_bounds", false)) or node.name == "NightKit":
			return false
		node = node.get_parent()
	return node == root


## Fit generated bulbs onto the nearest actual mesh surface, not the corner of a box.
## Creator/builder coordinates remain authoritative; only their physical lens orientation is inferred.
static func _seat_bulbs(root: Node3D, kit: Node3D, anchors: Dictionary, retrofit := false, model_basis := Basis.IDENTITY) -> void:
	var hosts: Array[Dictionary] = []
	var cached := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not is_mount_surface(mi, root):
			continue
		var transform := _root_local(mi, root)
		if not transform.is_finite() or not _invertible_mount(transform.basis):
			continue
		hosts.append({node = mi, transform = transform, inverse = transform.affine_inverse(), box = transform * mi.get_aabb()})
	for child in kit.get_children():
		if not is_instance_valid(child) or not child is MeshInstance3D or not bool(child.get_meta("lighting_physical", false)) or child.has_meta("lighting_centerline"):
			continue
		var lamp := child as MeshInstance3D
		var label := str(lamp.name)
		var anchor_id := "landing_right" if label == "landing_lamp_right" else "landing" if label == "landing_lamp" else label
		var authored := anchors.has(anchor_id)
		var preferred := Vector3.UP
		var emission_axis := Vector3.ZERO
		if label.begins_with("landing_"):
			preferred = Vector3.FORWARD
			if retrofit: emission_axis = Vector3.FORWARD.rotated(Vector3.RIGHT, LANDING_PITCH_RAD)
		elif label.ends_with("left"): preferred = Vector3.LEFT
		elif label.ends_with("right"): preferred = Vector3.RIGHT
		elif label == "nav_tail": preferred = Vector3.BACK
		elif label.ends_with("ventral"): preferred = Vector3.DOWN
		# A declared creator point may describe an optical effect in free space.
		# Only factory apertures may bypass the physical retrofit contact test.
		if retrofit and authored and (root.get_meta("light_anchors", {}) as Dictionary).has(anchor_id):
			continue
		var best := {}
		var candidates := hosts
		if retrofit and authored:
			var owner := root.get_node_or_null(lamp.get_meta("follow", NodePath(".")))
			candidates = []
			for host: Dictionary in hosts:
				if owner == host.node or (owner != null and owner.is_ancestor_of(host.node)):
					candidates.append(host)
		best = _find_bulb_seat(candidates, cached, lamp.position, preferred, false, model_basis, emission_axis)
		if best.is_empty() and not authored:
			best = _find_bulb_seat(candidates, cached, lamp.position, preferred, true, model_basis, emission_axis)
		if retrofit:
			var diameter := _fit_package(best)
			if authored and (diameter == 0.0 or (model_basis * (best.position - lamp.position)).length() > 0.0005):
				diameter = 0.0
				best = {}
				var layout: Dictionary = kit.get_meta("geometry_layout")
				var fallback := {"nav_left": layout.left.centre, "nav_right": layout.right.centre,
					"nav_tail": layout.tail, "strobe_left": layout.left.trailing, "strobe_right": layout.right.trailing,
					"landing": layout.landing}
				if fallback.has(anchor_id) and not lamp.has_meta("gear_gated"):
					var warnings: PackedStringArray = kit.get_meta("layout_warnings", PackedStringArray())
					warnings.append("%s creator point lacks socket contact; using automatic fitting" % anchor_id)
					kit.set_meta("layout_warnings", warnings)
					lamp.remove_meta("follow")
					lamp.remove_meta("follow_offset")
					lamp.position = fallback[anchor_id]
					best = _find_bulb_seat(hosts, cached, lamp.position, preferred, false, model_basis, emission_axis)
					if best.is_empty():
						best = _find_bulb_seat(hosts, cached, lamp.position, preferred, true, model_basis, emission_axis)
					diameter = _fit_package(best)
			# A ray through the edge of a tapered wing can hit a valid face with
			# insufficient room for the flange. Move at most 24 mm toward the
			# same rigid part and retry. Never jump to the adjacent control surface.
			if diameter == 0.0 and not best.is_empty():
				var near_hosts: Array[Dictionary] = []
				for host: Dictionary in hosts:
					if host.node == best.host:
						near_hosts.append(host)
						break
				var inward: Vector3 = (near_hosts[0].box.get_center() - best.position).normalized()
				for step: float in [0.006, 0.012, 0.024]:
					var retry := _find_bulb_seat(near_hosts, cached, best.position + inward * step / maxf((model_basis * inward).length(), 0.000001), preferred, false, model_basis, emission_axis)
					if retry.is_empty() or (model_basis * (retry.position - lamp.position)).length() > LAMP_SEARCH_M:
						continue
					diameter = _fit_package(retry)
					if diameter > 0.0:
						best = retry
						break
			if diameter == 0.0:
				var warnings: PackedStringArray = kit.get_meta("layout_warnings", PackedStringArray())
				warnings.append("%s omitted: no supported LED seat" % label)
				kit.set_meta("layout_warnings", warnings)
				if label.begins_with("landing_lamp"):
					kit.get_node(NodePath(label.replace("landing_lamp", "landing_light"))).free()
				lamp.free()
				continue
			_resize_retrofit_bulb(lamp, diameter)
		if best.is_empty():
			lamp.basis = _metric_mount_basis(preferred, model_basis) if retrofit else _mount_basis(preferred)
			if not authored:
				var warnings: PackedStringArray = kit.get_meta("layout_warnings", PackedStringArray())
				warnings.append("%s has no nearby physical mount; retaining its diagnosed automatic anchor" % label)
				kit.set_meta("layout_warnings", warnings)
			continue
		lamp.basis = _metric_mount_basis(best.normal, model_basis) if retrofit else _mount_basis(best.normal)
		if not authored or retrofit:
			lamp.position = best.position + best.normal * (0.0 if retrofit else 0.0003)
			lamp.set_meta("lighting_surface_host", root.get_path_to(best.host))
			if retrofit:
				lamp.set_meta("follow", root.get_path_to(best.host))
		lamp.set_meta("lighting_mount_normal", best.normal)


## Most bulbs seat with a few fixed BVH rays. A tapered tip can fall between
## all of them. Only on a miss, aim through a nearby real face on each candidate
## host. The BVH selects the first skin along the ray with the same range limit.
static func _find_bulb_seat(hosts: Array[Dictionary], cached: Dictionary, seed: Vector3, preferred: Vector3, aim_at_skin: bool, model_basis := Basis.IDENTITY, emission_axis := Vector3.ZERO) -> Dictionary:
	var best := {}
	var best_score := INF
	var inverse := model_basis.inverse()
	var beam_axis := (model_basis * emission_axis).normalized()
	# Axis extents of the world search sphere in the model frame.
	var rows := inverse.transposed()
	var search_extent := Vector3(rows.x.length(), rows.y.length(), rows.z.length()) * LAMP_SEARCH_M
	for host: Dictionary in hosts:
		if not (host.box as AABB).intersects(AABB(seed - search_extent, search_extent * 2.0)):
			continue
		var source: Mesh = host.node.mesh
		var identity := source.get_instance_id()
		if not cached.has(identity):
			cached[identity] = _surface_bvh(source.get_faces())
		var bvh := cached[identity] as TriangleMesh
		if bvh == null: continue
		var directions: Array[Vector3] = []
		if aim_at_skin:
			var faces: PackedVector3Array = (host.transform as Transform3D) * source.get_faces()
			var nearest_squared := LAMP_SEARCH_M * LAMP_SEARCH_M
			var toward_seed := Vector3.ZERO
			for i in range(0, faces.size() - 2, 3):
				var offset := seed - (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
				var squared := (model_basis * offset).length_squared()
				if squared > 0.0 and squared < nearest_squared:
					nearest_squared = squared
					toward_seed = offset
			if not toward_seed.is_zero_approx():
				directions.append(toward_seed.normalized())
		else:
			directions.assign([preferred, Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK])
			var radial := seed - (host.box as AABB).get_center()
			if radial.length_squared() > 0.000001: directions.append(radial.normalized())
		for direction: Vector3 in directions:
			var reach := LAMP_SEARCH_M / (model_basis * direction).length()
			var begin: Vector3 = host.inverse * (seed + direction * reach)
			var end: Vector3 = host.inverse * (seed - direction * reach)
			var hit := bvh.intersect_segment(begin * SURFACE_QUERY_SCALE, end * SURFACE_QUERY_SCALE)
			if hit.is_empty(): continue
			var position: Vector3 = host.transform * (Vector3(hit.position) / SURFACE_QUERY_SCALE)
			var normal: Vector3 = (host.inverse.basis.transposed() * Vector3(hit.normal)).normalized()
			if normal.dot(direction) < 0.0: normal = -normal
			# The whole landing cone must clear the seat plane, including on scaled models.
			if emission_axis != Vector3.ZERO and (inverse.transposed() * normal).normalized().dot(beam_axis) < sin(deg_to_rad(LANDING_ANGLE_DEG)):
				continue
			var distance := (model_basis * (position - seed)).length()
			var score := distance + (1.0 - normal.dot(preferred)) * 0.001
			if distance <= LAMP_SEARCH_M and score < best_score:
				best_score = score
				best = {position = position, normal = normal, host = host.node, host_inverse = host.inverse, model_basis = model_basis}
	return best


## FW-35b: each light names the model part it is mounted on (the smallest mesh whose box, grown 2 cm, holds it), so a
## crash wreck can carry it on that part (render/crash/wreck.gd follows meta "crash_follow"); light quads never count
## in the wreck's collision boxes ("crash_no_bounds"). The flying kit keeps its own structure.
static func _mark_hosts(root: Node3D, kit: Node3D, strip_hosts: Dictionary = {}) -> void:
	var hosts: Array = []
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	for mesh_index in meshes.size():
		var mi := meshes[mesh_index] as MeshInstance3D
		if mi.mesh == null or not is_mount_surface(mi, root):
			continue
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != root:
			if n is Node3D:
				t = (n as Node3D).transform * t
			n = n.get_parent()
		hosts.append({node = mi, mesh_index = mesh_index, transform = t, box = (t * mi.get_aabb()).grow(0.02)})
	for item in kit.get_children():
		var anchor: Vector3 = (item as Node3D).position
		if item is MeshInstance3D and not ((item as MeshInstance3D).mesh is QuadMesh):
			anchor = (item as Node3D).transform * (item as MeshInstance3D).get_aabb().get_center() # a strip: the middle of its line
		var best: Dictionary = {}
		var fitted_host := -1 if item.has_meta("follow") else int(strip_hosts.get(str(item.name), -1))
		for host: Dictionary in hosts:
			if fitted_host >= 0:
				if host.mesh_index == fitted_host:
					best = host
					item.set_meta("lighting_surface_host", root.get_path_to(host.node))
					break
				continue
			if item.has_meta("lighting_surface_host") and root.get_path_to(host.node) == item.get_meta("lighting_surface_host"):
				best = host
				break
			if (host.box as AABB).has_point(anchor) and (best.is_empty() or (host.box as AABB).get_volume() < (best.box as AABB).get_volume()):
				best = host
		item.set_meta("crash_no_bounds", true)
		if not best.is_empty():
			item.set_meta("crash_follow", root.get_path_to(best.node))
			if not item.has_meta("follow"):
				item.set_meta("follow", root.get_path_to(best.node))
		if item.has_meta("follow") and not bool(item.get_meta("follow_transform", false)):
			var host := root.get_node_or_null(item.get_meta("follow")) as Node3D
			if host != null:
				var transform := _root_local(host, root)
				if transform.is_finite() and _invertible_mount(transform.basis):
					item.set_meta("follow_transform_offset", transform.affine_inverse() * (item as Node3D).transform)
					item.set_meta("follow_transform", true)
		if item.has_meta("follow"):
			kit.set_meta("dynamic", true)
