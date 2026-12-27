## CR-09: one hidden cut face per separable half-wing. Fit the skin with the
## prepared scuff BVHs once. Interior colours and torn edges are estimates.
extends RefCounted

const ScuffCache := preload("res://render/crash/airframe_scuffs.gd")
const STATIONS := 22
const BALSA := Color("d6af74")
const FOAM := Color("efece2")
const LAMINATE := Color("444345")

var _surface := SurfaceTool.new()


func build(panels: Array[Dictionary], bounds: AABB, kind: String, construction: String) -> MeshInstance3D:
	var inward := Vector3.RIGHT if kind == "wing_left" else Vector3.LEFT
	var side := -inward.x
	var root_x := minf(bounds.end.x, 0.0) if side < 0.0 else maxf(bounds.position.x, 0.0)
	# Probe just outboard of the seam. Skip open sheets and unsupported joins.
	var x := root_x + side * clampf(bounds.size.x * 0.012, 0.002, 0.012)
	# Fairings and hinge tabs can reach inboard of the fixed wing. Bound
	# the search to the innermost tenth of this panel and ignore its tip.
	var limit := root_x + side * bounds.size.x * 0.10
	var nearby: Array[Dictionary] = []
	var host_span := 0.0
	var host: Dictionary = {}
	for panel: Dictionary in panels:
		var box: AABB = panel.transform * panel.local_aabb
		if box.position.x <= maxf(limit, x) and box.end.x >= minf(limit, x):
			nearby.append(panel)
			if box.size.x > host_span:
				host_span = box.size.x
				host = panel
	if nearby.is_empty():
		return null
	var profile := _profile(nearby, bounds, x)
	if profile.size() < 10:
		# Locate the start of the continuous skin, not the tab's box.
		profile = _profile(nearby, bounds, limit)
		if profile.size() < 10:
			return null
		var minimum := maxf(10.0, profile.size() * 0.70)
		root_x = x
		x = limit
		for step in 5:
			var middle := 0.5 * (root_x + x)
			var sample := _profile(nearby, bounds, middle)
			if sample.size() >= minimum:
				x = middle
				profile = sample
			else:
				root_x = middle
	var chord := profile[-1].z - profile[0].z
	var rng := RandomNumberGenerator.new()
	rng.seed = 10631 if side < 0.0 else 10633
	var tint := BALSA if construction == "wood" else FOAM if construction == "foam" else LAMINATE
	var length := clampf(0.14 * chord, 0.012, 0.065)
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev_lo := Vector3.ZERO
	var prev_hi := Vector3.ZERO
	var prev_inner := Vector3.ZERO
	var prev_outer := Vector3.ZERO
	for i in range(0, profile.size(), 2):
		var lo := profile[i]
		var hi := profile[i + 1]
		var offset := absf(x - root_x) + 0.001
		var lip_lo := lo + inward * (offset + length * rng.randf_range(0.01, 0.26))
		var lip_hi := hi + inward * (offset + length * rng.randf_range(0.01, 0.26))
		# Adjacent facets share the same irregular edge, even across folds.
		var roughness := 0.22 if construction == "foam" else 0.08
		var inner := lip_lo.lerp(lip_hi, rng.randf_range(0.16, 0.48)) + inward * length * rng.randf_range(-0.05, roughness)
		var outer := lip_lo.lerp(lip_hi, rng.randf_range(0.53, 0.87)) + inward * length * rng.randf_range(-0.05, roughness)
		if i > 0:
			var colour := tint.darkened(rng.randf_range(0.0, 0.22))
			_quad(profile[i - 2], lo, lip_lo, prev_lo, colour, Vector3.DOWN)
			_quad(profile[i - 1], hi, lip_hi, prev_hi, colour, Vector3.UP)
			if construction == "wood":
				# Open bays between the ribs. Two tapered, splintered spar ends.
				var f := (lo.z - profile[0].z) / chord
				var band := prev_lo.lerp(prev_hi, 0.17)
				var edge := lip_lo.lerp(lip_hi, 0.17)
				_quad(prev_lo, lip_lo, edge, band, colour, inward)
				_quad(prev_hi, lip_hi, lip_hi.lerp(lip_lo, 0.17), prev_hi.lerp(prev_lo, 0.17), colour, inward)
				var web := colour if f < 0.16 or f > 0.84 or absf(f - 0.5) < 0.05 else Color("46301e")
				_quad(band, edge, lip_hi.lerp(lip_lo, 0.17), prev_hi.lerp(prev_lo, 0.17), web, inward)
				for station: float in [0.32, 0.66]:
					var z := profile[0].z + chord * station
					if profile[i - 2].z < z and lo.z >= z:
						_splinters(band, edge, lip_hi.lerp(lip_lo, 0.26), prev_hi.lerp(prev_lo, 0.26),
							inward * length, colour, rng)
			else:
				# Torn foam breaks into low facets. Frayed laminates have a
				# dark interior and occasional long shards at the skin.
				_quad(prev_lo, lip_lo, inner, prev_inner, colour, inward)
				_quad(inner, outer, prev_outer, prev_inner, colour.darkened(0.06), inward)
				_quad(prev_outer, outer, lip_hi, prev_hi, colour, inward)
				if construction == "composite" and rng.randf() < 0.4:
					_triangle(prev_hi, lip_hi, prev_hi + inward * length * rng.randf_range(0.3, 0.85),
						colour.lightened(0.15), Vector3.UP)
		prev_lo = lip_lo
		prev_hi = lip_hi
		prev_inner = inner
		prev_outer = outer
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = 0.90
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	_surface.set_material(finish)
	var cut := MeshInstance3D.new()
	cut.mesh = _surface.commit()
	cut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cut.visible = false
	cut.name = "fracture_" + kind
	cut.transform = host.inverse
	host.node.add_child(cut)
	return cut


