## CR-03a/19a/22a. Bounded, disposable crash presentation.
## The simulation never reads these particles, marks or fragment transforms.
extends Node3D

const MAX_MARKS := 16
const MAX_DECALS := 8 # Godot 4.8 Compatibility limit per receiving geometry instance.
const Ground := preload("res://render/ground.gd")
const Exposure := preload("res://render/world/exposure.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")
const FLAME_SHADER := preload("res://render/crash/flame.gdshader")
const DECAL_GROUP := &"openrc_crash_ground_decals"
const MAX_SPLINTERS := 160
# CR-03b: surfaces that throw no dust (hard paving, structures); sparks need a metal part sliding fast on one.
# GP-07d: the field's "runway" is a mown grass strip (DECISIONS 2026-10-06, surface_friction.json), so it throws
# grass like the mown field; a paved runway would be its own surface type.
const HARD_SURFACES := ["asphalt", "concrete", "building", "vehicle", "lamp"]
const SPARK_SLIDE_MPS := 10.0
const METAL_GROUPS := ["engine", "propeller"]
# Cut grass and turf, bare soil, and bark. Alpha ramps keep the existing fade shape.
const DUST_COLORS := {
	"grass": [Color(0.30, 0.36, 0.16), Color(0.36, 0.30, 0.18)],
	"soil": [Color(0.38, 0.30, 0.20), Color(0.46, 0.40, 0.30)],
	"bark": [Color(0.24, 0.17, 0.10), Color(0.32, 0.25, 0.17)],
	"leaves": [Color(0.20, 0.32, 0.12), Color(0.28, 0.36, 0.16)],
}
const DEFAULT_DEBRIS := [Color(0.62, 0.40, 0.19)]
const RAW_EDGES := {
	"wood": [Color(0.92, 0.78, 0.53), Color(0.72, 0.48, 0.25)],
	"foam": [Color(0.91, 0.91, 0.86), Color(0.77, 0.78, 0.74)],
	"composite": [Color(0.14, 0.15, 0.16), Color(0.34, 0.35, 0.36)],
}
const GOUGE := Color(0.36, 0.23, 0.12, 0.80)
const RUBBER := Color(0.075, 0.071, 0.068, 0.64)
const SCORCH := Color(0.035, 0.029, 0.025, 0.92)
static var _furrow: ImageTexture
## CR-03b: ejecta fall by material: turf clods, soil and bark drop back; leaves drift (m/s², downward).
const EJECTA_FALL := {"grass": 4.0, "soil": 4.0, "bark": 4.0, "leaves": 0.8}
# CR-22b (research.md): burn rates and venting timing are presentation estimates, not measurements.
const KEROSENE_BURN_KG_S := 0.035
const GASOLINE_BURN_KG_S := 0.05
const KEROSENE_FIRE_MAX_S := 50.0
const GASOLINE_FIRE_MAX_S := 40.0
const VENT_DELAY_MAX_S := 30.0
const VENT_DELAY_MIN_S := 5.0
const VENT_DURATION_S := 20.0
const FLARE_S := 3.0
const FLARE_MIN_SEVERITY := 0.8
const CENTRAL_GROUPS := ["fuselage", "engine", "propeller"]
# CR-22d: ignition flash when a fuel fire starts. Roberts (1981) fireball correlations, D = 5.8·M^(1/3) m and
# t = 0.45·M^(1/3) s, applied to an estimated atomised share of the fuel; a minimum duration keeps it perceptible.
const FLASH_ATOMISED_FRACTION := 0.01
const FLASH_MIN_S := 0.35
const FLASH_MAX_RADIUS_M := 1.2
# LGT-03/11: light cast by the fire (data/lighting/lamps.json). A pilot's eye would adapt to a fire this close, but the
# exposure does not see crash fires until LGT-13. Until then the shared pool limit keeps them from whitening a night field.
static var fire_lamp := LampTable.lamp("crash_fire")
static var flash_lamp := LampTable.lamp("crash_flash")
## The smallest pool worth lighting, as a share of sunlit ground. By day the fire adds 0.3% and the flash 1%: nobody
## can see it, yet the first lamp on each material makes Compatibility compile a shader (4 s in all on a UHD 630).
const LIGHT_MIN_POOL := 0.03
var vent: CPUParticles3D # CR-22b: grey-white smoke from a damaged LiPo pack
var _vent_start_s := INF
var _vent_end_s := -INF
var _flare_end_s := -INF
var fireball: CPUParticles3D # CR-22d
var _flash_end_s := -INF
var _flash_s := 0.0
var debris_colors: Array = DEFAULT_DEBRIS.duplicate()
var construction := ""
var chip_size := Vector3(0.018, 0.008, 0.11)
var chip_limit := MAX_SPLINTERS
var dust_size_limit := 0.42
var _chip_material := ""
var _chip_wind := Vector3.ZERO
var _ground_slope := Vector3.ZERO
var _ground_hit := false
var _scorched := false
var _next_puff_s := 0.0
var emitters: Array[CPUParticles3D] = []
var dust: CPUParticles3D
var smoke: CPUParticles3D
var flame: CPUParticles3D
var sparks: CPUParticles3D
var touch_dust: CPUParticles3D # E3d1: small puff for a soft hull contact that continues the flight
var blade_chips: CPUParticles3D # E3d2: fragments of propeller blades after a prop strike
var light: OmniLight3D
var marks: Array[MeshInstance3D] = []
var mark_decals: Array[Decal] = []
## Read-only [height_up, dh/dnorth, dh/deast] provider, set by the presentation owner.
var ground_sampler: Callable
var fragments: MultiMeshInstance3D
var _positions := PackedVector3Array()
var _velocities := PackedVector3Array()
var _rotations := PackedVector3Array()
var _spins := PackedVector3Array()
var _sizes := PackedVector3Array()
var _rng := RandomNumberGenerator.new()
var _age := 0.0
var _fire_duration := 0.0
var _active := false
var _paused := false
var _mark_index := 0
var _fragment_count := 0
# The render slots never move. Only the indices of chips still flying are compacted.
var _moving_chips := PackedInt32Array()
var _moving_count := 0
var _fragments_settled := true
var _origin := Vector3.ZERO
## CR-AUD-05: render height of the supporting ground under the impact (sampled, else the field datum 0).
var _ground_y := 0.0
var last_update_usec := 0
## CR-AUD-12: event age consumes the whole supplied time (like the wreck clock); only the chip integration is
## subdivided, at most MAX_MOTION_SUBSTEPS steps of MAX_MOTION_STEP_S per update. Beyond that budget the motion
## remainder is dropped (bounded catch-up), never the age.
const MAX_MOTION_STEP_S := 0.05
const MAX_MOTION_SUBSTEPS := 8
## CR-AUD-05: an impact this far above its supporting ground leaves no ground gouge at the impact point.
const GROUND_MARK_MAX_HEIGHT_M := 0.75


