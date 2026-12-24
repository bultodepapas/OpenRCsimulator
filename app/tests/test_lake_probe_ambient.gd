extends SceneTree
const Probe := preload("res://render/lake/lake_reflection.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var probe := Probe.new()
	probe.reflection_mask = 2
	probe.cull_mask = 8
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.001, 0.002, 0.004)
	environment.ambient_light_energy = 0.7
	environment.tonemap_exposure = 12596.5
	probe._sync_color_ambient(environment, true)
	check("color-only world ambient reaches the Compatibility probe without exposure multiplication",
		probe.ambient_mode == ReflectionProbe.AMBIENT_COLOR
		and probe.ambient_color == environment.ambient_light_color
		and is_equal_approx(probe.ambient_color_energy, 0.7))
	check("ambient correction retains reflection strength, masks and update cadence",
		probe.intensity == 1.0 and probe.visible and probe.reflection_mask == 2
		and probe.cull_mask == 8 and probe.update_mode == ReflectionProbe.UPDATE_ONCE
		and probe.get_meta("refreshes", 0) == 0)
	var color_before := probe.ambient_color
	environment.tonemap_exposure = 150000.0
	probe._sync_color_ambient(environment, true)
	check("adaptation gain alone never changes unexposed ambient", probe.ambient_color == color_before
		and is_equal_approx(probe.ambient_color_energy, 0.7))
	environment.ambient_light_color = Color(0.12, 0.2, 0.3)
	environment.ambient_light_energy = 1.2
	probe._sync_color_ambient(environment, true)
	check("a paused world color/energy edit propagates without a cube refresh",
		probe.ambient_color == environment.ambient_light_color
		and is_equal_approx(probe.ambient_color_energy, 1.2) and probe.get_meta("refreshes", 0) == 0)
	probe._sync_color_ambient(environment, false)
	check("other renderers retain environment-sourced probe ambient", probe.ambient_mode == ReflectionProbe.AMBIENT_ENVIRONMENT)
	probe._sync_color_ambient(environment, true)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	probe._sync_color_ambient(environment, true)
	check("a sky-ambient world restores the existing probe mode", probe.ambient_mode == ReflectionProbe.AMBIENT_ENVIRONMENT)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	probe._sync_color_ambient(environment, true)
	probe._sync_color_ambient(null, true)
	check("removing the world environment cannot leave a stale color override", probe.ambient_mode == ReflectionProbe.AMBIENT_ENVIRONMENT)
	check("the probe never rewrites the world environment", environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR
		and environment.ambient_light_color == Color(0.12, 0.2, 0.3)
		and is_equal_approx(environment.ambient_light_energy, 1.2) and environment.tonemap_exposure == 150000.0)
	probe.free()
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
	var capture := probe.prepare_capture()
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


## Mobile has no usable probe: the water mirrors the sky map, or the haze where the world has no sky reflections.
func _test_mirror() -> void:
	check("only Mobile goes without the probe", not Probe.usable("mobile") and Probe.usable("forward_plus")
		and Probe.usable("gl_compatibility"))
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
