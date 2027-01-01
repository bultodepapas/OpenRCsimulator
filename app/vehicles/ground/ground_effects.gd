## Render-only effects for ground vehicles. Physics values are read-only inputs.
extends Node3D

const Lamps := preload("res://vehicles/ground/ground_lamps.gd")
const SceneLights := preload("res://render/lighting/scene_light_policy.gd")
const CORNERS := ["FL", "FR", "RL", "RR"]
const SMOKE_TEXTURE: Texture2D = preload("res://assets/crash/smoke.png")
const GRIME_SHADER_PATH := "res://vehicles/ground/ground_grime_overlay.gdshader"
const NitroLights = preload("res://vehicles/ground/monster_car_2_lights.gd")
const PARTICLES_PER_TIRE := 24
const MAX_GRIME := 0.46
const TIRE_RADIUS_FALLBACK_M := 0.061
const FULL_SHELL_GRIME_OPACITY_GAIN := 1.8

# Layer 15 isolates reflected night light from the track and signs.
const NIGHT_RECEIVER := 1 << 14
## Light on a surface that faces the cue, times exposure. A mid-grey panel then shows at about 5% of white.
const NIGHT_FILL_ON_SCREEN := 0.28
var _night_fill: OmniLight3D
var _receivers: Array[MeshInstance3D] = []
var _prepared := false
## Standalone fixtures can still exercise the original renderer. Drive owns
## accepted-tick dirt independently of the lighting and dry dust controller.
var regional_dirt := false
var dust_enabled := true
var headlights_enabled := true
var auxiliary_enabled := false
var neon_enabled := true
var _nitro_lights: Node3D
var _vehicle_root: Node3D
var _body_mesh: MeshInstance3D
var _shell_meshes: Array[MeshInstance3D] = []
var _wheel_nodes: Array[Node3D] = []
var _wheel_radii := PackedFloat32Array()
var _belt_speed := PackedFloat64Array()
var _prints: TrackPrints
var _emitters: Array[CPUParticles3D] = []
var _dust_levels := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _grime_material: ShaderMaterial
var _grime_meshes: Array[GeometryInstance3D] = []
var _grime_materials: Array[ShaderMaterial] = []
# Bindings remain per mesh; only distinct, vehicle-owned resources need uploads.
var _grime_update_materials: Array[ShaderMaterial] = []
enum Coverage { CLEAN, DIRT_BAND, FULL }
var _coverage := Coverage.CLEAN
var _above_dirt_band := {}
var _grime_frame_valid := false
var _grime_world_frame := Transform3D.IDENTITY
var _uploaded_grime := 0.0
var _uploaded_wet := 0.0
var _full_shell_grime := false
var _grime_amount := 0.0
var _wet_amount := 0.0
var _paused := false
var _last_headlight_energy := 0.0
var _night_weight := 0.0
var _brake_lights := false
var _reverse_lights := false
var _lamp_mount: Node3D
var _amber_marker: StandardMaterial3D
var _authored_lenses := {}
var _electric_applied := false
var _scene_light_revision := -1
var _lens_gain := 1.0
var _last_heads := false
var _brake_beams: Array[SpotLight3D] = []
var _reverse_beams: Array[SpotLight3D] = []
var _headlight_lights: Array[SpotLight3D] = []
var _headlight_materials: Array[StandardMaterial3D] = []
var _headlight_lens_colors: Array[Color] = []
var _tail_materials: Array[StandardMaterial3D] = []
var _tail_lens_colors: Array[Color] = []
var _reverse_materials: Array[StandardMaterial3D] = []
var _reverse_lens_colors: Array[Color] = []


func _exit_tree() -> void:
	for mesh in _receivers:
		if is_instance_valid(mesh):
			mesh.layers &= ~NIGHT_RECEIVER
	_receivers.clear()
	if is_instance_valid(_lamp_mount):
		_lamp_mount.queue_free()
	if is_instance_valid(_body_mesh):
		for beam in _headlight_lights:
			if is_instance_valid(beam) and beam.get_parent() == _body_mesh:
				beam.queue_free()
		for surface: int in _authored_lenses:
			var binding: Dictionary = _authored_lenses[surface]
			if _body_mesh.get_surface_override_material(surface) == binding.copy:
				_body_mesh.set_surface_override_material(surface, binding.previous)
	_bind_grime(Coverage.CLEAN)


## Only wet sheen and shader warmup require the whole shell. Change bindings
## on coverage transitions and leave other owners' overlays alone.
func _bind_grime(coverage: Coverage) -> void:
	if coverage == _coverage:
		return
	_coverage = coverage
	for i in _grime_materials.size():
		var mesh := _grime_meshes[i]
		if not is_instance_valid(mesh):
			continue
		var covered := coverage == Coverage.FULL or (coverage == Coverage.DIRT_BAND and not _above_dirt_band.has(i))
		if covered and mesh.material_overlay == null:
			mesh.material_overlay = _grime_materials[i]
		elif not covered and mesh.material_overlay == _grime_materials[i]:
			mesh.material_overlay = null


## Compile the overlay on the actual wheel and shell surfaces under the loading
## cover. Leave the live dirt and wetness amounts, emitters and clean path alone.
func begin_surface_draw() -> MultiMeshInstance3D:
	if not _prepared or _coverage != Coverage.CLEAN or _emitters.is_empty():
		return null
	_bind_grime(Coverage.FULL)
	var sample := _surface_sample(_emitters[0].mesh, true)
	if _prints != null and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# The tread has a different vertex format from the dust. Use the
		# live mesh but keep the impression ring empty through cancellation.
		sample.add_child(_surface_sample(_prints.multimesh.mesh, false))
	_vehicle_root.add_child(sample)
	sample.position = Vector3.UP * 0.4
	return sample


static func _surface_sample(mesh: Mesh, custom_data: bool) -> MultiMeshInstance3D:
	var sample := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = custom_data
	batch.mesh = mesh
	batch.instance_count = 1
	batch.set_instance_transform(0, Transform3D.IDENTITY)
	batch.set_instance_color(0, Color.WHITE)
	sample.multimesh = batch
	sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sample


