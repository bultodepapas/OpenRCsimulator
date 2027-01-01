## Bounded, render-only water and mud response for tires and track stations.
## Input telemetry is treated as an accepted read-only snapshot.
extends Node3D

signal mud_landed(point: Vector3, velocity: Vector3, radius: float)

const Surface := preload("res://vehicles/ground/surface_interaction.gd")
const CORNERS := ["FL", "FR", "RL", "RR"]
const Splash := preload("res://audio/car_splash.gd")
const SPLASH_ONE := Splash.ONE
const SPLASH_TWO := Splash.TWO

const DROPS_PER_WHEEL := 8
const DROP_BUDGET_PER_KIND := DROPS_PER_WHEEL * 4
const RING_COUNT_PER_WHEEL := 2
const MAX_FRAME_DELTA_S := 0.1
const DROP_LIFETIME_S := 0.62
const SPRAY_BUDGET := [0, 24, 64, 128]
const RIPPLE_LIFETIME_S := 0.40


class Drop:
	var born := -INF
	var origin := Vector3.ZERO
	var velocity := Vector3.ZERO
	var gravity := 9.81
	var impact_age := INF
	var size := 0.0
	var opacity := 0.0


class Spray:
	var drops: Array[Drop] = []
	var until_next := PackedFloat64Array([0, 0, 0, 0])
	var serial := 0

	func resize(capacity: int) -> void:
		var old_size := drops.size()
		drops.resize(capacity)
		for i in range(old_size, capacity):
			drops[i] = Drop.new()

	func reset() -> void:
		for drop in drops:
			drop.born = -INF
		until_next.fill(0.0)
		serial = 0

var audio_enabled := true
# Drive feeds accepted samples. Standalone render fixtures supply their own intervals.
var tick_driven := false
var _gravity := 9.81
var _next_impact := INF
## Standalone callers retain the original wheel-relative pools until opted in.
var quality := -1

var _water_flight: Spray
var _mud_flight: Spray
var _ripple_birth := PackedFloat64Array()
var _ripple_amplitude := PackedFloat32Array()
var _prepared := false
var _paused := false
var _pools_clear := true
var _vehicle_root: Node3D
var _wheel_nodes: Array[MeshInstance3D] = []
var _wheel_radii := PackedFloat32Array()
var _belt_speed := PackedFloat64Array()
var _water_droplets: MultiMeshInstance3D
var _water_multimesh: MultiMesh
var _mud_droplets: MultiMeshInstance3D
var _mud_multimesh: MultiMesh
var _rings: Array[MeshInstance3D] = []
var _ring_materials: Array[StandardMaterial3D] = []
var _audio_player: Splash
var _clock_s := 0.0
var _water_activity := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _mud_activity := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _water_active_wheels := 0
var _mud_active_wheels := 0
var _water_instance_cursor := 0
var _mud_instance_cursor := 0


## Bind the four source wheel meshes once. No imported mesh or material is mutated.
func prepare(visual: Dictionary, scene_parent: Node = null) -> bool:
	if _prepared:
		return false
	var root_value: Variant = visual.get("root")
	var nodes_value: Variant = visual.get("nodes")
	if not root_value is Node3D or typeof(nodes_value) != TYPE_DICTIONARY:
		return false
	var checked_wheels: Array[MeshInstance3D] = []
	for corner: String in CORNERS:
		var wheel_value: Variant = nodes_value.get(corner + "_WheelMesh")
		if not wheel_value is MeshInstance3D or (wheel_value as MeshInstance3D).mesh == null:
			return false
		checked_wheels.append(wheel_value as MeshInstance3D)
	_vehicle_root = root_value as Node3D
	_wheel_nodes = checked_wheels
	if visual.has("belt_speed_mps"):
		_belt_speed = visual.belt_speed_mps
	for wheel: MeshInstance3D in _wheel_nodes:
		var bounds := wheel.get_aabb()
		var radius := clampf(maxf(bounds.size.y, bounds.size.z) * 0.5, 0.035, 0.10)
		_wheel_radii.append(float(visual.get("contact_radius_m", radius)))
	if scene_parent != null and get_parent() == null:
		scene_parent.add_child(self)
	_audio_player = Splash.new()
	add_child(_audio_player)
	quality = clampi(quality, -1, 3)
	if quality != 0:
		_build_pools()
	_prepared = true
	return true


