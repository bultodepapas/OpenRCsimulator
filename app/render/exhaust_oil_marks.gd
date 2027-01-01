## Presentation-only dynamic exhaust oil and carbon soot marks conforming to
## fixed airframe skin downstream of combustion exhaust outlets.
## Accumulates deterministically from accepted 240 Hz observations and never
## writes back to simulation state or consumes fluids.
extends RefCounted

const AircraftDetail := preload("res://render/aircraft_detail.gd")
const SmokeSystem := preload("res://render/smoke/smoke_system.gd")
const OIL_SHADER := preload("res://render/exhaust_oil_marks.gdshader")

const GRID_U := 28
const GRID_V := 11
const LIFT_M := 0.00085
const MM := 1000.0
const MAX_STEP_JUMP_M := 0.028
const OIL_META := "exhaust_oil_mark"
const SKIP_META := "airframe_scuff_skip"
const SKIP_PARTS: Array[String] = [
	"propeller", "gear", "wheel", "hinge", "door", "exhaust", "engine",
	"canopy", "glass", "windscreen", "pilot", "antenna", "spinner",
	"carb", "scoop_exit_door", "band", "dowel", "horn", "pushrod",
	"linkage", "clevis", "servo", "tail_well",
]
const VISIBLE_EPS := 0.002


## Deterministic tick-driven accumulator for oil film, carbon soot, wetness,
## wake reach, and rivulet flow phase. Unit-testable without a scene tree.
class OilMarkState extends RefCounted:
	const TICKS_PER_SECOND := 240.0
	const MAX_GAP_TICKS := 240

	var _initialized := false
	var _last_tick := -1
	var oil_deposit := 0.0
	var soot_deposit := 0.0
	var wetness := 0.0
	var streak_reach := 0.24
	var flow_phase := 0.0

	func reset() -> void:
		_initialized = false
		_last_tick = -1
		oil_deposit = 0.0
		soot_deposit = 0.0
		wetness = 0.0
		streak_reach = 0.24
		flow_phase = 0.0

	func observe(tick: int, family: String, visual_family: String, running: bool,
			rpm_load: float, throttle: float, speed_mps: float, wash_mps: float,
			startup_surge: float, accel_surge: float, decel_wisp: float,
			mixture_ratio: float = 1.0) -> Dictionary:
		if family in ["electric_clear", "turbine_clear", "unsupported"]:
			return snapshot()
		var valid := is_finite(rpm_load) and is_finite(throttle) and is_finite(speed_mps) \
			and is_finite(wash_mps) and is_finite(startup_surge) and is_finite(accel_surge) \
			and is_finite(decel_wisp) and is_finite(mixture_ratio)
		if not valid:
			return snapshot()
		if _last_tick >= 0 and (tick < _last_tick or tick - _last_tick > MAX_GAP_TICKS):
			reset()
		var dt := clampf(float(tick - _last_tick) / TICKS_PER_SECOND, 0.0, 0.25) \
			if _initialized and tick > _last_tick else 0.0
		_initialized = true
		_last_tick = tick
		if dt <= 0.0:
			return snapshot()

		var oil_mult := 0.95
		var soot_mult := 0.92
		match family:
			"glow_oil":
				oil_mult = 1.35
				soot_mult = 0.28
			"glow_four_stroke":
				oil_mult = 0.85
				soot_mult = 0.22
			"gasoline_light":
				if visual_family == "f4u-corsair-250":
					oil_mult = 1.15
					soot_mult = 1.05
				else:
					oil_mult = 0.95
					soot_mult = 0.92

		var load_c := clampf(rpm_load, 0.0, 1.0)
		var startup_c := clampf(startup_surge, 0.0, 1.0)
		var accel_c := clampf(accel_surge, 0.0, 1.0)
		var decel_c := clampf(decel_wisp, 0.0, 1.0)
		var mix_mult := clampf(0.55 + 0.45 * mixture_ratio, 0.45, 1.55) if mixture_ratio > 0.0 else 1.0

		if running:
			var oil_rate := (0.0055 + 0.0065 * load_c + 0.024 * startup_c + 0.032 * accel_c + 0.008 * decel_c) \
				* oil_mult * mix_mult * (1.0 - 0.55 * oil_deposit)
			var soot_rate := (0.0032 + 0.0055 * pow(load_c, 1.2) + 0.022 * startup_c + 0.036 * accel_c) \
				* soot_mult * mix_mult * (1.0 - 0.50 * soot_deposit)
			oil_deposit = clampf(oil_deposit + oil_rate * dt, 0.0, 1.0)
			soot_deposit = clampf(soot_deposit + soot_rate * dt, 0.0, 1.0)

			var wet_target := clampf(0.30 * oil_deposit + 0.55 * clampf(oil_rate * 22.0, 0.0, 1.0)
				+ 0.35 * startup_c + 0.35 * accel_c, 0.0, 1.0)
			var wet_tau := 1.2 if wet_target > wetness else 38.0
			wetness = clampf(lerpf(wetness, maxf(wet_target, 0.48 * oil_deposit) if wet_target > wetness else 0.48 * oil_deposit,
				1.0 - exp(-dt / wet_tau)), 0.0, 1.0)

			var dynamic_flow := maxf(0.0, speed_mps) + maxf(0.0, wash_mps) * 0.75
			var reach_target := clampf(0.24 + 0.52 * oil_deposit + 0.28 * clampf(dynamic_flow / 35.0, 0.0, 1.0), 0.24, 1.0)
			streak_reach = maxf(streak_reach, lerpf(streak_reach, reach_target, 1.0 - exp(-dt / 4.5)))
			flow_phase += wetness * clampf(dynamic_flow, 0.0, 60.0) * dt * 0.015
		else:
			# Real oil and soot persist after engine shutdown; fresh sheen slowly relaxes.
			wetness = clampf(lerpf(wetness, 0.42 * oil_deposit, 1.0 - exp(-dt / 45.0)), 0.0, 1.0)
		return snapshot()

	func snapshot() -> Dictionary:
		return {
			"oil_deposit": oil_deposit,
			"soot_deposit": soot_deposit,
			"wetness": wetness,
			"streak_reach": streak_reach,
			"flow_phase": flow_phase,
		}


