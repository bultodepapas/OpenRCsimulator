## VQ-RT-M1 stage 1 probe: partially covering casters (foliage) in the engine-owned caster scene (lane patches 0015 and
## 0017).
## Run with the application as project on a lane engine built through patch 0017 and started with
## rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--samples=4]
## Horizontal 2 m quads hover 1 m over a floor under a uniform sky, seen from straight above. The camera does not draw
## them (render layer 2), so the floor under them is in view; every caster's own shadow casting is off, so any shadow
## comes from the engine's traced scene. Quads (16 x 16 subdivisions, 512 triangles):
## - A opaque; B coverage 0.5 and C coverage 0.25, 8 cells per edge; D a MultiMesh of 64 small quads, coverage 0.5;
## - E0, E1, E2 the same quad with an alpha-scissor material: unmarked, coverage 1 (solid), coverage 0.5.
## Phases, each captured after the scene settles:
## - unmarked_alpha: before E1 and E2 are marked; no alpha-tested quad is traced and all three are counted as skipped;
## - sun: shadow darkness (1 - floor luminance / lit floor, linear) of B, C, D and E2 relative to A near 0.5, 0.25, 0.5
##   and 0.5; E1 equals A; E0 casts nothing; the status counts the partially covering casters;
## - frozen_a, frozen_b: a sun of zero angular radius, 30 frames apart: the foliage shadow regions are bit-identical;
## - unset: B's mark removed and C's coverage set to 1: both equal A;
## - ambient and ambient_all: overcast (no sun), ray-traced ambient occlusion: with the default ray types the floor under B
##   is as bright as open floor while A darkens it; with every ray type B darkens about half as much as A;
## - specular and specular_all: glossy spheres under A, under B and in the open reflect the sky straight up: with the
##   default ray types the sphere under B reflects like the open one; with every ray type it darkens;
## - no_sun_rays: ray types 12 (no sun): B no longer counts as traced for shadow ownership, A still does.
## Foliage receivers (0017), a second row built after those phases, seen by the camera at 0.5 m: R0 a lit coverage-marked
## card (the reference), R1 a coverage-marked card under a coverage 0.5 leaf card, R2 a coverage-marked card under an
## opaque slab, B4 an opaque box under a leaf card, M5 a coverage-marked MultiMesh of four cards under a leaf card; the
## leaves and the slab are hidden from the camera at 2 m. Ray types 3 again.
## - recv_0, recv_half, recv_1: openrc_rt_set_coverage_self_shadow 0, 0.5 and 1. Relative to R2's darkness, R1 and M5
##   are darkened 0, about 0.25 and 0.5; B4 0.5 at every strength, and the floor under B 0.5 of the floor under A as in
##   `sun`; R2 as dark as the floor under the opaque quad A at every strength;
## - recv_lamp_off, recv_lamp_0, recv_lamp_1, recv_lamp_ref: no sun, a listed lamp 2 m over R1's leaf: off; strength 0
##   (R1 as bright as with ray types 1, where lamp rays pass foliage for every receiver: recv_lamp_ref); strength 1
##   (R1 loses about half of the lamp's light).
## probe.json holds the statuses, region luminances, per-check verdicts with their numbers, and `ok`; the last line is
## `M1-RESULT ok|CHECKS FAILED|FAILED ...`.
extends SceneTree

const SETTLE := 14
const FROZEN_GAP := 30
const HEIGHT := 1.0
const QUAD_SIZE := 2.0
const SUBDIVISIONS := 15
const CELLS := 8
const REGION_HALF_M := 0.6 # Measured square around each shadow centre, inside the 2 m shadow.
const TOLERANCE := 0.05 # Absolute, on darkness relative to the opaque quad.
const SPHERE_RADIUS := 0.3
const QUAD_LAYER := 2
const SKY_COLOR := Color(0.8, 0.84, 0.9)
const CENTRES := {
	"A": Vector3(-7.5, HEIGHT, -3.0),
	"B": Vector3(-2.5, HEIGHT, -3.0),
	"C": Vector3(2.5, HEIGHT, -3.0),
	"D": Vector3(7.5, HEIGHT, -3.0),
	"E0": Vector3(-7.5, HEIGHT, 3.0),
	"E1": Vector3(-2.5, HEIGHT, 3.0),
	"E2": Vector3(2.5, HEIGHT, 3.0),
	"open": Vector3(7.5, HEIGHT, 3.0), # No quad: the reference for open floor and sky.
}