## A numeric 4.8 version is insufficient: some development builds expose
## Decal but their active renderer returns an invalid decal RID.
static func supports_decals() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var probe := RenderingServer.decal_create()
	if not probe.is_valid():
		return false
	RenderingServer.free_rid(probe)
	return true


func prepare(use_generic_splinters := true, thermal := true) -> void:
	if not emitters.is_empty():
		return
	_rng.seed = 220031
	var puff: Texture2D = load("res://assets/crash/smoke.png")
	dust = _particles(160, 2.2, puff, false)
	dust.one_shot = true
	dust.explosiveness = 0.94
	dust.spread = 82.0
	dust.initial_velocity_min = 1.5
	dust.initial_velocity_max = 6.0
	dust.gravity = Vector3(0, -0.6, 0)
	dust.scale_amount_min = 0.15
	dust.scale_amount_max = 0.55
	dust.scale_amount_curve = _curve([Vector2(0, 0.45), Vector2(0.16, 1.15), Vector2(0.5, 1.65), Vector2(1, 2.0)])
	dust.color_ramp = _gradient([Color(0.36,0.28,0.17,0), Color(0.38,0.30,0.20,0.65), Color(0.46,0.40,0.30,0)], [0.0,0.08,1.0])
	if thermal:
		_build_flame(puff)
	sparks = _particles(96, 0.65, null, true, 3)
	sparks.one_shot = true
	sparks.explosiveness = 0.98
	sparks.spread = 78.0
	sparks.initial_velocity_min = 2.0
	sparks.initial_velocity_max = 12.0
	sparks.gravity = Vector3(0, -9.81, 0)
	sparks.scale_amount_min = 0.015
	sparks.scale_amount_max = 0.035
	sparks.color_ramp = _gradient([Color(1,0.95,0.7,1),Color(1,0.22,0.025,0)], [0.0,1.0])
	if thermal:
		_build_vent_and_flash(puff)
	blade_chips = _particles(12, 1.6, null, false, 6)
	blade_chips.one_shot = true
	blade_chips.explosiveness = 1.0
	blade_chips.spread = 55.0
	blade_chips.initial_velocity_min = 3.0
	blade_chips.initial_velocity_max = 9.0
	blade_chips.gravity = Vector3(0, -9.81, 0)
	blade_chips.angular_velocity_min = -720.0
	blade_chips.angular_velocity_max = 720.0
	blade_chips.scale_amount_min = 1.0
	blade_chips.scale_amount_max = 1.0
	var shard := BoxMesh.new()
	shard.size = Vector3(0.012, 0.004, 0.06)
	var shard_material := StandardMaterial3D.new()
	shard_material.albedo_color = Color(0.08, 0.08, 0.08)
	shard_material.roughness = 0.6
	shard.material = shard_material
	blade_chips.mesh = shard
	_build_touch_dust(puff)
	touch_dust.color_ramp = dust.color_ramp
	if thermal:
		_build_light()
	_build_marks()
	if use_generic_splinters:
		_build_splinters()
	reset()

func _build_flame(puff: Texture2D) -> void:
	smoke = _particles(180, 6.0, puff, false)
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 2.4
	smoke.spread = 15.0
	smoke.gravity = Vector3(0, 0.35, 0)
	smoke.scale_amount_min = 0.3
	smoke.scale_amount_max = 0.8
	smoke.scale_amount_curve = _curve([Vector2(0,0.50),Vector2(0.12,1.45),Vector2(0.5,1.9),Vector2(1,3.2)])
	smoke.color_ramp = _gradient([Color(0.045,0.038,0.03,0),Color(0.05,0.045,0.04,0.87),Color(0.16,0.15,0.14,0.62),Color(0.3,0.29,0.28,0)], [0.0,0.04,0.45,1.0])
	flame = _particles(120, 0.85, load("res://assets/crash/flame.png"), true)
	# A shallow burning pool with tapered tongues. The separate ignition
	# flash remains spherical. Reuse the same cards and particle budget.
	flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	(flame.mesh as QuadMesh).size = Vector2(0.72, 1.4)
	flame.initial_velocity_min = 0.85
	flame.initial_velocity_max = 2.6
	flame.spread = 12.0
	flame.gravity = Vector3(0, 1.0, 0)
	flame.scale_amount_min = 0.28
	flame.scale_amount_max = 0.7
	flame.scale_amount_curve = _curve([Vector2(0,0.65),Vector2(0.22,1),Vector2(0.62,0.5),Vector2(1,0.05)])
	flame.color_ramp = _gradient([Color(1,0.92,0.62,0),Color(1,0.77,0.26,0.95),Color(1,0.25,0.025,0.55),Color(0.2,0.025,0.01,0)], [0.0,0.08,0.4,0.82])