var state := OilMarkState.new()
var _configured := false
var _family := ""
var _visual_family := ""
var _mesh_instance: MeshInstance3D
var _material: ShaderMaterial
var _sent := {}
var _vertex_count := 0
var _triangle_count := 0
var _valid_coverage := 0.0
var _anchor_point := Vector3.ZERO
var _anchor_normal := Vector3.UP


static func _preset(family: String, visual_family: String) -> Dictionary:
	match visual_family:
		"p51d-mustang-120":
			return {
				"length_m": 0.52,
				"width_start_m": 0.068,
				"width_end_m": 0.160,
				"oil_color": Color(0.065, 0.044, 0.025),
				"soot_color": Color(0.036, 0.032, 0.029),
				"oil_roughness": 0.08,
				"soot_roughness": 0.86,
				"max_opacity": 0.84,
				"seed": 11.3,
			}
		"f4u-corsair-250":
			return {
				"length_m": 0.82,
				"width_start_m": 0.075,
				"width_end_m": 0.26,
				"oil_color": Color(0.13, 0.095, 0.058),
				"soot_color": Color(0.24, 0.215, 0.19),
				"oil_roughness": 0.07,
				"soot_roughness": 0.84,
				"max_opacity": 0.86,
				"seed": 23.7,
			}
		"big-gasser-123":
			return {
				"length_m": 0.90,
				"width_start_m": 0.075,
				"width_end_m": 0.25,
				"oil_color": Color(0.075, 0.048, 0.026),
				"soot_color": Color(0.040, 0.035, 0.031),
				"oil_roughness": 0.08,
				"soot_roughness": 0.86,
				"max_opacity": 0.84,
				"seed": 37.1,
			}
	if family == "glow_four_stroke":
		return {
			"length_m": 0.66,
			"width_start_m": 0.035,
			"width_end_m": 0.076,
			"oil_color": Color(0.15, 0.090, 0.035),
			"soot_color": Color(0.09, 0.060, 0.030),
			"oil_roughness": 0.08,
			"soot_roughness": 0.80,
			"max_opacity": 0.74,
			"seed": 53.3,
		}
	return {
		"length_m": 0.72,
		"width_start_m": 0.038,
		"width_end_m": 0.084,
		"oil_color": Color(0.11, 0.055, 0.018),
		"soot_color": Color(0.065, 0.040, 0.018),
		"oil_roughness": 0.06,
		"soot_roughness": 0.78,
		"max_opacity": 0.82,
		"seed": 41.9,
	}


