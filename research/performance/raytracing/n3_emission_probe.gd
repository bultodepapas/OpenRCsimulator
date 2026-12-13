## VQ-RT-N2 engine probe: sixteen traced lights and emissive casters in reflections (lane patch 0016), in the engine-owned
## caster scene. Run with the application as project on a lane engine built through patch 0016 and started with
## rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir>
## Two areas of one night scene (dark background, weak ambient colour), every caster marked for the engine scene with its
## own shadow casting off, and one constant frame index, so every traced term repeats exactly between captures.
## - Lights (x near -14, seen from straight above): a 4 x 4 grid of cells 4 m apart, each a coloured lamp 1.6 m over the
##   floor (omni and spot alternately, no shadow maps) with a 0.3 m cube occluder at 0.8 m between lamp and floor. The
##   cubes and two 1.6 m slabs (N ordinary, O later emission-only) are on render layer 2, which the camera does not draw.
## - Reflections (x near 14, seen at an angle): a glossy metal floor and a glossy metal ball reflect a blue and a red
##   emissive box and a green emissive MultiMesh (two boxes); the emitters' materials emit the same colour and energy.
## Phases, each captured after the scene settles:
## - e_unmarked: no caster emission; the reflections of the emitters are dark, as before the patch;
## - e_marked: instance_set_openrc_rt_caster_emission() with the materials' emission: the reflections show their colour;
## - e_cleared: energy 0 for all: the whole capture is bit-identical to e_unmarked;
## - e_only: the emissions again, the red box emission-only: its reflection is still red;
## - l_plain, l_list8, l_list12, l_list16: no lamp listed, the first 8, the first 12, all 16 (reversed order, entries
##   1 cm off): a listed lamp's cell is in its cube's shadow, an unlisted one is lit under the cube;
## - l_terms: all 16 lamps, the sun and ray-traced ambient light; l_terms_emissive: cubes 1 and 5 also emissive: the whole
##   capture is bit-identical (emission never reaches sun, lamp or ambient rays);
## - l_only_lamp: lamps only, cube 2 and slab O emission-only: cell 2 is lit under its cube, every other cell is
##   bit-identical to l_list16;
## - l_only_ambient: sun and ambient only: slab N darkens the floor under it, slab O does not.
## - f_discard (x near 0, z near 20, seen from above, under the sun alone): one mesh with an opaque "trunk" quad surface
##   and a "card" quad surface whose shader uses discard, marked with coverage 0.5 (8 cells), beside an opaque reference
##   quad: the trunk's shadow is as dark as the reference's (ratio 1), the card's about half (the discard surface takes
##   the coverage, the solid one stays opaque); discard_traced_coverage counts the card.
## probe.json holds statuses, regions, per-check verdicts with their numbers and `ok`; the last line is
## `N3-RESULT ok|CHECKS FAILED|FAILED ...`.
extends SceneTree

const SETTLE := 12
const FRAME_INDEX := 7 # Constant: every per-pixel rotation repeats, so captures can be compared byte for byte.
const LIGHT_COUNT := 16
const CELL_SPACING := 4.0
const GRID_CENTRE := Vector3(-14.0, 0.0, 0.0)
const LAMP_HEIGHT := 1.6
const CUBE_SIZE := 0.3
const CUBE_HEIGHT := 0.8
const CENTRE_HALF_M := 0.12 # Floor square under a cube, inside its lamp shadow (about 0.37 m wide).
const RING_OFFSET_M := 0.9 # Lit floor beside a cube, outside its shadow.
const SLAB_HEIGHT := 0.6
const SLAB_SIZE := 1.6
const SLAB_N := Vector3(-18.0, SLAB_HEIGHT, 11.0)
const SLAB_O := Vector3(-10.0, SLAB_HEIGHT, 11.0)
const OPEN_FLOOR := Vector3(-14.0, 0.0, 11.0)
const HIDDEN_LAYER := 2
const E_CENTRE := Vector3(14.0, 0.0, 0.0)
const EMITTER_SIZE := 0.4
const EMITTER_HEIGHT := 0.5 # Box centres; they hover, so their mirror images are unambiguous.
const BLUE_CENTRE := Vector3(13.0, EMITTER_HEIGHT, -1.0)
const RED_CENTRE := Vector3(15.0, EMITTER_HEIGHT, -1.0)
const GREEN_CENTRES: Array[Vector3] = [Vector3(11.5, EMITTER_HEIGHT, -1.0), Vector3(16.5, EMITTER_HEIGHT, -1.0)]
const BALL_CENTRE := Vector3(14.0, 0.9, -3.0)
const BALL_RADIUS := 0.5
const BLUE := Color(0.15, 0.3, 1.0)
const RED := Color(1.0, 0.12, 0.1)
const GREEN := Color(0.12, 1.0, 0.2)
const EMISSION_ENERGY := 0.7
const EMITTER_ALBEDO := Color(0.05, 0.05, 0.05)
const E_EYE := Vector3(14.0, 1.6, 4.5)
const E_TARGET := Vector3(14.0, 0.3, -0.8)
const L_EYE := Vector3(-14.0, 17.0, 2.5)
const F_CENTRE := Vector3(0.0, 0.0, 20.0)
const F_HEIGHT := 1.0
const F_QUAD := 1.5
const F_OFFSETS := {"reference": Vector3(-2.5, 0.0, 0.0), "trunk": Vector3(0.0, 0.0, 0.0), "card": Vector3(2.5, 0.0, 0.0)}
const F_LIT := Vector3(0.0, 0.0, 22.5) # Open floor, outside every shadow.
const PHASES: Array[String] = ["e_unmarked", "e_marked", "e_cleared", "e_only", "l_plain", "l_list8", "l_list12", "l_list16",
		"l_terms", "l_terms_emissive", "l_only_lamp", "l_only_ambient", "f_discard"]

