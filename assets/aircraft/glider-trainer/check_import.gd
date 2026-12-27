extends SceneTree

# Verify the raw Blender source hashes and the actual PackedScene instances used by Home.
const Visual := preload("res://vehicles/glider/glider_visual.gd")
var folder := ProjectSettings.globalize_path("res://").path_join("../assets/aircraft/glider-trainer/")


func _init() -> void:
	quit(0 if _check() else 1)


func _check() -> bool:
	var path := Visual.MODEL_PATH
	var measured: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Visual.GEOMETRY))
	assert(FileAccess.get_sha256(path) == measured.sha256)
	for source: String in measured.source_sha256:
		var text := FileAccess.get_file_as_string(folder + source).replace("\r\n", "\n")
		assert(text.sha256_text() == measured.source_sha256[source], "Stale trainer source: " + source)
	var first: Node3D = Visual.build().root
	var second: Node3D = Visual.build().root
	var passed := _inspect(first, second, measured)
	first.free()
	second.free()
	return passed


func _inspect(first: Node3D, second: Node3D, measured: Dictionary) -> bool:
	var kit := first.get_node("Navigation")
	assert(kit.get_child_count() == 3)
	for lamp: String in ["nav_left", "nav_right", "nav_tail"]:
		var lens := kit.get_node(lamp) as MeshInstance3D
		assert(lens.get_meta("lighting_physical", false))
		assert(lens.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var count := 0
	var indices := 0
	for node: MeshInstance3D in first.find_children("*", "MeshInstance3D", true, false):
		if node.get_parent() == kit:
			continue
		assert(node.get_meta("extras", {}).has("openrc_section"))
		var material := node.mesh.surface_get_material(0) as StandardMaterial3D
		assert(material.vertex_color_use_as_albedo)
		count += node.mesh.get_surface_count()
		indices += node.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()
	assert(count == measured.primitives and indices == measured.triangles * 3)
	for role: String in measured.controls:
		var control: Dictionary = measured.controls[role]
		var hinge := first.find_child(control.node, true, false) as Node3D
		var other := second.find_child(control.node, true, false) as Node3D
		assert(hinge != null and other != null and hinge.get_parent().name == control.parent)
		assert(hinge.get_meta("extras", {}).has("openrc_section"))
		var rest := hinge.basis
		assert(hinge.position.distance_to(_v(control.rest_translation)) < 0.00002)
		assert(rest.x.distance_to(_v(control.rest_basis.x)) < 0.00002)
		assert(rest.y.distance_to(_v(control.rest_basis.y)) < 0.00002)
		assert(rest.z.distance_to(_v(control.rest_basis.z)) < 0.00002)
		var expected := Vector3.RIGHT if role == "rudder" else Vector3.UP
		for angle: float in [control.range_deg[0], control.range_deg[1], 0.0]:
			hinge.basis = rest * Basis(Vector3.RIGHT, deg_to_rad(angle * control.app_sign))
			var aft := hinge.basis * rest.inverse() * Vector3.BACK
			assert(absf(aft.dot(expected) - sin(deg_to_rad(angle))) < 0.002)
			assert(other.basis.is_equal_approx(rest))
		assert(hinge.basis.is_equal_approx(rest))
	print("GLIDER GLB PASS ", count, " surfaces, ", measured.triangles, " triangles")
	return true


func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