func _build_vent_and_flash(puff: Texture2D) -> void:
	vent = _particles(96, 5.0, puff, false)
	fireball = _particles(12, 0.6, load("res://assets/crash/flame.png"), true)
	fireball.one_shot = true
	fireball.explosiveness = 1.0
	fireball.spread = 180.0
	fireball.initial_velocity_min = 0.3
	fireball.initial_velocity_max = 1.2
	fireball.gravity = Vector3(0, 2.0, 0)
	fireball.scale_amount_curve = _curve([Vector2(0,0.4),Vector2(0.3,1.0),Vector2(1,0.2)])
	fireball.color_ramp = _gradient([Color(1,1,0.9,1.0),Color(1,0.85,0.45,1.0),Color(1,0.4,0.08,0.8),Color(0.2,0.06,0.02,0)], [0.0,0.15,0.55,1.0])
	# The flash is light from burning fuel: draw it after the dust thrown at the same instant, not under it.
	(fireball.mesh as QuadMesh).material.render_priority = 2
	vent.initial_velocity_min = 0.4
	vent.initial_velocity_max = 1.2
	vent.spread = 12.0
	vent.gravity = Vector3(0, 0.5, 0)
	vent.scale_amount_min = 0.15
	vent.scale_amount_max = 0.4
	vent.scale_amount_curve = _curve([Vector2(0,0.4),Vector2(0.5,1.6),Vector2(1,2.6)])
	vent.color_ramp = _gradient([Color(0.85,0.85,0.82,0),Color(0.82,0.82,0.80,0.7),Color(0.70,0.70,0.68,0)], [0.0,0.1,1.0])


func _build_light() -> void:
	light = OmniLight3D.new()
	light.light_color = Color(1,0.28,0.05)
	light.omni_range = 7.0
	fire_lamp.apply_falloff(light)
	light.shadow_enabled = false
	light.visible = false
	add_child(light)


## Stable streams keep the debris identical when thermal emitters are omitted.
func _particles(count: int, lifetime_s: float, texture: Texture2D, hot: bool, seed_slot := -1) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = count
	p.lifetime = lifetime_s
	p.local_coords = false
	# Alpha particle cards must not cast opaque quad silhouettes on the field.
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.direction = Vector3.UP
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25
	p.angular_velocity_min = -35.0
	p.angular_velocity_max = 35.0
	p.use_fixed_seed = true
	p.seed = 6300 + (emitters.size() if seed_slot < 0 else seed_slot)
	var material: Material = _flame_material(texture) if hot else _dust_material(texture)
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	mesh.material = material
	p.mesh = mesh
	add_child(p)
	emitters.append(p)
	return p

## LGT-03: dust and smoke only reflect light. Unshaded, their fixed colour becomes white at a night exposure.
static func _dust_material(texture: Texture2D) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.albedo_texture = texture
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.backlight_enabled = true
	material.backlight = Color(0.45, 0.45, 0.45)
	return material


static func _flame_material(texture: Texture2D) -> ShaderMaterial:
	Exposure.register()
	var material := ShaderMaterial.new()
	material.shader = FLAME_SHADER
	if texture != null:
		material.set_shader_parameter("flame", texture)
	return material


## Light energy of a source of `candela`, held below `on_screen` at the present exposure.
func _gradient(colors: Array, offsets: Array) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	g.offsets = PackedFloat32Array(offsets)
	return g

func _curve(points: Array) -> Curve:
	var curve := Curve.new()
	curve.max_value = 4
	for point: Vector2 in points:
		curve.add_point(point)
	return curve

## Streaks run down the long axis of the mark. A ragged rim of disturbed
## grass surrounds denser exposed soil. Both rendering paths share one mask.
static func _furrow_texture() -> ImageTexture:
	if _furrow != null:
		return _furrow
	var image := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	var grain := RandomNumberGenerator.new()
	grain.seed = 10349
	for x in image.get_width():
		var u := (x + 0.5) / 32.0 - 1.0
		var streak := grain.randf_range(0.58, 1.0)
		var length := grain.randf_range(0.74, 1.0)
		for y in image.get_height():
			var v := (y + 0.5) / 64.0 - 1.0
			var distance := u * u + v * v / length
			var rim := smoothstep(0.12, 0.65, distance)
			var alpha := 1.0 - smoothstep(0.36, 1.0, distance + rim * grain.randf_range(-0.03, 0.23))
			var value := lerpf(0.56, 1.0, rim) * grain.randf_range(0.78, 1.0)
			image.set_pixel(x, y, Color(value, value, value, alpha * lerpf(1.0, streak, rim)))
	image.generate_mipmaps()
	_furrow = ImageTexture.create_from_image(image)
	return _furrow


## One compressed patch and one short puff. No fire, wreck debris or audio pool.
func prepare_touch() -> void:
	if not emitters.is_empty(): return
	_build_touch_dust(load("res://assets/crash/smoke.png"))
	_build_marks(1)
	reset()


func _build_touch_dust(puff: Texture2D) -> void:
	touch_dust = _particles(24, 1.2, puff, false, 7 if dust != null else 0)
	touch_dust.one_shot = true
	touch_dust.explosiveness = 0.9
	touch_dust.spread = 35.0
	touch_dust.initial_velocity_min = 0.3
	touch_dust.gravity = Vector3(0, -0.8, 0)
	touch_dust.scale_amount_min = 0.08
	touch_dust.scale_amount_max = 0.25
	touch_dust.emission_sphere_radius = 0.05


