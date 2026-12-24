extends SceneTree
## LGT-17: nothing glows by accident. Night exposure is thousands of times the Day exposure, so every glow must name
## the level it wants on the screen. Reads every shader for light it makes itself, and checks the shared helpers.

const Exposure := preload("res://render/world/exposure.gd")
const AircraftLights := preload("res://render/world/aircraft_lights.gd")

## What a shader reads when its light already refers to the eye or to the light of the scene.
const TERMS := ["steady_glow(", "daylight_lift(", "steady_unshaded(", "glow_gain(", "world_exposure", "exposure_gain", "scene_exposure",
	"exposure_value", "race_exposure_comp", "venue_light(", "haze_fog(", "haze_lin"]
## Shaders without such a term, and why they are right.
const ALLOWED := {
	"a mask or a shadow, no light": ["contact_patch", "field_shadow_receiver", "projected_shadow_mask", "projected_shadow_receiver",
		"shadow_core_depth", "shadow_core_receiver", "shadow_core_wind", "windsock_shadow_mask"],
	"its owner sends light already divided by exposure": ["toy_parachute_pod", "toy_parachute_toy", "toy_parachute_beacon", "rgb_skin", "rgb_strip"],
	"light of the sun, the moon, a star or a fire, in scene units": ["sun_glare", "stars", "mountain_shower",
		"habitat_rain", "habitat_spray", "passes_meteor", "campfire_spill"],
	"shows the scene behind it": ["diamond", "diamond_low"],
}

var _checks := 0
var _failures := 0


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", message)


func _initialize() -> void:
	_test_shaders()
	_test_levels()
	_test_imported_glow()
	print("Steady glow: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _test_shaders() -> void:
	var allowed := {}
	for reason: String in ALLOWED:
		for shader: String in ALLOWED[reason]:
			allowed[shader] = false
	var seen := 0
	for path: String in _shaders("res://"):
		var code := _source(path, {})
		if not code.contains("shader_type spatial"):
			continue
		var mode := code.get_slice("render_mode", 1).get_slice(";", 0) if code.contains("render_mode") else ""
		var lines := _light_lines(code, "ALBEDO" if mode.contains("unshaded") else "EMISSION")
		if lines.is_empty():
			continue
		seen += 1
		var shader := path.get_file().get_basename()
		if allowed.has(shader):
			allowed[shader] = true
			continue
		var named := func(text: String) -> bool: return TERMS.any(func(term: String) -> bool: return text.contains(term))
		_check(named.call(code), "%s makes light without an exposure term: %s" % [path, lines[0].strip_edges()])
		if code.contains("steady_glow.gdshaderinc"):
			for line: String in lines:
				_check(named.call(line) or line.contains("vec3(0.0)"), "%s has a fixed glow: %s" % [path, line.strip_edges()])
	_check(seen > 30, "the scan finds the shaders that make light (%d)" % seen)
	for shader: String in allowed:
		_check(allowed[shader], "the allowed shader %s still exists and makes light" % shader)


## Every statement that writes `output`, up to its semicolon.
static func _light_lines(code: String, output: String) -> Array:
	var expression := RegEx.create_from_string("(?m)^[^/\\n]*\\b%s(?:\\.\\w+)?\\s*[+*]?=([^=][^;]*);" % output)
	return expression.search_all(code).map(func(found: RegExMatch) -> String: return found.get_string())


## A shader with its own includes; the shared engine includes are left out, or every shader would name their terms.
static func _source(path: String, done: Dictionary) -> String:
	if done.has(path) or path.contains("/render/world/"):
		return "" if done.size() > 0 else FileAccess.get_file_as_string(path)
	done[path] = true
	var code := FileAccess.get_file_as_string(path)
	for found: RegExMatch in RegEx.create_from_string("#include \"([^\"]+)\"").search_all(code):
		var target := found.get_string(1)
		code += "\n" + _source(target if target.begins_with("res://") else path.get_base_dir().path_join(target), done)
	return code


static func _shaders(folder: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "gdshader":
			found.append(folder.path_join(file))
	for child: String in DirAccess.get_directories_at(folder):
		if not child.begins_with(".") and child not in ["tests", "addons"]:
			found.append_array(_shaders(folder.path_join(child)))
	return found


## The light the renderer in use makes from an emission energy.
static func _light(energy: float) -> float:
	return Exposure.from_engine(energy) if RenderingServer.get_current_rendering_method() == "gl_compatibility" else energy


func _test_levels() -> void:
	for exposure: float in [0.3, 0.6, 6.0, 6000.0]:
		Exposure.set_value(exposure)
		var day := _light(2.0) * 0.6
		var glow := _light(Exposure.lens_energy(2.0)) * maxf(exposure, 0.6)
		var lift := _light(Exposure.lens_energy(2.0, 2)) * maxf(exposure, 0.6)
		_check(is_equal_approx(glow, day), "a glow keeps its Day level at exposure %.1f (%.4f)" % [exposure, glow])
		_check(is_equal_approx(lift, day * minf(1.0, 0.6 / exposure)), "a lift leaves with the daylight at %.1f" % exposure)
	Exposure.set_value(Exposure.DAY)


func _test_imported_glow() -> void:
	var root := Node3D.new()
	var materials: Array[StandardMaterial3D] = []
	for title: String in ["glowing_livery", "light_red", "lens_driven_elsewhere"]:
		var material := StandardMaterial3D.new()
		material.resource_name = title
		material.emission_enabled = true
		material.emission = Color.WHITE
		material.emission_energy_multiplier = 0.5
		var part := MeshInstance3D.new()
		part.mesh = BoxMesh.new()
		part.set_surface_override_material(0, material)
		root.add_child(part)
		materials.append(material)
	materials[2].set_meta(&"driven_emission", true)
	var bindings := AircraftLights.prepare_emission(root)
	AircraftLights.set_emission_mode(bindings, "all")
	var energy := func(index: int) -> float:
		return (root.get_child(index) as MeshInstance3D).get_active_material(0).emission_energy_multiplier
	_check(is_equal_approx(energy.call(0), 0.5) and is_equal_approx(energy.call(1), 0.5), "Day keeps the authored energies")
	Exposure.set_value(600.0)
	AircraftLights.set_emission_mode(bindings, "all")
	_check(is_equal_approx(_light(energy.call(0)) * 600.0, _light(0.5) * 0.6), "a glowing livery keeps its level at night")
	_check(is_equal_approx(_light(energy.call(1)) * 600.0, _light(0.5) * 0.6), "a navigation lens keeps its level at night")
	_check(is_equal_approx(materials[0].emission_energy_multiplier, 0.5), "the imported material is never changed")
	_check((root.get_child(2) as MeshInstance3D).get_active_material(0) == materials[2], "a lens with its own driver is left alone")
	Exposure.set_value(Exposure.DAY)
	AircraftLights.set_emission_mode(bindings, "all")
	_check(is_equal_approx(energy.call(0), 0.5) and is_equal_approx(energy.call(1), 0.5), "Day returns the authored energies")
	root.free()