## Changing detail must preserve the lens response and the splash voice's entry latch.
func set_quality(level: int) -> void:
	level = clampi(level, 0, 3)
	if level == quality:
		return
	quality = level
	if not _prepared:
		return
	if quality == 0:
		_next_impact = INF
		_water_droplets.free()
		_mud_droplets.free()
		_water_multimesh = null
		_mud_multimesh = null
		_water_flight = null
		_mud_flight = null
		for ring in _rings:
			ring.free()
		_rings.clear()
		_ring_materials.clear()
		_ripple_birth.clear()
		_ripple_amplitude.clear()
	elif _water_multimesh == null:
		_build_pools()
	else:
		_resize_spray()
		_draw_spray()


## Animate only from the accepted environment/wheel snapshot and motion telemetry.
## `wheel_water_height_m` is an absolute render-world UP elevation, as in the physics contract.
func update_render(dt: float, telemetry: Dictionary, paused: bool, _night_weight: float = 0.0) -> void:
	if not _prepared:
		return
	_paused = paused
	var safe_dt := clampf(dt, 0.0, MAX_FRAME_DELTA_S) if is_finite(dt) else 0.0
	if _audio_player != null:
		_audio_player.stream_paused = paused
		if not audio_enabled and _audio_player.stream != null:
			_audio_player.reset()
	if paused:
		return
	if tick_driven and quality > 0:
		if not _pools_clear:
			_pools_clear = not _draw_spray()
		return
	var parsed := _read_render_inputs(telemetry)
	if not bool(parsed.get("ok", false)):
		_clear_activity()
		return
	if not tick_driven:
		_clock_s += safe_dt
		if audio_enabled:
			_audio_player.update_entry(safe_dt, telemetry, _vehicle_root.global_position)
	_sample(safe_dt, telemetry, parsed, null)
	if quality > 0 and not _pools_clear:
		_dispatch_impacts()
		if not _draw_spray() and parsed.dry:
			_clear_activity()


## Capture even a one-tick water crossing. Never emit a whole frame at the
## peak of a brief pulse or infer release velocity from a later mesh pose.
func accept_tick(dt: float, state: PackedFloat64Array, telemetry: Dictionary, surface: Surface) -> void:
	_clock_s += dt
	if audio_enabled:
		_audio_player.update_entry(dt, telemetry, Vector3(state[1], -state[2], -state[0]))
	if quality == 0:
		return # The independent lens reads the current snapshot at draw time.
	_dispatch_impacts()
	if surface == null or not surface.sample_valid:
		return
	_gravity = surface.gravity
	var env: Dictionary = telemetry.environment
	var dry := true
	for i in 4:
		if env.wheel_depth_m[i] > 0 or env.wheel_submersion[i] > 0 or env.wheel_mud[i] > 0:
			dry = false
			break
	if dry and not surface.throwing:
		if _water_active_wheels > 0 or _mud_active_wheels > 0:
			_water_active_wheels = 0
			_mud_active_wheels = 0
		_water_activity.fill(0.0)
		_mud_activity.fill(0.0)
		if _water_flight != null:
			_water_flight.until_next.fill(0.0)
			_mud_flight.until_next.fill(0.0)
		return
	_sample(dt, telemetry, {dry = dry, environment = env, contacts = telemetry.wheel_in_contact,
		slips = telemetry.wheel_slip_speed_m_per_s, speed_m_per_s = telemetry.speed_m_per_s}, surface)


