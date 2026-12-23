## The permanent log pit stays in the field. One optional batch draws flames and sparks.
extends Node3D

const ShaderClock := preload("res://render/shader_clock.gd")
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")
const BASE_SCENE: PackedScene = preload("res://assets/landscape/night-lighting/campfire-pit.glb")
const SPILL_SHADER: Shader = preload("res://render/world/campfire_spill.gdshader")
const FUEL_SHADER: Shader = preload("res://render/world/campfire_fuel.gdshader")
const FLAME_SHADER: Shader = preload("res://render/world/campfire_flame.gdshader")

const VISUAL_SCALE := 3.6
const FLAME_SPRITE_COUNT := 5
const EMBER_COUNT := 8
const PARTICLE_COUNT := FLAME_SPRITE_COUNT + EMBER_COUNT
const OMNI_RANGE_M := 4.2
## Centre of the luminous column above the 0.39 m log pile.
const OMNI_BASE_POSITION := Vector3(0.0, 0.62, 0.0)
const OMNI_WOBBLE_M := 0.02 # per axis; at most 3.5 cm in total.
const FLICKER_AMPLITUDE := 0.15 # relative energy swing; occasional dips add up to FLICKER_DIP_DEPTH below.
const FLICKER_DIP_DEPTH := 0.2
const FLICKER_MIN := 1.0 - FLICKER_AMPLITUDE - FLICKER_DIP_DEPTH
const FLICKER_MAX := 1.0 + FLICKER_AMPLITUDE
const OMNI_COLOR_DIM := Color("#ff8040") # dimmer flame, redder
const OMNI_COLOR_BRIGHT := Color("#ffa166")
const LIGHTS_ON_ELEVATION_DEG := 3.0
const FULL_NIGHT_ELEVATION_DEG := -4.0

var _scaled_visuals: Node3D
var _particles: MultiMeshInstance3D
var _material: ShaderMaterial
var _fuel: Array[MeshInstance3D] = []
var _original_materials: Array[Material] = []
var _fuel_materials: Array[ShaderMaterial] = []
var _spill: MeshInstance3D
var _spill_material: ShaderMaterial
var _firelight: OmniLight3D
var _lamp := LampTable.lamp("campfire")
var _environment: Environment
var _enabled := false
var _local_gain := 1.0
var _heat := 1.0
var _clock_s := 0.0
var _wind := Vector3.ZERO
## Scene-owned effect nodes are written through configure(), set_enabled() and update_visual().
## Cache the inputs actually consumed by each group; the live Environment remains externally mutable.
var _visual_cache_valid := false
var _presented_clock := 0.0
var _presented_wind := Vector3.ZERO
var _presented_exposure := 0.0
var _presented_dusk := 0.0
var _presented_gain := 0.0
var _lighting_revision := -1


## Defer loading the atlas and allocating the GPU batch until first ignition.
static func build() -> Node3D:
	var script: GDScript = load("res://render/world/campfire.gd")
	var campfire: Node3D = script.new()
	campfire.name = "Campfire"
	campfire.call("_build_nodes")
	return campfire


func _enter_tree() -> void:
	add_to_group("scene_light_consumers")


func _build_nodes() -> void:
	set_process(false)
	_scaled_visuals = Node3D.new()
	_scaled_visuals.name = "ScaledVisuals"
	_scaled_visuals.scale = Vector3.ONE * VISUAL_SCALE
	add_child(_scaled_visuals)
	var base := BASE_SCENE.instantiate() as Node3D
	if base == null:
		push_error("Campfire: could not instantiate selected Kenney campfire base")
	else:
		base.name = "CampfireBase"
		_scaled_visuals.add_child(base)
	_build_light()
	set_enabled(false)


