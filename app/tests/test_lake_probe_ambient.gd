extends SceneTree
const Probe := preload("res://render/lake/lake_reflection.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_covered_capture()
	_test_mirror()
	print("Lake probe ambient: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _test_covered_capture() -> void:
	var field := Node3D.new()
	field.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(field)
	var lake := Node3D.new()
	field.add_child(lake)
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.layers = 2
	lake.add_child(water)
	var scenery := MeshInstance3D.new()
	field.add_child(scenery)
	var probe := Probe.new()
	lake.add_child(probe)
	probe.position = Vector3(80, 1, -52)
	probe.water_material = ShaderMaterial.new()
	probe.water_material.shader = preload("res://render/lake/water.gdshader")
	var main := Camera3D.new()
	field.add_child(main)
	main.make_current()
	probe.hide()
	check("hidden probes skip preparation", probe.prepare_capture() == null)
	probe.show()
	probe.reflection_mask = 0
	check("disabled reflections skip preparation", probe.prepare_capture() == null)
	probe.reflection_mask = 2
	var capture := probe.prepare_capture()
	check("capture has space for Forward+ mip levels", capture.size == Vector2i(64, 64))
	check("disabled activity prepares its static layers before the first draw",
		scenery.layers & 8 and water.layers == 2 and probe.get_meta("refreshes") == 1)
	check("capture discovers the probe in the same world without replacing the pilot",
		capture.find_world_3d() == field.get_world_3d() and root.get_camera_3d() == main
		and capture.get_camera_3d().global_position == probe.global_position
		and capture.get_camera_3d().cull_mask & probe.layers)
	capture.free()
	probe._process(0.0)
	check("unchanged lighting keeps the prepared cube", probe.get_meta("refreshes") == 1)
	probe.request_refresh()
	probe._process(0.0)
	check("later sky changes still refresh the capture", probe.get_meta("refreshes") == 2)
	field.free()


## Without a usable probe the water mirrors the sky map, or the haze where the world has no sky reflections.
func _test_mirror() -> void:
	check("only High uses the probe", Probe.usable("forward_plus") and not Probe.usable("mobile")
		and not Probe.usable("gl_compatibility"))
	var probe := Probe.new()
	probe.water_material = ShaderMaterial.new()
	probe.water_material.shader = preload("res://render/lake/water.gdshader")
	var environment := Environment.new()
	for row: Array in [[true, Environment.REFLECTION_SOURCE_DISABLED, false], [false, Environment.REFLECTION_SOURCE_DISABLED, true],
			[false, Environment.REFLECTION_SOURCE_SKY, false]]:
		probe.visible = row[0]
		environment.reflected_light_source = row[1]
		probe._sync_mirror(environment)
		check("mirrored haze with probe %s and reflection source %d" % [row[0], row[1]],
			bool(probe.water_material.get_shader_parameter("mirror_haze")) == row[2])
	probe.free()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
