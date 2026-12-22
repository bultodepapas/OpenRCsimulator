extends SceneTree

const Strip := preload("res://render/field_reflection.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Clock := preload("res://render/shader_clock.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var field := Node3D.new()
	field.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(field)
	var ground := MeshInstance3D.new()
	ground.layers |= 1 << 17
	field.add_child(ground)
	var lake := Node3D.new()
	lake.name = "Lake"
	field.add_child(lake)
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.layers = 2
	lake.add_child(water)
	var aircraft := MeshInstance3D.new()
	root.add_child(aircraft)
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://render/ground.gdshader")
	grass.set_shader_parameter("sun_dir", Vector3.UP)
	var strip := {id = "training", center_east = -32.0, center_north = 14.0}
	var data := {id = "default", runway = strip.id, surfaces = [{id = "rough"}, strip]}
	OS.unset_environment(Strip.SWITCH)
	Strip.attach(field, data, grass)
	check("off does no capture work", not field.has_node("StripReflection") and ground.layers & 8 == 0)
	Strip._install(field, data, grass)
	var probe := field.get_node("StripReflection") as Strip
	check("active strip uses east and negative north", absf(probe.position.x + 32.0) < 0.002
		and probe.position.z == -14.0 and probe.position.y > 0.0)
	check("covered load marks static geometry and preserves its receivers",
		ground.layers == (1 | 8 | (1 << 17)) and water.layers == 2 and aircraft.layers == 1)
	check("no self reflection, lake contribution or ambient override",
		probe.cull_mask == 8 and probe.reflection_mask == 1
		and probe.ambient_mode == ReflectionProbe.AMBIENT_DISABLED
		and probe.update_mode == ReflectionProbe.UPDATE_ONCE)
	var first := probe.position
	probe._process(100.0)
	check("wall time never drives the cube", first == probe.position)
	Atmosphere.cloud_phase = Vector3(0.25, 0, 0)
	Clock.last_clock = 3.0
	probe._process(0.0)
	check("drift respects the minimum interval", first == probe.position)
	Clock.last_clock = 4.0
	probe._process(0.0)
	check("accepted cloud movement refreshes", first != probe.position)
	probe.request_refresh()
	check("explicit sky edits refresh while paused without accumulating drift", first == probe.position)
	grass.set_shader_parameter("sun_dir", Vector3(0, 1, 1).normalized())
	probe._process(0.0)
	check("new sunlight invalidates a static capture", first != probe.position)
	Atmosphere.state = {light_source = "moon"}
	probe._process(0.0)
	check("a high moon cannot keep the day cube", not probe.visible)
	Atmosphere.state = {}
	grass.set_shader_parameter("sun_dir", Vector3.DOWN)
	probe._process(0.0)
	check("fixed sunset also returns to the sky", not probe.visible)
	grass.set_shader_parameter("sun_dir", Vector3.UP)
	probe._process(0.0)
	check("sunrise restores the local capture", probe.visible and first == probe.position)
	field.free()
	aircraft.free()
	print("Field reflection: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)