func configure(root: Node3D, exhausts: Array, propulsion: Dictionary, visual_family: String) -> bool:
	cleanup()
	state.reset()
	_configured = false
	_sent.clear()
	_vertex_count = 0
	_triangle_count = 0
	_valid_coverage = 0.0
	_anchor_point = Vector3.ZERO
	_anchor_normal = Vector3.UP

	var family := SmokeSystem.emissions_family(propulsion)
	if family in ["electric_clear", "turbine_clear", "unsupported"]:
		return false
	if root == null or not is_instance_valid(root) or exhausts.is_empty():
		return false
	var first_ex: Variant = exhausts[0]
	if not (first_ex is Dictionary) or not first_ex.has("position"):
		return false
	var raw_pos: Variant = first_ex.get("position")
	var outlet_pos := _to_vec3(raw_pos)
	if not outlet_pos.is_finite():
		return false

	_family = family
	_visual_family = visual_family
	var preset := _preset(family, visual_family)
	var length_m := float(preset.length_m)
	var width_start := float(preset.width_start_m)
	var width_end := float(preset.width_end_m)

	var corridor := AABB(
		Vector3(outlet_pos.x - 0.60, outlet_pos.y - 0.60, outlet_pos.z - 0.12),
		Vector3(1.20, 1.20, length_m + 0.30)
	)
	var candidates := _build_candidates(root, corridor)
	if candidates.is_empty():
		return false

	var anchor := _find_anchor(candidates, outlet_pos)
	if anchor.is_empty():
		return false
	_anchor_point = anchor.point
	_anchor_normal = anchor.normal

	var built := _build_strip_mesh(candidates, _anchor_point, _anchor_normal, length_m, width_start, width_end)
	var mesh: ArrayMesh = built.get("mesh")
	if mesh == null or int(built.triangle_count) == 0:
		return false

	_vertex_count = int(built.vertex_count)
	_triangle_count = int(built.triangle_count)
	_valid_coverage = float(built.valid_coverage)

	var mat := ShaderMaterial.new()
	mat.shader = OIL_SHADER
	mat.set_shader_parameter(&"oil_color", preset.oil_color)
	mat.set_shader_parameter(&"soot_color", preset.soot_color)
	mat.set_shader_parameter(&"oil_roughness", float(preset.oil_roughness))
	mat.set_shader_parameter(&"soot_roughness", float(preset.soot_roughness))
	mat.set_shader_parameter(&"max_opacity", float(preset.max_opacity))
	mat.set_shader_parameter(&"seed", float(preset.seed))
	mat.set_shader_parameter(&"oil_deposit", 0.0)
	mat.set_shader_parameter(&"soot_deposit", 0.0)
	mat.set_shader_parameter(&"wetness", 0.0)
	mat.set_shader_parameter(&"streak_reach", state.streak_reach)
	mat.set_shader_parameter(&"flow_phase", 0.0)
	_material = mat

	var mi := MeshInstance3D.new()
	mi.name = "ExhaustOilMarks"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	mi.set_meta(SKIP_META, true)
	mi.set_meta("crash_no_bounds", true)
	mi.set_meta(OIL_META, true)
	root.add_child(mi)
	_mesh_instance = mi
	_configured = true
	return true


