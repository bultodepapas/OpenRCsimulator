# TPD-05. Headless geometry and ownership checks. Pixel appearance needs a rendered run.
extends SceneTree

const Presenter := preload("res://render/toy_parachute_view.gd")
const Art := preload("res://render/toy_parachute_mesh.gd")
var _checks := 0
var _failed := 0


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _shapes(canopy: ArrayMesh, lines: ArrayMesh, diameter: float) -> void:
	var fabric := canopy.surface_get_blend_shape_arrays(0)
	var ropes := lines.surface_get_blend_shape_arrays(0)
	fabric.push_front(canopy.surface_get_arrays(0))
	ropes.push_front(lines.surface_get_arrays(0))
	for pose in fabric.size():
		var points: PackedVector3Array = fabric[pose][Mesh.ARRAY_VERTEX]
		var ends: PackedVector3Array = ropes[pose][Mesh.ARRAY_VERTEX]
		var valid := true
		var radius := 0.0
		for point in points:
			valid = valid and point.is_finite() and canopy.custom_aabb.has_point(point) and point.y >= -0.035
			radius = maxf(radius, Vector2(point.x, point.z).length())
		_check("bounded cloth in pose %d" % pose, valid)
		if pose == Art.Pose.OPEN:
			_check("open diameter", is_equal_approx(2.0 * radius, diameter))
		for panel in Art.PANELS:
			var rim := Art.RINGS * (Art.PANELS * Art.STEPS + 1) + panel * Art.STEPS
			_check("line %d meets skirt in pose %d" % [panel, pose], points[rim].is_equal_approx(ends[panel * 4 + 3]))


# Stock Stik axle height, wheel radius and maximum level gear travel.
# Check the actual transformed leaf corners over the whole stroke.
func _clearance(view: Presenter, frame: Dictionary, pod: Node3D) -> void:
	var compressed_plane := -0.22 - 0.0381 + 0.12
	var clear := true
	var previous := -1.0
	for step in 21:
		frame.door = step / 20.0
		view.present(frame, 0.0, false)
		var gap := 1.0
		for side in ["Left", "Right"]:
			var track := pod.get_node(side) as Node3D
			var last_top := -1.0
			for leaf: MeshInstance3D in track.get_children():
				var box := (track.transform * leaf.transform) * leaf.mesh.get_aabb()
				clear = clear and box.position.y > last_top and box.end.y < -0.0305
				clear = clear and box.position.y + pod.position.y > compressed_plane
				clear = clear and box.position.y >= -0.03501 and box.position.z >= -0.0925 and box.end.z <= 0.0925
				clear = clear and box.position.x >= -0.0495 and box.end.x <= 0.0495
				var edge := box.position.x if side == "Right" else -box.end.x
				gap = minf(gap, 2.0 * edge)
				last_top = box.end.y
		clear = clear and gap > previous
		if step == 0:
			_check("closed center seam", gap >= 0.0 and gap < 0.0002)
		previous = gap
	_check("sliding doors clear gear, rolls, rim and fairings", clear)
	var roll := pod.get_node("Pack0/Roll") as MeshInstance3D
	var width := (roll.transform * roll.mesh.get_aabb()).size.x
	_check("open outlet spans a packed toy", previous >= width + 0.003)