func _sample(safe_dt: float, telemetry: Dictionary, parsed: Dictionary, surface: Surface) -> void:
	var thrown: Variant = surface.throw_level if surface != null else telemetry.get("wheel_throw")
	var spin: Variant = telemetry.get("wheel_spin_rad_s")
	var forward: Variant = telemetry.get("forward_speed_m_per_s", parsed.speed_m_per_s)
	var throwing := false
	if quality > 0:
		if not _finite_number(forward) or not _valid_channel(spin) or not _valid_channel(thrown):
			_clear_activity()
			return
		if thrown != null:
			for amount: float in thrown:
				throwing = throwing or amount > 0.0
	if parsed.dry and not throwing and (quality <= 0 or _pools_clear):
		_clear_activity()
		return
	_pools_clear = false
	var environment: Dictionary = parsed.environment
	var contacts: PackedByteArray = parsed.contacts
	var slips: PackedFloat64Array = parsed.slips
	var speed := absf(float(parsed.speed_m_per_s))
	var body_submersion := float(environment.body_submersion)
	var water_depth := float(environment.water_depth_m)
	var motion := clampf((speed - 0.25) / 3.8, 0.0, 1.0) * 0.58
	if quality < 0:
		_update_pool_bounds()
	_water_active_wheels = 0
	_mud_active_wheels = 0
	_water_instance_cursor = 0
	_mud_instance_cursor = 0

	for wheel_index: int in 4:
		var wheel: MeshInstance3D = _wheel_nodes[wheel_index]
		var wheel_position := surface.hubs_world[wheel_index] if surface != null else wheel.global_position
		if not _vector3_is_finite(wheel_position):
			_water_activity[wheel_index] = 0.0
			_mud_activity[wheel_index] = 0.0
			_hide_wheel_pool(wheel_index)
			continue
		var slip := absf(float(slips[wheel_index]))
		var movement := maxf(motion, clampf((slip - 0.08) / 1.25, 0.0, 1.0))
		var submersion := float(environment.wheel_submersion[wheel_index])
		var surface_y := float(environment.wheel_water_height_m[wheel_index])
		var local_depth := float(environment.wheel_depth_m[wheel_index])
		var mud_fraction := float(environment.wheel_mud[wheel_index])
		var radius := _wheel_radii[wheel_index]
		var tire_bottom_y := wheel_position.y - radius
		var tire_top_y := wheel_position.y + radius
		var water_surface_intersects_tire := surface_y >= tire_bottom_y - 0.045 \
			and surface_y <= tire_top_y + 0.018
		var exposed_fraction := 1.0 - smoothstep(0.84, 0.98, submersion)
		var wet_fill := maxf(submersion, clampf(local_depth / maxf(radius * 2.0, 0.02), 0.0, 1.0))
		var water_level := movement * wet_fill * exposed_fraction
		var at_waterline := water_surface_intersects_tire and body_submersion < 0.99
		if not at_waterline:
			water_level = 0.0
		var mud_submersion := maxf(body_submersion, submersion)
		var mud_exposure := 1.0 - smoothstep(0.45, 0.82, mud_submersion)
		var mud_level := movement * mud_fraction * mud_exposure if contacts[wheel_index] != 0 else 0.0
		_water_activity[wheel_index] = clampf(water_level, 0.0, 1.0)
		_mud_activity[wheel_index] = clampf(mud_level, 0.0, 1.0)
		if _water_activity[wheel_index] > 0.035:
			_water_active_wheels += 1
		if _mud_activity[wheel_index] > 0.035:
			_mud_active_wheels += 1
		if quality >= 0:
			if quality > 0 and safe_dt > 0.0:
				var rim_speed := float(forward) if spin == null else float(spin[wheel_index]) * radius
				if surface != null:
					rim_speed = surface.rim_speed[wheel_index]
				elif _belt_speed.size() == 2:
					rim_speed = _belt_speed[wheel_index % 2]
				var spray := 0.0
				if at_waterline and submersion > 0.0 and local_depth > 0.0:
					# A spinning, unloaded wheel can paddle with zero reported ground slip.
					var paddle := smoothstep(0.2, 6.0, absf(rim_speed))
					spray = maxf(movement, paddle) * wet_fill * exposed_fraction
				var clods := mud_level if thrown == null else clampf(thrown[wheel_index], 0, 1) * mud_exposure
				_emit_spray(wheel_index, safe_dt, wheel_position, radius, surface_y,
					rim_speed, forward, spray, clods, surface)
			continue
		# Keep the measured activity for the lens even below the drop threshold.
		if _water_activity[wheel_index] <= 0.02 and _mud_activity[wheel_index] <= 0.02:
			_hide_wheel_pool(wheel_index)
			continue
		_sync_wheel_pool(wheel_index, wheel_position, radius, surface_y, water_depth,
			_water_activity[wheel_index], _mud_activity[wheel_index])
	if quality >= 0:
		return
	_water_droplets.global_transform = Transform3D.IDENTITY
	_mud_droplets.global_transform = Transform3D.IDENTITY
	_water_multimesh.visible_instance_count = _water_instance_cursor
	_mud_multimesh.visible_instance_count = _mud_instance_cursor