var _out := ""
var _samples := 4
var _frame := 0
var _phase := 0
var _wait := 0
var _sun_radius := 0.004625
var _sun_energy := 1.2
var _camera: Camera3D
var _sun: DirectionalLight3D
var _quads := {}
var _spheres: Array[MeshInstance3D] = []
var _frozen := {}
var _failed := ""
var _checks := {}
var _report := {"step": "VQ-RT-M1 stage 1 foliage coverage probe (patches 0015 and 0017)", "format": 2, "captures": {}}
var _receivers := {}
var _lamp: OmniLight3D

const PHASES: Array[String] = ["unmarked_alpha", "sun", "frozen_a", "frozen_b", "unset", "ambient", "ambient_all", "specular", "specular_all", "no_sun_rays",
		"recv_0", "recv_half", "recv_1", "recv_lamp_off", "recv_lamp_0", "recv_lamp_1", "recv_lamp_ref"]
# 0017: the foliage-receiver row. Receivers' top faces at RECEIVER_Y, the leaf cards and the opaque slab above them at
# LEAF_Y (hidden from the camera like the quads above).
const RECEIVER_Y := 0.5
const LEAF_Y := 2.0
const RECEIVER_HALF_M := 0.5
const RECEIVER_CENTRES := {
	"R0": Vector3(-10.0, RECEIVER_Y, 6.5),
	"R1": Vector3(-5.0, RECEIVER_Y, 6.5),
	"R2": Vector3(0.0, RECEIVER_Y, 6.5),
	"B4": Vector3(5.0, RECEIVER_Y, 6.5),
	"M5": Vector3(10.0, RECEIVER_Y, 6.5),
}
const LAMP_HEIGHT := 4.0
const LAMP_SKIP := 0.1


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()
		elif argument.begins_with("--samples="):
			_samples = clampi(int(argument.trim_prefix("--samples=")), 1, 16)


