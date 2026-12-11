## SUN-09 / DR. Count transitions through real camera and glare code, without timing the renderer.
extends SceneTree

const Rig := preload("res://vehicles/multirotor/multirotor_camera.gd")
const Glare := preload("res://render/landscape_upgrade/sun_glare.gd")
const Skyline := preload("res://render/sun/skyline.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var results := []
	for test: Array in [[0.5, false, true], [0.5, true, true], [0.0, false, true], [0.5, false, false]]:
		results.append(_case(test[0], test[1], test[2]))
	print("SKYLINE_RESULT ", JSON.stringify(results))
	quit(0 if results == [12, 0, 1, 0] and _low_camera() else 1)


func _case(advance: float, lens: bool, has_field: bool) -> int:
	var scene := Node3D.new()
	root.add_child(scene)
	if has_field:
		var field := Node3D.new()
		field.name = "Field"
		scene.add_child(field)
	var rig := Rig.new()
	var camera := rig.build(scene, 5000.0)
	if lens:
		camera.set_meta(Glare.OPTICS_META, "lens")
	var glare := Glare.new()
	glare.intensity = 0.0
	scene.add_child(glare)
	glare.set_process(false)
	var env := Environment.new()
	env.sky = Sky.new()
	var material := ShaderMaterial.new()
	material.shader = load("res://render/sky.gdshader")
	env.sky.sky_material = material
	glare.environment = env
	var previous := 0
	var starts := 0
	var pose := PackedFloat64Array([0, 0, -10, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	for frame in 60:
		pose[0] = frame * advance
		rig.update(pose, PackedFloat64Array([0, 0, 0]), 1.0 / 60.0, Callable())
		glare._process(1.0 / 60.0)
		if rig.view_name() != "fpv" or root.get_camera_3d() != camera or glare.get_meta("optics", "") != ("lens" if lens else "eye"):
			scene.free()
			return -1
		if glare.skyline() != null:
			var current := glare.skyline().get_instance_id()
			if current != previous:
				starts += 1
			previous = current
	scene.free()
	return starts


func _low_camera() -> bool:
	var field := Node3D.new()
	root.add_child(field)
	var obstacle := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.25, 1.0)
	obstacle.mesh = box
	obstacle.position = Vector3(0, 0.125, -6)
	field.add_child(obstacle)
	var captured := Skyline.capture_source(obstacle, obstacle.global_transform)
	var stock: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/multirotors/openrc-fpv5-x1.json"))
	var eye_m := float(stock.start.rest_height.value) - float(stock.camera.mount.value[2])
	var low := Skyline.new(field, Vector3.UP * eye_m)
	low.finish()
	var pilot := Skyline.new(field, Vector3.UP * 1.6)
	pilot.finish()
	var el := low.elevation(Vector3.FORWARD)
	var clear := Skyline.is_empty_elevation(pilot.elevation(Vector3.FORWARD))
	field.free()
	print("LOW_CAMERA ", JSON.stringify([eye_m, captured, el, clear]))
	return is_equal_approx(eye_m, 0.033) and not captured and el > 0 and clear