## Reset only this component's pools and voice; the source model remains untouched.
func reset() -> void:
	_gravity = 9.81
	_clock_s = 0.0
	_next_impact = INF
	_paused = false
	_pools_clear = false
	_clear_activity()
	if _audio_player != null:
		_audio_player.reset()


func diagnostic_snapshot() -> Dictionary:
	return {
		"prepared": _prepared,
		"water_active_wheels": 0 if _paused else _water_active_wheels,
		"mud_active_wheels": 0 if _paused else _mud_active_wheels,
		"water_activity_per_wheel": _water_activity.duplicate(),
		"mud_activity_per_wheel": _mud_activity.duplicate(),
		"water_drop_budget": _water_multimesh.instance_count if _water_multimesh != null else 0,
		"mud_drop_budget": _mud_multimesh.instance_count if _mud_multimesh != null else 0,
		"water_instances_visible": _water_multimesh.visible_instance_count if _water_multimesh != null else 0,
		"mud_instances_visible": _mud_multimesh.visible_instance_count if _mud_multimesh != null else 0,
		"ring_budget": _rings.size(),
		"audio_enabled": audio_enabled,
		"audio_pulses": _audio_player.pulses if _audio_player != null else 0,
		"paused": _paused,
		"clock_s": _clock_s,
	}


func _build_pools() -> void:
	var droplet_mesh := SphereMesh.new()
	droplet_mesh.radius = 1.0
	droplet_mesh.height = 2.0
	droplet_mesh.radial_segments = 8
	droplet_mesh.rings = 4
	_water_multimesh = _new_droplet_pool(droplet_mesh)
	_water_droplets = MultiMeshInstance3D.new()
	_water_droplets.name = "WaterDropPool"
	_water_droplets.multimesh = _water_multimesh
	_water_droplets.material_override = _drop_material(Color(0.66, 0.86, 0.9, 0.68), 0.12)
	_water_droplets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water_droplets.custom_aabb = AABB(Vector3(-8.0, -2.0, -8.0), Vector3(16.0, 6.0, 16.0))
	_water_droplets.top_level = true
	add_child(_water_droplets)

	_mud_multimesh = _new_droplet_pool(droplet_mesh)
	_mud_droplets = MultiMeshInstance3D.new()
	_mud_droplets.name = "MudClodPool"
	_mud_droplets.multimesh = _mud_multimesh
	_mud_droplets.material_override = _drop_material(Color(0.27, 0.16, 0.075, 0.86), 0.75)
	_mud_droplets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mud_droplets.custom_aabb = AABB(Vector3(-8.0, -2.0, -8.0), Vector3(16.0, 6.0, 16.0))
	_mud_droplets.top_level = true
	add_child(_mud_droplets)

	var ring_mesh := _make_ring_mesh()
	for wheel_index: int in 4:
		for ring_index: int in RING_COUNT_PER_WHEEL:
			var ring := MeshInstance3D.new()
			ring.name = "%sRipple%d" % [CORNERS[wheel_index], ring_index]
			ring.mesh = ring_mesh
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.top_level = true
			var material := StandardMaterial3D.new()
			material.roughness = 0.18
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			material.albedo_color = Color(0.35, 0.68, 0.72, 0.0)
			material.vertex_color_use_as_albedo = true
			material.render_priority = 2
			ring.material_override = material
			ring.visible = false
			add_child(ring)
			_rings.append(ring)
			_ring_materials.append(material)

	if quality > 0:
		_resize_spray()
	else:
		_update_pool_bounds()


func _new_droplet_pool(mesh: Mesh) -> MultiMesh:
	var pool := MultiMesh.new()
	pool.transform_format = MultiMesh.TRANSFORM_3D
	pool.use_colors = true
	pool.mesh = mesh
	if quality < 0:
		pool.instance_count = DROP_BUDGET_PER_KIND
	pool.visible_instance_count = 0
	return pool