## Use only a continuous chord segment hit from both directions. Never
## bridge a missing skin, a gear opening or the gap between wing panels.
static func _profile(panels: Array[Dictionary], bounds: AABB, x: float) -> PackedVector3Array:
	var run := PackedVector3Array()
	var longest := PackedVector3Array()
	for station in STATIONS:
		var z := bounds.position.z + bounds.size.z * (station + 0.5) / STATIONS
		var a := Vector3(x, bounds.position.y - 0.01, z)
		var b := Vector3(x, bounds.end.y + 0.01, z)
		var lo := ScuffCache._cast_segment(panels, a, b)
		var hi := ScuffCache._cast_segment(panels, b, a)
		if not lo.is_empty() and not hi.is_empty():
			var thickness: float = hi.point.y - lo.point.y
			if thickness > 0.002 and thickness < bounds.size.z * 0.32:
				run.append(lo.point)
				run.append(hi.point)
				continue
		if run.size() > longest.size():
			longest = run
		run = PackedVector3Array()
	return run if run.size() > longest.size() else longest


func _splinters(a: Vector3, b: Vector3, c: Vector3, d: Vector3, reach: Vector3,
		tint: Color, rng: RandomNumberGenerator) -> void:
	# Fray the spar along its grain. Keep one long sliver with two shorter ends.
	for j in 3:
		var base := float(j) / 3.0
		var p := a.lerp(d, base)
		var q := b.lerp(c, base)
		var r := b.lerp(c, base + 1.0 / 3.0)
		var s := a.lerp(d, base + 1.0 / 3.0)
		var tip := p.lerp(r, rng.randf_range(0.05, 0.95))
		tip += reach * (0.97 if j == 1 else rng.randf_range(0.25, 0.7))
		tip += (q - p) * rng.randf_range(-0.35, 0.35) + (s - p) * rng.randf_range(-0.8, 0.8)
		_triangle(p, q, tip, tint, reach)
		_triangle(q, r, tip, tint.darkened(0.2), reach)
		_triangle(r, s, tip, tint.lightened(0.08), reach)
		_triangle(s, p, tip, tint, reach)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, out: Vector3) -> void:
	_triangle(a, b, c, tint, out)
	_triangle(c, d, a, tint, out)


func _triangle(a: Vector3, b: Vector3, c: Vector3, tint: Color, out: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	var flip := n.dot(out) < 0.0
	_surface.set_normal(-n if flip else n)
	_surface.set_color(tint)
	_surface.add_vertex(a)
	_surface.add_vertex(c if flip else b)
	_surface.add_vertex(b if flip else c)