func end_surface_draw() -> void:
	_bind_grime(_live_coverage())


## Build all per-instance visuals once. `visual` is the read-only result from mt8_model.build().
func prepare(visual: Dictionary, scene_parent: Node = null) -> bool:
	if _prepared:
		return false
	var root_value: Variant = visual.get("root")
	var nodes_value: Variant = visual.get("nodes")
	if not root_value is Node3D or typeof(nodes_value) != TYPE_DICTIONARY:
		return false
	var checked_wheels: Array[Node3D] = []
	for corner in CORNERS:
		var wheel: Variant = nodes_value.get(corner + "_WheelMesh")
		if not wheel is MeshInstance3D:
			return false
		checked_wheels.append(wheel as Node3D)
	var body_value: Variant = nodes_value.get("Body")
	_vehicle_root = root_value as Node3D
	_wheel_nodes = checked_wheels
	_body_mesh = body_value as MeshInstance3D if body_value is MeshInstance3D else null
	var authored_body_value: Variant = visual.get("body_nodes", [])
	if typeof(authored_body_value) == TYPE_ARRAY:
		for mesh_value in authored_body_value:
			if mesh_value is MeshInstance3D:
				_append_shell_mesh(mesh_value as MeshInstance3D)
	if _body_mesh != null:
		_append_shell_mesh(_body_mesh)
	_full_shell_grime = _shell_meshes.size() > 1
	var has_shell: bool = visual.get("has_shell", true)
	if (has_shell and _shell_meshes.is_empty()) or (not regional_dirt and not _build_grime_overlay(visual)):
		_vehicle_root = null
		_shell_meshes.clear()
		_wheel_nodes.clear()
		_body_mesh = null
		return false
	_sync_grime_frame()
	if scene_parent != null and get_parent() == null:
		scene_parent.add_child(self)
	if visual.has("belt_speed_mps"):
		_belt_speed = visual.belt_speed_mps
		if not regional_dirt:
			_prints = TrackPrints.new()
			add_child(_prints)
	if dust_enabled:
		_build_dust_emitters(float(visual.get("contact_radius_m", 0.0)))
	if not _build_vehicle_lights(visual):
		return false
	_prepared = true
	return true


func set_dust(enabled: bool, radius_m: float) -> void:
	if enabled == dust_enabled:
		return
	dust_enabled = enabled
	if enabled:
		_build_dust_emitters(radius_m)
	else:
		for emitter in _emitters:
			emitter.free()
		_emitters.clear()
		_wheel_radii.clear()
		_dust_levels.fill(0.0)


