## SC-FIREFLY-RT: fireflies over the field's real habitat, near and far, few and sporadic, as in life.
## The native population (OpenRCNativeFireflies, research/native-kernel/src/ambient_fireflies.hpp) owns timing,
## behaviour and motion; this node surveys habitat once, then each frame draws the lit lanterns and lends a small pool
## of real omni lights to the nearest flashes. Those lights belong to the field's lamp owners, so on the ray-tracing
## lane they are traced (render/ray_tracing/light_selection.gd family "firefly") and their glow on grass, leaves and
## the aircraft is shadowed correctly. Presentation only: it reads the presented simulation time and never writes
## simulation state. Install with `install()` after the field and lights exist; `--fireflies=off` disables it.
extends Node3D

const FieldLights := preload("res://render/world/field_lights.gd")
const NearGrass := preload("res://render/near_grass.gd")
const World := preload("res://render/world/world.gd")
const Rain := preload("res://render/lens/rain_model.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const StaticCasters := preload("res://render/ray_tracing/static_casters.gd")
const HedgeKit := preload("res://render/property/hedge_kit.gd")
const SHADER := preload("res://scenery/ambient/fireflies.gdshader")
const Exposure := preload("res://render/world/exposure.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")

const NATIVE_CLASS := &"OpenRCNativeFireflies"
const NODE_NAME := "Fireflies"
## Peak luminous intensity of one flash, cd (Coblentz 1912: 1/400 cd typical). A 2026 photon count puts it up to
## ~100x lower; this keeps the classical measurement, which matches what observers report seeing on near leaves.
static var intensity_cd := LampTable.lamp("firefly").candela()
## Equivalent lantern disc, m.
const LANTERN_M := 0.004
## Lux per scene unit (app/data/fields/lights.json "conversion"), used when the lights file is unavailable.
const DEFAULT_CONVERSION := 100000.0
## Real lights lent to the nearest flashes, and how near the eye a flash must be to receive one.
const LIGHT_POOL := 4
const LIGHT_RADIUS_M := 30.0
## Beyond this the flash lights nothing measurable (0.0025 cd gives ~0.002 lx at 1.2 m).
const LIGHT_RANGE_M := 1.2
const MALE_COLOR := Color(0.78, 1.0, 0.22)
const FEMALE_COLOR := Color(1.0, 0.86, 0.24)
const HZ := 240.0
## Habitat kinds, as the native model: 0 meadow, 1 edge (hedge, woodland edge), 2 canopy (tree crowns), 3 reeds.
enum Kind { MEADOW, EDGE, CANOPY, REEDS }
## Patrol radius per kind, m, and the grid that merges instances into one site.
const RADIUS := [2.5, 5.0, 6.0, 3.0]
const CELL := [10.0, 14.0, 22.0, 9.0]
## Sites chosen per distance band from the pilot (render origin): near, middle, far, very far.
const BANDS := [60.0, 150.0, 300.0, 450.0]
const QUOTA := [10, 12, 14, 12]
## Nothing within this distance of the pilot, so no flash appears in front of the pilot's face.
const PILOT_CLEAR_M := 6.0
## Instances read per batch during the survey (evenly strided), which bounds the one-time cost.
const SAMPLES_PER_BATCH := 3000

var sites := PackedFloat64Array()
var site_count := 0
var lit := 0
var lights_lent := 0
var last_failure := ""
var _native: RefCounted
var _bugs: MultiMeshInstance3D
var _material: ShaderMaterial
var _lights: Array[OmniLight3D] = []
var _capacity := 0
var _conversion := DEFAULT_CONVERSION
var _trace := false
var _traced_second := -1


static func supported() -> bool:
	return ClassDB.class_exists(NATIVE_CLASS)


## Creates the node under `parent` (the world, beside FieldLights, so the ray-tracing controller finds its lights)
## and surveys `field`. Returns null when the native class is missing or no habitat qualifies.
static func install(parent: Node, field: Node3D, field_data: Dictionary, seed: int) -> Node3D:
	if not supported() or parent == null or not is_instance_valid(field):
		return null
	var node: Node3D = load("res://scenery/ambient/fireflies.gd").new()
	node.name = NODE_NAME
	parent.add_child(node)
	if not node.setup(field, field_data, seed):
		print("fireflies: ", node.last_failure)
		node.queue_free()
		return null
	print("fireflies: %d habitat sites" % node.site_count)
	if OS.get_cmdline_user_args().has("--fireflies-sites"):
		# Developer aid: the surveyed sites (x, y, z, radius, kind per site) for choosing evaluation views offline.
		print("fireflies sites ", JSON.stringify(Array(node.sites)))
	return node


func setup(field: Node3D, field_data: Dictionary, seed: int) -> bool:
	var layout: PackedFloat64Array = ClassDB.class_call_static(NATIVE_CLASS, &"layout")
	if layout.size() < 4:
		last_failure = "native layout refused"
		return false
	_capacity = int(layout[0])
	var light_data := FieldLights.load_from()
	var conversion := float((light_data.get("lights", {}) as Dictionary).get("conversion", 0.0))
	if light_data.get("ok", false) and conversion > 0.0:
		_conversion = conversion
	sites = survey(field, field_data, light_data, int(layout[3]))
	site_count = sites.size() / 5
	if site_count == 0:
		last_failure = "no habitat sites"
		return false
	_trace = OS.get_cmdline_user_args().has("--fireflies-sites")
	_native = ClassDB.instantiate(NATIVE_CLASS)
	if not _native.configure(seed, sites):
		last_failure = "native configure refused"
		return false
	_build_draw()
	_build_lights()
	return true


## One-time habitat survey: instance positions of the field's meadow tussocks, hedges, woodland edges, tree
## batches and lake reeds, merged on a grid per kind, filtered by the grass rules (runway, paths, structures, lamp
## pools) for ground sites, then chosen deterministically per distance band. Returns 5 values per site.
static func survey(field: Node3D, field_data: Dictionary, light_data: Dictionary, max_sites: int) -> PackedFloat64Array:
	var cells := {} # Vector3i(kind, cx, cz) -> [sum Vector3, count]
	var root := field.get_parent() if field.get_parent() != null else field
	var sources := [["RunwayMeadow", Kind.MEADOW], [StaticCasters.HEDGE_PREFIX + "*", Kind.EDGE], ["WoodlandEdges", Kind.EDGE],
		["SparseImportedHedgeTrees", Kind.CANOPY], ["ImportedVegetationBatches", Kind.CANOPY],
		["PropertyTrees", Kind.CANOPY], [HedgeKit.NODE, Kind.EDGE],
		["EmergentReeds", Kind.REEDS]]
	for source: Array in sources:
		for container: Node in root.find_children(str(source[0]), "", true, false):
			_collect(container, int(source[1]), cells)
	var exclusions: Array = []
	var scenery := field.get_node_or_null("Scenery")
	if scenery != null:
		exclusions = scenery.get_meta("grass_exclusions", []).duplicate()
	if light_data.get("ok", false):
		exclusions.append_array(NearGrass.light_exclusions(light_data.lights))
	var bands: Array = []
	for i in BANDS.size():
		bands.append([])
	for key: Vector3i in cells:
		var entry: Array = cells[key]
		var at: Vector3 = entry[0] / float(entry[1])
		var flat := Vector2(at.x, at.z).length()
		if flat < PILOT_CLEAR_M or flat > BANDS[-1]:
			continue
		if key.x in [Kind.MEADOW, Kind.REEDS] and not field_data.is_empty() \
				and not NearGrass.accepts(-at.z, at.x, field_data, exclusions):
			continue
		for band in BANDS.size():
			if flat <= BANDS[band]:
				# A stable order independent of dictionary order: hash of the cell.
				bands[band].append([hash(key), at, key.x])
				break
	var out := PackedFloat64Array()
	for band in BANDS.size():
		var list: Array = bands[band]
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for i in mini(int(QUOTA[band]), list.size()):
			if out.size() / 5 >= max_sites:
				break
			var at: Vector3 = list[i][1]
			var kind: int = list[i][2]
			out.append_array([at.x, at.y, at.z, float(RADIUS[kind]), float(kind)])
	return out


static func _collect(container: Node, kind: int, cells: Dictionary) -> void:
	var nodes: Array = [container]
	nodes.append_array(container.find_children("*", "GeometryInstance3D", true, false))
	for node: Node in nodes:
		if node is MultiMeshInstance3D:
			var batch := node as MultiMeshInstance3D
			if batch.multimesh == null or not batch.is_visible_in_tree():
				continue
			var actual := kind
			if container.name == "ImportedVegetationBatches" and StaticCasters.vegetation_class_reason(batch) != "":
				continue # ground cover and impostors are not tree crowns
			var mm := batch.multimesh
			var count := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
			var samples := mini(count, SAMPLES_PER_BATCH)
			var placement := batch.global_transform
			for i in samples:
				@warning_ignore("integer_division")
				var index := i if count == samples else i * count / samples
				_add(cells, actual, placement * mm.get_instance_transform(index).origin)
		elif node is MeshInstance3D and node != container and (node as MeshInstance3D).is_visible_in_tree():
			_add(cells, kind, (node as MeshInstance3D).global_position)


static func _add(cells: Dictionary, kind: int, at: Vector3) -> void:
	if not at.is_finite():
		return
	var size: float = CELL[kind]
	var key := Vector3i(kind, floori(at.x / size), floori(at.z / size))
	if cells.has(key):
		var entry: Array = cells[key]
		entry[0] += at
		entry[1] += 1
	else:
		cells[key] = [at, 1]


func _build_draw() -> void:
	Exposure.register() # the shader reads world_exposure and aircraft_reduced_flashes: register before it compiles
	LightingPolicy.register()
	_bugs = MultiMeshInstance3D.new()
	_bugs.name = "Lanterns"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = _capacity
	mm.visible_instance_count = 0
	_bugs.multimesh = mm
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"radiance", intensity_cd / (pow(LANTERN_M * 0.5, 2.0) * _conversion))
	_material.set_shader_parameter(&"size_m", LANTERN_M)
	_material.set_shader_parameter(&"male_color", MALE_COLOR)
	_material.set_shader_parameter(&"female_color", FEMALE_COLOR)
	_bugs.material_override = _material
	_bugs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bugs.extra_cull_margin = 1.0
	_bugs.hide()
	add_child(_bugs)