func _drop_material(tint: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.roughness = roughness
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = tint
	material.render_priority = 2
	return material


func _make_ring_mesh() -> ArrayMesh:
	const SEGMENTS := 32
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for index: int in SEGMENTS:
		var angle0 := TAU * float(index) / float(SEGMENTS)
		var angle1 := TAU * float(index + 1) / float(SEGMENTS)
		var inner0 := Vector3(cos(angle0) * 0.92, 0.0, sin(angle0) * 0.92)
		var outer0 := Vector3(cos(angle0), 0.0, sin(angle0))
		var inner1 := Vector3(cos(angle1) * 0.92, 0.0, sin(angle1) * 0.92)
		var outer1 := Vector3(cos(angle1), 0.0, sin(angle1))
		var base := vertices.size()
		vertices.append_array(PackedVector3Array([inner0, outer0, inner1, outer1]))
		normals.append_array(PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]))
		colors.append_array(PackedColorArray([
			Color(1.0, 1.0, 1.0, 0.4), Color(1.0, 1.0, 1.0, 0.0),
			Color(1.0, 1.0, 1.0, 0.4), Color(1.0, 1.0, 1.0, 0.0),
		]))
		indices.append_array(PackedInt32Array([base, base + 2, base + 1, base + 1, base + 2, base + 3]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var ring := ArrayMesh.new()
	ring.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return ring


func _resize_spray() -> void:
	if _water_flight == null:
		_water_flight = Spray.new()
		_mud_flight = Spray.new()
		_ripple_birth.resize(_rings.size())
		_ripple_birth.fill(-INF)
		_ripple_amplitude.resize(_rings.size())
	var budget: int = SPRAY_BUDGET[quality]
	_water_flight.resize(budget)
	_mud_flight.resize(budget)
	for pool: MultiMesh in [_water_multimesh, _mud_multimesh]:
		pool.visible_instance_count = 0
		pool.instance_count = budget
	_water_droplets.global_transform = Transform3D.IDENTITY
	_mud_droplets.global_transform = Transform3D.IDENTITY


func _emit_spray(i: int, dt: float, hub: Vector3, radius: float, surface_y: float,
		rim_speed: float, forward: float, water: float, mud: float, surface: Surface) -> void:
	var carrier: Vector3
	var axle: Vector3
	if surface != null:
		carrier = surface.hub_velocities[i]
		axle = surface.right_axes[i]
	else:
		var body := _vehicle_root.global_basis.orthonormalized()
		carrier = -body.z * forward
		axle = _wheel_nodes[i].global_basis.x.normalized()
		if _belt_speed.size() == 2 or absf(axle.dot(body.x)) < 0.25:
			axle = body.x
		elif axle.dot(body.x) < 0:
			axle = -axle
	var rear := axle.cross(Vector3.UP).normalized()
	var side := axle * (-1.0 if i % 2 == 0 else 1.0)
	var bank := surface.ground_planes[i] if surface != null else Plane(Vector3.UP, hub.y - radius)
	_emit_fan(_water_flight, i, dt, water, hub, radius, Plane(Vector3.UP, surface_y), carrier, rear, side, rim_speed)
	_emit_fan(_mud_flight, i, dt, mud, hub, radius, bank, carrier, rear, side, rim_speed)
	if water > 0.035:
		var first := i * RING_COUNT_PER_WHEEL
		var last := first + 1
		if _clock_s - maxf(_ripple_birth[first], _ripple_birth[last]) >= RIPPLE_LIFETIME_S * 0.5:
			var oldest := first if _ripple_birth[first] <= _ripple_birth[last] else last
			_ripple_birth[oldest] = _clock_s
			_ripple_amplitude[oldest] = water
			_rings[oldest].global_position = Vector3(hub.x, surface_y + 0.008, hub.z)


## Fixed pool, independent emission clocks per wheel. Rewind the hub for drops
## born between render samples, then integrate in world space after release.
func _emit_fan(batch: Spray, i: int, dt: float, amount: float, hub: Vector3, radius: float,
		floor_plane: Plane, carrier: Vector3, rear: Vector3, side: Vector3, rim_speed: float) -> void:
	if amount < 0.001:
		batch.until_next[i] = 0.0
		return
	var water := batch == _water_flight
	var strength := sqrt(amount)
	var interval := 1.0 / (batch.drops.size() * 0.9 * strength)
	var age := dt - batch.until_next[i]
	while age > 0:
		var drop := batch.drops[batch.serial % batch.drops.size()]
		var variation := fposmod(0.618034 * batch.serial + 0.17 * i, 1.0)
		var angle := 0.28 + 0.62 * variation
		# Positive spin rolls forward (-Z), so tread leaves the patch towards +Z.
		drop.born = _clock_s - age
		drop.origin = hub - carrier * age + rear * (signf(rim_speed) * sin(angle) * radius)
		drop.origin.y = (floor_plane.d if water else drop.origin.y - radius * cos(angle)) + 0.006
		var fling := clampf(rim_speed, -12.0, 12.0)
		var spread := (0.35 + variation) * strength
		var lift := absf(fling) * sin(angle)
		if water:
			# Bow splash also occurs when the tire is sliding with locked brakes.
			lift = lift * 0.6 + 0.16 * carrier.length()
			spread *= 1.9
		drop.velocity = carrier + rear * (fling * cos(angle)) + side * spread
		drop.velocity.y += minf(3.0, lift)
		drop.gravity = _gravity
		# Solve the trajectory along the local ground normal. Compressed
		# tread can begin below the tangent, so release at its surface.
		var h := floor_plane.distance_to(drop.origin)
		if h < 0.0:
			drop.origin -= floor_plane.normal * h
			h = 0.0
		var vy := drop.velocity.dot(floor_plane.normal)
		var g := _gravity * floor_plane.normal.y
		if g > 0:
			drop.impact_age = (vy + sqrt(vy * vy + 2.0 * g * h)) / g
		else:
			drop.impact_age = -h / vy if vy < 0 else INF
		if not water and quality >= 2 and drop.impact_age <= DROP_LIFETIME_S:
			_next_impact = minf(_next_impact, drop.born + drop.impact_age)
		drop.size = radius * (0.045 + 0.07 * (1.0 - variation)) * (1.0 if water else 1.25)
		drop.opacity = 0.45 + 0.55 * strength
		batch.serial += 1
		age -= interval
	batch.until_next[i] = -age


# Process a crossing before retirement even if this sample spans both.
# Inspect the bounded pool only when the earliest candidate is due.
func _dispatch_impacts() -> void:
	if _clock_s < _next_impact:
		return
	_next_impact = INF
	if quality < 2:
		return
	for drop in _mud_flight.drops:
		if drop.born == -INF or drop.impact_age > DROP_LIFETIME_S:
			continue
		var when := drop.born + drop.impact_age
		if when > _clock_s:
			_next_impact = minf(_next_impact, when)
			continue
		var hit := drop.origin + drop.velocity * drop.impact_age
		hit.y -= 0.5 * drop.gravity * drop.impact_age * drop.impact_age
		drop.born = -INF
		mud_landed.emit(hit, drop.velocity + Vector3.DOWN * (drop.gravity * drop.impact_age), drop.size)


func _draw_spray() -> bool:
	var water := _draw_flight(_water_flight, _water_droplets)
	var mud := _draw_flight(_mud_flight, _mud_droplets)
	var active := water or mud
	for i in _rings.size():
		var phase := (_clock_s - _ripple_birth[i]) / RIPPLE_LIFETIME_S
		var ring := _rings[i]
		ring.visible = phase < 1.0
		if ring.visible:
			active = true
			var radius := _wheel_radii[i / RING_COUNT_PER_WHEEL] + 0.24 * phase
			ring.scale = Vector3(radius, 1.0, radius)
			var alpha := _ripple_amplitude[i] * 0.65 * (1.0 - phase)
			_ring_materials[i].albedo_color = Color(0.35, 0.68, 0.72, alpha)
	return active


func _draw_flight(batch: Spray, node: MultiMeshInstance3D) -> bool:
	var count := 0
	var bounds := AABB()
	var stretch := 1.6 if batch == _water_flight else 1.0
	for drop in batch.drops:
		var age := _clock_s - drop.born
		if age >= minf(DROP_LIFETIME_S, drop.impact_age):
			continue
		var point := drop.origin + drop.velocity * age + Vector3.DOWN * (0.5 * drop.gravity * age * age)
		bounds = AABB(point, Vector3.ZERO) if count == 0 else bounds.expand(point)
		var shape := Basis.from_scale(Vector3(1.0, stretch, 1.0) * drop.size)
		node.multimesh.set_instance_transform(count, Transform3D(shape, point))
		var alpha := drop.opacity * (1.0 - age / DROP_LIFETIME_S)
		node.multimesh.set_instance_color(count, Color(1.0, 1.0, 1.0, alpha))
		count += 1
	if count > 0:
		node.custom_aabb = bounds.grow(0.04)
	node.multimesh.visible_instance_count = count
	return count > 0


func _sync_wheel_pool(wheel_index: int, wheel_position: Vector3, radius: float,
		surface_y: float, total_water_depth: float, water_activity: float,
		mud_activity: float) -> void:
	var vehicle_basis := _vehicle_root.global_basis.orthonormalized()
	var side_axis := _outward_side_vector(wheel_index, 1.0)
	var rear_axis := vehicle_basis * Vector3(0.0, 0.0, 1.0)
	if _belt_speed.size() == 2:
		# In a pivot the opposing tracks throw spray in opposite directions.
		rear_axis *= signf(_belt_speed[wheel_index % 2])
	var wheel_depth_factor := clampf(total_water_depth / maxf(radius * 5.0, 0.1), 0.0, 1.0)
	var water_count := ceili(water_activity * DROPS_PER_WHEEL) if water_activity > 0.02 else 0
	var mud_count := ceili(mud_activity * DROPS_PER_WHEEL) if mud_activity > 0.02 else 0
	for drop_index: int in water_count:
		var water_age := fposmod(_clock_s * 0.93 + float(wheel_index) * 0.17 + float(drop_index) * 0.113, DROP_LIFETIME_S)
		var water_lift := 0.48 + 0.72 * water_activity + 0.12 * wheel_depth_factor
		var water_flight_y := 0.015 + water_lift * water_age - 1.35 * water_age * water_age
		if water_flight_y > 0.0:
			var water_origin := wheel_position
			water_origin.y = surface_y + 0.012
			var water_fan := side_axis * (0.055 + 0.04 * sin(float(drop_index) * 1.7)) + rear_axis * 0.045
			var water_position := water_origin + water_fan * water_age + Vector3.UP * water_flight_y
			var water_radius := 0.006 + 0.009 * water_activity
			var water_transform := Transform3D(Basis.IDENTITY.scaled(Vector3(water_radius, water_radius * 1.5, water_radius)), water_position)
			_water_multimesh.set_instance_transform(_water_instance_cursor, water_transform)
			_water_multimesh.set_instance_color(_water_instance_cursor, Color(1.0, 1.0, 1.0,
				(1.0 - water_age / DROP_LIFETIME_S) * water_activity))
			_water_instance_cursor += 1

	for drop_index: int in mud_count:
		var mud_age := fposmod(_clock_s * 0.74 + float(wheel_index) * 0.21 + float(drop_index) * 0.127 + 0.19, DROP_LIFETIME_S)
		var mud_lift := 0.38 + 0.68 * mud_activity
		var mud_flight_y := 0.012 + mud_lift * mud_age - 1.25 * mud_age * mud_age
		if mud_flight_y > 0.0:
			var mud_origin := wheel_position
			mud_origin.y = wheel_position.y - radius + 0.015
			var mud_fan := side_axis * (0.065 + 0.035 * cos(float(drop_index) * 1.3)) + rear_axis * 0.06
			var mud_position := mud_origin + mud_fan * mud_age + Vector3.UP * mud_flight_y
			var mud_radius := 0.007 + 0.012 * mud_activity
			var mud_transform := Transform3D(Basis.IDENTITY.scaled(Vector3(mud_radius, mud_radius, mud_radius)), mud_position)
			_mud_multimesh.set_instance_transform(_mud_instance_cursor, mud_transform)
			_mud_multimesh.set_instance_color(_mud_instance_cursor, Color(1.0, 1.0, 1.0,
				(1.0 - mud_age / DROP_LIFETIME_S) * mud_activity))
			_mud_instance_cursor += 1

	for ripple_index: int in RING_COUNT_PER_WHEEL:
		var ring_index := wheel_index * RING_COUNT_PER_WHEEL + ripple_index
		if water_activity > 0.035:
			var ring_phase := fposmod(_clock_s * 0.52 + float(wheel_index) * 0.13 + float(ripple_index) * 0.5, 1.0)
			var ring_radius := radius * (1.35 + 2.3 * ring_phase + 0.8 * water_activity)
			var ring := _rings[ring_index]
			ring.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(ring_radius, 1.0, ring_radius)),
				Vector3(wheel_position.x, surface_y + 0.008, wheel_position.z))
			var alpha := water_activity * 0.38 * (1.0 - ring_phase)
			_ring_materials[ring_index].albedo_color = Color(0.35, 0.68, 0.72, alpha)
			ring.visible = alpha > 0.008
		else:
			_rings[ring_index].visible = false
			_ring_materials[ring_index].albedo_color = Color(0.35, 0.68, 0.72, 0.0)