func _build_marks(count := MAX_MARKS) -> void:
	for i in count:
		var mark := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * 2
		mark.mesh = plane
		var mat := StandardMaterial3D.new()
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = _furrow_texture()
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mark.material_override = mat
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.visible = false
		add_child(mark)
		marks.append(mark)
	# Reserve a world-wide bounded pool. Other effects in this world retain their planes.
	# Unsupported renderers keep the visible plane fallback.
	if not supports_decals():
		return
	var used := 0
	for existing: Node in get_tree().get_nodes_in_group(DECAL_GROUP):
		if existing is Decal and existing.get_world_3d() == get_world_3d(): used += 1
	for index in mini(count, maxi(0, MAX_DECALS - used)):
		var decal := Decal.new()
		decal.name = "GroundMark%d" % index
		decal.texture_albedo = (marks[index].material_override as StandardMaterial3D).albedo_texture
		decal.cull_mask = Ground.MARK_RECEIVER_LAYER
		decal.upper_fade = 0.0
		decal.lower_fade = 0.0
		decal.normal_fade = 0.5
		decal.visible = false
		add_child(decal)
		decal.add_to_group(DECAL_GROUP)
		mark_decals.append(decal)

func _build_splinters() -> void:
	fragments = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var shard := PrismMesh.new()
	shard.size = chip_size
	shard.left_to_right = 0.32
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.roughness = 1.0
	shard.material = mat
	mm.mesh = shard
	var capacity := clampi(chip_limit, 1, MAX_SPLINTERS)
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	fragments.multimesh = mm
	fragments.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fragments)
	_positions.resize(capacity)
	_velocities.resize(capacity)
	_rotations.resize(capacity)
	_spins.resize(capacity)
	_sizes.resize(capacity)
	_moving_chips.resize(capacity)

## `kerosene_fuel_kg` is deliberately the legacy kerosene-only scalar. Tagged liquid sources, including the accepted
## kerosene sample (CR-AUD-13), are handled by `energy_outcome()` and `apply_energy()`, which supersedes it.
func start(point: Vector3, velocity: Vector3, severity: Dictionary, kerosene_fuel_kg: float, hot_turbine: bool, wind: Vector3) -> void:
	reset()
	_active = true
	# CR-AUD-05: keep the impact's own height (a roof, tree or wall hit stays up there); never below the ground.
	_ground_y = _sample_floor(point)
	_origin = point if point.is_finite() else Vector3(0.0, _ground_y, 0.0)
	_origin.y = maxf(_origin.y, _ground_y + 0.04)
	var level := clampi(int(severity.get("class",0)),0,4)
	var power := clampf(float(severity.get("severity",0.0)),0.0,1.0)
	var radius := 0.07 + 0.43*sqrt(power)
	var surface := str(severity.get("surface",""))
	var slide := velocity.slide((Vector3.UP - _ground_slope).normalized())
	_ground_hit = level > 0 and _origin.y - _ground_y <= GROUND_MARK_MAX_HEIGHT_M \
		and severity.get("trigger", "") != "scenery" and surface != "water"
	_fire_duration = minf(KEROSENE_FIRE_MAX_S, kerosene_fuel_kg / KEROSENE_BURN_KG_S) if light != null and hot_turbine and level >= 3 and kerosene_fuel_kg > 0.0 and severity.get("tank_ruptured",false) else 0.0
	for p in emitters:
		p.position = _origin
	# CR-03b: material-driven ejecta thrown forward along the slide, never a spherical burst.
	var profile := dust_profile(surface)
	dust.direction = (slide.normalized()*0.6 + Vector3.UP*0.8).normalized() if slide.length() > 1.0 else Vector3.UP
	dust.spread = 30.0
	dust.initial_velocity_min = 0.25 + 0.7*power
	dust.initial_velocity_max = 0.9 + 3.3*sqrt(power)
	dust.emission_sphere_radius = radius * 0.65
	dust.scale_amount_min = 0.035 + 0.05*power
	dust.scale_amount_max = minf(0.10 + 0.32*sqrt(power), dust_size_limit)
	if not profile.is_empty():
		dust.color_ramp = _gradient([Color(profile[0], 0.0), Color(profile[0], 0.15 + 0.24*power),
			Color(profile[1], 0.035 + 0.055*power), Color(profile[1], 0.0)], [0.0, 0.04, 0.29, 0.72])
		dust.gravity = Vector3(0, -float(EJECTA_FALL.get(_profile_name(profile), 0.6)), 0) + wind.limit_length(8.0)*0.12
	_emit(dust, level > 0 and not profile.is_empty())
	_emit(sparks, sparks_for(level, surface, str(severity.get("component_group","")), float(severity.get("tangential_speed_mps", 0.0)), hot_turbine))
	var plume_wind := Vector3(wind.x, 0, wind.z).limit_length(8.0)
	if light != null:
		vent.gravity = Vector3(0, 0.5, 0) + wind.limit_length(10.0)*0.2
		flame.emission_box_extents = Vector3(0.10 + 0.29*power, 0.035, 0.10 + 0.29*power)
		flame.direction = (Vector3.UP + plume_wind * 0.13).normalized()
		flame.gravity = Vector3.UP + plume_wind * 0.32
		smoke.direction = (Vector3.UP + plume_wind * 0.25).normalized()
		smoke.gravity = Vector3.UP * 0.35 + plume_wind * 0.20
		_emit(flame, _fire_duration > 0)
		_emit(smoke, _fire_duration > 0)
		light.position = _origin + Vector3.UP*0.6
		light.visible = _fire_duration > 0 and shows(fire_lamp)
	if _ground_hit:
		mark(_origin, slide, radius, _fire_duration > 0, surface)
		_scorched = _fire_duration > 0
	# A local gear or canopy break need not expose the structure underneath.
	_chip_material = construction if level >= 3 or severity.get("component_group") in ["fuselage", "wing", "wingtip", "tail"] else ""
	_chip_wind = plume_wind
	_fragment_count = mini(splinter_count(level, power), clampi(chip_limit, 0, _positions.size())) if fragments != null else 0
	_moving_count = _fragment_count
	_fragments_settled = _fragment_count == 0
	if fragments != null:
		fragments.multimesh.visible_instance_count = _fragment_count
	var carry_velocity := slide.limit_length(80)
	for i in _fragment_count:
		_moving_chips[i] = i
		_positions[i] = _origin + Vector3(_rng.randf_range(-0.4,0.4),_rng.randf_range(0.0,0.35),_rng.randf_range(-0.4,0.4)) * radius
		# CR-03b: chips trail the slide; only a small spread and lift, scaled by severity, separates them.
		var carry := 0.15 + 0.05 * (i % 5)
		_velocities[i] = carry_velocity*carry + Vector3(_rng.randf_range(-1.5,1.5),_rng.randf_range(0.5,3.0),_rng.randf_range(-1.5,1.5))*(0.4 + power)
		_rotations[i] = Vector3(_rng.randf()*TAU,_rng.randf()*TAU,_rng.randf()*TAU)
		_spins[i] = Vector3(_rng.randf_range(-14,14),_rng.randf_range(-14,14),_rng.randf_range(-14,14))
		var size := _rng.randf()
		_sizes[i] = _chip_shape(i) * (0.26 + size * size)
		fragments.multimesh.set_instance_color(i, chip_color(i, hot_turbine))
		_draw_chip(i)