var _out := ""
var _frame := 0
var _phase := 0
var _wait := 0
var _camera: Camera3D
var _sun: DirectionalLight3D
var _lamps: Array[Light3D] = []
var _cubes: Array[MeshInstance3D] = []
var _slab_n: MeshInstance3D
var _slab_o: MeshInstance3D
var _blue: MeshInstance3D
var _red: MeshInstance3D
var _green: MultiMeshInstance3D
var _foliage: MeshInstance3D
var _listed := 0
var _list_reversed := false
var _images := {}
var _ball_points := {}
var _cell_rects := {} # Cell index -> floor rectangle of the lights view, kept from its captures.
var _checks := {}
var _failed := ""
var _report := {"step": "VQ-RT-N2 sixteen lights and emissive casters probe (patch 0016)", "format": 1, "captures": {}}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()


func _process(_delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame < 3:
		return false
	if _frame == 3:
		for method: StringName in [&"openrc_rt_set_engine_scene", &"instance_set_openrc_rt_caster", &"instance_set_openrc_rt_caster_color", &"instance_set_openrc_rt_caster_emission", &"openrc_rt_set_lights", &"openrc_rt_set_ambient", &"openrc_rt_set_specular"]:
			if not RenderingServer.has_method(method):
				_failed = "this engine has no RenderingServer.%s: the probe needs the ray-tracing lane through patch 0016" % method
				return _finish()
		if not bool(RenderingServer.call(&"openrc_rt_is_available")):
			_failed = "the engine's scene queries are not available: start with rendering/openrc/ray_tracing/scene_queries=true on a Vulkan device with ray queries"
			return _finish()
		_build_scene()
		_prepare(PHASES[0])
		_wait = SETTLE
		return false
	_send_frame()
	if _wait > 0:
		_wait -= 1
		return false
	if _phase >= PHASES.size():
		return _finish()
	_capture(PHASES[_phase])
	if _failed != "":
		return _finish()
	_phase += 1
	if _phase < PHASES.size():
		_prepare(PHASES[_phase])
	_wait = SETTLE
	return false


## Every frame, as the application's controller does: the sun, the listed lamps (their drawn positions) and the terms.
func _send_frame() -> void:
	RenderingServer.call(&"openrc_rt_set_scene", RID(), _sun.global_transform.basis.z, 0.004625, 4, PackedVector4Array(), FRAME_INDEX)
	var lights := PackedVector4Array()
	for k: int in _listed:
		var index := LIGHT_COUNT - 1 - k if _list_reversed else k
		var position := _lamps[index].global_position
		if _list_reversed:
			position += Vector3(0.006, 0.0, -0.008) # 1 cm off, inside the 2 cm match.
		lights.append(Vector4(position.x, position.y, position.z, 0.05))
	RenderingServer.call(&"openrc_rt_set_lights", lights, 1)


## The scene state of `phase`, set before it settles.
func _prepare(phase: String) -> void:
	var reflections := phase.begins_with("e_")
	if reflections:
		_camera.fov = 40.0
		_camera.look_at_from_position(E_EYE, E_TARGET, Vector3.UP)
	elif phase.begins_with("f_"):
		_camera.fov = 70.0
		_camera.look_at_from_position(F_CENTRE + Vector3(0.0, 9.0, 0.0), F_CENTRE, Vector3(0.0, 0.0, -1.0))
	else:
		_camera.fov = 70.0
		_camera.look_at_from_position(L_EYE, Vector3(L_EYE.x, 0.0, L_EYE.z), Vector3(0.0, 0.0, -1.0))
	match phase:
		"e_unmarked":
			_listed = 0
		"e_marked":
			_emit(_blue, BLUE, EMISSION_ENERGY, false)
			_emit(_red, RED, EMISSION_ENERGY, false)
			_emit(_green, GREEN, EMISSION_ENERGY, false)
		"e_cleared":
			_emit(_blue, BLUE, 0.0, false)
			_emit(_red, RED, 0.0, false)
			_emit(_green, GREEN, 0.0, false)
		"e_only":
			_emit(_blue, BLUE, EMISSION_ENERGY, false)
			_emit(_red, RED, EMISSION_ENERGY, true)
			_emit(_green, GREEN, EMISSION_ENERGY, false)
		"l_plain":
			_listed = 0
		"l_list8":
			_listed = 8
		"l_list12":
			_listed = 12
		"l_list16":
			_listed = 16
			_list_reversed = true
		"l_terms":
			_sun.visible = true
			RenderingServer.call(&"openrc_rt_set_ambient", 16, 2.0, 1.0)
		"l_terms_emissive":
			_emit(_cubes[1], Color(1.0, 1.0, 1.0), 8.0, false)
			_emit(_cubes[5], BLUE, 8.0, false)
		"l_only_lamp":
			_sun.visible = false
			RenderingServer.call(&"openrc_rt_set_ambient", 0, 2.0, 0.0)
			_emit(_cubes[2], Color(1.0, 0.5, 0.0), 4.0, true)
			_emit(_slab_o, Color(1.0, 0.5, 0.0), 4.0, true)
		"l_only_ambient":
			_listed = 0
			for lamp: Light3D in _lamps:
				lamp.visible = false
			_sun.visible = true
			RenderingServer.call(&"openrc_rt_set_ambient", 16, 2.0, 1.0)
		"f_discard":
			RenderingServer.call(&"openrc_rt_set_ambient", 0, 2.0, 0.0)
			RenderingServer.call(&"instance_set_openrc_rt_caster_coverage", _foliage.get_instance(), 0.5, 8)


func _emit(node: GeometryInstance3D, color: Color, energy: float, emission_only: bool) -> void:
	RenderingServer.call(&"instance_set_openrc_rt_caster_emission", node.get_instance(), color, energy, emission_only)


func _build_scene() -> void:
	var world := Node3D.new()
	root.add_child(world)

	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0.002, 0.002, 0.004)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.5, 0.55, 0.65)
	settings.ambient_light_energy = 0.15
	settings.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	settings.ssao_enabled = false
	settings.ssr_enabled = false
	var environment := WorldEnvironment.new()
	environment.environment = settings
	world.add_child(environment)

	# Hidden except in the sun phases; it always gives the traced sun its direction.
	_sun = DirectionalLight3D.new()
	_sun.light_energy = 1.0
	_sun.shadow_enabled = true
	_sun.visible = false
	world.add_child(_sun)
	_sun.rotation_degrees = Vector3(-60.0, 30.0, 0.0)

	# Lights area: a matte floor, lamps and their cubes.
	var matte := StandardMaterial3D.new()
	matte.albedo_color = Color(0.5, 0.5, 0.5)
	matte.roughness = 1.0
	matte.metallic_specular = 0.0
	_plane(world, GRID_CENTRE + Vector3(0.0, 0.0, 2.5), Vector2(24.0, 26.0), matte)
	var cube_mesh := BoxMesh.new()
	cube_mesh.size = Vector3(CUBE_SIZE, CUBE_SIZE, CUBE_SIZE)
	var cube_material := StandardMaterial3D.new()
	cube_material.albedo_color = Color(0.4, 0.4, 0.4)
	cube_material.roughness = 1.0
	for k: int in LIGHT_COUNT:
		var centre := _cell_centre(k)
		var lamp: Light3D
		if k % 2 == 0:
			var omni := OmniLight3D.new()
			omni.omni_range = 2.4
			lamp = omni
		else:
			var spot := SpotLight3D.new()
			spot.spot_range = 2.4
			spot.spot_angle = 55.0
			lamp = spot
		lamp.light_color = Color.from_hsv(float(k) / float(LIGHT_COUNT), 0.6, 1.0)
		lamp.light_energy = 3.0
		lamp.shadow_enabled = false
		world.add_child(lamp)
		lamp.position = centre + Vector3(0.0, LAMP_HEIGHT, 0.0)
		lamp.rotation_degrees = Vector3(-90.0, 0.0, 0.0) # Spots aim straight down.
		_lamps.append(lamp)
		var cube := MeshInstance3D.new()
		cube.mesh = cube_mesh
		cube.material_override = cube_material
		_add_caster(world, cube, centre + Vector3(0.0, CUBE_HEIGHT, 0.0), HIDDEN_LAYER)
		_cubes.append(cube)
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(SLAB_SIZE, 0.1, SLAB_SIZE)
	for centre: Vector3 in [SLAB_N, SLAB_O]:
		var slab := MeshInstance3D.new()
		slab.mesh = slab_mesh
		slab.material_override = cube_material
		_add_caster(world, slab, centre, HIDDEN_LAYER)
		if centre == SLAB_N:
			_slab_n = slab
		else:
			_slab_o = slab

	# Discard area: a reference quad and one two-surface mesh (opaque trunk quad, discard-shader card quad), all on layer 2.
	_plane(world, F_CENTRE, Vector2(8.0, 8.0), matte)
	var quad := PlaneMesh.new()
	quad.size = Vector2(F_QUAD, F_QUAD)
	quad.subdivide_width = 15
	quad.subdivide_depth = 15
	var reference := MeshInstance3D.new()
	reference.mesh = quad
	reference.material_override = cube_material
	_add_caster(world, reference, F_CENTRE + F_OFFSETS["reference"] + Vector3(0.0, F_HEIGHT, 0.0), HIDDEN_LAYER)
	var cut := Shader.new()
	cut.code = "shader_type spatial;\nvoid fragment() {\n\tALBEDO = vec3(0.3, 0.5, 0.25);\n\tif (UV.x > 2.0) {\n\t\tdiscard;\n\t}\n}\n"
	var card_material := ShaderMaterial.new()
	card_material.shader = cut
	var two := ArrayMesh.new()
	for name: String in ["trunk", "card"]:
		var arrays := quad.get_mesh_arrays()
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i: int in vertices.size():
			vertices[i] += F_OFFSETS[name]
		arrays[Mesh.ARRAY_VERTEX] = vertices
		two.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		two.surface_set_material(two.get_surface_count() - 1, cube_material if name == "trunk" else card_material)
	_foliage = MeshInstance3D.new()
	_foliage.mesh = two
	_add_caster(world, _foliage, F_CENTRE + Vector3(0.0, F_HEIGHT, 0.0), HIDDEN_LAYER)

	# Reflections area: a glossy metal floor and ball, two emissive boxes and an emissive MultiMesh.
	var polished := StandardMaterial3D.new()
	polished.albedo_color = Color(0.9, 0.9, 0.9)
	polished.metallic = 1.0
	polished.roughness = 0.05
	_plane(world, E_CENTRE, Vector2(12.0, 12.0), polished)
	var ball := MeshInstance3D.new()
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = BALL_RADIUS
	ball_mesh.height = BALL_RADIUS * 2.0
	ball_mesh.radial_segments = 128
	ball_mesh.rings = 64
	ball.mesh = ball_mesh
	ball.material_override = polished
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.position = BALL_CENTRE
	world.add_child(ball)
	var emitter_mesh := BoxMesh.new()
	emitter_mesh.size = Vector3(EMITTER_SIZE, EMITTER_SIZE, EMITTER_SIZE)
	_blue = MeshInstance3D.new()
	_blue.mesh = emitter_mesh
	_blue.material_override = _emissive_material(BLUE)
	_add_caster(world, _blue, BLUE_CENTRE, 1)
	_red = MeshInstance3D.new()
	_red.mesh = emitter_mesh
	_red.material_override = _emissive_material(RED)
	_add_caster(world, _red, RED_CENTRE, 1)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = emitter_mesh
	multimesh.instance_count = GREEN_CENTRES.size()
	for index: int in GREEN_CENTRES.size():
		multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, GREEN_CENTRES[index]))
	_green = MultiMeshInstance3D.new()
	_green.multimesh = multimesh
	_green.material_override = _emissive_material(GREEN)
	_add_caster(world, _green, Vector3.ZERO, 1)
	for node: GeometryInstance3D in [_blue, _red, _green]:
		# The application's rule: the caster colour is the material's albedo.
		RenderingServer.call(&"instance_set_openrc_rt_caster_color", node.get_instance(), EMITTER_ALBEDO)

	_camera = Camera3D.new()
	_camera.cull_mask = 1 # Cubes and slabs are on layer 2.
	world.add_child(_camera)
	_camera.current = true

	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	RenderingServer.call(&"openrc_rt_set_specular", 1, 3.0, 0.4, 1.0, true)
	_report["scene"] = {"frame_index": FRAME_INDEX, "lights": LIGHT_COUNT, "cell_spacing_m": CELL_SPACING, "lamp_height_m": LAMP_HEIGHT,
			"cube_m": CUBE_SIZE, "cube_height_m": CUBE_HEIGHT, "emission_energy": EMISSION_ENERGY,
			"emitters": {"blue": BLUE.to_html(false), "red": RED.to_html(false), "green": GREEN.to_html(false)},
			"specular": {"samples": 1, "range_m": 3.0, "max_roughness": 0.4, "strength": 1.0, "hit_color": true}}