func _outward_side_vector(wheel_index: int, distance: float) -> Vector3:
	var side_sign := -1.0 if wheel_index in [0, 2] else 1.0
	return _vehicle_root.global_basis.orthonormalized() * Vector3(side_sign * distance, 0.0, 0.0)


func _clear_activity() -> void:
	if _pools_clear:
		return
	_pools_clear = true
	_next_impact = INF
	_water_activity.fill(0.0)
	_mud_activity.fill(0.0)
	_water_active_wheels = 0
	_mud_active_wheels = 0
	_water_instance_cursor = 0
	_mud_instance_cursor = 0
	if _water_flight != null:
		_water_flight.reset()
		_mud_flight.reset()
		_ripple_birth.fill(-INF)
	if _water_multimesh != null:
		_water_multimesh.visible_instance_count = 0
	if _mud_multimesh != null:
		_mud_multimesh.visible_instance_count = 0
	for ring: MeshInstance3D in _rings:
		ring.visible = false
	for material: StandardMaterial3D in _ring_materials:
		material.albedo_color = Color(0.35, 0.68, 0.72, 0.0)


func _update_pool_bounds() -> void:
	if _vehicle_root == null:
		return
	var center := _vehicle_root.global_position
	if not _vector3_is_finite(center):
		return
	var bounds := AABB(center - Vector3(4.0, 3.0, 4.0), Vector3(8.0, 6.0, 8.0))
	if _water_droplets != null:
		_water_droplets.custom_aabb = bounds
	if _mud_droplets != null:
		_mud_droplets.custom_aabb = bounds