func _chip_shape(index: int) -> Vector3:
	if index % 3 == 1:
		return Vector3(1.8, 0.24, 0.6) # Thin painted covering.
	match _chip_material:
		"wood": return Vector3(0.55, 0.64, 0.95)
		"foam": return Vector3(1.45, 1.9, 0.37)
		"composite": return Vector3(0.8, 0.35, 0.58)
	return Vector3.ONE


func _draw_chip(index: int) -> void:
	var orientation := Basis.from_euler(_rotations[index]).scaled_local(_sizes[index])
	fragments.multimesh.set_instance_transform(index, Transform3D(orientation, _positions[index]))

## Restart only an effect that actually begins. Stopping emission lets existing particles fade;
## reset() hides the pool, so the next impact or delayed vent starts a fresh cycle.
func _emit(emitter: CPUParticles3D, enabled: bool) -> void:
	if enabled and not emitter.visible:
		emitter.visible = true
		emitter.restart()
	emitter.emitting = enabled

## CR-03b: dust colours for a ground or obstacle surface, [start, end]; empty = no dust (hard surfaces).
static func dust_profile(surface: String) -> Array:
	var s := surface.to_lower()
	if HARD_SURFACES.has(s) or s == "water":
		return []
	if s == "tree_trunk":
		return DUST_COLORS.bark
	if s == "tree_foliage":
		return DUST_COLORS.leaves
	if s in ["rough", "dirt", "parked_aircraft"]:
		return DUST_COLORS.soil
	return DUST_COLORS.grass


static func _profile_name(profile: Array) -> String:
	for name: String in DUST_COLORS:
		if DUST_COLORS[name] == profile:
			return name
	return ""


## CR-03b: sparks need metal (a hot turbine casing at C3+, or an engine/propeller part) sliding fast on a hard surface.
static func sparks_for(level: int, surface: String, component_group: String, tangential_mps: float, hot_turbine: bool) -> bool:
	if not HARD_SURFACES.has(surface.to_lower()) or level < 2:
		return false
	if hot_turbine and level >= 3:
		return true
	return METAL_GROUPS.has(component_group) and tangential_mps >= SPARK_SLIDE_MPS


## CR-03b: chips from the struck part at C2, a wreck's worth at C3/C4, scaled by severity; none below C2.
static func splinter_count(level: int, power: float) -> int:
	if level < 2:
		return 0
	if level == 2:
		return int(round(8.0 + 8.0 * clampf(power, 0.0, 1.0)))
	return mini(MAX_SPLINTERS, int(round((32 + level * 28) * (0.5 + 0.5 * clampf(power, 0.0, 1.0)))))


## CR-03b: debris takes the airframe's own covering colours (sampled once by the director); empty keeps the default.
func set_debris_colors(colors: Array) -> void:
	debris_colors = colors.duplicate() if not colors.is_empty() else DEFAULT_DEBRIS.duplicate()


## Colour of chip `index`: the airframe palette in turn; a hot turbine adds soot-dark casing pieces.
func chip_color(index: int, hot_turbine: bool) -> Color:
	if hot_turbine and index % 3 == 0:
		return Color(0.18, 0.18, 0.17)
	if RAW_EDGES.has(_chip_material) and index % 3 != 1:
		return RAW_EDGES[_chip_material][index % 2]
	return debris_colors[index % debris_colors.size()]


## Cache the local tangent just once. Hundreds of terrain queries per frame
## for small debris would dwarf the cost of the single MultiMesh.
func _sample_floor(point: Vector3) -> float:
	_ground_slope = Vector3.ZERO
	if ground_sampler.is_valid() and point.is_finite():
		var sample: PackedFloat64Array = ground_sampler.call(point)
		if sample.size() == 3 and is_finite(sample[0]):
			if is_finite(sample[1]) and is_finite(sample[2]):
				_ground_slope = Vector3(sample[2], 0, -sample[1])
			return float(sample[0])
	return 0.0