func _plane(world: Node3D, centre: Vector3, size: Vector2, material: Material) -> void:
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = size
	plane.mesh = mesh
	plane.material_override = material
	plane.position = centre
	world.add_child(plane)


func _emissive_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = EMITTER_ALBEDO
	material.roughness = 0.9
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = EMISSION_ENERGY
	return material


## A caster marked for the engine scene on render `layer`, its own shadow casting off.
func _add_caster(world: Node3D, node: GeometryInstance3D, position: Vector3, layer: int) -> void:
	node.layers = 1 << (layer - 1)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = position
	world.add_child(node)
	RenderingServer.call(&"instance_set_openrc_rt_caster", node.get_instance(), true)


func _cell_centre(k: int) -> Vector3:
	return GRID_CENTRE + Vector3((float(k % 4) - 1.5) * CELL_SPACING, 0.0, (float(k / 4) - 1.5) * CELL_SPACING)


func _pixel(image: Image, point: Vector3) -> Vector2i:
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var pixel := _camera.unproject_position(point) * scale
	return Vector2i(int(round(pixel.x)), int(round(pixel.y)))


## Pixel rectangle of the floor square of half-size `half` around `centre` (top-down views).
func _floor_rect(image: Image, centre: Vector3, half: float) -> Rect2i:
	var a := _pixel(image, centre + Vector3(-half, 0.0, -half))
	var b := _pixel(image, centre + Vector3(half, 0.0, half))
	var rect := Rect2i(Vector2i(mini(a.x, b.x), mini(a.y, b.y)), Vector2i(absi(a.x - b.x), absi(a.y - b.y)))
	return rect.intersection(Rect2i(Vector2i.ZERO, image.get_size()))