func _hide_wheel_pool(wheel_index: int) -> void:
	if quality >= 0:
		return
	for ring_index: int in RING_COUNT_PER_WHEEL:
		var index := wheel_index * RING_COUNT_PER_WHEEL + ring_index
		_rings[index].visible = false
		_ring_materials[index].albedo_color = Color(0.35, 0.68, 0.72, 0.0)


func _read_render_inputs(telemetry: Dictionary) -> Dictionary:
	var environment_value: Variant = telemetry.get("environment")
	if typeof(environment_value) != TYPE_DICTIONARY:
		return {}
	var environment: Dictionary = environment_value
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
	var dry := true
	for index: int in 4:
		if not _finite_number(wheel_submersion[index]) or float(wheel_submersion[index]) < 0.0 \
				or float(wheel_submersion[index]) > 1.0 or not _finite_number(wheel_water_height[index]) \
				or not _finite_number(wheel_depth[index]) or float(wheel_depth[index]) < 0.0 \
				or not _finite_number(wheel_mud[index]) or float(wheel_mud[index]) < 0.0 \
				or float(wheel_mud[index]) > 1.0:
			return {}
		if wheel_submersion[index] > 0.0 or wheel_depth[index] > 0.0 or wheel_mud[index] > 0.0:
			dry = false
	var contacts_value: Variant = telemetry.get("wheel_in_contact")
	var slips_value: Variant = telemetry.get("wheel_slip_speed_m_per_s")
	var speed_value: Variant = telemetry.get("speed_m_per_s")
	if typeof(contacts_value) != TYPE_PACKED_BYTE_ARRAY or contacts_value.size() != 4 \
			or typeof(slips_value) != TYPE_PACKED_FLOAT64_ARRAY or slips_value.size() != 4 \
			or not _finite_number(speed_value):
		return {}
	for slip_value: Variant in slips_value:
		if not _finite_number(slip_value):
			return {}
	return {"ok": true, "dry": dry, "environment": environment, "contacts": contacts_value,
		"slips": slips_value, "speed_m_per_s": float(speed_value)}


static func _valid_channel(values: Variant) -> bool:
	if values == null:
		return true
	if not values is PackedFloat64Array or values.size() != 4:
		return false
	for value: float in values:
		if not is_finite(value):
			return false
	return true


static func _finite_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _vector3_is_finite(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)
