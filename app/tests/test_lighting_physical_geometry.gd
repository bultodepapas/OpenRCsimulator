extends SceneTree
## Physical LED geometry must share the existing light bindings and touch the fitted skin.

const Lights := preload("res://render/world/aircraft_lights.gd")
const Rig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_physical_geometry()
	_test_removable_packages()
	_test_scaled_packages()
	_test_authored_mounts_and_rig()
	_test_fitted_curved_wing()
	_test_fitted_strip_stays_on_one_hinged_part()
	_test_small_triangle_fitting()
	_test_concave_span_fitting()
	_test_hidden_parent_is_not_a_bulb_host()
	_test_automatic_bulb_between_probe_axes()
	await process_frame
	print("Physical aircraft LEDs: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


## Measure the actual kit path and its rendered hardware, including a ridge narrow
## enough to take the smaller package and a crack that the center/rim probes miss.
func _test_removable_packages() -> void:
	var plane := Node3D.new()
	root.add_child(plane)
	var wing := MeshInstance3D.new()
	wing.mesh = BoxMesh.new()
	(wing.mesh as BoxMesh).size = Vector3(0.9, 0.04, 0.18)
	plane.add_child(wing)
	var kit := Lights.attach(plane, {}, "fitted")
	var lamp := kit.get_node_or_null("nav_left") as MeshInstance3D
	var passive := kit.get_node_or_null("PassiveHardware/nav_left") as MeshInstance3D
	_check("socketless wing receives one removable port LED", lamp != null and passive != null)
	if lamp != null and passive != null:
		_check("navigation cover is a measured five-millimeter part",
			is_equal_approx(float(lamp.get_meta("lamp_diameter_m", 0.0)), 0.005)
			and passive.mesh.get_surface_count() == 2
			and is_equal_approx(_cover_width(passive), 0.005)
			and (passive.mesh.surface_get_material(1) as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA)
		Lights.set_mode(kit, "off")
		var tape := kit.get_node_or_null("PassiveHardware/strip_left") as MeshInstance3D
		_check("OFF retains passive hardware and hides powered optics", passive.is_visible_in_tree()
			and tape != null and tape.is_visible_in_tree() and not lamp.is_visible_in_tree())
		wing.rotation.y = 0.35
		Lights.update_dynamic(kit, plane, 1.0)
		var lens := kit.get_node("landing_lamp") as MeshInstance3D
		var beam := kit.get_node("landing_light") as SpotLight3D
		var cone: Vector4 = (lens.get_active_material(0) as ShaderMaterial).get_shader_parameter("landing_cone")
		var axis := (lens.global_basis * Vector3(cone.x, cone.y, cone.z)).normalized()
		_check("fitted lens follows the moving beam and retains its half-angle",
			axis.is_equal_approx(-beam.global_basis.z.normalized()) and absf(axis.x) > 0.3
			and is_equal_approx(cone.w, cos(deg_to_rad(beam.spot_angle))))
		_check("unpowered package follows the moving host and names its wreck part", passive.transform.is_equal_approx(lamp.transform)
			and passive.get_meta("crash_follow", NodePath()) == plane.get_path_to(wing))
		Lights.set_mode(kit, "all")
		wing.hide()
		Lights.update_dynamic(kit, plane, 1.0)
		_check("hidden host gates the lamp and passive hardware", not lamp.visible and not passive.visible)
		wing.show()
		Lights.update_dynamic(kit, plane, 1.0)
		_check("exposed host restores the lamp and passive hardware", lamp.visible and passive.visible)
	var none := Lights.attach(plane, {}, "none")
	_check("removing retrofit releases both optics and shells", none.get_child_count() == 0 and not is_instance_valid(kit))
	_check("repeated removal and installation are idempotent", none == Lights.attach(plane, {}, "none")
		and Lights.attach(plane, {}, "fitted") == Lights.attach(plane, {}, "fitted"))
	Lights.attach(plane, {}, "none")
	wing.rotation.y = 0.0
	plane.set_meta("lighting_layout", {"version": 1, "strips": [], "anchors": [
		{"id": "nav_left", "node_path": ".", "position_m": [-0.46, 0.015, -0.11], "gear_gated": false}]})
	var corrected := Lights.attach(plane, {}, "fitted")
	var remounted := corrected.get_node("nav_left") as MeshInstance3D
	_check("floating creator optic falls back to a proven socket on the actual wing",
		remounted.get_meta("lighting_surface_host", NodePath()) == plane.get_path_to(wing)
		and not remounted.position.is_equal_approx(Vector3(-0.46, 0.015, -0.11))
		and corrected.get_meta("layout_warnings").has("nav_left creator point lacks socket contact; using automatic fitting"))
	Lights.attach(plane, {}, "none")
	plane.set_meta("lighting_layout", {"version": 1, "strips": [], "anchors": [
		{"id": "nav_left", "node_path": ".", "position_m": [-0.45, 0.01, -0.04], "gear_gated": false}]})
	var honored := Lights.attach(plane, {}, "fitted")
	_check("a creator seat with full contact keeps its declared position",
		honored.get_node("nav_left").position.is_equal_approx(Vector3(-0.45, 0.01, -0.04))
		and not honored.get_meta("layout_warnings").has("nav_left creator point lacks socket contact; using automatic fitting"))
	(wing.mesh as BoxMesh).size = Vector3(0.0045, 0.004, 0.02)
	var hit := {position = Vector3(0, 0.002, 0), normal = Vector3.UP, host = wing, host_inverse = Transform3D.IDENTITY}
	_check("narrow seat admits the three millimeter package", is_equal_approx(Lights._fit_package(hit), 0.003))
	var disconnected := SurfaceTool.new()
	disconnected.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x_bounds: Vector2 in [Vector2(-0.02, 0.0006), Vector2(0.0008, 0.02)]:
		for uv: Vector2 in [Vector2(0,-1),Vector2(0,1),Vector2(1,1),Vector2(0,-1),Vector2(1,1),Vector2(1,-1)]:
			disconnected.add_vertex(Vector3(lerpf(x_bounds.x, x_bounds.y, uv.x), 0.002, uv.y * 0.02))
	wing.mesh = disconnected.commit()
	_check("a submillimeter break under the holder rejects the seat", Lights._fit_package(hit) == 0.0)
	plane.set_meta("light_anchors", {
		"nav_left": {"position": Vector3.LEFT * 0.002, "follow": plane.get_path_to(wing)},
		"nav_tail": {"enabled": false},
		"landing": {"position": Vector3.LEFT * 0.001, "follow": plane.get_path_to(wing)},
		"landing_right": {"position": Vector3.RIGHT * 0.001, "follow": plane.get_path_to(wing)}
	})
	var stock := Lights.attach(plane, {}, "none")
	var stock_nav := stock.get_node("nav_left") as MeshInstance3D
	var beam_l := stock.get_node("landing_light") as SpotLight3D
	var beam_r := stock.get_node("landing_light_right") as SpotLight3D
	_check("removal retains only factory optics and one beam per declared landing aperture",
		stock.get_child_count() == 5 and stock_nav.mesh is QuadMesh and stock_nav.basis.y.is_equal_approx(Vector3.LEFT)
		and is_equal_approx(beam_l.light_energy + beam_r.light_energy, Lights.LANDING_ENERGY))
	# Exercise both builders through attach() with a valid body and two factory apertures.
	wing.mesh = BoxMesh.new()
	(wing.mesh as BoxMesh).size = Vector3(0.9, 0.04, 0.18)
	plane.remove_meta("lighting_layout")
	for installation: String in ["legacy", "fitted", "none"]:
		for paired: bool in [true, false]:
			var anchors: Dictionary = plane.get_meta("light_anchors")
			anchors.landing_right.enabled = paired
			stock = Lights.attach(plane, {}, installation)
			var primary := stock.get_node("landing_light") as SpotLight3D
			var bound: Array = stock.get_meta("light_bindings").landing
			var spots := bound.filter(func(node: Node3D) -> bool: return node is SpotLight3D)
			var expected := 2 if paired else 1
			_check("%s binds %d installed landing beams" % [installation, expected], spots.size() == expected)
			for spot: SpotLight3D in spots:
				_check("%s %s shares the rated output and beam shape" % [installation, spot.name],
					is_equal_approx(spot.light_energy, Lights.LANDING_ENERGY / expected) and is_equal_approx(spot.spot_attenuation, 2.0)
					and is_equal_approx(spot.spot_range, 80.0) and is_equal_approx(spot.spot_angle, 16.0))
			Lights.set_mode(stock, "nav")
			_check(installation + " NAV switches off the landing aperture", not primary.is_visible_in_tree())
			stock.free()
	plane.set_meta("light_anchors", {"landing": {"position": Vector3.ZERO}})
	plane.set_meta("lighting_layout", {"version": 1, "strips": [], "anchors": [
		{"id": "landing_right", "node_path": ".", "position_m": [0.35, 1.0, 0.0], "gear_gated": false}]})
	stock = Lights.attach(plane, {}, "fitted")
	_check("rejecting an unsupported second seat leaves the installed beam at full power",
		stock.get_node_or_null("landing_light_right") == null
		and stock.get_meta("layout_warnings").has("landing_lamp_right omitted: no supported LED seat")
		and is_equal_approx((stock.get_node("landing_light") as SpotLight3D).light_energy, Lights.LANDING_ENERGY))
	plane.free()


func _cover_width(shell: MeshInstance3D) -> float:
	var cover: PackedVector3Array = shell.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	var bounds := AABB(cover[0], Vector3.ZERO)
	for vertex in cover:
		bounds = bounds.expand(vertex)
	return bounds.size.x


func _test_scaled_packages() -> void:
	var model := Node3D.new()
	root.add_child(model)
	var wing := MeshInstance3D.new()
	wing.mesh = BoxMesh.new()
	(wing.mesh as BoxMesh).size = Vector3(1.2, 0.08, 0.15)
	model.add_child(wing)
	model.scale = Vector3(-1.5, 0.6, 0.85)
	var kit := Lights.attach(model, {}, "fitted")
	var passive := kit.get_node_or_null("PassiveHardware/nav_left") as MeshInstance3D
	var world_width := 0.0
	if passive != null:
		var vertices: PackedVector3Array = passive.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
		for a in vertices:
			for b in vertices:
				world_width = maxf(world_width, (passive.global_basis * (a - b)).slide(passive.global_basis.y.normalized()).length())
	_check("a mirrored nonuniform model still carries a five millimeter cover in world space",
		is_equal_approx(world_width, 0.005))
	model.rotate_y(0.4)
	_check("rotating an airframe reuses its fitted geometry", kit == Lights.attach(model, {}, "fitted"))
	model.scale = Vector3.ONE * 0.008
	kit = Lights.attach(model, {}, "fitted")
	_check("an airframe scaled below the footprint cannot accept a full size LED", not kit.has_node("nav_left"))
	model.free()


func _test_physical_geometry() -> void:
	# One straight strip makes dimensions measurable without knowledge of the builder.
	var path := PackedVector3Array([Vector3(-0.4, 0.0, 0.0), Vector3(0.4, 0.0, 0.0)])
	var first := Lights.strip("strip_left", path, Color.WHITE, Vector3.UP, true, 0.02)
	var second := Lights.strip("strip_left", path, Color.WHITE, Vector3.UP, true, 0.02)
	var strip_stats := _surface_stats(first)
	_check("strip has separate halo and physical emitter vertices with the physical marker", bool(strip_stats["ready"]))
	_check("physical strip emitter has three-dimensional thickness and finite surface normals",
		bool(strip_stats["ready"]) and (strip_stats["size"] as Vector3).y > 0.001
		and (strip_stats["size"] as Vector3).z > 0.001 and bool(strip_stats["normals_valid"]))
	_check("strip emitter stays close to its 80 cm installation line", bool(strip_stats["ready"])
		and (strip_stats["minimum"] as Vector3).x >= -0.44 and (strip_stats["maximum"] as Vector3).x <= 0.44
		and absf((strip_stats["minimum"] as Vector3).y) <= 0.04 and absf((strip_stats["maximum"] as Vector3).y) <= 0.04
		and absf((strip_stats["minimum"] as Vector3).z) <= 0.04 and absf((strip_stats["maximum"] as Vector3).z) <= 0.04)
	_check("strip has an opaque tape or package surface", _opaque_package(first))
	_check("strip LEDs and opaque packages use outward-facing winding",
		_clockwise_triangles(first, 0, true) and _clockwise_triangles(first, 1, false))
	_check("strip retains its authored centerline, face and width",
		first.get_meta("lighting_centerline", PackedVector3Array()) == path
		and first.get_meta("lighting_face", Vector3.ZERO) == Vector3.UP
		and is_equal_approx(float(first.get_meta("lighting_width_m", 0.0)), 0.02))
	_check("strip instances own their animated and package materials", _independent_materials(first, second))

	var bulb := Lights.bulb("nav_left", Color.RED, Vector3.ZERO, 0.02)
	var other_bulb := Lights.bulb("nav_left", Color.RED, Vector3.ZERO, 0.02)
	var bulb_stats := _surface_stats(bulb)
	var bulb_size: Vector3 = bulb_stats["size"]
	_check("bulb has separate halo and physical emitter vertices with the physical marker", bool(bulb_stats["ready"]))
	_check("physical bulb is a finite three-dimensional dome within its stated size", bool(bulb_stats["ready"])
		and bulb_size.x > 0.001 and bulb_size.y > 0.001 and bulb_size.z > 0.001
		and bulb_size.x <= 0.04 and bulb_size.y <= 0.04 and bulb_size.z <= 0.04
		and bool(bulb_stats["normals_valid"]) and bool(bulb_stats["normals_vary"]))
	_check("bulb has an opaque socket or package surface", _opaque_package(bulb))
	_check("bulb dome and opaque package use outward-facing winding",
		_clockwise_triangles(bulb, 0, true) and _clockwise_triangles(bulb, 1, false))
	_check("bulb instances own their animated and package materials", _independent_materials(bulb, other_bulb))
	var legacy := Lights.sprite("generic", Color.WHITE, Vector3.ZERO, 0.02)
	_check("generic sprite callers retain their existing billboard mesh", legacy.mesh is QuadMesh)
	first.free()
	second.free()
	bulb.free()
	other_bulb.free()
	legacy.free()


## Inspect the physical and halo branches without assuming a triangle count or tessellation.
func _surface_stats(node: MeshInstance3D) -> Dictionary:
	var result := {"ready": false, "minimum": Vector3.ZERO, "maximum": Vector3.ZERO, "size": Vector3.ZERO,
		"normals_valid": false, "normals_vary": false}
	if node == null or node.mesh == null or node.mesh.get_surface_count() < 2:
		return result
	var arrays: Array = node.mesh.surface_get_arrays(0)
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array \
			or not arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array:
		return result
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	if vertices.is_empty() or normals.size() != vertices.size() or tags.size() != vertices.size():
		return result
	var halo_count := 0
	var physical_count := 0
	var marked := true
	var normals_valid := true
	var normals_vary := false
	var first_normal := Vector3.ZERO
	var bounds := AABB()
	for index in vertices.size():
		var point := vertices[index]
		var normal := normals[index]
		var tag := tags[index]
		marked = marked and tag.y > 0.5
		if tag.x < 0.5:
			halo_count += 1
			continue
		if physical_count == 0:
			bounds = AABB(point, Vector3.ZERO)
			first_normal = normal
		else:
			bounds = bounds.expand(point)
			normals_vary = normals_vary or first_normal.distance_to(normal) > 0.1
		physical_count += 1
		normals_valid = normals_valid and point.is_finite() and normal.is_finite() \
			and normal.length() > 0.5 and normal.length() < 1.5
	result["ready"] = marked and halo_count >= 3 and physical_count >= 3
	result["minimum"] = bounds.position
	result["maximum"] = bounds.end
	result["size"] = bounds.size
	result["normals_valid"] = normals_valid
	result["normals_vary"] = normals_vary
	return result


func _opaque_package(node: MeshInstance3D) -> bool:
	if node == null or node.mesh == null or node.mesh.get_surface_count() < 2:
		return false
	var material := node.mesh.surface_get_material(1) as StandardMaterial3D
	if material == null or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return false
	var arrays: Array = node.mesh.surface_get_arrays(1)
	return arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array and (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() >= 3


## Godot renders clockwise front faces. Compare geometry winding with the
## supplied outward normals, ignoring degenerate triangles at each dome pole.
func _clockwise_triangles(node: MeshInstance3D, surface: int, physical_only: bool) -> bool:
	if node == null or node.mesh == null or node.mesh.get_surface_count() <= surface:
		return false
	var arrays: Array = node.mesh.surface_get_arrays(surface)
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
		return false
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array else PackedVector2Array()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	if normals.size() != vertices.size() or (physical_only and tags.size() != vertices.size()):
		return false
	var count := indices.size() if not indices.is_empty() else vertices.size()
	if count % 3 != 0:
		return false
	var checked := 0
	for index in range(0, count, 3):
		var ia := indices[index] if not indices.is_empty() else index
		var ib := indices[index + 1] if not indices.is_empty() else index + 1
		var ic := indices[index + 2] if not indices.is_empty() else index + 2
		if physical_only and (tags[ia].x < 0.5 or tags[ib].x < 0.5 or tags[ic].x < 0.5):
			continue
		var face := (vertices[ib] - vertices[ia]).cross(vertices[ic] - vertices[ia])
		var normal := normals[ia] + normals[ib] + normals[ic]
		if face.length_squared() < 1.0e-18:
			continue
		if normal.length_squared() < 1.0e-12 or face.normalized().dot(normal.normalized()) >= -0.01:
			return false
		checked += 1
	return checked > 0


func _independent_materials(first: MeshInstance3D, second: MeshInstance3D) -> bool:
	if first.mesh == null or second.mesh == null or first.mesh.get_surface_count() < 2 or second.mesh.get_surface_count() < 2:
		return false
	for surface in 2:
		var first_material := first.mesh.surface_get_material(surface)
		var second_material := second.mesh.surface_get_material(surface)
		if first_material == null or second_material == null or first_material == second_material:
			return false
	return true


func _test_authored_mounts_and_rig() -> void:
	var aircraft := Node3D.new()
	root.add_child(aircraft)
	var wing := MeshInstance3D.new()
	var wing_mesh := BoxMesh.new()
	wing_mesh.size = Vector3(2.0, 0.08, 0.3)
	wing.mesh = wing_mesh
	aircraft.add_child(wing)
	var mount := Node3D.new()
	mount.name = "Mount"
	mount.position = Vector3(-0.3, 0.1, 0.2)
	mount.rotation = Vector3(0.1, 0.2, 0.3)
	mount.scale = Vector3(1.3, 0.8, 1.1)
	aircraft.add_child(mount)
	var local_position := Vector3(-0.2, 0.05, 0.0)
	var path := PackedVector3Array([Vector3(-0.5, 0.04, 0), Vector3(-0.2, 0.04, 0)])
	aircraft.set_meta("lighting_layout", {"version": 1, "anchors": [
		{"id": "nav_left", "node_path": "Mount", "position_m": [-0.2, 0.05, 0.0], "gear_gated": false},
		{"id": "landing", "node_path": "Mount", "position_m": [-0.2, 0.05, 0.0], "gear_gated": true},
	], "strips": [{"id": "strip_left", "node_path": "Mount", "points_m": [[-0.5, 0.04, 0.0], [-0.2, 0.04, 0.0]],
		"face": [0, 1, 0], "width_m": 0.012}]})
	var kit := Lights.attach(aircraft)
	var nav := kit.get_node("nav_left") as MeshInstance3D
	var strip := kit.get_node("strip_left") as MeshInstance3D
	var landing := kit.get_node("landing_lamp") as MeshInstance3D
	_check("authored semantic nodes contain physical lamp and strip geometry", bool(_surface_stats(nav).ready)
		and bool(_surface_stats(strip).ready) and bool(_surface_stats(landing).ready))
	_check("authored strip keeps its local path and the mount's complete transform", strip.transform.is_equal_approx(mount.transform)
		and strip.get_meta("lighting_centerline", PackedVector3Array()) == path
		and is_equal_approx(float(strip.get_meta("lighting_width_m", 0.0)), 0.012))
	_check("authored bulb follows the mount-local point", nav.position.is_equal_approx(mount.transform * local_position))
	mount.position += Vector3(0.1, 0.2, 0.3)
	mount.rotate_z(0.4)
	Lights.update_dynamic(kit, aircraft, 0.0)
	_check("rotated and scaled host still carries the strip and bulb", strip.transform.is_equal_approx(mount.transform)
		and nav.position.is_equal_approx(mount.transform * local_position))
	_check("retracted gear gates the physical landing lamp and beam", not landing.visible
		and not (kit.get_node("landing_light") as Node3D).visible)
	Lights.update_dynamic(kit, aircraft, 1.0)
	_check("extended gear restores the physical landing lamp and beam", landing.visible
		and (kit.get_node("landing_light") as Node3D).visible)
	var package_material := strip.mesh.surface_get_material(1)
	var rig := Rig.new()
	root.add_child(rig)
	var configured: Dictionary = rig.configure(aircraft, Profile.preset("night_radian"))
	_check("profile configures physical equipment on the existing kit", bool(configured.get("ok", false))
		and rig.get_kit() == kit and strip.get_surface_override_material(0) is ShaderMaterial
		and strip.mesh.surface_get_material(1) == package_material)
	rig.set_mode("nav")
	_check("NAV hides the whole physical strip and retains navigation", not strip.visible and nav.visible)
	rig.set_mode("off")
	_check("OFF hides the whole physical kit", not kit.visible)
	rig.dispose()
	_check("rig disposal restores the emitter without replacing the package", strip.get_surface_override_material(0) == null
		and strip.mesh.surface_get_material(1) == package_material)
	rig.free()
	aircraft.free()


func _test_fitted_curved_wing() -> void:
	var aircraft := Node3D.new()
	root.add_child(aircraft)
	var wing := MeshInstance3D.new()
	wing.name = "CurvedWing"
	wing.mesh = _curved_wing_mesh()
	aircraft.add_child(wing)
	var kit := Lights.attach(aircraft)
	for name: String in ["strip_left", "strip_right", "strip_top_left", "strip_top_right"]:
		var strip := kit.get_node_or_null(name) as MeshInstance3D
		var points: PackedVector3Array = strip.get_meta("lighting_centerline", PackedVector3Array()) if strip != null else PackedVector3Array()
		var top := name.begins_with("strip_top_")
		var contact := points.size() >= 2
		for point: Vector3 in points:
			# y = ±(0.06 + 0.5 * abs(z - 0.02)) is the analytic mesh surface.
			var fitted := strip.transform * point
			var expected_y := (1.0 if top else -1.0) * (0.06 + 0.5 * absf(fitted.z - 0.02))
			var outward_gap := (1.0 if top else -1.0) * (fitted.y - expected_y) / sqrt(1.25)
			contact = contact and absf(fitted.z) <= 0.201 and absf(outward_gap - 0.00015) <= 0.00005
		_check("%s follows the curved skin rather than the chord's maximum height" % name, contact)
	var moving := kit.get_node_or_null("strip_top_left") as MeshInstance3D
	if moving != null:
		var points: PackedVector3Array = moving.get_meta("lighting_centerline", PackedVector3Array())
		if not points.is_empty():
			var initial := moving.transform * points[0]
			wing.position = Vector3(0.1, 0.2, 0.3)
			wing.rotation = Vector3(0.1, 0.2, 0.3)
			wing.scale = Vector3(1.1, 0.9, 1.2)
			Lights.update_dynamic(kit, aircraft, 1.0)
			_check("automatically fitted strip follows its moving mesh", (moving.transform * points[0]).is_equal_approx(wing.transform * initial))
		else:
			_check("automatically fitted strip has a centerline to follow", false)
	else:
		_check("automatically fitted strip exists for host tracking", false)
	aircraft.free()


## Two triangulated V-shaped skins. Their chord midpoint is about 10 cm
## below/above their edge extrema, independently exposing bounds-based placement.
## The bend is offset from the midpoint so rays do not land on a triangle seam.
func _curved_wing_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var chords := [-0.2, 0.02, 0.2]
	for sign_value: float in [-1.0, 1.0]:
		for chord in 2:
			var z0: float = chords[chord]
			var z1: float = chords[chord + 1]
			var a := Vector3(-1.0, sign_value * (0.06 + 0.5 * absf(z0 - 0.02)), z0)
			var b := Vector3(1.0, sign_value * (0.06 + 0.5 * absf(z0 - 0.02)), z0)
			var c := Vector3(1.0, sign_value * (0.06 + 0.5 * absf(z1 - 0.02)), z1)
			var d := Vector3(-1.0, sign_value * (0.06 + 0.5 * absf(z1 - 0.02)), z1)
			var triangle_points := [a, c, b, a, d, c] if sign_value > 0.0 else [a, b, c, a, c, d]
			for point: Vector3 in triangle_points:
				surface.add_vertex(point)
	return surface.commit()


func _test_small_triangle_fitting() -> void:
	# An independent 4 mm square target exposes the engine's small-triangle
	# determinant tolerance. Both probe points lie strictly inside the square.
	var a := Vector3(-0.002, 0.0, -0.002)
	var b := Vector3(0.002, 0.0, -0.002)
	var c := Vector3(0.002, 0.0, 0.002)
	var d := Vector3(-0.002, 0.0, 0.002)
	var triangles := PackedVector3Array([a, c, b, a, d, c])
	var source := PackedVector3Array([Vector3(-0.001, 0.001, -0.0004), Vector3(0.001, 0.001, -0.0004)])
	var bvh: TriangleMesh = Lights._surface_bvh(triangles, true)
	var fitted: Dictionary = Lights._fit_surface_line(source, bvh, Vector3.UP)
	var points: PackedVector3Array = fitted.get("line", PackedVector3Array())
	var contact := points.size() >= 2
	for point: Vector3 in points:
		contact = contact and point.is_finite() and point.y >= 0.0 and point.y <= 0.002
	_check("small imported-mesh triangles remain hittable in surface fitting", contact)
	var tape: Dictionary = Lights._fit_surface_line(source, bvh, Vector3.UP, Lights.STRIP_WIDTH_M)
	_check("a four-millimeter ledge cannot support a fifteen-millimeter tape", tape.line.is_empty())


func _test_fitted_strip_stays_on_one_hinged_part() -> void:
	# A flush joint at x=-0.7 has no air gap. A centerline-only search could
	# carry the entire strip on one part when the other part articulates.
	var aircraft := Node3D.new()
	root.add_child(aircraft)
	var tip_part := MeshInstance3D.new()
	tip_part.name = "FoldingTip"
	var tip_box := BoxMesh.new()
	tip_box.size = Vector3(0.3, 0.08, 0.3)
	tip_part.mesh = tip_box
	tip_part.position.x = -0.85
	aircraft.add_child(tip_part)
	var inner := MeshInstance3D.new()
	inner.name = "InnerWing"
	var inner_box := BoxMesh.new()
	inner_box.size = Vector3(1.7, 0.08, 0.3)
	inner.mesh = inner_box
	inner.position.x = 0.15
	aircraft.add_child(inner)
	var kit := Lights.attach(aircraft)
	var tape := kit.get_node_or_null("strip_top_left") as MeshInstance3D
	var points := PackedVector3Array()
	var chosen: MeshInstance3D
	if tape != null:
		points = tape.get_meta("lighting_centerline", PackedVector3Array())
		chosen = aircraft.get_node_or_null(tape.get_meta("lighting_surface_host", NodePath())) as MeshInstance3D
	_check("automatic tape retains its sampled rigid host", chosen == inner and points.size() >= 2)
	var attached := chosen == inner and points.size() >= 2
	tip_part.rotation.z = 0.7
	inner.rotation.z = -0.3
	Lights.update_dynamic(kit, aircraft, 1.0)
	if attached:
		for point: Vector3 in points:
			var local := inner.transform.affine_inverse() * (tape.transform * point)
			attached = attached and absf(local.x) <= 0.8501 and absf(local.y - 0.04015) < 0.00005
	_check("all retained strip stations remain on the longer inboard skin after articulation", attached)
	aircraft.free()


func _test_concave_span_fitting() -> void:
	# The lower skin is 20 mm lower halfway along this span. Linear interpolation
	# between coarse endpoints is inside the actual wing at the midpoint.
	var stations := [-0.01, 0.0, 0.024, 0.026, 0.05, 0.06]
	var heights := [-0.02, -0.02, -0.04, -0.04, -0.02, -0.02]
	var triangles := PackedVector3Array()
	for index in range(stations.size() - 1):
		var a := Vector3(float(stations[index]), float(heights[index]), -0.05)
		var b := Vector3(float(stations[index + 1]), float(heights[index + 1]), -0.05)
		var c := Vector3(float(stations[index + 1]), float(heights[index + 1]), 0.05)
		var d := Vector3(float(stations[index]), float(heights[index]), 0.05)
		triangles.append_array(PackedVector3Array([a, b, c, a, c, d]))
	var ta := Vector3(-0.01, 0.02, -0.05)
	var tb := Vector3(0.06, 0.02, -0.05)
	var tc := Vector3(0.06, 0.02, 0.05)
	var td := Vector3(-0.01, 0.02, 0.05)
	triangles.append_array(PackedVector3Array([ta, tc, tb, ta, td, tc]))
	var slope := 0.02 / 0.024
	var coarse_y := -0.02 - slope * 0.001
	var coarse := PackedVector3Array([Vector3(0.001, coarse_y, 0.008), Vector3(0.049, coarse_y, 0.008)])
	var bvh: TriangleMesh = Lights._surface_bvh(triangles, true)
	var fitted: Dictionary = Lights._fit_surface_line(coarse, bvh, Vector3.DOWN)
	var points: PackedVector3Array = fitted.get("line", PackedVector3Array())
	var lower_contact := points.size() >= 3
	var saw_bottom := false
	for point: Vector3 in points:
		var surface_y := -0.04
		var derivative := 0.0
		if point.x < 0.024:
			surface_y = -0.02 - slope * point.x
			derivative = slope
		elif point.x > 0.026:
			surface_y = -0.04 + slope * (point.x - 0.026)
			derivative = slope
		var outward_gap := (surface_y - point.y) / sqrt(1.0 + derivative * derivative)
		lower_contact = lower_contact and point.is_finite() and absf(outward_gap - 0.00015) <= 0.00005
		if point.x > 0.024 and point.x < 0.026:
			saw_bottom = absf(point.y + 0.04015) <= 0.00005
	_check("spanwise-concave lower strip follows the lower skin across its recessed center", lower_contact and saw_bottom)


func _test_hidden_parent_is_not_a_bulb_host() -> void:
	var aircraft := Node3D.new()
	root.add_child(aircraft)
	var visible_host := MeshInstance3D.new()
	visible_host.name = "VisibleHost"
	var visible_box := BoxMesh.new()
	visible_box.size = Vector3(0.08, 0.04, 0.08)
	visible_host.mesh = visible_box
	aircraft.add_child(visible_host)
	var hidden_parent := Node3D.new()
	hidden_parent.name = "HiddenParent"
	hidden_parent.visible = false
	aircraft.add_child(hidden_parent)
	var decoy := MeshInstance3D.new()
	decoy.name = "CloserDecoy"
	var decoy_box := BoxMesh.new()
	decoy_box.size = Vector3(0.01, 0.01, 0.01)
	decoy.mesh = decoy_box
	decoy.position = Vector3(0.010, 0.034, 0.004)
	hidden_parent.add_child(decoy)
	var kit := Node3D.new()
	var lamp := Lights.bulb("nav_tail", Color.WHITE, Vector3(0.011, 0.03, 0.006), 0.02)
	kit.add_child(lamp)
	Lights._seat_bulbs(aircraft, kit, {})
	_check("a visible mesh inside a hidden parent cannot steal a bulb's mount",
		decoy.visible and not decoy.is_visible_in_tree() and lamp.get_meta("lighting_surface_host", NodePath()) == aircraft.get_path_to(visible_host))
	kit.free()
	aircraft.free()


func _test_automatic_bulb_between_probe_axes() -> void:
	var aircraft := Node3D.new()
	var skin := MeshInstance3D.new()
	var triangles := SurfaceTool.new()
	triangles.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Both triangles miss the axial rays, and the distant triangle pulls the
	# host's bounds center beyond the near triangle's angular footprint.
	for center in [Vector3(0.04, 0.03, 0.02), Vector3(1.0, 0.05, 0.2)]:
		for corner in [Vector3.ZERO, Vector3(0.01, 0, 0), Vector3(0, 0, 0.01)]:
			triangles.add_vertex(center + corner)
	skin.mesh = triangles.commit()
	aircraft.add_child(skin)
	var kit := Node3D.new()
	var bulb := Lights.bulb("strobe_left", Color.WHITE, Vector3.ZERO, 0.02)
	kit.add_child(bulb)
	Lights._seat_bulbs(aircraft, kit, {})
	var contact := bulb.position - bulb.basis.y * 0.0003
	_check("an automatic strobe between axial rays seats on the actual near triangle",
		bulb.get_meta("lighting_surface_host", NodePath()) == aircraft.get_path_to(skin)
		and absf(contact.y - 0.03) < 0.00001 and contact.x >= 0.04 and contact.z >= 0.02
		and contact.x + contact.z <= 0.07001 and bulb.position.length() < Lights.LAMP_SEARCH_M)
	kit.free()
	aircraft.free()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL ", label)