## Called by the render loop with accepted telemetry and controls. The road callback receives
## NED north/east in metres; the wheel's render-space position maps to (-z, x).
func update_render(
	simulation_elapsed_since_render: float,
	telemetry: Dictionary,
	last_controls: Dictionary,
	road: Callable,
	paused: bool,
	night_weight: float,
) -> void:
	if not _prepared:
		return
	var dt := clampf(simulation_elapsed_since_render, 0.0, 0.1) if is_finite(simulation_elapsed_since_render) else 0.0
	_paused = paused
	if _coverage != Coverage.CLEAN:
		_sync_grime_frame()
	_update_lights(last_controls, night_weight)
	if not dust_enabled:
		return
	if paused:
		for emitter in _emitters:
			emitter.emitting = false
			emitter.speed_scale = 0.0
		return
	for emitter in _emitters:
		emitter.speed_scale = 1.0
	if _prints != null:
		_prints.advance(dt)
	var contacts: Variant = telemetry.get("wheel_in_contact", PackedByteArray())
	var slips: Variant = telemetry.get("wheel_slip_speed_m_per_s", PackedFloat64Array())
	var speed_value: Variant = telemetry.get("speed_m_per_s", 0.0)
	if not road.is_valid() or typeof(contacts) != TYPE_PACKED_BYTE_ARRAY \
			or contacts.size() != 4 or typeof(slips) != TYPE_PACKED_FLOAT64_ARRAY \
			or slips.size() != 4 or typeof(speed_value) not in [TYPE_FLOAT, TYPE_INT] \
			or not is_finite(float(speed_value)):
		_clear_dust_levels()
		return
	for slip_value in slips:
		if not is_finite(float(slip_value)):
			_clear_dust_levels()
			return
	var speed := absf(float(speed_value))
	var environment := _accepted_environment(telemetry)
	var dirt_activity := 0.0
	var distance_soil_activity := 0.0
	var mud_activity := 0.0
	var wet_target := float(environment.get("body_submersion", 0.0))
	var water_wash := wet_target
	var body_wet := wet_target > 0.01
	if not environment.is_empty():
		var environment_submersion: PackedFloat64Array = environment.wheel_submersion
		for i in 4:
			wet_target = maxf(wet_target, float(environment_submersion[i]))
			water_wash = maxf(water_wash, float(environment_submersion[i]))
		body_wet = float(environment.body_submersion) > 0.01
	for i in 4:
		var level := 0.0
		var source := _wheel_nodes[i].global_position
		if _prints != null:
			# Sample directly under the contact, including when the cab is pitched.
			source -= _vehicle_root.global_basis.y * _wheel_radii[i]
			source.y += _wheel_radii[i]
		var sample_value: Variant = {}
		if _vector3_is_finite(source):
			sample_value = road.call(-source.z, source.x)
		var road_water := 0.0
		var road_water_depth := 0.0
		var road_mud := 0.0
		var road_waterline_active := false
		if typeof(sample_value) == TYPE_DICTIONARY:
			var road_sample: Dictionary = sample_value
			var depth_value: Variant = road_sample.get("water_depth_m", 0.0)
			if _finite_number(depth_value) and float(depth_value) >= 0.0:
				road_water_depth = float(depth_value)
			var height_value: Variant = road_sample.get("water_height_m")
			if _finite_number(height_value) and _vector3_is_finite(source):
				var water_height := float(height_value)
				road_waterline_active = road_water_depth > 0.0 \
					and water_height >= source.y - _wheel_radii[i] - 0.045 \
					and water_height <= source.y + _wheel_radii[i] + 0.018
			var mud_value: Variant = road_sample.get("mud_fraction", 0.0)
			if _finite_number(mud_value) and float(mud_value) >= 0.0 and float(mud_value) <= 1.0:
				road_mud = float(mud_value)
		if road_waterline_active:
			road_water = clampf(road_water_depth / 0.04, 0.0, 1.0)
		wet_target = maxf(wet_target, road_water)
		water_wash = maxf(water_wash, road_water)
		var wheel_water := 0.0
		var wheel_mud := road_mud
		if not environment.is_empty():
			var environment_submersion: PackedFloat64Array = environment.wheel_submersion
			var environment_mud: PackedFloat64Array = environment.wheel_mud
			wheel_water = float(environment_submersion[i])
			wheel_mud = maxf(wheel_mud, float(environment_mud[i]))
		wet_target = maxf(wet_target, wheel_water)
		water_wash = maxf(water_wash, wheel_water)
		if contacts[i] != 0:
			var slip_speed := absf(float(slips[i]))
			var over_wet_surface := body_wet or road_waterline_active or wheel_water > 0.01
			var over_mud := wheel_mud > 0.001
			if typeof(sample_value) == TYPE_DICTIONARY:
				var sample: Dictionary = sample_value
				var surface_factor := _surface_dust_factor(str(sample.get("surface_id", "")))
				var ground_height: Variant = sample.get("height_m", source.y - _wheel_radii[i])
				var ground_height_valid := typeof(ground_height) in [TYPE_FLOAT, TYPE_INT] \
					and is_finite(float(ground_height))
				if _prints != null and dt > 0.0 and not over_wet_surface and ground_height_valid and sample.has("height_m") \
						and (speed > 0.02 or slip_speed > 0.04) and (surface_factor > 0.0 or over_mud):
					var patch := Vector3(source.x, float(ground_height), source.z)
					_prints.press(i, patch, _vehicle_root.global_basis, sample, slip_speed, maxf(surface_factor, wheel_mud))
				if _full_shell_grime and surface_factor > 0.0 and ground_height_valid \
						and not over_wet_surface and not over_mud:
					distance_soil_activity += surface_factor * maxf(speed, slip_speed)
				if surface_factor > 0.0 and ground_height_valid and not over_wet_surface \
						and not over_mud and (speed >= 0.35 or slip_speed >= 0.12):
					var speed_factor := clampf((speed - 0.35) / 4.5, 0.0, 1.0)
					var slip_factor := clampf((slip_speed - 0.04) / 1.4, 0.0, 1.0)
					level = surface_factor * maxf(speed_factor * 0.45, slip_factor)
					source.y = float(ground_height) + 0.018
					var emitter := _emitters[i]
					emitter.global_transform = Transform3D(_vehicle_root.global_basis.orthonormalized(), source)
					if _prints != null:
						emitter.direction = Vector3(0.0, 0.84, 0.54 * signf(_belt_speed[i % 2]))
					emitter.speed_scale = 0.45 + sqrt(level) * 0.9
					emitter.initial_velocity_max = lerpf(0.5, 1.4, level)
					emitter.scale_amount_max = lerpf(0.45, 0.9, level)
					emitter.color = Color(1.0, 0.92, 0.81, 0.8 * sqrt(level))
			if wheel_mud > 0.0 and (speed >= 0.2 or slip_speed >= 0.04):
				var mud_motion := maxf(clampf((speed - 0.2) / 2.8, 0.0, 1.0),
					clampf((slip_speed - 0.03) / 0.9, 0.0, 1.0))
				mud_activity += wheel_mud * mud_motion
		_dust_levels[i] = level
		_emitters[i].emitting = level > 0.015
		dirt_activity += level
	if dt > 0.0 and not regional_dirt:
		if _full_shell_grime and distance_soil_activity > 0.0:
			_grime_amount = minf(MAX_GRIME, _grime_amount + distance_soil_activity * dt * 0.0005)
		elif dirt_activity > 0.0:
			_grime_amount = minf(MAX_GRIME, _grime_amount + dirt_activity * 0.25 * dt * 0.028)
		if mud_activity > 0.0:
			_grime_amount = minf(MAX_GRIME, _grime_amount + mud_activity * 0.25 * dt * 0.08)
		if water_wash > 0.0:
			_grime_amount = maxf(0.0, _grime_amount - water_wash * dt * 0.006)
		var wet_rate := 1.5 if wet_target > _wet_amount else 0.22
		_wet_amount = move_toward(_wet_amount, clampf(wet_target, 0.0, 1.0), wet_rate * dt)
		_sync_grime_amounts()


## Reset clears only this component's particle buffers and overlay. Body visibility and source
## materials remain untouched.
func reset() -> void:
	if not _prepared:
		return
	clean_vehicle()
	_paused = false
	for emitter in _emitters:
		emitter.speed_scale = 1.0
	_update_lights({}, _night_weight)


## Clean only render-side grime, wet sheen and particle buffers.
func clean_vehicle() -> void:
	if not _prepared:
		return
	_grime_amount = 0.0
	_wet_amount = 0.0
	_sync_grime_frame()
	_sync_grime_amounts()
	_clear_dust_levels()
	if _prints != null:
		_prints.clear()
	for emitter in _emitters:
		emitter.restart()
		emitter.emitting = false
		emitter.speed_scale = 0.0 if _paused else 1.0