func _process(_delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame < 3:
		return false
	if _frame == 3:
		for method: StringName in [&"openrc_rt_set_engine_scene", &"instance_set_openrc_rt_caster", &"openrc_rt_instance_is_traced", &"instance_set_openrc_rt_caster_coverage", &"openrc_rt_set_coverage_rays", &"openrc_rt_set_coverage_self_shadow", &"openrc_rt_set_lights", &"openrc_rt_set_ambient", &"openrc_rt_set_specular"]:
			if not RenderingServer.has_method(method):
				_failed = "this engine has no RenderingServer.%s: the probe needs the ray-tracing lane through patch 0017" % method
				return _finish()
		if not bool(RenderingServer.call(&"openrc_rt_is_available")):
			_failed = "the engine's scene queries are not available: start with rendering/openrc/ray_tracing/scene_queries=true on a Vulkan device with ray queries"
			return _finish()
		_build_scene()
		_wait = SETTLE
		return false
	# The sun, samples and frame index every frame, as the application's controller does.
	var toward_sun := _sun.global_transform.basis.z
	RenderingServer.call(&"openrc_rt_set_scene", RID(), toward_sun, _sun_radius, _samples, PackedVector4Array(), _frame)
	if _lamp != null:
		var lamp := _lamp.global_position
		RenderingServer.call(&"openrc_rt_set_lights", PackedVector4Array([Vector4(lamp.x, lamp.y, lamp.z, LAMP_SKIP)]) if _lamp.light_energy > 0.0 else PackedVector4Array(), 2)
	if _wait > 0:
		_wait -= 1
		return false
	if _phase >= PHASES.size():
		return _finish()
	var phase := PHASES[_phase]
	_capture(phase)
	if _failed != "":
		return _finish()
	_phase += 1
	_wait = SETTLE
	_prepare_after(phase)
	return false


## The change that leads from `phase` to the next one.
func _prepare_after(phase: String) -> void:
	match phase:
		"unmarked_alpha":
			_set_coverage("E1", 1.0)
			_set_coverage("E2", 0.5)
		"sun":
			_sun_radius = 0.0 # Every sun sample takes the same direction, whatever the frame index.
		"frozen_a":
			_wait = FROZEN_GAP
		"frozen_b":
			_sun_radius = 0.004625
			_set_coverage("B", -1.0) # Mark removed.
			_set_coverage("C", 1.0)
		"unset":
			_set_coverage("B", 0.5)
			_set_coverage("C", 0.25)
			_sun.light_energy = 0.0
			RenderingServer.call(&"openrc_rt_set_ambient", 16, 2.0, 1.0)
		"ambient":
			RenderingServer.call(&"openrc_rt_set_coverage_rays", 15)
		"ambient_all":
			RenderingServer.call(&"openrc_rt_set_coverage_rays", 3)
			RenderingServer.call(&"openrc_rt_set_ambient", 0, 2.0, 0.0)
			RenderingServer.call(&"openrc_rt_set_specular", 1, 3.0, 0.4, 1.0, false)
			for sphere: MeshInstance3D in _spheres:
				sphere.visible = true
		"specular":
			RenderingServer.call(&"openrc_rt_set_coverage_rays", 15)
		"specular_all":
			RenderingServer.call(&"openrc_rt_set_coverage_rays", 12)
		"no_sun_rays":
			RenderingServer.call(&"openrc_rt_set_coverage_rays", 3)
			RenderingServer.call(&"openrc_rt_set_specular", 0, 1.0, 0.4, 0.0, true)
			for sphere: MeshInstance3D in _spheres:
				sphere.visible = false
			_sun.light_energy = _sun_energy
			_build_receivers()
			_wait = SETTLE * 2 # New BLAS builds.
			RenderingServer.call(&"openrc_rt_set_coverage_self_shadow", 0.0)
		"recv_0":
			RenderingServer.call(&"openrc_rt_set_coverage_self_shadow", 0.5)
		"recv_half":
			RenderingServer.call(&"openrc_rt_set_coverage_self_shadow", 1.0)
		"recv_1":
			_sun.light_energy = 0.0
			_lamp.light_energy = 0.0
		"recv_lamp_off":
			_lamp.light_energy = 6.0
			RenderingServer.call(&"openrc_rt_set_coverage_self_shadow", 0.0)
		"recv_lamp_0":
			RenderingServer.call(&"openrc_rt_set_coverage_self_shadow", 1.0)
		"recv_lamp_1":
			RenderingServer.call(&"openrc_rt_set_coverage_rays", 1) # Lamp rays pass foliage for every receiver.


## 0017: the foliage-receiver row (see the header). Receivers are drawn (layer 1) and are casters like the game's
## foliage; the leaf cards and the slab above them are hidden from the camera.
func _build_receivers() -> void:
	var world := _sun.get_parent() as Node3D
	var receiver_material := StandardMaterial3D.new()
	receiver_material.albedo_color = Color(0.35, 0.55, 0.3)
	receiver_material.roughness = 1.0
	receiver_material.metallic_specular = 0.0
	var card := PlaneMesh.new()
	card.size = Vector2(QUAD_SIZE, QUAD_SIZE)
	card.subdivide_width = SUBDIVISIONS
	card.subdivide_depth = SUBDIVISIONS
	var plain := StandardMaterial3D.new()
	plain.albedo_color = Color(0.3, 0.5, 0.25)
	for name: String in ["R0", "R1", "R2"]:
		var receiver := MeshInstance3D.new()
		receiver.mesh = card
		receiver.material_override = receiver_material
		_add_receiver(world, receiver, name, RECEIVER_CENTRES[name], 0.5)
	var box := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(QUAD_SIZE, 2.0 * RECEIVER_Y, QUAD_SIZE)
	box.mesh = box_mesh
	box.material_override = receiver_material
	_add_receiver(world, box, "B4", RECEIVER_CENTRES["B4"] - Vector3(0.0, RECEIVER_Y, 0.0), -1.0)
	# Four 1 m cards filling the 2 m square, one MultiMesh, coverage 0.5.
	var small := PlaneMesh.new()
	small.size = Vector2(QUAD_SIZE / 2.0, QUAD_SIZE / 2.0)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = small
	multimesh.instance_count = 4
	for index: int in 4:
		multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3((float(index % 2) - 0.5) * QUAD_SIZE / 2.0, 0.0, (floorf(index / 2.0) - 0.5) * QUAD_SIZE / 2.0)))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = multimesh
	batch.material_override = receiver_material
	_add_receiver(world, batch, "M5", RECEIVER_CENTRES["M5"], 0.5)
	# Above them, hidden from the camera: leaf cards (coverage 0.5) over R1, B4 and M5, an opaque slab over R2.
	for name: String in ["R1", "B4", "M5"]:
		var leaf := MeshInstance3D.new()
		leaf.mesh = card
		leaf.material_override = plain
		_add_caster(world, leaf, "L" + name)
		leaf.position = Vector3(RECEIVER_CENTRES[name].x, LEAF_Y, RECEIVER_CENTRES[name].z)
		_set_coverage("L" + name, 0.5)
	var slab := MeshInstance3D.new()
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(QUAD_SIZE, 0.1, QUAD_SIZE)
	slab.mesh = slab_mesh
	slab.material_override = plain
	_add_caster(world, slab, "LR2")
	slab.position = Vector3(RECEIVER_CENTRES["R2"].x, LEAF_Y, RECEIVER_CENTRES["R2"].z)
	# A lamp 2 m over R1's leaf, off until the lamp phases; listed every frame while lit.
	_lamp = OmniLight3D.new()
	_lamp.omni_range = 8.0
	_lamp.light_energy = 0.0
	_lamp.shadow_enabled = false
	world.add_child(_lamp)
	_lamp.position = Vector3(RECEIVER_CENTRES["R1"].x, LAMP_HEIGHT, RECEIVER_CENTRES["R1"].z)