func _run() -> void:
	var carrier := Node3D.new()
	var field := Node3D.new()
	root.add_child(carrier)
	root.add_child(field)
	field.position = Vector3(2, 15, -8)
	field.rotation.x = 1.0
	var view := Presenter.new()
	var specs := []
	var frame := {door = 0.0, tick = 0, slots = []}
	for i in 4:
		specs.append({diameter = [0.55, 0.35, 0.8, 0.55][i],
				primary = Color.CORAL, secondary = Color.IVORY, light = ["lantern", "off", "firefly", "twin"][i]})
		frame.slots.append({phase = "stowed", age = 0.0, fill = 0.0, collapse = 0.0,
				position = Vector3(7, 8, -3), flow = Vector3.ZERO})
	var mount := Vector3(0, -0.087752, 0.226)
	view.setup(carrier, field, mount, specs)
	view.present(frame, 1.0, false)
	var pod := carrier.get_node("ToyPod") as Node3D
	var body := field.get_node("ToyDrops/Toy0") as Node3D
	var canopy := body.get_node("Canopy") as MeshInstance3D
	var lines := body.get_node("Lines") as MeshInstance3D
	var halo := body.get_node("Halo") as MeshInstance3D
	var lamp := body.get_node("Lens").material_override as StandardMaterial3D
	var fabric := canopy.material_override as ShaderMaterial
	_check("fabric shader exposes panel colors and glow", fabric.shader.get_shader_uniform_list().size() == 3)
	_check("packed on carrier", pod.position == mount and pod.get_node("Pack0").visible and not body.visible)
	_check("no off hardware", not field.has_node("ToyDrops/Toy1/Lens"))
	_check("twin has two lenses", field.get_node("ToyDrops/Toy3").get_child_count() == body.get_child_count() + 3)
	_check("no shared light demand", field.find_children("*", "Light3D", true, false).is_empty())
	_check("same-size mesh shared", canopy.mesh == field.get_node("ToyDrops/Toy3/Canopy").mesh)
	for i in 3:
		var toy := field.get_node("ToyDrops/Toy%d" % i)
		_shapes(toy.get_node("Canopy").mesh, toy.get_node("Lines").mesh, specs[i].diameter)

	_clearance(view, frame, pod)
	var first: Dictionary = frame.slots[0]
	frame.door = 1.0
	first.phase = "packed"
	view.present(frame, 1.0, false)
	carrier.position = Vector3.ONE * 10
	_check("single departure", body.visible and not pod.get_node("Pack0").visible and pod.get_node("Pack1").visible)
	_check("detached pose and layer", body.global_position.is_equal_approx(first.position) and canopy.layers == 1)
	_check("zero flow upright", body.global_basis.is_equal_approx(Basis.IDENTITY))
	_check("packed lens only", lamp.emission_enabled and fabric.get_shader_parameter(&"lantern") == 0.0)

	first.age = 0.45
	first.phase = "inflating"
	first.fill = 0.25
	first.flow = Vector3(1, 2, 0)
	view.present(frame, 1.0, false)
	var pose := body.global_transform
	_check("skirt matches area", canopy.get_blend_shape_value(1) == 0.5 and lines.get_blend_shape_value(1) == 0.5)
	_check("leans with flow", pose.basis.y.x > 0.0 and pose.basis.y.y > 0.5)
	_check("partial glow", fabric.get_shader_parameter(&"lantern") == 0.25)
	view.present(frame, 1.0, true, 1)
	_check("low detail locator only", lamp.emission_enabled and not halo.visible and fabric.get_shader_parameter(&"lantern") == 0.0)
	view.present(frame, 1.0, true, 3)
	_check("steady mode", body.global_transform == pose and fabric.get_shader_parameter(&"lantern") == 0.25)
	view.present(frame, 1.0, true, 3, 4.0)
	_check("projected marker exposure", halo.visible and halo.material_override.get_shader_parameter(&"local_exposure") == 4.0)
	_check("fabric exposure cap", fabric.get_shader_parameter(&"lantern") == 0.0625)
	view.present(frame, 0.0, true)
	_check("daylight unpowered", not halo.visible and not lamp.emission_enabled and fabric.get_shader_parameter(&"lantern") == 0.0)

	first.flow = Vector3(0, 1, -2)
	first.phase = "landed"
	first.collapse = 1.0
	view.present(frame, 1.0, false)
	_check("skirt rests downwind", body.global_basis.x.is_equal_approx(Vector3.FORWARD))
	_check("partial landing", canopy.get_blend_shape_value(3) == 0.5 and canopy.get_blend_shape_value(2) == 0.5)
	_check("ground marker only", lamp.emission_enabled and fabric.get_shader_parameter(&"lantern") == 0.0)
	first.phase = "retired"
	view.present(frame, 1.0, false)
	_check("retired", not body.visible and not pod.get_node("Pack0").visible)

	view.setup(carrier, field, mount, [])
	_check("empty kit removes owned nodes", carrier.get_child_count() == 0 and field.get_child_count() == 0)
	view.dispose()
	carrier.free()
	field.free()
	print("Toy parachute view: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)
