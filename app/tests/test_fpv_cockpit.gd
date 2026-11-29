## CAM-FPV-02e: body-fixed eye clearance, actual window openings and camera-only appearance.
extends SceneTree

const Airplane := preload("res://render/airplane.gd")
const Cockpit := preload("res://render/camera/fpv_cockpit.gd")
const Imported := preload("res://aircraft/imported_model.gd")
const Paint := preload("res://render/vehicle_paint.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")

# These parts independently distinguish opaque interior structure, face and glazing.
const EXPECTED := {
	"gp-extra-300s-60": {windows = ["canopy"], opaque = "instrument_panel", face = "pilot_eyewear", fittings = "instrument_dials"},
	"p51d-mustang-120": {windows = ["windscreen", "canopy"], opaque = "cockpit_tub", face = "pilot_goggles", fittings = "cockpit_fittings"},
	"f4u-corsair-250": {windows = ["windshield_glass", "canopy_glass"], opaque = "canopy_frame", fittings = "FPVCorsairInstruments"},
	"sebart-avanti-s-a200-p100rx": {windows = ["canopy_glass"], opaque = "cockpit"},
	"turbo-lumber-evolution": {windows = ["canopy_glass"], opaque = "fuselage_core", fittings = "FPVCabinLiner"},
}

var failures := 0
var count := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", reason)