## CR-AUD-05: render height of the ground under `point` from `ground_sampler`; the field datum 0 without a valid sample.
func ground_height(point: Vector3) -> float:
	if ground_sampler.is_valid() and point.is_finite():
		var sample: PackedFloat64Array = ground_sampler.call(point)
		if sample.size() == 3 and is_finite(sample[0]):
			return float(sample[0])
	return 0.0


func mark(point: Vector3, direction: Vector3, radius: float, burned := false, surface := "grass") -> MeshInstance3D:
	# Reserve the primary gouge/scorch for the lifetime of this aftermath.
	var slot := 0 if _mark_index == 0 or marks.size() == 1 else 1+((_mark_index-1) % (marks.size()-1))
	var item := marks[slot]
	_mark_index += 1
	var height := 0.0
	var normal := Vector3.UP
	var sample_valid := not ground_sampler.is_valid()
	if ground_sampler.is_valid():
		var sample: PackedFloat64Array = ground_sampler.call(point)
		if sample.size() == 3 and is_finite(sample[0]) and is_finite(sample[1]) and is_finite(sample[2]):
			sample_valid = true
			height = sample[0]
			normal = Vector3(-sample[2], 1.0, sample[1]).normalized()
	var along := Vector3(direction.x, 0, direction.z)
	if along.length_squared() < 0.000001: along = Vector3.BACK
	along = (along - normal * along.dot(normal)).normalized()
	item.basis = Basis(normal.cross(along).normalized(), normal, along)
	item.position = Vector3(point.x, height, point.z) + normal * (0.012 + float(_mark_index % MAX_MARKS)*0.0002)
	# Vertical impact speed must not elongate a horizontal ground scuff.
	var slide_speed := Vector2(direction.x,direction.z).length()
	item.scale = Vector3(clampf(radius*0.8,0.045,1.4),1,clampf(radius+slide_speed*0.035,0.1,2.5))
	var color := RUBBER if surface in HARD_SURFACES else GOUGE
	color.a *= clampf(radius / 0.23, 0.46, 1.0)
	_tint_mark(slot, SCORCH if burned else color)
	item.visible = true
	if slot < mark_decals.size():
		var decal := mark_decals[slot]
		decal.basis = item.basis.orthonormalized()
		decal.position = Vector3(point.x, height, point.z)
		decal.size = Vector3(2 * item.scale.x, 0.5, 2 * item.scale.z)
		decal.visible = sample_valid
		item.visible = not sample_valid
	return item


func _tint_mark(slot: int, color: Color) -> void:
	(marks[slot].material_override as StandardMaterial3D).albedo_color = color
	if slot < mark_decals.size():
		mark_decals[slot].modulate = color


## E3d1: a soft hull contact that continues the flight: a scuff along the slide and a small puff thrown along it,
## sized by `strength` (0..1). Never a radial burst; the crash aftermath (start) supersedes it.
func touch(point: Vector3, velocity: Vector3, strength: float, surface := "grass") -> void:
	var level := clampf(strength, 0.0, 1.0)
	if surface == "water":
		return
	mark(point, velocity, 0.06 + 0.22 * level, false, surface)
	# CR-03b: the same surface rule as crash dust: turf, soil or nothing on paving.
	var profile := dust_profile(surface)
	if profile.is_empty():
		return
	touch_dust.color_ramp = _gradient([Color(profile[0], 0.0), Color(profile[0], 0.14 + 0.25 * level), Color(profile[1], 0.0)], [0.0, 0.1, 1.0])
	var slide := Vector3(velocity.x, 0.0, velocity.z)
	touch_dust.position = Vector3(point.x, ground_height(point) + 0.03, point.z)
	touch_dust.direction = global_basis * ((slide.normalized() * 0.8 + Vector3.UP * 0.6).normalized() if slide.length() > 0.5 else Vector3.UP)
	touch_dust.scale_amount_max = 0.09 + 0.15 * level
	touch_dust.initial_velocity_max = 0.8 + 3.0 * level
	touch_dust.visible = true
	touch_dust.restart()
	touch_dust.emitting = true


## E3d2: the blades of a turning propeller break on the ground: a burst of blade fragments thrown along the slide
## and upward, and a surface puff. The flight continues; the crash aftermath (start) supersedes it.
func prop_break(point: Vector3, velocity: Vector3, surface := "grass") -> void:
	touch(point, velocity, 0.6, surface)
	var slide := Vector3(velocity.x, 0.0, velocity.z)
	blade_chips.position = Vector3(point.x, maxf(point.y, ground_height(point) + 0.03), point.z)
	blade_chips.direction = (slide.normalized() * 0.5 + Vector3.UP).normalized() if slide.length() > 0.5 else Vector3.UP
	blade_chips.visible = true
	blade_chips.restart()
	blade_chips.emitting = true


func secondary(point: Vector3, strength: float, surface := "grass") -> void:
	if not _active or _paused or strength < 0.3 or surface == "water":
		return
	mark(point, Vector3.ZERO, 0.06 + clampf(strength, 0, 1)*0.22, false, surface)


## The wreck supplies only monitored ground slides. Stamp a narrow furrow
## on each sample and reuse the small touch emitter less frequently.
func skid(point: Vector3, velocity: Vector3, surface: String) -> void:
	if not _active or _paused or surface == "water":
		return
	var strength := clampf(velocity.length() / 32.0, 0.06, 0.55)
	if _age >= _next_puff_s:
		_next_puff_s = _age + 0.32
		touch(point, velocity, strength, surface)
	else:
		mark(point, velocity, 0.06 + 0.22 * strength, false, surface)