func observe(tick: int, running: bool, rpm_load: float, throttle: float, speed_mps: float,
		wash_mps: float, startup_surge: float, accel_surge: float, decel_wisp: float,
		mixture_ratio: float = 1.0) -> Dictionary:
	if not _configured:
		return state.snapshot()
	return state.observe(tick, _family, _visual_family, running, rpm_load, throttle,
		speed_mps, wash_mps, startup_surge, accel_surge, decel_wisp, mixture_ratio)


func apply(detail_enabled: bool = true) -> void:
	if not _configured or not is_instance_valid(_mesh_instance) or _material == null:
		return
	var show := detail_enabled and (state.oil_deposit >= VISIBLE_EPS or state.soot_deposit >= VISIBLE_EPS)
	if _mesh_instance.visible != show:
		_mesh_instance.visible = show
	if not show:
		return
	_send(&"oil_deposit", state.oil_deposit)
	_send(&"soot_deposit", state.soot_deposit)
	_send(&"wetness", state.wetness)
	_send(&"streak_reach", state.streak_reach)
	_send(&"flow_phase", state.flow_phase)


func reset() -> void:
	state.reset()
	_sent.clear()
	if _material != null:
		_material.set_shader_parameter(&"oil_deposit", 0.0)
		_material.set_shader_parameter(&"soot_deposit", 0.0)
		_material.set_shader_parameter(&"wetness", 0.0)
		_material.set_shader_parameter(&"streak_reach", state.streak_reach)
		_material.set_shader_parameter(&"flow_phase", 0.0)
	if is_instance_valid(_mesh_instance):
		_mesh_instance.visible = false


func cleanup() -> void:
	if is_instance_valid(_mesh_instance):
		if _mesh_instance.get_parent() != null:
			_mesh_instance.get_parent().remove_child(_mesh_instance)
		_mesh_instance.free()
	_mesh_instance = null
	_material = null
	_configured = false
	_sent.clear()


func stats() -> Dictionary:
	return {
		"configured": _configured,
		"family": _family,
		"visual_family": _visual_family,
		"vertex_count": _vertex_count,
		"triangle_count": _triangle_count,
		"valid_coverage": _valid_coverage,
		"anchor_point": _anchor_point,
		"anchor_normal": _anchor_normal,
		"oil_deposit": state.oil_deposit,
		"soot_deposit": state.soot_deposit,
		"wetness": state.wetness,
		"streak_reach": state.streak_reach,
		"flow_phase": state.flow_phase,
		"visible": _mesh_instance.visible if is_instance_valid(_mesh_instance) else false,
	}


func _send(param: StringName, value: float) -> void:
	if _sent.has(param) and absf(float(_sent[param]) - value) <= 0.001:
		return
	_sent[param] = value
	_material.set_shader_parameter(param, value)


static func _to_vec3(raw: Variant) -> Vector3:
	if raw is Vector3:
		return raw
	if raw is Array and raw.size() >= 3:
		return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	return Vector3(NAN, NAN, NAN)