func _window(image: Image, point: Vector3, half: int) -> Rect2i:
	var pixel := _pixel(image, point)
	return Rect2i(pixel - Vector2i(half, half), Vector2i(2 * half + 1, 2 * half + 1)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))


## Mean linear RGB of `rect` (the capture is sRGB-encoded after a linear tonemapper).
func _mean_rgb(image: Image, rect: Rect2i) -> Vector3:
	var sum := Vector3.ZERO
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var lin := image.get_pixel(x, y).srgb_to_linear()
			sum += Vector3(lin.r, lin.g, lin.b)
	return sum / float(maxi(rect.get_area(), 1))


func _luminance(rgb: Vector3) -> float:
	return 0.2126 * rgb.x + 0.7152 * rgb.y + 0.0722 * rgb.z


## Floor point (the plane y = 0) where a camera at `eye` sees the mirror image of `target`.
func _mirror_point(eye: Vector3, target: Vector3) -> Vector3:
	var image := Vector3(target.x, -target.y, target.z)
	return eye.lerp(image, eye.y / (eye.y - image.y))


## Point of the ball, visible from the eye, whose mirror reflection passes closest to `target`; searched once.
func _ball_point(eye: Vector3, target: Vector3) -> Vector3:
	if _ball_points.has(target):
		return _ball_points[target]
	var best := BALL_CENTRE
	var best_distance := INF
	for i: int in 180:
		for j: int in 360:
			var theta := PI * (float(i) + 0.5) / 180.0
			var phi := TAU * float(j) / 360.0
			var normal := Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi))
			var point := BALL_CENTRE + normal * BALL_RADIUS
			var view := (point - eye).normalized()
			if view.dot(normal) >= -0.05:
				continue # Not facing the eye.
			var reflected := view - 2.0 * view.dot(normal) * normal
			var to_target := target - point
			var along := to_target.dot(reflected)
			if along <= 0.0:
				continue
			var distance := (to_target - reflected * along).length()
			if distance < best_distance:
				best_distance = distance
				best = point
	_ball_points[target] = best
	return best