func _build_particles() -> void:
	ShaderClock.register()
	for mesh: MeshInstance3D in _scaled_visuals.find_children("*", "MeshInstance3D", true, false):
		var fuel := ShaderMaterial.new()
		fuel.shader = FUEL_SHADER
		fuel.set_shader_parameter("visual_scale", VISUAL_SCALE)
		fuel.set_shader_parameter("wood", mesh.name == &"wood")
		_fuel.append(mesh)
		_original_materials.append(mesh.material_override)
		_fuel_materials.append(fuel)
	_material = ShaderMaterial.new()
	_material.shader = FLAME_SHADER
	_material.set_shader_parameter("flame_atlas", load("res://assets/landscape/night-lighting/flames-8x10.png"))
	_material.set_shader_parameter("flame_count", FLAME_SPRITE_COUNT)
	var quad := QuadMesh.new()
	quad.material = _material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = quad
	batch.instance_count = PARTICLE_COUNT
	for i in PARTICLE_COUNT:
		var root := Vector3.ZERO
		if i < FLAME_SPRITE_COUNT:
			var angle := TAU * float(i) / FLAME_SPRITE_COUNT
			var radius := 0.0 if i == 0 else 0.145
			root = Vector3(cos(angle) * radius, 0.24, sin(angle) * radius)
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, root))
	# Include shader displacement at full wind, including the last visible spark.
	batch.custom_aabb = AABB(Vector3(-1.4, 0.0, -1.4), Vector3(2.8, 1.8, 2.8))
	_particles = MultiMeshInstance3D.new()
	_particles.name = "FlamesAndSparks"
	_particles.multimesh = batch
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_particles)


func _build_light() -> void:
	_firelight = OmniLight3D.new()
	_firelight.name = "WarmFireLight"
	_firelight.light_color = Color("#ff9559")
	_firelight.light_energy = 0.0
	_firelight.omni_range = OMNI_RANGE_M
	_lamp.apply_falloff(_firelight)
	_firelight.shadow_enabled = false
	_firelight.position = OMNI_BASE_POSITION
	add_child(_firelight)


## The default installation sits on level turf. Keep the patch just above it,
## below the logs, with enough margin for the wind-displaced source.
func _build_spill() -> void:
	_spill_material = ShaderMaterial.new()
	_spill_material.shader = SPILL_SHADER
	_spill_material.set_shader_parameter("turf", load("res://assets/landscape/rc-ground/grass-albedo.jpg"))
	var patch := PlaneMesh.new()
	patch.size = Vector2(6.4, 6.4)
	patch.material = _spill_material
	_spill = MeshInstance3D.new()
	_spill.name = "FirelightOnTurf"
	_spill.mesh = patch
	_spill.position.y = 0.004
	_spill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spill)


## The base stays visible when the fire and both spill paths are off.
func configure(enabled: bool, environment: Environment, local_gain: float) -> void:
	_environment = environment
	_local_gain = clampf(local_gain, 0.0, 1000.0)
	set_enabled(enabled)


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	_visual_cache_valid = false
	if enabled and _particles == null:
		_build_particles()
	if _particles != null:
		_particles.visible = enabled
		for i in _fuel.size():
			_fuel[i].material_override = _fuel_materials[i] if enabled else _original_materials[i]
	if enabled:
		update_visual(_clock_s, _wind)
	else:
		if _spill != null:
			_spill.visible = false
		_firelight.visible = false
		_firelight.light_energy = 0.0


## World.update supplies the same clock to ShaderClock and this light. Particle
## motion is evaluated in the vertex shader even when the light budget is zero.
func update_visual(clock_s: float, wind: Vector3 = Vector3.ZERO) -> void:
	if not is_finite(clock_s):
		return
	_clock_s = clock_s
	_wind = wind
	if not _enabled:
		return
	var horizontal := Vector3(wind.x, 0.0, wind.z).limit_length(14.0) if wind.is_finite() else Vector3.ZERO
	var exposure := _current_exposure()
	var dusk := _dusk_factor()
	var wind_changed := not _visual_cache_valid or horizontal != _presented_wind
	var exposure_changed := not _visual_cache_valid or exposure != _presented_exposure
	var clock_changed := not _visual_cache_valid or _clock_s != _presented_clock
	if wind_changed:
		_material.set_shader_parameter("wind_mps", horizontal)
	if exposure_changed:
		_material.set_shader_parameter("exposure_value", exposure)
		for fuel in _fuel_materials:
			fuel.set_shader_parameter("exposure_value", exposure)
	if clock_changed:
		_heat = flicker_factor(_clock_s)
		_material.set_shader_parameter("heat", _heat)
		for fuel in _fuel_materials:
			fuel.set_shader_parameter("heat", _heat)
	if clock_changed or wind_changed or exposure_changed or dusk != _presented_dusk \
			or _local_gain != _presented_gain or _lighting_revision != ScenePolicy.revision:
		_update_light(exposure, dusk, horizontal)
	_presented_clock = _clock_s
	_presented_wind = horizontal
	_presented_exposure = exposure
	_presented_dusk = dusk
	_presented_gain = _local_gain
	_visual_cache_valid = true