func _distance_to_face(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var n := (b - a).cross(c - a)
	if n.length_squared() > 1e-25 and (b - a).cross(p - a).dot(n) >= 0.0 \
			and (c - b).cross(p - b).dot(n) >= 0.0 and (a - c).cross(p - c).dot(n) >= 0.0:
		return absf(n.normalized().dot(p - a))
	var ab := Geometry3D.get_closest_point_to_segment(p, a, b)
	var bc := Geometry3D.get_closest_point_to_segment(p, b, c)
	var ca := Geometry3D.get_closest_point_to_segment(p, c, a)
	return minf(p.distance_to(ab), minf(p.distance_to(bc), p.distance_to(ca)))


## A sphere enclosing all four near-plane corners for the widest vertical view (1:1).
## Continuous clearance of the sphere also covers every pan/tilt position between stops.
func _clear_lens(model: Node3D, camera: Camera3D, mount: Dictionary, label: String) -> void:
	var eye: Vector3 = mount.mount.origin
	var half_edge := float(mount.near_m) * tan(deg_to_rad(float(mount.hfov_deg)) * 0.5)
	var radius := Vector3(half_edge, half_edge, mount.near_m).length()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or not (part.layers & camera.cull_mask) or part.mesh == null:
			continue
		var pose := Imported.relative(model, part)
		if not (pose * part.mesh.get_aabb()).grow(radius).has_point(eye):
			continue
		var faces := part.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a := pose * faces[i]
			var b := pose * faces[i + 1]
			var c := pose * faces[i + 2]
			if not AABB(a, Vector3.ZERO).expand(b).expand(c).grow(radius).has_point(eye):
				continue
			if _distance_to_face(eye, a, b, c) < radius:
				_check(false, "%s near plane meets %s" % [label, part.name])
				return


## Check actual window triangles above and on both sides, plus the forward glass on the
## neutral horizon. The Lumber's overhead boundary is its authored opaque high-wing liner.
func _enclosure(model: Node3D, camera: Camera3D, expected: Dictionary, mount: Dictionary, label: String) -> void:
	var windows: Array[MeshInstance3D] = []
	for name_: String in expected.windows:
		windows.append(model.find_child(name_, true, false) as MeshInstance3D)
	var eye: Vector3 = mount.mount.origin
	var directions := [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.FORWARD]
	var liner := model.find_child("FPVCabinLiner", true, false) as MeshInstance3D
	for direction: Vector3 in directions:
		var distance := INF
		var parts := [liner] if liner != null and direction == Vector3.UP else windows
		for part: MeshInstance3D in parts:
			var relative := Imported.relative(model, part)
			var inverse := relative.affine_inverse()
			var hit := part.mesh.generate_triangle_mesh().intersect_ray(inverse * eye, inverse.basis * direction)
			if not hit.is_empty():
				distance = minf(distance, eye.distance_to(relative * (hit.position as Vector3)))
		_check(distance > mount.near_m and distance < 0.5, "%s eye enclosed along %s" % [label, direction])
		if direction == Vector3.FORWARD and is_finite(distance):
			_check(_open_segment(model, camera, eye, eye + direction * (distance + 0.001)),
				label + " neutral line of sight passes the windshield")
	if liner != null:
		var bvh := liner.mesh.generate_triangle_mesh()
		_check(bvh.intersect_ray(eye, Vector3.FORWARD).is_empty(), label + " windscreen opens above panel")
		_check(not bvh.intersect_ray(eye, Vector3(0, -0.46, -1).normalized()).is_empty(), label + " sees panel below horizon")
		# The narrow B pillars separate the two measured side-window apertures at Z .0805.
		for side: float in [-1.0, 1.0]:
			var beam := Vector3(side * 0.054, eye.y, 0.0805)
			_check(not bvh.intersect_ray(eye, (beam - eye).normalized()).is_empty(), label + " sees side-window pillar")
			_check(bvh.intersect_ray(eye, Vector3.RIGHT * side).is_empty(), label + " side window opens forward of pillar")


## The Lumber glazing lies against a closed foam hull. Inspect its actual facing and
## active skin culling, so a double-sided repaint cannot silently seal the windscreen.
func _open_segment(model: Node3D, camera: Camera3D, eye: Vector3, end: Vector3) -> bool:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or not (part.layers & camera.cull_mask) or part.mesh == null:
			continue
		var inverse := Imported.relative(model, part).affine_inverse()
		var local_eye := inverse * eye
		var local_end := inverse * end
		if not part.mesh.get_aabb().grow(0.0001).intersects_segment(local_eye, local_end):
			continue
		var tree := part.mesh.generate_triangle_mesh()
		if tree == null:
			continue
		var hit := tree.intersect_segment(local_eye, local_end)
		if hit.is_empty():
			continue
		if str(part.name) == "fuselage_core" and model.find_child("FPVCabinLiner", true, false) != null:
			var faces := tree.get_faces()
			var index := int(hit.face_index) * 3
			var normal := (faces[index + 1] - faces[index]).cross(faces[index + 2] - faces[index])
			# Godot treats clockwise winding as an exterior face.
			if normal.dot(local_end - local_eye) < 0.0 and _back_faces_culled(part):
				continue
		return false
	return true


func _back_faces_culled(part: MeshInstance3D) -> bool:
	for i in part.mesh.get_surface_count():
		var material := part.get_active_material(i)
		if material is BaseMaterial3D and material.cull_mode != BaseMaterial3D.CULL_BACK:
			return false
		if material is ShaderMaterial and ("cull_front" in material.shader.code or "cull_disabled" in material.shader.code):
			return false
	return true


## The scale dials must retain both their printed marks and dark faces in a single draw.
func _check_fittings(model: Node3D, part_name: String, camera: Camera3D, label: String) -> void:
	var node := model.find_child(part_name, true, false) as MeshInstance3D
	var batched := node != null and node.mesh != null and node.mesh.get_surface_count() == 1
	_check(batched, label + " single fittings surface")
	if not batched:
		return
	var arrays := node.mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var dark := false
	var light := false
	for color: Color in colors:
		dark = dark or color.v < 0.12
		light = light or color.v > 0.7
	_check(dark and light and bool(node.layers & camera.cull_mask), label + " printed instrument contrast in cabin")
	_check(node.mesh.surface_get_array_index_len(0) > 0 and node.mesh.get_faces().size() <= 1800 * 3,
		label + " indexed cockpit fittings within triangle budget")


func _snapshot(model: Node3D, record: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var names: Array = record.windows.duplicate()
	names.append(record.opaque)
	if record.has("face"):
		names.append(record.face)
	for node_name: String in names:
		var part := model.find_child(node_name, true, false) as MeshInstance3D
		if part == null:
			return []
		var overrides: Array[Material] = []
		for s in part.mesh.get_surface_count():
			overrides.append(part.get_surface_override_material(s))
		result.append({part = part, overrides = overrides, material = part.material_override,
			layers = part.layers, visible = part.visible, shadow = part.cast_shadow})
	return result


func _case(airplane: Dictionary, label: String, camera: Camera3D) -> void:
	var view := Cockpit.new()
	var model: Node3D = airplane.root
	root.add_child(model)
	var record: Dictionary = EXPECTED[airplane.visual_family]
	var before := _snapshot(model, record)
	var mount := Cockpit.cockpit(airplane)
	_check(not mount.is_empty() and not before.is_empty(), label + " admitted installed bindings")
	if mount.is_empty() or before.is_empty():
		model.free()
		return
	var mask := camera.cull_mask
	_check(mount.id == "cockpit" and mount.mount.basis == Basis.IDENTITY and mount.look_limits_deg.x > 0.0
		and mount.look_limits_deg.y > 0.0, label + " structural eye with two look axes")
	_check(view.enter(airplane, camera), label + " select clear glazing")
	var reflection_mask := Cockpit.exterior_cull_mask(camera)
	for data: Dictionary in before:
		var part: MeshInstance3D = data.part
		var outer_only: bool = str(part.name) in record.windows or str(part.name) == record.get("face", "")
		_check(bool(part.layers & camera.cull_mask) != outer_only, label + " camera role of " + str(part.name))
		_check(bool(part.layers & reflection_mask), label + " exterior reflection sees " + str(part.name))
	_check(model.find_children("FPVGlazing*", "MeshInstance3D", true, false).is_empty(), label + " clear inner surface omitted")
	if record.has("fittings"):
		_check_fittings(model, record.fittings, camera, label)
	_enclosure(model, camera, record, mount, label)
	if airplane.visual_family == "sebart-avanti-s-a200-p100rx":
		# Rays toward the panel at both lower look stops used to intersect the tan headrest at 36 mm.
		var eye: Vector3 = mount.mount.origin
		# At the lower stop the 16:9 image includes the middle of the imported front panel.
		var panel_face := Vector3(0.0, 0.130, -0.3416)
		var sightline := panel_face - eye
		var down_deg := rad_to_deg(atan2(-sightline.y, -sightline.z))
		var half_vertical := rad_to_deg(atan(tan(deg_to_rad(mount.hfov_deg * 0.5)) * 9.0 / 16.0))
		_check(absf(down_deg - mount.look_limits_deg.y) < half_vertical and
			_open_segment(model, camera, eye, panel_face - sightline.normalized() * 0.001),
			label + " sees its original instrument panel beneath the glare shield")
		for side: float in [-1.0, 1.0]:
			var ray := Vector3(side * 0.48, -0.74, -0.47).normalized()
			_check(_open_segment(model, camera, eye, eye + ray * 0.06), label + " looks past front headrest")
	_clear_lens(model, camera, mount, label)
	_check(view.enter(airplane, camera, "realistic", 0.6), label + " select realistic glazing")
	var inner_glass := model.find_children("FPVGlazing*", "MeshInstance3D", true, false)
	_check(inner_glass.size() == record.windows.size(), label + " every window has an interior surface")
	for child: MeshInstance3D in inner_glass:
		var pane := child.get_parent() as MeshInstance3D
		var finish := child.material_override as ShaderMaterial
		_check(child.mesh == pane.mesh and child.transform == Transform3D.IDENTITY and finish != null
			and is_equal_approx(float(finish.get_shader_parameter("strength")), 0.6)
			and bool(child.layers & camera.cull_mask) and not (child.layers & reflection_mask),
			label + " glass follows its source with a camera-local material")
	_clear_lens(model, camera, mount, label)
	var held := camera.cull_mask
	var invalid := airplane.duplicate()
	invalid.model_manifest_sha256 = "changed"
	_check(not view.enter(invalid, camera) and not view.enter(airplane, camera, "invalid")
		and not view.enter(airplane, camera, "realistic", NAN) and camera.cull_mask == held,
		label + " bad replacement preserves installed view")
	if airplane.visual_family == "f4u-corsair-250":
		var hood := model.find_child("canopy_glass", true, false) as Node3D
		var closed := hood.transform
		for open: float in [0.5, 1.0]:
			Imported.apply_mechanisms(airplane, {canopy = open})
			_check(hood.transform != closed and hood.get_node("FPVGlazing").transform == Transform3D.IDENTITY
				and Cockpit.cockpit(airplane).mount == mount.mount, label + " moving hood leaves eye body-fixed")
			_clear_lens(model, camera, mount, label)
		Imported.apply_mechanisms(airplane, {canopy = 0.0})
	view.leave()
	view.leave()
	_check(camera.cull_mask == mask and Cockpit.exterior_cull_mask(camera) == mask, label + " camera mask restored")
	for data: Dictionary in before:
		var part: MeshInstance3D = data.part
		_check(part.layers == data.layers and part.cast_shadow == data.shadow and part.visible == data.visible
			and part.material_override == data.material, label + " exact exterior state for " + str(part.name))
		for s in part.mesh.get_surface_count():
			_check(part.get_surface_override_material(s) == data.overrides[s], label + " exact painted surface resource")
	_check(model.find_children("FPV*", "MeshInstance3D", true, false).is_empty(), label + " removed cabin-only surfaces")
	if airplane.visual_family == "f4u-corsair-250":
		var panel := model.find_child("cockpit_interior", true, false) as MeshInstance3D
		_check(view.enter(airplane, camera), "enter Corsair cockpit with panel visible")
		var dials := panel.get_node_or_null("FPVCorsairInstruments") as MeshInstance3D
		panel.hide()
		_check(dials != null and not dials.is_visible_in_tree(), "hiding the panel also hides its dials")
		panel.show()
		view.leave()
		camera.cull_mask = mask & ~panel.layers
		_check(view.enter(airplane, camera) and model.find_child("FPVCorsairInstruments", true, false) == null,
			"a camera excluding the panel also excludes its dials")
		view.leave()
		camera.cull_mask = mask
	if airplane.visual_family == "turbo-lumber-evolution" and label.ends_with("/default"):
		var pane := model.find_child("canopy_glass", true, false) as MeshInstance3D
		_check(view.enter(airplane, camera), "active paint change")
		var paint: Dictionary = Paint.choices("turbo-lumber-evolution")[-1]
		_check(Paint.apply(model, "turbo-lumber-evolution", paint.id).ok, "repaint the active airframe")
		var latest := pane.get_surface_override_material(0)
		camera.cull_mask ^= 1 << 9
		view.leave()
		_check(pane.get_surface_override_material(0) == latest and camera.cull_mask == (mask ^ (1 << 9)),
			"keep the new paint and independently changed camera layer")
		camera.cull_mask = mask
	_check(view.enter(airplane, camera, "realistic"), label + " detach active installation")
	root.remove_child(model)
	_check(camera.cull_mask == mask, label + " actor leaving tree restores camera immediately")
	for item: MeshInstance3D in model.find_children("FPV*", "MeshInstance3D", true, false):
		_check(not item.visible and item.is_queued_for_deletion(), label + " detached cabin surfaces stop drawing")
	count += 1
	model.free()


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	for id: String in Catalog.airplane_flyable_ids():
		if not EXPECTED.has(id):
			var unsupported := Airplane.build(id)
			_check(Cockpit.cockpit(unsupported).is_empty(), id + " has no cockpit")
			if not unsupported.is_empty():
				unsupported.root.free()
			continue
		var skins: Array = Airplane.livery_choices(id)
		if skins.is_empty():
			skins.append({id = ""})
		for skin: Dictionary in skins:
			var skin_id: String = skin.id
			var airplane := Airplane.build(id, NAN, {}, skin_id)
			var label := id + "/" + ("default" if skin_id.is_empty() else skin_id)
			_check(not airplane.is_empty(), label + " stock airframe builds")
			if not airplane.is_empty():
				_case(airplane, label, camera)
			await process_frame
	camera.free()
	print("FPV cockpit: %d installations, %d failed" % [count, failures])
	quit(1 if failures else 0)