func _capture(phase: String) -> void:
	var image := root.get_texture().get_image()
	if image == null:
		_failed = "no image"
		return
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		image.save_png(_out.path_join(phase + ".png"))
	var entry := {"frame": _frame, "status": RenderingServer.call(&"openrc_rt_get_status")}
	var regions := {}
	if phase.begins_with("e_"):
		var points := {
			"blue_floor": _mirror_point(E_EYE, BLUE_CENTRE),
			"red_floor": _mirror_point(E_EYE, RED_CENTRE),
			"green_floor": _mirror_point(E_EYE, GREEN_CENTRES[1]),
			"blue_ball": _ball_point(E_EYE, BLUE_CENTRE),
			"red_ball": _ball_point(E_EYE, RED_CENTRE),
			"blue_face": BLUE_CENTRE + Vector3(0.0, 0.0, EMITTER_SIZE * 0.5),
			"red_face": RED_CENTRE + Vector3(0.0, 0.0, EMITTER_SIZE * 0.5),
			"green_face": GREEN_CENTRES[1] + Vector3(0.0, 0.0, EMITTER_SIZE * 0.5),
			"floor_aside": Vector3(18.0, 0.0, 2.5), # Reflects the empty night away from every emitter.
		}
		for name: String in points:
			var half := 1 if name.ends_with("_ball") else 5
			var rect := _window(image, points[name], half)
			regions[name] = {"pixel": [rect.position.x + half, rect.position.y + half], "linear_rgb": _array(_mean_rgb(image, rect))}
	elif phase.begins_with("f_"):
		var toward_sun := _sun.global_transform.basis.z
		for name: String in F_OFFSETS:
			var centre: Vector3 = F_CENTRE + F_OFFSETS[name] + Vector3(0.0, F_HEIGHT, 0.0)
			var shadow := centre - toward_sun * (F_HEIGHT / maxf(toward_sun.y, 0.05))
			regions[name] = snappedf(_luminance(_mean_rgb(image, _floor_rect(image, Vector3(shadow.x, 0.0, shadow.z), 0.35))), 0.00001)
		regions["lit"] = snappedf(_luminance(_mean_rgb(image, _floor_rect(image, F_LIT, 0.35))), 0.00001)
	else:
		for k: int in LIGHT_COUNT:
			var centre := _cell_centre(k)
			_cell_rects[k] = _floor_rect(image, centre, RING_OFFSET_M + 0.1)
			var under := _luminance(_mean_rgb(image, _floor_rect(image, centre, CENTRE_HALF_M)))
			var ring := 0.0
			for offset: Vector3 in [Vector3(RING_OFFSET_M, 0, 0), Vector3(-RING_OFFSET_M, 0, 0), Vector3(0, 0, RING_OFFSET_M), Vector3(0, 0, -RING_OFFSET_M)]:
				ring += 0.25 * _luminance(_mean_rgb(image, _floor_rect(image, centre + offset, 0.1)))
			regions["cell%d" % k] = {"under": snappedf(under, 0.00001), "ring": snappedf(ring, 0.00001), "ratio": snappedf(under / ring if ring > 0.0 else -1.0, 0.0001)}
		for name: String in ["slab_n", "slab_o", "open"]:
			var point: Vector3 = {"slab_n": SLAB_N, "slab_o": SLAB_O, "open": OPEN_FLOOR}[name]
			regions[name] = snappedf(_luminance(_mean_rgb(image, _floor_rect(image, Vector3(point.x, 0.0, point.z), 0.4))), 0.00001)
	entry["regions"] = regions
	_images[phase] = image
	_report["captures"][phase] = entry