## Stable, allocation-light readout for focused tests and capture manifests.
func diagnostic_snapshot() -> Dictionary:
	var effective_levels := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var active_wheels := 0
	for i in 4:
		if not _paused:
			effective_levels[i] = _dust_levels[i]
		if effective_levels[i] > 0.015:
			active_wheels += 1
	return {
		"prepared": _prepared,
		"dust_emission_levels": effective_levels,
		"dust_active_wheels": active_wheels,
		"particle_emitter_count": _emitters.size(),
		"particle_budget_per_wheel": PARTICLES_PER_TIRE,
		"particle_budget_total": _emitters.size() * PARTICLES_PER_TIRE,
		"grime_overlay_count": _grime_materials.size(),
		"grime_material_count": _grime_update_materials.size(),
		"grime_shell_mesh_count": _shell_meshes.size(),
		"track_prints": _prints.count if _prints != null else 0,
		"full_shell_grime": _full_shell_grime,
		"grime_amount": _grime_amount,
		"wet_amount": _wet_amount,
		"headlights_enabled": headlights_enabled and not _headlight_lights.is_empty(),
		"headlight_energy": _last_headlight_energy,
		"brake_lights": _brake_lights,
		"reverse_lights": _reverse_lights,
		"lighting": _nitro_lights.diagnostic_snapshot() if _nitro_lights != null else {},
		"paused": _paused,
	}


func _build_grime_overlay(visual: Dictionary) -> bool:
	var shader := ResourceLoader.load(GRIME_SHADER_PATH, "Shader") as Shader
	if shader == null:
		return false
	if not _shell_meshes.is_empty():
		var shell_bounds := _body_bounds_in_vehicle_space() if _full_shell_grime else _body_mesh.get_aabb()
		# MODEL_MATRIX is supplied per draw by Godot. All shell uniforms use the
		# same vehicle-space bounds, so sharing within this vehicle is exact.
		_grime_material = _make_grime_material(shader, shell_bounds, false, _full_shell_grime)
		_grime_update_materials.append(_grime_material)
		# Untracked shell fittings are rigid in vehicle space. Leave the deformable
		# main shell, moving wheels and a 1 mm rounding margin in the dry pass.
		var top: float = _grime_material.get_shader_parameter("dirt_band_top")
		for i in _shell_meshes.size():
			var part := _shell_meshes[i]
			if _full_shell_grime and part != _body_mesh and _mesh_bounds_in_vehicle_space(part).position.y > top + 0.001:
				_above_dirt_band[i] = true
			_grime_meshes.append(part)
			_grime_materials.append(_grime_material)
	for wheel_value in _wheel_nodes:
		var wheel_mesh := wheel_value as MeshInstance3D
		if wheel_mesh == null:
			return false
		var wheel_bounds := _mesh_bounds_in_vehicle_space(wheel_mesh) if _full_shell_grime else wheel_mesh.get_aabb()
		var wheel_material := _make_grime_material(shader, wheel_bounds, true, _full_shell_grime)
		_grime_meshes.append(wheel_mesh)
		_grime_materials.append(wheel_material)
		_grime_update_materials.append(wheel_material)
	if visual.has("running_gear"):
		# Both complete belts share one local-space pass with the eight rollers
		# and four end wheels. No changes to imported materials or shoe meshes.
		var radius: float = visual.contact_radius_m
		var bounds := AABB(Vector3.DOWN * radius, Vector3.UP * (2.0 * radius))
		var coat := _make_grime_material(shader, bounds, true)
		_grime_update_materials.append(coat)
		for part: GeometryInstance3D in visual.running_gear:
			_grime_meshes.append(part)
			_grime_materials.append(coat)
	return true