static func _eligible_mesh(mi: MeshInstance3D, root: Node3D) -> bool:
	if mi.mesh == null or not mi.is_visible_in_tree():
		return false
	if mi.has_meta(OIL_META) or mi.has_meta("airframe_scuff") or mi.has_meta("crash_no_bounds") \
			or mi.get_meta(SKIP_META, false):
		return false
	if mi.material_override is BaseMaterial3D \
			and (mi.material_override as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return false
	var cursor: Node = mi
	while cursor != null and cursor != root:
		var label := String(cursor.name).to_lower()
		for token: String in SKIP_PARTS:
			if label.contains(token):
				return false
		cursor = cursor.get_parent()
	return true


static func _local_to_root(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			xf = (cursor as Node3D).transform * xf
		cursor = cursor.get_parent()
	return xf


static func _build_candidates(root: Node3D, corridor: AABB) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in root.find_children("*", "MeshInstance3D", true, false):
		var mi := item as MeshInstance3D
		if not _eligible_mesh(mi, root):
			continue
		var xf := _local_to_root(mi, root)
		var local_box := mi.get_aabb()
		var root_box := xf * local_box
		if not root_box.intersects(corridor):
			continue
		var faces := AircraftDetail.scuff_faces(root, mi.mesh)
		if faces.is_empty():
			continue
		faces = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * MM), Vector3.ZERO) * faces
		var bvh := TriangleMesh.new()
		if not bvh.create_from_faces(faces):
			continue
		out.append({
			"node": mi,
			"bvh": bvh,
			"xf": xf,
			"inv": xf.affine_inverse(),
			"basis": xf.basis,
			"local_aabb": local_box.grow(0.004),
		})
	return out


static func _cast_segment(candidates: Array[Dictionary], from: Vector3, to: Vector3) -> Dictionary:
	var best := {}
	var best_t := INF
	for c: Dictionary in candidates:
		var inv: Transform3D = c.inv
		var a := inv * from
		var b := inv * to
		var box: AABB = c.local_aabb
		if not (box.has_point(a) or box.has_point(b) or box.intersects_segment(a, b) != null):
			continue
		var hit: Dictionary = (c.bvh as TriangleMesh).intersect_segment(a * MM, b * MM)
		if hit.is_empty():
			continue
		var pt: Vector3 = c.xf * ((hit.position as Vector3) / MM)
		var t := pt.distance_to(from)
		if t >= best_t:
			continue
		var n: Vector3 = (c.basis * (hit.normal as Vector3)).normalized()
		if n.dot(from - pt) < 0.0:
			n = -n
		best_t = t
		best = {"node": c.node, "point": pt, "normal": n}
	return best


static func _find_anchor(candidates: Array[Dictionary], outlet_pos: Vector3) -> Dictionary:
	var dz_list: Array[float] = [0.025, 0.06, 0.11, 0.17, 0.24]
	for dz: float in dz_list:
		var probe := outlet_pos + Vector3(0.0, 0.0, dz)
		var target := Vector3(0.0, clampf(outlet_pos.y * 0.25, -0.035, 0.008), probe.z)
		var out_dir := Vector3(outlet_pos.x, clampf(outlet_pos.y, -0.25, 0.015) - target.y, 0.0)
		out_dir = out_dir.normalized() if out_dir.length() >= 0.01 else Vector3.DOWN
		var dirs: Array[Vector3] = [
			out_dir,
			(out_dir + Vector3.DOWN * 0.35).normalized(),
			(out_dir + Vector3.UP * 0.25).normalized(),
		]
		var best := {}
		var best_dist := INF
		for d: Vector3 in dirs:
			var hit := _cast_segment(candidates, target + d * 0.45, target)
			if hit.is_empty():
				continue
			var hp: Vector3 = hit.point
			var hn: Vector3 = hit.normal
			if absf(hn.z) >= 0.78 or hn.dot(d) <= 0.20:
				continue
			var dist := hp.distance_to(probe)
			if dist > 0.16:
				continue
			if dist < best_dist:
				best_dist = dist
				best = hit
		if not best.is_empty():
			return best
	return {}


static func _cast_nearest(candidates: Array[Dictionary], from: Vector3, to: Vector3, ref_point: Vector3) -> Dictionary:
	var best := {}
	var best_dist := INF
	for c: Dictionary in candidates:
		var inv: Transform3D = c.inv
		var a := inv * from
		var b := inv * to
		var box: AABB = c.local_aabb
		if not (box.has_point(a) or box.has_point(b) or box.intersects_segment(a, b) != null):
			continue
		var hit: Dictionary = (c.bvh as TriangleMesh).intersect_segment(a * MM, b * MM)
		if hit.is_empty():
			continue
		var pt: Vector3 = c.xf * ((hit.position as Vector3) / MM)
		var dist := pt.distance_to(ref_point)
		if dist >= best_dist:
			continue
		var n: Vector3 = (c.basis * (hit.normal as Vector3)).normalized()
		if n.dot(from - pt) < 0.0:
			n = -n
		best_dist = dist
		best = {"node": c.node, "point": pt, "normal": n}
	return best