func _array(value: Vector3) -> Array:
	return [snappedf(value.x, 0.00001), snappedf(value.y, 0.00001), snappedf(value.z, 0.00001)]


func _rgb(phase: String, name: String) -> Vector3:
	var entry: Dictionary = _report["captures"].get(phase, {}).get("regions", {}).get(name, {})
	var rgb: Array = entry.get("linear_rgb", [-1.0, -1.0, -1.0])
	return Vector3(rgb[0], rgb[1], rgb[2])


func _cell(phase: String, k: int) -> float:
	return float(_report["captures"].get(phase, {}).get("regions", {}).get("cell%d" % k, {}).get("ratio", -1.0))


func _value(phase: String, name: String) -> float:
	return float(_report["captures"].get(phase, {}).get("regions", {}).get(name, -1.0))


func _status(phase: String, key: String) -> Variant:
	return _report["captures"].get(phase, {}).get("status", {}).get(key, null)


func _check(name: String, ok: bool, values: Dictionary) -> void:
	values["ok"] = ok
	_checks[name] = values


## Byte comparison of two captures, whole or within the floor squares of the cells except `skip`.
func _identical(a: String, b: String, cells_only: bool, skip: int) -> Dictionary:
	var first: Image = _images.get(a)
	var second: Image = _images.get(b)
	if first == null or second == null:
		return {"ok": false, "error": "missing capture"}
	if not cells_only:
		var same := first.get_data() == second.get_data()
		return {"ok": same, "bytes": first.get_data().size()}
	var compared := 0
	for k: int in LIGHT_COUNT:
		if k == skip:
			continue
		var rect: Rect2i = _cell_rects.get(k, Rect2i())
		if rect.get_area() == 0:
			return {"ok": false, "error": "cell %d has no rectangle" % k}
		if first.get_region(rect).get_data() != second.get_region(rect).get_data():
			return {"ok": false, "first_difference_cell": k}
		compared += rect.get_area()
	return {"ok": compared > 0, "pixels": compared}