func particle_count() -> int:
	return PARTICLE_COUNT


func refresh_scene_lights() -> void:
	if _enabled:
		_lighting_revision = -1
		update_visual(_clock_s, _wind)


func _update_light(exposure: float, dusk: float, horizontal: Vector3) -> void:
	if _firelight == null:
		return
	_lighting_revision = ScenePolicy.revision
	var direct := ScenePolicy.level == 0 or ScenePolicy.level >= 4
	var energy := _lamp.energy(exposure, _local_gain) * dusk * _heat
	var active := energy > 0.0
	_firelight.visible = direct and active
	_firelight.light_energy = energy if direct else 0.0
	if not direct and active and _spill == null:
		_build_spill()
	if _spill != null:
		_spill.visible = not direct and active
	if not active:
		return
	var warmth := clampf((_heat - FLICKER_MIN) / (FLICKER_MAX - FLICKER_MIN), 0.0, 1.0)
	var color := OMNI_COLOR_DIM.lerp(OMNI_COLOR_BRIGHT, warmth)
	var source := OMNI_BASE_POSITION + horizontal * 0.012 + Vector3(
		_flicker_noise(_clock_s, 11.0), 0.6 * _flicker_noise(_clock_s, 12.0), _flicker_noise(_clock_s, 13.0)) * OMNI_WOBBLE_M
	if direct:
		_firelight.light_color = color
		_firelight.position = source
	else:
		var linear := color.srgb_to_linear()
		_spill_material.set_shader_parameter("energy_rgb", Vector3(linear.r, linear.g, linear.b) * energy)
		_spill_material.set_shader_parameter("light_position", source)


## Irregular but deterministic energy factor from the presentation clock alone: incommensurate sines plus rare deep dips.
static func flicker_factor(clock_s: float) -> float:
	var dip := maxf(_flicker_noise(clock_s, 7.0) - 0.3, 0.0) / 0.7
	return 1.0 + FLICKER_AMPLITUDE * _flicker_noise(clock_s, 0.0) - FLICKER_DIP_DEPTH * dip * dip


## Sum of three sines with unrelated frequencies and phases per channel `k`; result in [-1, 1].
static func _flicker_noise(t: float, k: float) -> float:
	return (sin(t * (2.17 + 0.311 * k) + 1.3 * k) + 0.7 * sin(t * (4.83 + 0.537 * k) + 2.1 * k)
		+ 0.4 * sin(t * (9.41 + 0.773 * k) + 0.7 * k)) / 2.1


func _current_exposure() -> float:
	return maxf(float(_environment.tonemap_exposure) if _environment != null else 1.0, 0.001)


func _dusk_factor() -> float:
	if _environment == null or _environment.sky == null:
		return 1.0
	var material := _environment.sky.sky_material as ShaderMaterial
	if material == null:
		return 1.0
	var direction_value: Variant = material.get_shader_parameter("disc_dir")
	if not direction_value is Vector3:
		direction_value = material.get_shader_parameter("sun_dir")
	if not direction_value is Vector3:
		return 1.0
	var direction: Vector3 = (direction_value as Vector3).normalized()
	var elevation_deg := rad_to_deg(asin(clampf(direction.y, -1.0, 1.0)))
	var transition := clampf((LIGHTS_ON_ELEVATION_DEG - elevation_deg) /
		(LIGHTS_ON_ELEVATION_DEG - FULL_NIGHT_ELEVATION_DEG), 0.0, 1.0)
	return transition * transition * (3.0 - 2.0 * transition)