static func _project_point(candidates: Array[Dictionary], p: Vector3, n: Vector3, reach: float = 0.055) -> Dictionary:
	var hit := _cast_nearest(candidates, p + n * minf(reach, 0.020), p - n * reach, p)
	if hit.is_empty():
		return {}
	if (hit.normal as Vector3).dot(n) < 0.25:
		return {}
	return hit


static func _build_strip_mesh(candidates: Array[Dictionary], anchor_point: Vector3, anchor_normal: Vector3,
		length_m: float, width_start: float, width_end: float) -> Dictionary:
	var count := GRID_U * GRID_V
	var pts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var valid := PackedFloat32Array()
	pts.resize(count)
	nrms.resize(count)
	valid.resize(count)

	var du := length_m / float(GRID_U - 1)
	@warning_ignore("integer_division")
	var j_mid := GRID_V / 2
	var spine_p := anchor_point
	var spine_n := anchor_normal.normalized()

	for i in GRID_U:
		var u := float(i) / float(GRID_U - 1)
		var spine_ok := true
		if i > 0:
			var aft := Vector3.BACK - spine_n * Vector3.BACK.dot(spine_n)
			aft = aft.normalized() if aft.length() > 0.05 else Vector3.BACK
			var guess := spine_p + aft * du
			var sh := _project_point(candidates, guess, spine_n, 0.065)
			if not sh.is_empty() and (sh.point as Vector3).distance_to(spine_p) <= maxf(du * 2.2, MAX_STEP_JUMP_M * 1.4):
				spine_p = sh.point
				spine_n = (spine_n.lerp(sh.normal, 0.65)).normalized()
			else:
				var reacquire := _project_point(candidates, guess, spine_n, 0.12)
				if not reacquire.is_empty() and (reacquire.point as Vector3).distance_to(guess) <= 0.055:
					spine_p = reacquire.point
					spine_n = (spine_n.lerp(reacquire.normal, 0.65)).normalized()
				else:
					spine_p = guess
					spine_ok = false
		var mid_idx := i * GRID_V + j_mid
		pts[mid_idx] = spine_p
		nrms[mid_idx] = spine_n
		valid[mid_idx] = 1.0 if spine_ok else 0.0

		var half_w := 0.5 * lerpf(width_start, width_end, pow(u, 0.78))
		var dv := half_w / float(j_mid)

		for side_sign: int in [-1, 1]:
			var prev_p := spine_p
			var prev_n := spine_n
			var chain_ok := spine_ok
			for step in range(1, j_mid + 1):
				var j := j_mid + side_sign * step
				var idx := i * GRID_V + j
				var aft_local := Vector3.BACK - prev_n * Vector3.BACK.dot(prev_n)
				aft_local = aft_local.normalized() if aft_local.length() > 0.05 else Vector3.BACK
				var lat := prev_n.cross(aft_local).normalized() * float(side_sign)
				var guess_lat := prev_p + lat * dv
				if chain_ok:
					var lh := _project_point(candidates, guess_lat, prev_n, 0.050)
					if not lh.is_empty() and (lh.point as Vector3).distance_to(prev_p) <= MAX_STEP_JUMP_M:
						prev_p = lh.point
						prev_n = (prev_n.lerp(lh.normal, 0.70)).normalized()
						pts[idx] = prev_p
						nrms[idx] = prev_n
						valid[idx] = 1.0
						continue
				else:
					var lh_rec := _project_point(candidates, guess_lat, prev_n, 0.055)
					if not lh_rec.is_empty() and (lh_rec.point as Vector3).distance_to(guess_lat) <= MAX_STEP_JUMP_M:
						chain_ok = true
						prev_p = lh_rec.point
						prev_n = (prev_n.lerp(lh_rec.normal, 0.70)).normalized()
						pts[idx] = prev_p
						nrms[idx] = prev_n
						valid[idx] = 1.0
						continue
				chain_ok = false
				prev_p = guess_lat
				pts[idx] = prev_p
				nrms[idx] = prev_n
				valid[idx] = 0.0

	# Soften validity mask along edges next to invalid samples so edges never clip abruptly.
	var mask := valid.duplicate()
	for i in GRID_U:
		for j in GRID_V:
			var idx := i * GRID_V + j
			if valid[idx] < 0.5:
				mask[idx] = 0.0
				continue
			if i == 0 or i == GRID_U - 1 or j == 0 or j == GRID_V - 1:
				continue
			if valid[(i - 1) * GRID_V + j] < 0.5 or valid[(i + 1) * GRID_V + j] < 0.5 \
					or valid[i * GRID_V + (j - 1)] < 0.5 or valid[i * GRID_V + (j + 1)] < 0.5:
				mask[idx] = 0.0

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	vertices.resize(count)
	normals.resize(count)
	tangents.resize(count * 4)
	uvs.resize(count)
	colors.resize(count)

	var valid_count := 0
	for i in GRID_U:
		var u := float(i) / float(GRID_U - 1)
		for j in GRID_V:
			var v := float(j) / float(GRID_V - 1)
			var idx := i * GRID_V + j
			var n := nrms[idx].normalized()
			vertices[idx] = pts[idx] + n * LIFT_M
			normals[idx] = n
			uvs[idx] = Vector2(u, v)
			colors[idx] = Color(1.0, 1.0, 1.0, mask[idx])
			if valid[idx] > 0.5:
				valid_count += 1
			var t_aft := Vector3.BACK - n * Vector3.BACK.dot(n)
			if i < GRID_U - 1 and valid[(i + 1) * GRID_V + j] > 0.5:
				var seg := pts[(i + 1) * GRID_V + j] - pts[idx]
				seg -= n * seg.dot(n)
				if seg.length() > 0.0001:
					t_aft = seg
			t_aft = t_aft.normalized() if t_aft.length() > 0.0001 else Vector3.BACK
			var t_lat := Vector3.RIGHT
			if j < GRID_V - 1 and j > 0:
				var lseg := pts[i * GRID_V + (j + 1)] - pts[i * GRID_V + (j - 1)]
				if lseg.length() > 0.0001:
					t_lat = lseg.normalized()
			var sign_handed := 1.0 if n.cross(t_aft).dot(t_lat) >= 0.0 else -1.0
			tangents[idx * 4 + 0] = t_aft.x
			tangents[idx * 4 + 1] = t_aft.y
			tangents[idx * 4 + 2] = t_aft.z
			tangents[idx * 4 + 3] = sign_handed

	var indices := PackedInt32Array()
	for i in GRID_U - 1:
		for j in GRID_V - 1:
			var a := i * GRID_V + j
			var b := a + 1
			var c := (i + 1) * GRID_V + j
			var d := c + 1
			if valid[a] < 0.5 and valid[b] < 0.5 and valid[c] < 0.5 and valid[d] < 0.5:
				continue
			var avg_n := (normals[a] + normals[b] + normals[c] + normals[d]).normalized()
			var flip := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]).dot(avg_n) > 0.0
			indices.append_array([a, c, b, b, c, d] if flip else [a, b, c, b, d, c])

	if indices.is_empty():
		return {"mesh": null, "vertex_count": 0, "triangle_count": 0, "valid_coverage": 0.0}

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	@warning_ignore("integer_division")
	var tri_count := indices.size() / 3
	return {
		"mesh": mesh,
		"vertex_count": vertices.size(),
		"triangle_count": tri_count,
		"valid_coverage": float(valid_count) / float(count),
	}