func _evaluate() -> void:
	# (a) Sixteen traced lights. Untraced, a cell is brightest under its cube (ratio of floor under the cube to the floor
	# beside it above 1, l_plain); traced, the cube's shadow leaves only the weak ambient light there, a ratio below 0.3
	# of the cell's own untraced ratio (dark-hued lamps keep the most, relative to their dim light).
	var listed := {"l_plain": 0, "l_list8": 8, "l_list12": 12, "l_list16": 16}
	for phase: String in listed:
		var shadowed := PackedStringArray()
		var lit := PackedStringArray()
		var ok := true
		for k: int in LIGHT_COUNT:
			var ratio := _cell(phase, k)
			var untraced := _cell("l_plain", k)
			var in_shadow := ratio >= 0.0 and untraced > 0.9 and ratio < 0.3 * untraced
			var expect_shadow: bool = k < int(listed[phase])
			ok = ok and (in_shadow if expect_shadow else ratio > 0.9 and absf(ratio - untraced) <= 0.01 * untraced)
			if in_shadow:
				shadowed.append(str(k))
			else:
				lit.append(str(k))
		_check(phase + "_cells", ok, {"shadowed": ",".join(shadowed), "lit": ",".join(lit), "listed": listed[phase]})
		_check(phase + "_status", _status(phase, "light_count") == listed[phase] and _status(phase, "lights_matched") == listed[phase] and _status(phase, "max_lights") == 16,
				{"light_count": _status(phase, "light_count"), "lights_matched": _status(phase, "lights_matched"), "max_lights": _status(phase, "max_lights")})
	var worst_traced := 0.0
	var least_untraced := INF
	for k: int in LIGHT_COUNT:
		worst_traced = maxf(worst_traced, _cell("l_list16", k) / maxf(_cell("l_plain", k), 1e-6))
		least_untraced = minf(least_untraced, _cell("l_plain", k))
	worst_traced = snappedf(worst_traced, 0.0001)
	_check("l_ratio_summary", worst_traced < 0.3 and least_untraced > 0.9, {"worst_traced_over_untraced": worst_traced, "least_untraced_ratio": least_untraced})

	# (b) Emission in reflections: dark without the mark, the emitter's colour with it.
	for colour: String in ["blue", "red", "green"]:
		var channel := {"red": 0, "green": 1, "blue": 2}[colour] as int
		var face := _rgb("e_marked", colour + "_face")
		var surfaces: Array[String] = [colour + "_floor"]
		if colour != "green":
			surfaces.append(colour + "_ball")
		for region: String in surfaces:
			var before := _rgb("e_unmarked", region)
			var after := _rgb("e_marked", region)
			var others := 0.0
			for c: int in 3:
				if c != channel:
					others = maxf(others, after[c])
			var ratio := after[channel] / face[channel] if face[channel] > 0.0 else -1.0
			# The floor and ball are polished metal of albedo 0.9: the reflection carries 0.6 to 1.1 of the emitter's own
			# light in its dominant channel, before the Fresnel and roughness weights the engine applies.
			var low := 0.25 if region.ends_with("_ball") else 0.5
			_check(region + "_dark_without_mark", before.x >= 0.0 and _luminance(before) < 0.01, {"rgb_unmarked": _array(before)})
			_check(region + "_shows_emission", after[channel] > 3.0 * others and ratio > low and ratio < 1.2,
					{"rgb_marked": _array(after), "emitter_face": _array(face), "dominant_ratio_to_face": snappedf(ratio, 0.0001)})
	var aside_before := _rgb("e_unmarked", "floor_aside")
	var aside_after := _rgb("e_marked", "floor_aside")
	_check("floor_aside_unchanged", aside_before.x >= 0.0 and (aside_after - aside_before).length() < 0.002, {"unmarked": _array(aside_before), "marked": _array(aside_after)})
	_check("e_marked_status", _status("e_marked", "emission_slots") == 3 and _status("e_marked", "emission_instances") == 3 and _status("e_marked", "emission_tlas_instances") == 4
			and _status("e_marked", "emission_dropped") == 0 and _status("e_marked", "emission_active") == true and _status("e_unmarked", "emission_active") == false,
			{"slots": _status("e_marked", "emission_slots"), "instances": _status("e_marked", "emission_instances"), "tlas_instances": _status("e_marked", "emission_tlas_instances"),
			"dropped": _status("e_marked", "emission_dropped"), "active_marked": _status("e_marked", "emission_active"), "active_unmarked": _status("e_unmarked", "emission_active")})
	# (e) A cleared emission returns to the unmarked image, byte for byte.
	_check("e_cleared_identical_to_unmarked", bool(_identical("e_unmarked", "e_cleared", false, -1).ok), _identical("e_unmarked", "e_cleared", false, -1))
	# (d) Emission-only: still met by specular rays.
	var only := _rgb("e_only", "red_floor")
	_check("e_only_red_still_reflected", only.x > 3.0 * maxf(only.y, only.z) and absf(only.x - _rgb("e_marked", "red_floor").x) < 0.02 * maxf(only.x, 0.01) + 0.002,
			{"rgb": _array(only), "marked": _array(_rgb("e_marked", "red_floor")), "emission_only_instances": _status("e_only", "emission_only_instances")})

	# (c) Emission never reaches sun, lamp or ambient rays.
	_check("l_terms_emissive_identical", bool(_identical("l_terms", "l_terms_emissive", false, -1).ok), _identical("l_terms", "l_terms_emissive", false, -1))
	_check("l_terms_emission_active", _status("l_terms", "emission_active") == true and _status("l_terms_emissive", "emission_active") == true,
			{"l_terms": _status("l_terms", "emission_active"), "l_terms_emissive": _status("l_terms_emissive", "emission_active")})
	# (d) Emission-only: no lamp shadow of cube 2, the other cells as with all sixteen lamps before.
	_check("l_only_lamp_cube2_casts_nothing", _cell("l_only_lamp", 2) > 0.9, {"ratio": _cell("l_only_lamp", 2), "ratio_before": _cell("l_list16", 2)})
	_check("l_only_lamp_other_cells_identical", bool(_identical("l_list16", "l_only_lamp", true, 2).ok), _identical("l_list16", "l_only_lamp", true, 2))
	# The red box (from e_only), cube 2 and slab O.
	_check("l_only_status", _status("l_only_lamp", "emission_only_instances") == 3, {"emission_only_instances": _status("l_only_lamp", "emission_only_instances")})
	# (d) Emission-only: no sun shadow or ambient occlusion under slab O; slab N keeps both.
	var open := _value("l_only_ambient", "open")
	var under_n := _value("l_only_ambient", "slab_n")
	var under_o := _value("l_only_ambient", "slab_o")
	_check("l_only_ambient_slab_n_darkens", open > 0.0 and under_n < 0.8 * open, {"open": open, "slab_n": under_n})
	_check("l_only_ambient_slab_o_casts_nothing", open > 0.0 and absf(under_o / open - 1.0) <= 0.015, {"open": open, "slab_o": under_o, "ratio": snappedf(under_o / open if open > 0.0 else -1.0, 0.0001)})

	# Discard surfaces with a coverage below 1 take the coverage; the mesh's solid surface stays opaque.
	var lit := _value("f_discard", "lit")
	var dark_reference := 1.0 - _value("f_discard", "reference") / lit if lit > 0.0 else -1.0
	for name: String in ["trunk", "card"]:
		var ratio := (1.0 - _value("f_discard", name) / lit) / dark_reference if lit > 0.0 and dark_reference > 0.2 else -1.0
		var expected := 1.0 if name == "trunk" else 0.5
		_check("f_discard_ratio_" + name, absf(ratio - expected) <= (0.02 if name == "trunk" else 0.05), {"ratio": snappedf(ratio, 0.0001), "expected": expected, "reference_darkness": snappedf(dark_reference, 0.0001)})
	_check("f_discard_status", _status("f_discard", "discard_traced_coverage") == 1 and _status("f_discard", "coverage_instances") == 1 and _status("f_discard", "coverage_tlas_instances") == 1 and _status("f_discard", "alpha_tested_traced_coverage") == 0,
			{"discard_traced_coverage": _status("f_discard", "discard_traced_coverage"), "coverage_instances": _status("f_discard", "coverage_instances"),
			"coverage_tlas_instances": _status("f_discard", "coverage_tlas_instances"), "alpha_tested_traced_coverage": _status("f_discard", "alpha_tested_traced_coverage")})