## A receiver drawn by the camera and traced as a caster, with the coverage mark `coverage` (negative: none).
func _add_receiver(world: Node3D, node: GeometryInstance3D, name: String, position: Vector3, coverage: float) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = position
	world.add_child(node)
	RenderingServer.call(&"instance_set_openrc_rt_caster", node.get_instance(), true)
	if coverage >= 0.0:
		RenderingServer.call(&"instance_set_openrc_rt_caster_coverage", node.get_instance(), coverage, CELLS)
	_receivers[name] = node


func _set_coverage(name: String, coverage: float) -> void:
	RenderingServer.call(&"instance_set_openrc_rt_caster_coverage", (_quads[name] as GeometryInstance3D).get_instance(), coverage, CELLS)


func _build_scene() -> void:
	var world := Node3D.new()
	root.add_child(world)

	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = SKY_COLOR
	sky_material.sky_horizon_color = SKY_COLOR
	sky_material.ground_horizon_color = SKY_COLOR
	sky_material.ground_bottom_color = SKY_COLOR
	var sky := Sky.new()
	sky.sky_material = sky_material
	var settings := Environment.new()
	settings.background_mode = Environment.BG_SKY
	settings.sky = sky
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	settings.ambient_light_energy = 0.5
	settings.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	settings.ssao_enabled = false
	settings.ssr_enabled = false
	var environment := WorldEnvironment.new()
	environment.environment = settings
	world.add_child(environment)

	_sun = DirectionalLight3D.new()
	_sun.light_energy = _sun_energy
	_sun.shadow_enabled = true
	world.add_child(_sun)
	_sun.rotation_degrees = Vector3(-75.0, 20.0, 0.0)

	var floor_instance := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(40.0, 40.0)
	floor_instance.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.45, 0.45, 0.45)
	floor_material.roughness = 1.0
	floor_material.metallic_specular = 0.0
	floor_instance.material_override = floor_material
	world.add_child(floor_instance)

	var plain := StandardMaterial3D.new()
	plain.albedo_color = Color(0.3, 0.5, 0.25)
	var scissor := StandardMaterial3D.new()
	scissor.albedo_color = Color(0.3, 0.5, 0.25)
	scissor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	scissor.alpha_scissor_threshold = 0.5
	var quad_mesh := PlaneMesh.new()
	quad_mesh.size = Vector2(QUAD_SIZE, QUAD_SIZE)
	quad_mesh.subdivide_width = SUBDIVISIONS
	quad_mesh.subdivide_depth = SUBDIVISIONS
	for name: String in ["A", "B", "C", "E0", "E1", "E2"]:
		var quad := MeshInstance3D.new()
		quad.mesh = quad_mesh
		quad.material_override = scissor if name.begins_with("E") else plain
		_add_caster(world, quad, name)
	_set_coverage("B", 0.5)
	_set_coverage("C", 0.25)

	# D: 8 x 8 small quads filling the same 2 m square, one MultiMesh, coverage 0.5.
	var leaf := PlaneMesh.new()
	leaf.size = Vector2(QUAD_SIZE / 8.0, QUAD_SIZE / 8.0)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = leaf
	multimesh.instance_count = 64
	for index: int in 64:
		var offset := Vector3((float(index % 8) - 3.5) * QUAD_SIZE / 8.0, 0.0, (floorf(index / 8.0) - 3.5) * QUAD_SIZE / 8.0)
		multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, offset))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = multimesh
	batch.material_override = plain
	_add_caster(world, batch, "D")
	_set_coverage("D", 0.5)

	# Glossy spheres under A, under B and in the open, shown only in the specular phases. Not casters.
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = SPHERE_RADIUS
	sphere_mesh.height = SPHERE_RADIUS * 2.0
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.9, 0.9, 0.9)
	metal.metallic = 1.0
	metal.roughness = 0.05
	for name: String in ["A", "B", "open"]:
		var sphere := MeshInstance3D.new()
		sphere.mesh = sphere_mesh
		sphere.material_override = metal
		sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sphere.position = Vector3(CENTRES[name].x, SPHERE_RADIUS, CENTRES[name].z)
		sphere.visible = false
		world.add_child(sphere)
		_spheres.append(sphere)

	_camera = Camera3D.new()
	_camera.fov = 60.0
	_camera.cull_mask = 1 # The quads are on layer 2.
	world.add_child(_camera)
	_camera.current = true
	_camera.look_at_from_position(Vector3(0.0, 14.0, 0.0), Vector3.ZERO, Vector3(0.0, 0.0, -1.0))

	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	_report["scene"] = {"samples": _samples, "height_m": HEIGHT, "quad_m": QUAD_SIZE, "subdivisions": SUBDIVISIONS, "cells": CELLS,
			"region_half_m": REGION_HALF_M, "tolerance": TOLERANCE, "sun_rotation_degrees": [-75.0, 20.0, 0.0]}