func update(delta: float, paused: bool) -> void:
	var began := Time.get_ticks_usec()
	if _paused != paused:
		for p in emitters:
			p.speed_scale = 0.0 if paused else 1.0
	_paused = paused
	if not _active or paused:
		last_update_usec = Time.get_ticks_usec()-began
		return
	var supplied := maxf(delta, 0.0) if is_finite(delta) else 0.0
	var previous_age := _age
	_age += supplied
	# A cold impact has no lamp or emitters to advance. Delayed battery
	# events still run even after every fragment has come to rest.
	if previous_age < maxf(maxf(_fire_duration, _flash_end_s), maxf(_vent_end_s, _flare_end_s)):
		_update_thermal()
	if previous_age < 12.0 and not _fragments_settled:
		var steps := clampi(int(ceil(supplied / MAX_MOTION_STEP_S)), 1, MAX_MOTION_SUBSTEPS)
		var dt := minf(supplied / steps, MAX_MOTION_STEP_S)
		_integrate_chips(dt, steps)
	last_update_usec = Time.get_ticks_usec()-began


## Whether the eye, adapted to the present light, can see the pool of this lamp on the ground.
static func shows(lamp: LampTable.Lamp) -> bool:
	return lamp.base * Exposure.last >= LIGHT_MIN_POOL * lamp.pool_m * lamp.pool_m * LampTable.POOL_LIMIT


func _update_thermal() -> void:
	var burning := fire_strength()
	var venting := _age >= _vent_start_s and _age < _vent_end_s
	_emit(vent, venting)
	var flaring := _age >= _vent_start_s and _age < _flare_end_s
	if flaring:
		burning = maxf(burning, 1.0)
	if burning > 0.0 and _ground_hit and not _scorched:
		_tint_mark(0, SCORCH)
		_scorched = true
	_emit(flame, burning > 0)
	_emit(smoke, burning > 0)
	light.visible = burning > 0 and shows(fire_lamp)
	# With reduced flashes the fire burns steadily and the ignition lights nothing: only its flame is drawn.
	var flicker := 1.0 if LightingPolicy.reduced_flashes else 1.0 + 0.2 * sin(_age * 19.0) + 0.15 * sin(_age * 31.0)
	light.light_energy = burning * flicker * fire_lamp.energy(Exposure.last)
	var flash := 0.0 if LightingPolicy.reduced_flashes else flash_strength()
	if flash > 0.0:
		light.visible = light.visible or shows(flash_lamp)
		light.light_energy = maxf(light.light_energy, flash * flash_lamp.energy(Exposure.last))


## Keep the same bounded ballistic steps for each chip, then publish just
## its final pose this frame. Resting chips keep their last MultiMesh slot.
func _integrate_chips(dt: float, steps: int) -> void:
	var gravity_step := Vector3.DOWN * 9.81 * dt
	var drag := exp(-dt * 0.65)
	var light_drag := exp(-dt * 2.8)
	var drift := _chip_wind * (1.0 - light_drag)
	var foam := _chip_material == "foam"
	for slot in range(_moving_count - 1, -1, -1):
		var i := _moving_chips[slot]
		var pos := _positions[i]
		var velocity := _velocities[i]
		var rotation := _rotations[i]
		var spin := _spins[i]
		var light_chip := foam or i % 3 == 1
		for step in steps:
			velocity += gravity_step
			if light_chip and velocity.y < 0.0:
				velocity = velocity * light_drag + drift
			else:
				velocity *= drag
			pos += velocity * dt
			rotation += spin * dt
			var floor_y := _ground_y + 0.012 + _ground_slope.dot(pos - _origin)
			if pos.y >= floor_y: continue
			pos.y = floor_y
			velocity.y = absf(velocity.y) * 0.2
			velocity.x *= 0.55
			velocity.z *= 0.55
			spin *= 0.35
			if velocity.length_squared() < 0.12 or spin.length_squared() < 0.002:
				velocity = Vector3.ZERO
				rotation.x = 0.0
				rotation.z = 0.0
				# Walking backwards means the swapped chip has already advanced.
				_moving_count -= 1
				_moving_chips[slot] = _moving_chips[_moving_count]
				break
		_positions[i] = pos
		_velocities[i] = velocity
		_rotations[i] = rotation
		_spins[i] = spin
		_draw_chip(i)
	_fragments_settled = _moving_count == 0


## CR-22d: 1 at ignition, fading to 0 over the flash duration; 0 when no flash.
func flash_strength() -> float:
	if not _active or _flash_s <= 0.0 or _age >= _flash_end_s:
		return 0.0
	return clampf((_flash_end_s - _age) / _flash_s, 0.0, 1.0)


func fire_strength() -> float:
	if not _active:
		return 0.0
	var flare := 1.0 if _age >= _vent_start_s and _age < _flare_end_s else 0.0
	return maxf(clampf((_fire_duration-_age)/3.0,0,1), flare)