func _finish() -> bool:
	_report["failed"] = _failed
	if _failed == "":
		_evaluate()
		var ok := not _checks.is_empty()
		for name: String in _checks:
			ok = ok and bool(_checks[name].ok)
		_report["ok"] = ok
		_report["checks"] = _checks
	_report["engine"] = Engine.get_version_info().string
	_report["adapter"] = RenderingServer.get_video_adapter_name()
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		var file := FileAccess.open(_out.path_join("probe.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "\t") + "\n")
			file.close()
	if _failed != "":
		printerr("N3-RESULT FAILED: " + _failed)
	else:
		var failed := PackedStringArray()
		for name: String in _checks:
			if not bool(_checks[name].ok):
				failed.append(name)
		var summary := PackedStringArray()
		for region: String in ["blue_floor", "red_floor", "blue_ball", "red_ball", "green_floor"]:
			summary.append("%s=%s" % [region, str(_checks.get(region + "_shows_emission", {}).get("dominant_ratio_to_face", "?"))])
		summary.append("discard trunk=%s card=%s" % [str(_checks.get("f_discard_ratio_trunk", {}).get("ratio", "?")), str(_checks.get("f_discard_ratio_card", {}).get("ratio", "?"))])
		summary.append("traced/untraced_max=%s untraced_min=%s" % [str(_checks.get("l_ratio_summary", {}).get("worst_traced_over_untraced", "?")), str(_checks.get("l_ratio_summary", {}).get("least_untraced_ratio", "?"))])
		print("N3-RESULT ", "ok" if bool(_report.get("ok", false)) else "CHECKS FAILED " + ",".join(failed), " ", " ".join(summary), " checks=", _checks.size())
	if RenderingServer.has_method(&"openrc_rt_set_lights"):
		RenderingServer.call(&"openrc_rt_set_lights", PackedVector4Array(), 1)
		RenderingServer.call(&"openrc_rt_set_ambient", 0, 1.0, 0.0)
		RenderingServer.call(&"openrc_rt_set_specular", 0, 1.0, 0.4, 0.0, true)
	if RenderingServer.has_method(&"openrc_rt_set_engine_scene") and root.get_world_3d() != null:
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	if RenderingServer.has_method(&"openrc_rt_set_scene"):
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	quit(0 if _failed == "" and bool(_report.get("ok", false)) else 1)
	return true