## A caster on render layer 2 (not drawn by the camera), its own shadow casting off.
func _add_caster(world: Node3D, node: GeometryInstance3D, name: String) -> void:
	node.layers = 1 << (QUAD_LAYER - 1)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = CENTRES.get(name, Vector3.ZERO)
	world.add_child(node)
	RenderingServer.call(&"instance_set_openrc_rt_caster", node.get_instance(), true)
	_quads[name] = node


## Floor centre of the sun shadow of the quad `name` (the quad centre itself in the overcast phases).
func _shadow_centre(name: String) -> Vector3:
	var centre: Vector3 = CENTRES[name]
	var toward_sun := _sun.global_transform.basis.z
	var point := centre - toward_sun * (centre.y / maxf(toward_sun.y, 0.05))
	return Vector3(point.x, 0.0, point.z)


func _pixel(image: Image, point: Vector3) -> Vector2i:
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var pixel := _camera.unproject_position(point) * scale
	return Vector2i(int(round(pixel.x)), int(round(pixel.y)))


## Pixel rectangle of the floor square of half-size `half` around `centre`.
func _rect(image: Image, centre: Vector3, half: float) -> Rect2i:
	var a := _pixel(image, centre + Vector3(-half, 0.0, -half))
	var b := _pixel(image, centre + Vector3(half, 0.0, half))
	var top_left := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var size := Vector2i(absi(a.x - b.x), absi(a.y - b.y))
	return Rect2i(top_left, size).intersection(Rect2i(Vector2i.ZERO, image.get_size()))


## Mean linear luminance of the pixels in `rect`.
func _mean_luminance(image: Image, rect: Rect2i) -> float:
	var total := 0.0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var lin := image.get_pixel(x, y).srgb_to_linear()
			total += 0.2126 * lin.r + 0.7152 * lin.g + 0.0722 * lin.b
	return total / float(maxi(rect.get_area(), 1))


func _capture(phase: String) -> void:
	var image := root.get_texture().get_image()
	if image == null:
		_failed = "no image"
		return
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		image.save_png(_out.path_join(phase + ".png"))
	var entry := {"frame": _frame, "status": RenderingServer.call(&"openrc_rt_get_status")}
	var traced := {}
	for name: String in ["A", "B"]:
		traced[name] = bool(RenderingServer.call(&"openrc_rt_instance_is_traced", (_quads[name] as GeometryInstance3D).get_instance()))
	entry["traced"] = traced
	var regions := {}
	var overcast := phase.begins_with("ambient") or phase.begins_with("specular")
	if phase.begins_with("specular"):
		# The sphere tops, seen straight down: their reflection rays point straight up, through the quad above.
		for name: String in ["A", "B", "open"]:
			var top := Vector3(CENTRES[name].x, SPHERE_RADIUS * 2.0, CENTRES[name].z)
			var pixel := _pixel(image, top)
			regions[name] = _mean_luminance(image, Rect2i(pixel - Vector2i(3, 3), Vector2i(7, 7)))
	else:
		for name: String in CENTRES:
			var centre := Vector3(CENTRES[name].x, 0.0, CENTRES[name].z) if overcast else _shadow_centre(name)
			regions[name] = _mean_luminance(image, _rect(image, centre, REGION_HALF_M))
		# Lit floor between the rows, away from every shadow.
		regions["lit"] = _mean_luminance(image, _rect(image, Vector3(0.0, 0.0, 0.0), REGION_HALF_M))
	if phase.begins_with("recv_"):
		# 0017: the receivers' top faces, under the sun shadow of what is above them (R0: its centre; lamp phases: the
		# centre, under the lamp).
		var toward_sun := _sun.global_transform.basis.z
		for name: String in RECEIVER_CENTRES:
			var centre: Vector3 = RECEIVER_CENTRES[name]
			if name != "R0" and not phase.begins_with("recv_lamp"):
				centre -= toward_sun * ((LEAF_Y - RECEIVER_Y) / maxf(toward_sun.y, 0.05))
				centre.y = RECEIVER_Y
			regions["recv_" + name] = _mean_luminance(image, _rect(image, centre, RECEIVER_HALF_M))
		entry["coverage_self_shadow"] = float(entry["status"].get("coverage_self_shadow", -1.0))
	entry["regions"] = regions
	if phase.begins_with("frozen"):
		var bytes := {}
		for name: String in ["B", "C", "D", "E2"]:
			var rect := _rect(image, _shadow_centre(name), REGION_HALF_M)
			bytes[name] = image.get_region(rect).get_data()
		_frozen[phase] = bytes
	_report["captures"][phase] = entry