## CR-22b: what each tagged energy source does in this crash (research.md). Pure. sources: {kind: kg};
## report: the director's crash report (class, severity, component_group, tank_ruptured).
## Returns {fire_kind, fire_s, stain, vent_delay_s (−1 = none), vent_s, flare}.
static func energy_outcome(sources: Dictionary, report: Dictionary, engine_running: bool, hot_turbine: bool) -> Dictionary:
	var level := clampi(int(report.get("class", 0)), 0, 4)
	var severity := clampf(float(report.get("severity", 0.0)), 0.0, 1.0)
	var central := CENTRAL_GROUPS.has(str(report.get("component_group", "")))
	var ruptured := bool(report.get("tank_ruptured", false))
	var out := {fire_kind = "", fire_s = 0.0, stain = false, vent_delay_s = -1.0, vent_s = 0.0, flare = false,
		flash = false, flash_radius_m = 0.0, flash_s = 0.0}
	var kerosene := float(sources.get("kerosene", 0.0))
	var gasoline := float(sources.get("gasoline", 0.0))
	var glow := float(sources.get("glow_fuel", 0.0))
	var lipo := float(sources.get("lipo", 0.0))
	if kerosene > 0.0 and hot_turbine and ruptured and level >= 3:
		out.fire_kind = "kerosene"
		out.fire_s = minf(KEROSENE_FIRE_MAX_S, kerosene / KEROSENE_BURN_KG_S)
	elif gasoline > 0.0 and engine_running and level == 4 and central:
		out.fire_kind = "gasoline"
		out.fire_s = minf(GASOLINE_FIRE_MAX_S, gasoline / GASOLINE_BURN_KG_S)
	if not out.fire_kind.is_empty():
		# A fuel fire starts with a short flash of the atomised fuel; glow and LiPo never flash (research.md).
		var atomised := FLASH_ATOMISED_FRACTION * (kerosene if out.fire_kind == "kerosene" else gasoline)
		var cube := pow(atomised, 1.0 / 3.0)
		out.flash = true
		out.flash_radius_m = minf(0.5 * 5.8 * cube, FLASH_MAX_RADIUS_M)
		out.flash_s = maxf(0.45 * cube, FLASH_MIN_S)
	if (glow > 0.0 or gasoline > 0.0 or kerosene > 0.0) and ruptured and out.fire_kind.is_empty():
		out.stain = true # methanol burns nearly invisibly; a spill shows as a dark wet stain
	if lipo > 0.0 and level >= 3 and central:
		out.vent_delay_s = lerpf(VENT_DELAY_MAX_S, VENT_DELAY_MIN_S, severity)
		out.vent_s = VENT_DURATION_S
		out.flare = level == 4 and severity >= FLARE_MIN_SEVERITY
	return out


## CR-22b: applies the energy outcome: fuel fire (gasoline or kerosene, CR-AUD-13), flash, fuel stain, LiPo venting.
func apply_energy(outcome: Dictionary) -> void:
	if light == null: return
	if not _active:
		return
	if bool(outcome.get("flash", false)):
		var radius := float(outcome.flash_radius_m)
		_flash_s = float(outcome.flash_s)
		_flash_end_s = _age + _flash_s
		fireball.position = _origin + Vector3.UP * radius * 0.6
		fireball.emission_sphere_radius = radius * 0.5
		fireball.scale_amount_min = radius * 1.8
		fireball.scale_amount_max = radius * 2.8
		fireball.lifetime = _flash_s + 0.25
		fireball.visible = true
		fireball.restart()
		fireball.emitting = true
		light.visible = shows(flash_lamp)
	# CR-AUD-13: the outcome is built from the accepted impact fuel sample, so it owns every fuel fire's duration;
	# start()'s legacy declared-kerosene scalar only stands until it arrives. No fire kind → no fire.
	var fire_kind := str(outcome.get("fire_kind", ""))
	if fire_kind == "gasoline" or fire_kind == "kerosene":
		_fire_duration = maxf(_finite_or_zero(outcome.get("fire_s", 0.0)), 0.0)
	elif outcome.has("fire_kind"):
		_fire_duration = 0.0
	if outcome.has("fire_kind"):
		_emit(flame, _fire_duration > 0.0)
		_emit(smoke, _fire_duration > 0.0)
		light.visible = _fire_duration > 0.0 and shows(fire_lamp)
		if _ground_hit and _scorched != (_fire_duration > 0.0):
			_scorched = _fire_duration > 0.0
			_tint_mark(0, SCORCH if _scorched else GOUGE)
	if _ground_hit and bool(outcome.get("stain", false)):
		var stain := mark(_origin, Vector3.ZERO, 0.7)
		_tint_mark(marks.find(stain), Color(0.05, 0.05, 0.04, 0.55))
	if float(outcome.get("vent_delay_s", -1.0)) >= 0.0:
		_vent_start_s = float(outcome.vent_delay_s)
		_vent_end_s = _vent_start_s + float(outcome.vent_s)
		_flare_end_s = _vent_start_s + FLARE_S if bool(outcome.get("flare", false)) else -INF
		vent.position = _origin + Vector3.UP * 0.1

static func _finite_or_zero(value: Variant) -> float:
	if not (value is float or value is int):
		return 0.0
	var number := float(value)
	return number if is_finite(number) else 0.0


func reset() -> void:
	_active = false
	_ground_y = 0.0
	_ground_hit = false
	_scorched = false
	_next_puff_s = 0.0
	_paused = false
	_age = 0
	_fire_duration = 0
	_vent_start_s = INF
	_vent_end_s = -INF
	_flare_end_s = -INF
	_flash_end_s = -INF
	_flash_s = 0.0
	_mark_index = 0
	_fragment_count = 0
	_moving_count = 0
	_fragments_settled = true
	_rng.seed = 220031
	for p in emitters:
		p.emitting = false
		p.visible = false
		p.speed_scale = 1
	for item in marks:
		item.visible = false
	for decal in mark_decals:
		decal.visible = false
	if fragments != null:
		fragments.multimesh.visible_instance_count = 0
	if light != null:
		light.visible = false
		light.light_energy = 0.0 # a new fire must not start at the previous level

func stats() -> Dictionary:
	return {particles=emitters.reduce(func(total: int, p: CPUParticles3D) -> int: return total + p.amount, 0), splinters=_fragment_count, marks=mini(_mark_index,marks.size()), fire=fire_strength(), update_usec=last_update_usec}