func _build_lights() -> void:
	for i in LIGHT_POOL:
		var light := OmniLight3D.new()
		light.name = "FireflyLight%d" % i
		light.set_meta("role", "firefly")
		light.omni_range = LIGHT_RANGE_M
		LampTable.lamp("firefly").apply_falloff(light)
		light.light_size = LANTERN_M
		light.shadow_enabled = false # the ray-tracing lane traces it; raster keeps it shadowless
		light.light_energy = 0.0
		light.visible = false
		add_child(light)
		_lights.append(light)


## Per presented frame. `sim_time_s` is the presented simulation time; `lighting` and `sky_config` are the
## flight's lighting and sky settings (sun elevation and rain preset).
func present(camera: Camera3D, sim_time_s: float, lighting: Dictionary, sky_config: Dictionary) -> void:
	if _native == null or not is_instance_valid(camera) or not is_finite(sim_time_s):
		_hide()
		return
	var ticks := sim_time_s * HZ
	var tick := floori(ticks)
	var eye := camera.global_position
	var elevation := sun_elevation(lighting, World.visual_state())
	var rain := Rain.rate_for_preset(str(sky_config.get("preset", "classic")))
	var frame: PackedFloat64Array = _native.evaluate(tick, ticks - tick, eye, elevation, ShaderClock.last_wind, rain,
		LightingPolicy.reduced_flashes)
	var count := int(frame[0]) if frame.size() >= 2 else 0
	if _trace and floori(sim_time_s) != _traced_second:
		# Developer aid (with --fireflies-sites): once per simulated second, what the population returned.
		_traced_second = floori(sim_time_s)
		print("fireflies frame t=%.3f elevation=%.2f wind=%s rain=%.2f count=%d activity=%.3f" % [sim_time_s,
			elevation, str(ShaderClock.last_wind), rain, count, frame[1] if frame.size() >= 2 else -1.0])
	if count <= 0 or frame.size() < 2 + count * 6:
		_hide()
		return
	var environment := camera.environment if camera.environment != null else camera.get_world_3d().environment
	_material.set_shader_parameter(&"haze_density",
		environment.fog_density if environment != null and environment.fog_enabled else 0.0)
	var mm := _bugs.multimesh
	var drawn := 0
	var lent := 0
	for i in count:
		var k := 2 + i * 6
		var at := Vector3(frame[k], frame[k + 1], frame[k + 2])
		var strength := frame[k + 3]
		var female := frame[k + 4] > 0.5
		if lent < LIGHT_POOL and frame[k + 5] <= LIGHT_RADIUS_M:
			var light := _lights[lent]
			light.global_position = at
			light.light_energy = intensity_cd / _conversion * strength
			light.light_color = FEMALE_COLOR if female else MALE_COLOR
			light.visible = true
			lent += 1
		if not camera.is_position_in_frustum(at):
			continue
		mm.set_instance_transform(drawn, Transform3D(Basis.IDENTITY, at))
		mm.set_instance_custom_data(drawn, Color(strength, float(female), 0.0, 0.0))
		drawn += 1
	for i in range(lent, LIGHT_POOL):
		_lights[i].visible = false
		_lights[i].light_energy = 0.0
	mm.visible_instance_count = drawn
	_bugs.visible = drawn > 0
	lit = count
	lights_lent = lent


## The true solar elevation (deg): fixed-time lighting carries it separately from its clamped light; a flowing sky
## gives it through the visual sun direction (as scenery/ambient_sky.gd reads it).
static func sun_elevation(lighting: Dictionary, visual: Dictionary) -> float:
	if not lighting.has("solar"):
		var sun: Vector3 = visual.get("sun_dir", Vector3.ZERO)
		if sun.is_finite() and sun.length_squared() > 0.0:
			return rad_to_deg(asin(clampf(sun.normalized().y, -1.0, 1.0)))
	return World.aircraft_sun_elevation(lighting)


func _hide() -> void:
	lit = 0
	lights_lent = 0
	if _bugs != null:
		_bugs.multimesh.visible_instance_count = 0
		_bugs.hide()
	for light in _lights:
		light.visible = false
		light.light_energy = 0.0