func _region(phase: String, name: String) -> float:
	var entry: Dictionary = _report["captures"].get(phase, {})
	return float(entry.get("regions", {}).get(name, -1.0))


func _status(phase: String, key: String) -> int:
	var entry: Dictionary = _report["captures"].get(phase, {})
	return int(entry.get("status", {}).get(key, -1))


## Shadow darkness of a region in a sun phase: 1 - luminance / lit floor.
func _darkness(phase: String, name: String) -> float:
	var lit := _region(phase, "lit")
	return 1.0 - _region(phase, name) / lit if lit > 0.0 else -1.0


func _check(name: String, ok: bool, values: Dictionary) -> void:
	values["ok"] = ok
	_checks[name] = values


func _evaluate() -> void:
	# Unmarked alpha-tested quads are not traced.
	_check("unmarked_alpha_skipped", _status("unmarked_alpha", "skipped_alpha_tested") == 3 and _status("unmarked_alpha", "alpha_tested_traced_solid") == 0 and _status("unmarked_alpha", "alpha_tested_traced_coverage") == 0,
			{"skipped_alpha_tested": _status("unmarked_alpha", "skipped_alpha_tested")})
	var opaque_before := _darkness("unmarked_alpha", "A")
	for name: String in ["E0", "E1", "E2"]:
		var d := _darkness("unmarked_alpha", name)
		_check("unmarked_alpha_no_shadow_" + name, opaque_before > 0.2 and absf(d) < 0.02, {"darkness": snappedf(d, 0.0001), "opaque": snappedf(opaque_before, 0.0001)})

	# Coverage ratios under the sun.
	var opaque := _darkness("sun", "A")
	_check("opaque_shadow", opaque > 0.2, {"darkness": snappedf(opaque, 0.0001)})
	var expected := {"B": 0.5, "C": 0.25, "D": 0.5, "E1": 1.0, "E2": 0.5, "E0": 0.0, "open": 0.0}
	for name: String in expected:
		var ratio := _darkness("sun", name) / opaque if opaque > 0.0 else -1.0
		var tolerance := 0.02 if float(expected[name]) in [0.0, 1.0] else TOLERANCE
		_check("sun_ratio_" + name, absf(ratio - float(expected[name])) <= tolerance, {"ratio": snappedf(ratio, 0.0001), "expected": expected[name], "tolerance": tolerance})
	var counts := {"coverage_instances": 4, "coverage_tlas_instances": 67, "skipped_alpha_tested": 1, "alpha_tested_traced_solid": 1, "alpha_tested_traced_coverage": 1, "coverage_rays_active": 3, "multimesh_items": 64, "pending_builds": 0, "blas_failed": 0}
	for key: String in counts:
		_check("sun_status_" + key, _status("sun", key) == int(counts[key]), {"value": _status("sun", key), "expected": counts[key]})

	# No temporal noise: 30 frames apart, the frame index advancing, a point sun.
	for name: String in ["B", "C", "D", "E2"]:
		var a: PackedByteArray = _frozen.get("frozen_a", {}).get(name, PackedByteArray())
		var b: PackedByteArray = _frozen.get("frozen_b", {}).get(name, PackedByteArray([1]))
		_check("frozen_identical_" + name, a.size() > 0 and a == b, {"bytes": a.size(), "frames": [_report["captures"].get("frozen_a", {}).get("frame", -1), _report["captures"].get("frozen_b", {}).get("frame", -1)]})
	var frozen_dark := _darkness("frozen_a", "B") / maxf(_darkness("frozen_a", "A"), 1e-6)
	_check("frozen_ratio_B", absf(frozen_dark - 0.5) <= TOLERANCE, {"ratio": snappedf(frozen_dark, 0.0001)})

	# Unset coverage equals the opaque caster; coverage 1 on a plain quad too.
	var opaque_unset := _darkness("unset", "A")
	for name: String in ["B", "C"]:
		var d := _darkness("unset", name)
		_check("unset_equals_opaque_" + name, absf(d - opaque_unset) <= 0.005, {"darkness": snappedf(d, 0.0001), "opaque": snappedf(opaque_unset, 0.0001)})
	_check("unset_status_coverage_instances", _status("unset", "coverage_instances") == 2, {"value": _status("unset", "coverage_instances"), "expected": 2})

	# Ambient: skipped by default, half with every ray type.
	var open := _region("ambient", "open")
	var under_a := _region("ambient", "A")
	var under_b := _region("ambient", "B")
	_check("ambient_traced_under_opaque", under_a < 0.95 * open, {"open": snappedf(open, 0.0001), "A": snappedf(under_a, 0.0001)})
	_check("ambient_skips_foliage", absf(under_b / open - 1.0) <= 0.01, {"B": snappedf(under_b, 0.0001), "ratio": snappedf(under_b / open, 0.0001)})
	_check("ambient_status_rays", _status("ambient", "coverage_rays_active") == 3, {"value": _status("ambient", "coverage_rays_active")})
	var open_all := _region("ambient_all", "open")
	var fraction := (open_all - _region("ambient_all", "B")) / maxf(open_all - _region("ambient_all", "A"), 1e-6)
	_check("ambient_all_half", absf(fraction - 0.5) <= 0.15, {"fraction_of_opaque": snappedf(fraction, 0.0001)})
	_check("ambient_all_status_rays", _status("ambient_all", "coverage_rays_active") == 15, {"value": _status("ambient_all", "coverage_rays_active")})

	# Specular: skipped by default, blocked with every ray type.
	var sky := _region("specular", "open")
	var blocked := _region("specular", "A")
	var foliage := _region("specular", "B")
	_check("specular_traced_under_opaque", blocked < 0.6 * sky, {"open": snappedf(sky, 0.0001), "A": snappedf(blocked, 0.0001)})
	_check("specular_skips_foliage", absf(foliage / sky - 1.0) <= 0.03, {"B": snappedf(foliage, 0.0001), "ratio": snappedf(foliage / sky, 0.0001)})
	var foliage_all := _region("specular_all", "B")
	# Shadow ownership: a partially covering caster counts as traced only while sun rays meet it.
	var traced_all: Dictionary = _report["captures"].get("specular_all", {}).get("traced", {})
	var traced_no_sun: Dictionary = _report["captures"].get("no_sun_rays", {}).get("traced", {})
	_check("traced_with_sun_rays", bool(traced_all.get("A", false)) and bool(traced_all.get("B", false)), {"traced": traced_all})
	_check("not_traced_without_sun_rays", bool(traced_no_sun.get("A", false)) and not bool(traced_no_sun.get("B", true)), {"traced": traced_no_sun})
	_check("specular_all_blocks_foliage", foliage_all < 0.95 * foliage and foliage_all > _region("specular_all", "A") - 0.002, {"B": snappedf(foliage_all, 0.0001), "A": snappedf(_region("specular_all", "A"), 0.0001)})

	_evaluate_receivers()