func _make_grime_material(shader: Shader, bounds: AABB, full_height: bool, vehicle_space: bool = false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("dirt_amount", 0.0)
	material.set_shader_parameter("wet_amount", 0.0)
	material.set_shader_parameter("use_vehicle_space", vehicle_space)
	material.set_shader_parameter(
		"dirt_opacity_gain",
		FULL_SHELL_GRIME_OPACITY_GAIN if vehicle_space else 1.0,
	)
	if full_height:
		var margin := maxf(bounds.size.y * 0.04, 0.002)
		material.set_shader_parameter("dirt_band_bottom", bounds.end.y + margin)
		material.set_shader_parameter("dirt_band_top", bounds.end.y + margin * 2.0)
	else:
		material.set_shader_parameter("dirt_band_bottom", bounds.position.y + bounds.size.y * 0.04)
		material.set_shader_parameter("dirt_band_top", bounds.position.y + bounds.size.y * 0.48)
	return material


func _append_shell_mesh(mesh: MeshInstance3D) -> void:
	if mesh != null and not _shell_meshes.has(mesh):
		_shell_meshes.append(mesh)


func _sync_grime_frame() -> void:
	if not _full_shell_grime or _vehicle_root == null:
		return
	var world_frame := _vehicle_root.global_transform
	if _grime_frame_valid and world_frame == _grime_world_frame:
		return
	var vehicle_from_world := world_frame.affine_inverse()
	for material in _grime_update_materials:
		material.set_shader_parameter("vehicle_from_world", vehicle_from_world)
	_grime_world_frame = world_frame
	_grime_frame_valid = true


func _sync_grime_amounts() -> void:
	# Exact comparison: even the smallest accepted change reaches the shader.
	var dirt_changed := _grime_amount != _uploaded_grime
	var wet_changed := _wet_amount != _uploaded_wet
	if not dirt_changed and not wet_changed:
		return
	for material in _grime_update_materials:
		if dirt_changed:
			material.set_shader_parameter("dirt_amount", _grime_amount)
		if wet_changed:
			material.set_shader_parameter("wet_amount", _wet_amount)
	_uploaded_grime = _grime_amount
	_uploaded_wet = _wet_amount
	var coverage := _live_coverage()
	if coverage != Coverage.CLEAN and _coverage == Coverage.CLEAN:
		_sync_grime_frame()
	_bind_grime(coverage)


func _live_coverage() -> Coverage:
	if _wet_amount > 0.0:
		return Coverage.FULL
	return Coverage.DIRT_BAND if _grime_amount > 0.0 else Coverage.CLEAN


func _build_dust_emitters(contact_radius_m: float) -> void:
	var dust_material := StandardMaterial3D.new()
	dust_material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	dust_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	dust_material.backlight_enabled = true
	dust_material.backlight = Color(0.45, 0.45, 0.45)
	dust_material.billboard_keep_scale = true
	dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_material.vertex_color_use_as_albedo = true
	dust_material.albedo_color = Color(0.79, 0.68, 0.53, 0.34)
	dust_material.albedo_texture = SMOKE_TEXTURE
	dust_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dust_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dust_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var dust_quad := QuadMesh.new()
	dust_quad.size = Vector2(0.20, 0.20)
	dust_quad.material = dust_material
	for i in 4:
		var wheel := _wheel_nodes[i] as MeshInstance3D
		var radius := TIRE_RADIUS_FALLBACK_M
		if contact_radius_m > 0.0:
			radius = contact_radius_m
		elif wheel != null and wheel.mesh != null:
			var wheel_bounds := wheel.get_aabb()
			radius = clampf(maxf(wheel_bounds.size.y, wheel_bounds.size.z) * 0.5, 0.035, 0.10)
		_wheel_radii.append(radius)
		var particles := CPUParticles3D.new()
		particles.name = CORNERS[i] + "Dust"
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.amount = PARTICLES_PER_TIRE
		particles.lifetime = 1.35
		particles.lifetime_randomness = 0.28
		particles.local_coords = false
		particles.one_shot = false
		particles.emitting = false
		particles.speed_scale = 1.0
		particles.fixed_fps = 60
		particles.fract_delta = true
		particles.mesh = dust_quad
		particles.direction = Vector3(0.0, 0.84, 0.54)
		particles.spread = 31.0
		particles.gravity = Vector3(0.0, -0.3, 0.0)
		particles.initial_velocity_min = 0.16
		particles.initial_velocity_max = 0.82
		particles.linear_accel_min = 0.03
		particles.linear_accel_max = 0.22
		particles.scale_amount_min = 0.35
		particles.scale_amount_max = 0.8
		particles.color = Color(1.0, 0.92, 0.81, 0.45)
		particles.visibility_aabb = AABB(Vector3(-2.5, -1.0, -2.5), Vector3(5.0, 4.0, 5.0))
		add_child(particles)
		_emitters.append(particles)


func _build_vehicle_lights(visual: Dictionary) -> bool:
	if visual.has("bumper_lamps"):
		var pods: Dictionary = visual.bumper_lamps
		_lamp_mount = Node3D.new()
		_lamp_mount.name = "BumperLights"
		_vehicle_root.add_child(_lamp_mount)
		_headlight_materials.append(pods.head)
		_headlight_lens_colors.append(pods.head.emission)
		_tail_materials.append(pods.tail)
		_tail_lens_colors.append(pods.tail.emission)
		_reverse_materials.append(pods.backup)
		_reverse_lens_colors.append(pods.backup.emission)
		# A single cone covers both pods at trail distances. Its aperture is local
		# to the removable body on the Névé and the chassis on the Sendero.
		var front_mount: Node3D = pods.get("front_mount", _lamp_mount)
		_headlight_lights.append(Lamps.low_beam(front_mount, "TrailBeam", pods.front, pods.head.emission, 5.0))
		_brake_beams.append(_rear_spot("BrakeSpill", pods.rear, pods.tail.emission, 0.55))
		_reverse_beams.append(_rear_spot("ReverseSpill", pods.rear, pods.backup.emission, 0.9))
		_update_lights({}, _night_weight)
		return true
	if visual.has("headlight_positions"):
		_nitro_lights = NitroLights.new()
		if not _nitro_lights.prepare(visual):
			_nitro_lights.free()
			_nitro_lights = null
			return false
		_headlight_lights = _nitro_lights.headlights
		_update_lights({}, _night_weight)
		return true
	var bounds := _body_bounds_in_vehicle_space()
	var half_width := clampf(bounds.size.x * 0.34, 0.075, 0.15)
	var body_y := bounds.position.y + bounds.size.y * 0.53
	var front_z := bounds.position.z - 0.013
	var rear_z := bounds.end.z + 0.013
	_lamp_mount = Node3D.new()
	_lamp_mount.name = "MT8LampMount"
	var host := _body_mesh as Node3D if _body_mesh != null else _vehicle_root
	host.add_child(_lamp_mount)
	_lamp_mount.global_transform = _vehicle_root.global_transform
	# Both pairs of projectors share a lens material, as do the amber markers.
	var authored_head := _bind_lens_surface("MT8_Light_White")
	_amber_marker = _bind_lens_surface("MT8_Light_Amber")
	if _amber_marker != null:
		_amber_marker.albedo_color = _amber_marker.albedo_color.darkened(0.7)
		_amber_marker.emission = Color(1.0, 0.49, 0.065)
	if authored_head != null:
		_headlight_materials.append(authored_head)
		_headlight_lens_colors.append(authored_head.albedo_color)
	var tail_color := Lamps.STOP_RED
	var reverse_color := Color(0.91, 0.94, 1.0)
	var stop := _bind_lens_surface("MT8_Light_Stop")
	var backup := _bind_lens_surface("MT8_Light_Reverse")
	if stop != null:
		stop.emission_enabled = true
		stop.emission = tail_color
		_tail_materials.append(stop)
		_tail_lens_colors.append(tail_color)
	if backup != null:
		backup.emission_enabled = true
		backup.emission = reverse_color
		_reverse_materials.append(backup)
		_reverse_lens_colors.append(reverse_color)
	var sphere: SphereMesh
	if authored_head == null or stop == null or backup == null:
		sphere = SphereMesh.new()
		sphere.radius = 0.013
		sphere.height = 0.026
		sphere.radial_segments = 10
		sphere.rings = 6
	for side in [-1.0, 1.0]:
		var head_position := Vector3(side * half_width, body_y, front_z)
		var head_color := Color(1.0, 0.79, 0.48)
		if authored_head != null:
			head_position = _lamp_mount.to_local(_body_mesh.to_global(Vector3(side * 0.127, 0.114, -0.2925)))
		else:
			var head_material := _make_lens_material(head_color, 0.25)
			_headlight_materials.append(head_material)
			_headlight_lens_colors.append(head_color)
			_add_lens(sphere, head_material, head_position, Vector3(0.88, 0.7, 0.55), "HeadlightLens")
		var tint := authored_head.emission if authored_head != null else head_color
		var label := "HeadlightBeamLeft" if side < 0 else "HeadlightBeamRight"
		_headlight_lights.append(Lamps.low_beam(_lamp_mount, label, head_position + Vector3.FORWARD * 0.012, tint, 8.0))
		var tail_position := Vector3(side * half_width * 0.83, body_y, rear_z)
		# Seat the inserts in the pickup's tailgate bezels above the amber strip.
		if authored_head != null:
			tail_position = _lamp_mount.to_local(_body_mesh.to_global(Vector3(side * 0.123, 0.137, 0.2913)))
		if stop == null:
			var tail_material := _make_lens_material(tail_color, 0.18)
			_tail_materials.append(tail_material)
			_tail_lens_colors.append(tail_color)
			_add_lens(sphere, tail_material, tail_position, Vector3(0.88, 0.86, 0.29), "TailLightLens")
		var reverse_position := tail_position + Vector3(-side * 0.019, 0.0, 0.0)
		if backup == null:
			var reverse_material := _make_lens_material(reverse_color, 0.0)
			_reverse_materials.append(reverse_material)
			_reverse_lens_colors.append(reverse_color)
			_add_lens(sphere, reverse_material, reverse_position, Vector3(0.48, 0.38, 0.28), "ReverseLightLens")
		_brake_beams.append(_rear_spot("BrakeSpill", tail_position, tail_color, 0.8))
		_reverse_beams.append(_rear_spot("ReverseSpill", reverse_position, reverse_color, 1.4))
	_update_lights({}, _night_weight)
	return true


func _bind_lens_surface(label: String) -> StandardMaterial3D:
	if _body_mesh == null or _body_mesh.mesh == null:
		return null
	for surface in _body_mesh.mesh.get_surface_count():
		var source := _body_mesh.get_active_material(surface) as StandardMaterial3D
		if source != null and source.resource_name == label:
			var copy := source.duplicate() as StandardMaterial3D
			_authored_lenses[surface] = {"previous": _body_mesh.get_surface_override_material(surface), "copy": copy}
			_body_mesh.set_surface_override_material(surface, copy)
			return copy
	return null


func _rear_spot(label: String, aperture: Vector3, color: Color, range_m: float) -> SpotLight3D:
	var side := "Left" if aperture.x < 0 else "Right"
	return Lamps.spot(_lamp_mount, label + side, aperture + Vector3.BACK * 0.007,
		Vector3(0, -0.32, 1), color, range_m, 55.0, 8.0, 4.0)


func _body_bounds_in_vehicle_space() -> AABB:
	if _full_shell_grime:
		var shell_bounds := AABB()
		var has_bounds := false
		for shell_mesh in _shell_meshes:
			var mesh_bounds := _mesh_bounds_in_vehicle_space(shell_mesh)
			if not has_bounds:
				shell_bounds = mesh_bounds
				has_bounds = true
			else:
				var low := shell_bounds.position.min(mesh_bounds.position)
				var high := shell_bounds.end.max(mesh_bounds.end)
				shell_bounds = AABB(low, high - low)
		if has_bounds:
			return shell_bounds
	if _body_mesh != null:
		return _mesh_bounds_in_vehicle_space(_body_mesh)
	var front_left := _vehicle_root.to_local(_wheel_nodes[0].global_position)
	var front_right := _vehicle_root.to_local(_wheel_nodes[1].global_position)
	var rear_left := _vehicle_root.to_local(_wheel_nodes[2].global_position)
	var rear_right := _vehicle_root.to_local(_wheel_nodes[3].global_position)
	var min_x := minf(minf(front_left.x, front_right.x), minf(rear_left.x, rear_right.x))
	var max_x := maxf(maxf(front_left.x, front_right.x), maxf(rear_left.x, rear_right.x))
	var min_z := minf(front_left.z, front_right.z) - 0.05
	var max_z := maxf(rear_left.z, rear_right.z) + 0.05
	return AABB(Vector3(min_x, front_left.y + 0.035, min_z), Vector3(max_x - min_x, 0.06, max_z - min_z))


func _mesh_bounds_in_vehicle_space(mesh: MeshInstance3D) -> AABB:
	var local_bounds := mesh.get_aabb()
	var mesh_to_vehicle := _vehicle_root.global_transform.affine_inverse() * mesh.global_transform
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for x in 2:
		for y in 2:
			for z in 2:
				var local_point := local_bounds.position + Vector3(
					local_bounds.size.x * float(x),
					local_bounds.size.y * float(y),
					local_bounds.size.z * float(z),
				)
				var vehicle_point := mesh_to_vehicle * local_point
				lo = lo.min(vehicle_point)
				hi = hi.max(vehicle_point)
	if lo.is_finite() and hi.is_finite():
		return AABB(lo, hi - lo)
	return local_bounds


func _add_lens(mesh: Mesh, material: StandardMaterial3D, position: Vector3, scale_value: Vector3, label: String) -> void:
	var lens := MeshInstance3D.new()
	lens.name = label
	lens.mesh = mesh
	lens.material_override = material
	lens.position = position
	lens.scale = scale_value
	_lamp_mount.add_child(lens)


func _make_lens_material(color: Color, initial_energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = initial_energy
	material.roughness = 0.3
	return material


## Apply garage switches immediately, including while the simulation is paused.
func refresh_lights(controls: Dictionary) -> void:
	if _prepared:
		_update_lights(controls, _night_weight)


## A faint cool cue, so dark metal and tyres keep a shape where nothing lights the truck. The eye adapts to the
## floodlit runway, not to the truck, until LGT-13; tie the cue to that exposure so it can never clip (LGT-02).
## Keep its direction in world space even as the chassis rolls.
func _update_night_fill(night: float) -> void:
	if night <= 0.0 or not SceneLights.admits_detail(3):
		if _night_fill != null and _night_fill.visible:
			_night_fill.hide()
		return
	if _night_fill == null:
		_night_fill = OmniLight3D.new()
		_night_fill.name = "NightSkyFill"
		_night_fill.light_color = Color("#b7d3ff")
		_night_fill.light_specular = 1.0
		_night_fill.omni_range = 1.6
		_night_fill.light_cull_mask = NIGHT_RECEIVER
		_night_fill.shadow_enabled = false
		_night_fill.light_bake_mode = Light3D.BAKE_DISABLED
		_night_fill.light_volumetric_fog_energy = 0.0
		_night_fill.light_indirect_energy = 0.0
		_night_fill.distance_fade_enabled = true
		_night_fill.distance_fade_begin = 8.0
		_night_fill.distance_fade_length = 4.0
		for mesh: MeshInstance3D in _vehicle_root.find_children("*", "MeshInstance3D", true, false):
			if not (mesh.layers & NIGHT_RECEIVER):
				mesh.layers |= NIGHT_RECEIVER
				_receivers.append(mesh)
		add_child(_night_fill)
	_night_fill.global_position = _vehicle_root.global_position + Vector3(-0.42, 0.85, 0.32)
	Lamps.power(_night_fill, NIGHT_FILL_ON_SCREEN * night / maxf(Lamps.Exposure.last, Lamps.DAY_EXPOSURE))


func _update_lights(controls: Dictionary, night_weight: float) -> void:
	if _headlight_lights.is_empty(): return
	var night := clampf(night_weight, 0.0, 1.0) if is_finite(night_weight) else 0.0
	_night_weight = night
	_update_night_fill(night)
	if _nitro_lights != null:
		_nitro_lights.observe(controls, night, headlights_enabled, auxiliary_enabled, neon_enabled)
		_last_headlight_energy = _headlight_lights[0].light_energy
		_brake_lights = _nitro_lights._last_brake
		_reverse_lights = false
		return
	var braking := Lamps.braking(controls)
	var reversing: bool = controls.get("reverse", false) == true
	var heads_changed := not _electric_applied or _last_heads != headlights_enabled
	var policy_changed := _scene_light_revision != SceneLights.revision
	var gain := Lamps.lens_gain()
	var lens_changed := not _electric_applied or Lamps.lens_moved(_lens_gain, gain)
	if lens_changed:
		_lens_gain = gain
	if heads_changed or lens_changed:
		_last_headlight_energy = Lamps.energy(Lamps.HEAD_CD) if headlights_enabled else 0.0
		if _amber_marker != null:
			_amber_marker.emission_energy_multiplier = Lamps.lens_energy(1.15) if headlights_enabled else 0.0
		for light in _headlight_lights:
			Lamps.power(light, _last_headlight_energy)
		for i in _headlight_materials.size():
			_headlight_materials[i].emission_energy_multiplier = Lamps.lens_energy(1.9) if headlights_enabled else 0.0
			_headlight_materials[i].albedo_color = _headlight_lens_colors[i] if headlights_enabled else _headlight_lens_colors[i] * 0.12
	if heads_changed or policy_changed or lens_changed or _brake_lights != braking:
		var energy := Lamps.energy(Lamps.STOP_CD if braking else Lamps.TAIL_CD if headlights_enabled else 0.0)
		if not SceneLights.admits_detail(2): energy = 0.0
		for beam in _brake_beams:
			Lamps.power(beam, energy)
		for i in _tail_materials.size():
			_tail_materials[i].emission_energy_multiplier = Lamps.lens_energy(Lamps.tail_energy(braking, headlights_enabled))
			_tail_materials[i].albedo_color = _tail_lens_colors[i] if braking else _tail_lens_colors[i] * 0.14
	if not _electric_applied or policy_changed or lens_changed or _reverse_lights != reversing:
		var energy := Lamps.energy(Lamps.REVERSE_CD) if reversing and SceneLights.admits_detail(2) else 0.0
		for beam in _reverse_beams:
			Lamps.power(beam, energy)
		for i in _reverse_materials.size():
			_reverse_materials[i].emission_energy_multiplier = Lamps.lens_energy(1.25) if reversing else 0.0
			_reverse_materials[i].albedo_color = _reverse_lens_colors[i] if reversing else _reverse_lens_colors[i] * 0.10
	_scene_light_revision = SceneLights.revision
	_electric_applied = true
	_last_heads = headlights_enabled
	_brake_lights = braking
	_reverse_lights = reversing


func _clear_dust_levels() -> void:
	for i in _emitters.size():
		_dust_levels[i] = 0.0
		_emitters[i].emitting = false


static func _vector3_is_finite(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)


func _accepted_environment(telemetry: Dictionary) -> Dictionary:
	var value: Variant = telemetry.get("environment")
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	var environment: Dictionary = value
	if environment.get("ok") != true:
		return {}
	for key: String in ["body_submersion", "water_depth_m", "buoyancy_n", "drag_power_w", "power_w"]:
		if not _finite_number(environment.get(key)):
			return {}
	if float(environment.body_submersion) < 0.0 or float(environment.body_submersion) > 1.0 \
			or float(environment.water_depth_m) < 0.0 or float(environment.buoyancy_n) < 0.0 \
			or float(environment.drag_power_w) > 0.0:
		return {}
	var wheel_submersion: Variant = environment.get("wheel_submersion")
	var wheel_water_height: Variant = environment.get("wheel_water_height_m")
	var wheel_depth: Variant = environment.get("wheel_depth_m")
	var wheel_mud: Variant = environment.get("wheel_mud")
	if typeof(wheel_submersion) != TYPE_PACKED_FLOAT64_ARRAY or wheel_submersion.size() != 4 \
			or typeof(wheel_water_height) != TYPE_PACKED_FLOAT64_ARRAY or wheel_water_height.size() != 4 \
			or typeof(wheel_depth) != TYPE_PACKED_FLOAT64_ARRAY or wheel_depth.size() != 4 \
			or typeof(wheel_mud) != TYPE_PACKED_FLOAT64_ARRAY or wheel_mud.size() != 4:
		return {}
	for i in 4:
		if not _finite_number(wheel_submersion[i]) or float(wheel_submersion[i]) < 0.0 \
				or float(wheel_submersion[i]) > 1.0 or not _finite_number(wheel_water_height[i]) \
				or not _finite_number(wheel_depth[i]) or float(wheel_depth[i]) < 0.0 \
				or not _finite_number(wheel_mud[i]) or float(wheel_mud[i]) < 0.0 \
				or float(wheel_mud[i]) > 1.0:
			return {}
	return environment


static func _finite_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _surface_dust_factor(surface_id: String) -> float:
	var id := surface_id.to_lower()
	if id.contains("gravel"):
		return 1.0
	if id.contains("dirt"):
		return 0.88
	if id.contains("grass") or id.contains("mown") or id.contains("rough"):
		return 0.48
	return 0.0


## Three 14 mm pitches per instance. The four loaded stations trace the two
## belts in a straight run, then sweep separate arcs as the chassis pivots.
## Use a fixed pool and age the marks in simulation time, including on coast.
class TrackPrints extends MultiMeshInstance3D:
	const CAPACITY := 256
	const PITCH := 0.014
	const STEP := 3.0 * PITCH
	const LIFE := 2.0
	const FADE := 0.45
	var count := 0
	var _next := 0
	var _clock := 0.0
	var _birth := PackedFloat64Array()
	var _alpha := PackedFloat32Array()
	var _poses: Array[Transform3D] = []
	var _last := PackedVector3Array()
	var _previous := 0
	var _pressed := 0

	func _init() -> void:
		name = "TrackPrints"
		top_level = true
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = _tread()
		multimesh.instance_count = CAPACITY
		_birth.resize(CAPACITY)
		_alpha.resize(CAPACITY)
		_poses.resize(CAPACITY)
		_last.resize(4)
		clear()

	func clear() -> void:
		count = 0
		_next = 0
		_clock = 0.0
		_pressed = 0
		_previous = 0
		multimesh.visible_instance_count = 0

	func advance(dt: float) -> void:
		if dt <= 0.0:
			return
		_previous = _pressed
		_pressed = 0
		_clock += dt
		if count == 0:
			return
		# Oldest first. Only touch instances during their fade interval.
		var oldest := posmod(_next - count, CAPACITY)
		var before := count
		for j in before:
			var slot := (oldest + j) % CAPACITY
			var fade := _fade(slot)
			if fade >= 1.0:
				break
			multimesh.set_instance_color(slot, Color(1, 1, 1, _alpha[slot] * fade))
			if fade <= 0.0:
				count -= 1
		if count == 0:
			multimesh.visible_instance_count = 0
			_next = 0
		elif count < before and count * 2 <= multimesh.visible_instance_count:
			_compact()

	func _fade(slot: int) -> float:
		return clampf((LIFE - (_clock - _birth[slot])) / FADE, 0.0, 1.0)

	func _compact() -> void:
		# At half occupancy the high end of a wrapped run is outside the new
		# prefix. Move its low slots up first so no unread mark is overwritten.
		var oldest := posmod(_next - count, CAPACITY)
		for j in count:
			var dst := count - 1 - j if _next < count else j
			var src := (oldest + dst) % CAPACITY
			_birth[dst] = _birth[src]
			_alpha[dst] = _alpha[src]
			_poses[dst] = _poses[src]
			multimesh.set_instance_transform(dst, _poses[dst])
			multimesh.set_instance_color(dst, Color(1, 1, 1, _alpha[dst] * _fade(dst)))
		_next = count
		multimesh.visible_instance_count = count

	func press(i: int, point: Vector3, chassis: Basis, sample: Dictionary, slip: float, soil: float) -> void:
		var normal := Vector3.UP
		var ned: Variant = sample.get("normal_ned")
		if ned is PackedFloat64Array and ned.size() == 3:
			normal = Vector3(ned[1], -ned[2], -ned[0]).normalized()
		var right := normal.cross(chassis.z).normalized()
		if not normal.is_finite() or normal.y < 0.2 or right.is_zero_approx():
			return
		point += normal * 0.004
		var bit := 1 << i
		_pressed |= bit
		var distance := _last[i].distance_to(point)
		# Break the trail over jumps, water, hard surfaces and spawn changes.
		if (_previous & bit) == 0 or distance > 0.25:
			_last[i] = point
			return
		if distance < STEP:
			return
		var surface_basis := Basis(right, normal, right.cross(normal))
		var delta := (point - _last[i]).normalized() * STEP
		var opacity := soil * lerpf(0.18, 0.38, smoothstep(0.04, 0.48, slip))
		for j in floori(distance / STEP):
			var centre := _last[i] + delta * 0.5
			_last[i] += delta
			_birth[_next] = _clock
			_alpha[_next] = opacity
			_poses[_next] = Transform3D(surface_basis, centre)
			multimesh.set_instance_transform(_next, _poses[_next])
			multimesh.set_instance_color(_next, Color(1, 1, 1, opacity))
			if _next >= multimesh.visible_instance_count:
				multimesh.visible_instance_count = _next + 1
			count = mini(count + 1, CAPACITY)
			_next = (_next + 1) % CAPACITY

	## Match the two angled grip blocks and centre lug of the Blender shoe.
	static func _tread() -> Mesh:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		material.albedo_color = Color(0.17, 0.12, 0.07)
		material.roughness = 1.0
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(material)
		for pitch: int in [-1, 0, 1]:
			for pad: int in [-1, 0, 1]:
				var width := 0.014 if pad == 0 else 0.025
				for corner: Vector2 in [Vector2(-1,-1), Vector2(1,-1), Vector2(-1,1),
						Vector2(-1,1), Vector2(1,-1), Vector2(1,1)]:
					var x := corner.x * width * 0.5
					tool.set_normal(Vector3.UP)
					tool.add_vertex(Vector3(pad * 0.0305 + x, 0.0, pitch * PITCH + 0.004 * corner.y - pad * x * 0.105))
		return tool.commit()