## 0017: darkness of receiver `name` in `phase` relative to the lit reference card R0.
func _receiver_darkness(phase: String, name: String) -> float:
	var lit := _region(phase, "recv_R0")
	return 1.0 - _region(phase, "recv_" + name) / lit if lit > 0.0 else -1.0


## 0017: foliage receivers skip other foliage by default, follow the strength, and stay shadowed by opaque casters; the
## floor and an opaque box receive leaf shadows at every strength.
func _evaluate_receivers() -> void:
	var strengths := {"recv_0": 0.0, "recv_half": 0.5, "recv_1": 1.0}
	for phase: String in strengths:
		var strength: float = strengths[phase]
		var suffix := phase.trim_prefix("recv_")
		var reported := float(_report["captures"].get(phase, {}).get("coverage_self_shadow", -1.0))
		_check("recv_status_strength_" + suffix, absf(reported - strength) < 1e-6, {"value": reported, "expected": strength})
		# The card under the opaque slab: as dark as the floor under the opaque quad A, whatever the strength.
		var opaque := _receiver_darkness(phase, "R2")
		var floor_opaque := _darkness(phase, "A")
		_check("recv_opaque_shadows_foliage_" + suffix, opaque > 0.2 and absf(opaque / floor_opaque - 1.0) <= 0.05, {"R2": snappedf(opaque, 0.0001), "floor_A": snappedf(floor_opaque, 0.0001)})
		# Foliage receivers (a plain card and a MultiMesh) under a coverage 0.5 leaf card: 0.5 x strength of the opaque.
		var expected := 0.5 * strength
		var tolerance := 0.02 if strength == 0.0 else TOLERANCE
		for name: String in ["R1", "M5"]:
			var ratio := _receiver_darkness(phase, name) / opaque if opaque > 0.0 else -1.0
			_check("recv_foliage_ratio_%s_%s" % [name, suffix], absf(ratio - expected) <= tolerance, {"ratio": snappedf(ratio, 0.0001), "expected": expected, "tolerance": tolerance})
		# Other receivers keep the leaf shadow at every strength: an opaque box and the floor.
		var box := _receiver_darkness(phase, "B4") / opaque if opaque > 0.0 else -1.0
		_check("recv_box_ratio_" + suffix, absf(box - 0.5) <= TOLERANCE, {"ratio": snappedf(box, 0.0001), "expected": 0.5})
		var floor_ratio := _darkness(phase, "B") / floor_opaque if floor_opaque > 0.0 else -1.0
		_check("recv_floor_ratio_" + suffix, absf(floor_ratio - 0.5) <= TOLERANCE, {"ratio": snappedf(floor_ratio, 0.0001), "expected": 0.5})
	# At strength 0.5 about half the darkening of strength 1, from one traversal per ray.
	var half := _receiver_darkness("recv_half", "R1") / maxf(_receiver_darkness("recv_1", "R1"), 1e-6)
	_check("recv_half_of_full_R1", absf(half - 0.5) <= 0.1, {"ratio": snappedf(half, 0.0001), "expected": 0.5, "tolerance": 0.1})
	# Lamp: strength 0 equals lamp rays that pass foliage for every receiver; strength 1 loses about half the lamp light.
	var lamp_off := _region("recv_lamp_off", "recv_R1")
	var lamp_ref := _region("recv_lamp_ref", "recv_R1")
	var lamp_0 := _region("recv_lamp_0", "recv_R1")
	var lamp_1 := _region("recv_lamp_1", "recv_R1")
	var lamp_light := lamp_ref - lamp_off
	_check("recv_lamp_lights_R1", lamp_light > 0.05 * lamp_ref, {"off": snappedf(lamp_off, 0.0001), "ref": snappedf(lamp_ref, 0.0001)})
	_check("recv_lamp_strength_0", absf(lamp_0 / lamp_ref - 1.0) <= 0.01, {"strength_0": snappedf(lamp_0, 0.0001), "ref": snappedf(lamp_ref, 0.0001)})
	var lamp_blocked := (lamp_ref - lamp_1) / maxf(lamp_light, 1e-6)
	_check("recv_lamp_strength_1_half", absf(lamp_blocked - 0.5) <= 0.1, {"blocked_fraction": snappedf(lamp_blocked, 0.0001), "expected": 0.5, "tolerance": 0.1})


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
		printerr("M1-RESULT FAILED: " + _failed)
	else:
		var failed := PackedStringArray()
		for name: String in _checks:
			if not bool(_checks[name].ok):
				failed.append(name)
		var ratios := PackedStringArray()
		for name: String in ["B", "C", "D", "E1", "E2"]:
			ratios.append("%s=%s" % [name, str(_checks.get("sun_ratio_" + name, {}).get("ratio", "?"))])
		for suffix: String in ["0", "half", "1"]:
			ratios.append("R1@%s=%s" % [suffix, str(_checks.get("recv_foliage_ratio_R1_" + suffix, {}).get("ratio", "?"))])
		ratios.append("lamp_blocked@1=%s" % str(_checks.get("recv_lamp_strength_1_half", {}).get("blocked_fraction", "?")))
		print("M1-RESULT ", "ok" if bool(_report.get("ok", false)) else "CHECKS FAILED " + ",".join(failed), " ", " ".join(ratios), " checks=", _checks.size())
	if RenderingServer.has_method(&"openrc_rt_set_coverage_self_shadow"):
		RenderingServer.call(&"openrc_rt_set_coverage_self_shadow", 0.0)
		RenderingServer.call(&"openrc_rt_set_lights", PackedVector4Array(), 1)
	if RenderingServer.has_method(&"openrc_rt_set_coverage_rays"):
		RenderingServer.call(&"openrc_rt_set_coverage_rays", 3)
		RenderingServer.call(&"openrc_rt_set_ambient", 0, 1.0, 0.0)
		RenderingServer.call(&"openrc_rt_set_specular", 0, 1.0, 0.4, 0.0, true)
	if RenderingServer.has_method(&"openrc_rt_set_engine_scene") and root.get_world_3d() != null:
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	if RenderingServer.has_method(&"openrc_rt_set_scene"):
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	quit(0 if _failed == "" and bool(_report.get("ok", false)) else 1)
	return true
