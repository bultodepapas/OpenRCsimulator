## Detachable display toys. Analytic animation on the flight clock, with no feedback to vehicle dynamics.
extends RefCounted

const LakeSurface := preload("res://physics/lake_surface.gd")
const Choice := preload("res://app_state/firework_choice.gd")
const Models := preload("res://assets/toy_fireworks/show.glb")
const Magnifier := preload("res://render/camera/magnifier.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Obstacles := preload("res://render/camera/camera_collision.gd")
const Clock := preload("res://render/shader_clock.gd")
const Exposure := preload("res://render/world/exposure.gd")
const Enamel := preload("res://render/toy_enamel.gdshader")
const Exhaust := preload("res://render/toy_exhaust.gdshader")
const Confetti := preload("res://render/toy_confetti.gdshader")
const Whistle := preload("res://assets/toy_fireworks/whistle.wav")
const Whoosh := preload("res://assets/toy_fireworks/whoosh.wav")
const Pop := preload("res://assets/toy_fireworks/pop.wav")
const KeyLabels := preload("res://ui/key_labels.gd")
const Frames := preload("res://render/frames.gd")
const Motion := preload("res://render/toy_firework_motion.gd")
const AircraftContacts := preload("res://render/toy_aircraft_contacts.gd")
const MAX_FLIGHT_S := 20.0
const BURST_S := 2.8
const SMOKE_S := 0.48
const BOMB_FUSE_S := 1.10
const MOTOR_S := 0.40
const GRAVITY := 9.81
const SURFACE_STEP_M := 0.08
const CUE_WINDOW_S := 0.06

# The display owns its events. Only observers with a connected signal pay for a receipt.
signal shot_finished(generation: int, shot_id: int, result: String, time_s: float, point: Vector3)

var use_native := true
var rack_state := PackedFloat64Array()
var traffic_source: Node
var finish := Choice.DEFAULT_SKIN
var _traffic: AircraftContacts
var _check_traffic := true
var _generation := 0
var _next_id := 1
var soundscape: Node
var allow_master_audio := false
var environment: RefCounted
var _batches := {}
var _toys: Array[MeshInstance3D] = []
var _active: Array[Display] = []


static func ceiling(env: RefCounted) -> float:
	var height: float = env.ground_max_height()
	var lake: Dictionary = env.lake
	if not lake.is_empty():
		height = maxf(height, float(lake.wave_bounds.max_amplitude_m) - float(lake.water_level_down_m))
	return height


func ground(x: float, z: float, time_s: float) -> float:
	return surface_height(environment, x, z, time_s)


static func surface_height(env: RefCounted, x: float, z: float, time_s: float) -> float:
	var height: float = env.ground(-z, x)[0]
	var lake: Dictionary = env.lake
	if not lake.is_empty() and height < float(lake.wave_bounds.max_amplitude_m) - float(lake.water_level_down_m):
		var shore := LakeSurface.shore_distance_validated(lake, -z, x)
		if shore >= 0.0:
			var water := -LakeSurface.contact_height_down_validated(lake, PackedFloat64Array([-z, x]), time_s, shore)
			height = maxf(height, water)
	return height


## The centre and both rates come from the same interpolated state as the visible mount.
## Use the accepted height for the safety lock, even before the first frame after reset.
func release_from_rack(world: Node3D, rocket: bool, clock_s: float, height_agl: float,
		fallback: PackedFloat64Array, wind: Vector3) -> String:
	var state := fallback if rack_state.is_empty() else rack_state
	var pivot := Frames.ned_to_render(state.slice(0, 3))
	var frame := Frames.quat_to_render(state.slice(6, 10))
	var velocity := frame * Frames.ned_to_render(state.slice(3, 6))
	var omega := frame * Frames.ned_to_render(state.slice(10, 13))
	return try_release(world, rocket, clock_s, velocity, height_agl, wind, omega, pivot)


func try_release(world: Node3D, rocket: bool, clock_s: float, velocity: Vector3, height_agl: float,
		wind := Vector3.ZERO, omega := Vector3.ZERO, pivot := Vector3.ZERO) -> String:
	if not is_finite(height_agl) or height_agl <= 1.0:
		return tr("Fly more than 1 m above the surface.")
	if not release(world, rocket, clock_s, velocity, wind, omega, pivot):
		return tr("No rockets left.") if rocket else tr("No toy bombs left.")
	return tr("Fireworks") + "    " + remaining()


## The helicopter beam stretches along X. The blimp's dropped centre
## must fit the same cabin on both lengths, so its tips are authored separately.
static func _rack(parent: Node3D, models: Node, fit: Dictionary, choice: String, gondola: bool) -> void:
	var bar := MeshInstance3D.new()
	bar.name = "FireworkRack"
	if gondola:
		bar.mesh = models.get_node("GondolaRackShort" if choice == "bombs" else "GondolaRack").mesh
	else:
		var span: float = fit.spans[0 if choice == "bombs" else -1]
		bar.mesh = models.get_node("FireworkRack").mesh
		bar.scale = Vector3(span / 430.0, fit.scale, fit.scale)
	bar.position = fit.rack * 0.001
	parent.add_child(bar)
	Magnifier.tag(bar)


## The artwork is part of the mesh. All detail levels share the same vertex
## colours and material. Only load the selected pair, with no per-frame work.
static func models_for(skin: String) -> PackedScene:
	if skin != Choice.DEFAULT_SKIN and Choice.SKINS.has(skin):
		return load("res://assets/toy_fireworks/%s.glb" % skin)
	return Models


## Home supplies a single preview carrier. Only the Corsair uses folding panels.
static func mount(id: String, choice: String, left: Node3D, right: Node3D, skin := "") -> Array[MeshInstance3D]:
	var toys: Array[MeshInstance3D] = []
	if not Choice.valid(id, choice) or left == null or right == null:
		return toys
	var models := Models.instantiate()
	var pair := models_for(skin)
	var bodies := models if pair == Models else pair.instantiate()
	var fit := Choice.fit(id)
	var seats: Array = fit.get("seats", [])
	if fit.has("rack"):
		_rack(left, models, fit, choice, id == Choice.BLIMP)
		for span: float in fit.spans:
			var mesh: Mesh = models.get_node("BombShoe" if seats.is_empty() else "RocketShoe").mesh
			var top := mesh.get_aabb().end.y * 1000.0 * float(fit.scale)
			seats.append(fit.rack + Vector3(span, 2.0 - top, 0))
	for i in seats.size():
		var kind := "Bomb" if i == 0 else "Rocket"
		if choice != "both" and choice != kind.to_lower() + "s":
			continue
		for side in [-1, 1]:
			var shoe := MeshInstance3D.new()
			shoe.name = kind + "Shoe"
			shoe.mesh = models.get_node(kind + "Shoe").mesh
			shoe.position = seats[i] * Vector3(side, 1, 1) * 0.001
			shoe.scale = Vector3.ONE * float(fit.scale)
			var toy := MeshInstance3D.new()
			toy.name = kind
			toy.mesh = bodies.get_node(kind).mesh
			shoe.add_child(toy)
			(left if side < 0 else right).add_child(shoe)
			Magnifier.tag(shoe)
			toys.append(toy)
	if bodies != models:
		bodies.free()
	models.free()
	return toys


func setup(id: String, choice: String, model: Node3D, skin := "") -> bool:
	finish = skin if Choice.SKINS.has(skin) else Choice.DEFAULT_SKIN
	# Rigid aircraft use the model frame, independent of the painted or batched skin.
	# The Corsair's folding panels share that frame at rest and move with their mounts.
	if id == "f4u-corsair-250":
		_toys = mount(id, choice, model.find_child("wing_left_fixed", true, false),
			model.find_child("wing_right_fixed", true, false), skin)
	else:
		_toys = mount(id, choice, model, model, skin)
	return not _toys.is_empty()


## A terminal crash stops the flight clock. Clear airborne displays without rearming.
func retire(reason := "crash") -> void:
	for show in _active:
		_finish(show, reason)
		show.free()
	_active.clear()
	_traffic = null
	_check_traffic = true
	rack_state = PackedFloat64Array()


func _finish(show: Display, reason: String) -> void:
	if show.closed:
		return
	show.closed = true
	var impact := is_finite(show.burst_s)
	shot_finished.emit(show.generation, show.shot_id, reason,
		show.launch_s + (show.burst_s if impact else show._last_s),
		show.impact_position if impact else show.origin + show.body.position)


func reset() -> void:
	retire("reset")
	_generation += 1
	for toy in _toys:
		toy.show()


func release(world: Node3D, rocket: bool, clock_s: float, velocity: Vector3,
		wind := Vector3.ZERO, omega := Vector3.ZERO, pivot := Vector3.ZERO) -> bool:
	for slot in _toys.size():
		var toy := _toys[slot]
		if toy.visible and (toy.name == &"Rocket") == rocket:
			var show := Display.new()
			world.add_child(show)
			_active.append(show)
			show.cue_started.connect(_balance_cues)
			# The carrier may go straight Home, without a reset or another draw.
			show.tree_exiting.connect(_finish.bind(show, "exit"), CONNECT_ONE_SHOT)
			show.generation = _generation
			show.shot_id = _next_id
			_next_id += 1
			var inherited := velocity + omega.cross(toy.global_position - pivot)
			show.start(toy, rocket, clock_s, inherited, soundscape, slot, _batches, allow_master_audio, wind, use_native)
			if is_instance_valid(traffic_source) and _traffic == null and _check_traffic:
				_traffic = AircraftContacts.new()
				_traffic.sample(traffic_source, clock_s)
				# Avoid scanning solo scene children on every draw. Recheck on the
				# next release when the field or its traffic can have changed.
				if _traffic.empty_field():
					_traffic = null
					_check_traffic = false
			toy.hide()
			return true
	return false


## Reduce overlapping transients by 1/sqrt(N). Only visit voices on a launch or pop.
func _balance_cues(clock_s: float) -> void:
	var group: Array[Display] = []
	for show in _active:
		if show.audio != null and absf(show.cue_s - clock_s) <= CUE_WINDOW_S:
			group.append(show)
	var trim := linear_to_db(1.0 / sqrt(group.size()))
	for show in group:
		show.audio.volume_db = show.cue_db + trim
		show.audio.max_db = -3.0 + trim


func remaining() -> String:
	var counts := {}
	for toy in _toys:
		var key := KEY_M if toy.name == &"Rocket" else KEY_X
		counts[key] = counts.get(key, 0) + int(toy.visible)
	var parts := PackedStringArray()
	for key: int in counts:
		parts.append("%s × %d" % [KeyLabels.label(key), counts[key]])
	return "    ".join(parts)


func present(clock_s: float, ground: Callable, obstacles: Dictionary = {}, paused := false,
		ceiling := INF) -> void:
	if _active.is_empty():
		return
	if _traffic != null and not paused:
		_traffic.sample(traffic_source, clock_s)
	var airborne := false
	for i in range(_active.size() - 1, -1, -1):
		var show := _active[i]
		var done := show.finished(clock_s, ground, obstacles, paused, ceiling, _traffic)
		if not show.closed and is_finite(show.burst_s):
			_finish(show, show.contact_proxy.get("kind", "surface"))
		if done:
			_active.remove_at(i)
			_finish(show, "rewind" if clock_s < show.launch_s else "expired")
			show.free()
		elif show.body.visible:
			airborne = true
	if not airborne:
		_traffic = null
	_check_traffic = true


## One display per released toy. Only the body is stepped on the CPU.
class Display extends Node3D:
	signal cue_started(clock_s: float)

	var shot_id: int
	var generation: int
	var closed := false
	var wind: Vector3
	var boost: Vector3
	var drag: float
	var burn_s: float
	var hit_radius: float
	var hit_offset: Vector3
	var origin: Vector3
	var impact_position: Vector3
	var motion: RefCounted
	var _frame: Basis
	var _curvature: float
	var _reach: float
	var _stop_s: float
	var cue_s: float
	var cue_db: float
	var _floor_offset: float
	var body := MeshInstance3D.new()
	var trail: MultiMeshInstance3D
	var confetti: MultiMeshInstance3D
	var audio: AudioStreamPlayer3D
	var size_factor: float
	var velocity: Vector3
	var launch_s: float
	var burst_s := INF
	var contact_proxy := {}
	var rocket: bool
	var _last_s := 0.0
	var _soundscape: Node
	var _paused := false
	var _slot: int
	var _batches: Dictionary

	func start(toy: MeshInstance3D, powered: bool, clock_s: float, inherited: Vector3,
			mixer: Node, slot: int, batches: Dictionary, master_audio := false,
			air := Vector3.ZERO, use_native := true) -> void:
		name = "Firework"
		origin = toy.global_position
		global_position = origin
		rocket = powered
		launch_s = clock_s
		_slot = slot
		_batches = batches
		body.mesh = toy.mesh
		body.basis = toy.global_basis
		size_factor = body.basis.x.length()
		_frame = body.basis.orthonormalized()
		add_child(body)
		Magnifier.tag(body)
		velocity = inherited - _frame.y * 1.5
		wind = air if air.is_finite() else Vector3.ZERO
		drag = 0.14 if rocket else 0.10
		# The modelled envelope excludes the thin fins. All finishes share these dimensions.
		hit_radius = size_factor * (0.024 if rocket else 0.043)
		_reach = size_factor * (0.150 if rocket else 0.130) - hit_radius
		if rocket:
			var forward := -_frame.z
			velocity += forward * 4.0
			burn_s = MOTOR_S
			boost = forward * (15.0 / burn_s)
		_stop_s = burn_s if rocket else BOMB_FUSE_S
		# Bound the acceleration before and after burnout for the whole display.
		_curvature = (GRAVITY + boost.length() + drag * (velocity - wind).length()) * 0.125
		if use_native and ClassDB.class_exists(&"OpenRCNativeFireworkMotion"):
			motion = ClassDB.instantiate(&"OpenRCNativeFireworkMotion")
		else:
			motion = Motion.new()
		motion.configure(velocity, wind, boost, drag, burn_s)
		_soundscape = mixer
		if master_audio or is_instance_valid(_soundscape):
			audio = AudioStreamPlayer3D.new()
			audio.unit_size = 16.0
			audio.max_distance = 220.0
			audio.pitch_scale = 0.96 + 0.02 * slot
			body.add_child(audio)
			_play(Whoosh if rocket else Whistle, -4.0 if rocket else -7.0, launch_s)

	func _play(cue: AudioStream, level_db: float, clock_s: float) -> void:
		if audio == null:
			return
		if is_instance_valid(_soundscape):
			audio.bus = _soundscape.output_bus()
		audio.stream = cue
		cue_s = clock_s
		cue_db = level_db
		cue_started.emit(clock_s)
		audio.play()

	func path(t: float) -> Vector3:
		return motion.position_at(t)

	func finished(clock_s: float, ground: Callable, obstacles: Dictionary, paused: bool, ceiling: float, traffic: AircraftContacts = null) -> bool:
		var age := clock_s - launch_s
		if age < 0.0:
			return true
		if audio != null and _paused != paused:
			_paused = paused
			audio.stream_paused = paused
		if body.visible and age > _last_s:
			_advance(minf(age, MAX_FLIGHT_S), ground, obstacles, ceiling, traffic)
		if body.visible and age >= MAX_FLIGHT_S:
			return true # Left the field without contact.
		if age >= burst_s + BURST_S:
			return true
		if not Policy.effects_allowed():
			if trail != null:
				body.material_override = null
				trail.free()
				trail = null
			if confetti != null:
				confetti.free()
				confetti = null
			return false
		var density := Policy.effect_density()
		if body.visible and trail == null and age < _stop_s + SMOKE_S:
			_make_trail()
		if not body.visible and confetti == null:
			_make_confetti()
		# Switch the immutable buffers in place. Keep the original clocks and audio.
		if confetti != null and confetti.multimesh.instance_count != int(256 * density):
			confetti.multimesh = _buffer(int(256 * density))
		if trail != null:
			if age >= _stop_s + SMOKE_S:
				body.material_override = null
				trail.free()
				trail = null
			else:
				var puffs := int(96 * density)
				if trail.multimesh.instance_count != puffs + 12:
					trail.multimesh = _buffer(puffs + 12)
					trail.material_override.set_shader_parameter("puff_count", puffs)
		return false

	# Keep the previous rail roll. At a vertical reversal there is no unique
	# shortest arc, so pitch around the previous right axis deterministically.
	func _place(t: float, offset: Vector3) -> void:
		var speed: Vector3 = motion.velocity_at(t)
		if speed.length_squared() > 0.001:
			var axis := speed.normalized()
			var turn := Quaternion(_frame.x, PI) if -_frame.z.dot(axis) < -0.999999 else Quaternion(-_frame.z, axis)
			_frame = (Basis(turn) * _frame).orthonormalized()
		# One transform notification for both rotation and translation.
		body.transform = Transform3D(_frame.scaled(Vector3.ONE * size_factor), offset)

	func _axis(t: float) -> Vector3:
		var speed: Vector3 = motion.velocity_at(t)
		return speed.normalized() if speed.length_squared() > 0.001 else -_frame.z

	# Use the whole envelope for one inexpensive broad sweep. Only near a
	# candidate do we sweep the overlapping spheres along the body axis.
	func _solid(a: Vector3, b: Vector3, r: float, lo: float, hi: float,
			obstacles: Dictionary, traffic: AircraftContacts) -> Dictionary:
		var hit := Obstacles.sweep(obstacles, a, b, r, 0.0)
		if traffic != null:
			var plane := traffic.sweep(a, b, r, launch_s + lo, launch_s + hi)
			if plane.fraction < hit.fraction:
				return plane
		return hit

	func _advance(age: float, ground: Callable, obstacles: Dictionary, ceiling: float,
			traffic: AircraftContacts) -> void:
		var offset := body.position
		while _last_s < age:
			var next := minf(age, _last_s + 0.05)
			if _last_s < burn_s:
				next = minf(next, burn_s)
			var start := origin + offset
			offset = path(next)
			var end := origin + offset
			# Maximum chord error is bounded by acceleration * dt² / 8.
			var span := next - _last_s
			var margin := _curvature * span * span
			var bound := hit_radius + _reach + margin
			var near_floor := minf(start.y, end.y) <= ceiling + bound
			var near_solid := (not obstacles.is_empty() or traffic != null) and \
				_solid(start, end, bound, _last_s, next, obstacles, traffic).has("proxy")
			if near_floor or near_solid:
				if _trace(start, next, ground, obstacles, traffic, ceiling, near_solid):
					return
			_last_s = next
		_place(age, offset)

	func _trace(start: Vector3, until: float, ground: Callable, obstacles: Dictionary, traffic: AircraftContacts,
			ceiling: float, solids: bool) -> bool:
		var lo := _last_s
		var a := start
		var start_axis := _axis(lo)
		while lo < until:
			var hi := minf(until, lo + 1.0 / 120.0)
			var b := origin + path(hi)
			var end_axis := _axis(hi)
			var best := Obstacles.CLEAR
			var along := 0.0
			if solids:
				for i in range(-3, 4):
					var offset := _reach * (float(i) / 3.0)
					var hit := _solid(a + start_axis * offset, b + end_axis * offset, hit_radius, lo, hi, obstacles, traffic)
					if hit.fraction < best.fraction:
						best = hit
						along = offset
			var t := lerpf(lo, hi, best.fraction)
			if minf(a.y, b.y) <= ceiling + hit_radius + _reach + 0.001 and _surface_hit(lo, t, ground, ceiling):
				return true
			if best.has("proxy"):
				contact_proxy = best.proxy
				_place(t, path(t))
				hit_offset = _axis(t) * along
				impact_position = body.global_position + hit_offset
				_impact(t, ground.call(impact_position.x, impact_position.z, launch_s + t))
				return true
			lo = hi
			a = b
			start_axis = end_axis
		return false

	# A bank can touch the middle or the tail first. Sample each support at its
	# own horizontal position, including the local wave height at that instant.
	func _floor_at(t: float, ground: Callable, ceiling: float) -> float:
		var center := origin + path(t)
		var nose := _axis(t) * _reach
		for i in range(1, -2, -1):
			var point := center + nose * i
			if point.y > ceiling + hit_radius:
				continue
			var height: float = ground.call(point.x, point.z, launch_s + t)
			if is_finite(height) and point.y <= height + hit_radius:
				hit_offset = nose * i
				return height
		return -INF

	func _surface_hit(start: float, end: float, ground: Callable, ceiling: float) -> bool:
		var from: Vector3 = motion.velocity_at(start)
		var to: Vector3 = motion.velocity_at(end)
		var distance := maxf(from.length(), to.length()) * (end - start)
		var steps := maxi(1, ceili(distance / SURFACE_STEP_M))
		var lo := start
		for i in range(1, steps + 1):
			var hi := lerpf(start, end, float(i) / steps)
			var floor_y := _floor_at(hi, ground, ceiling)
			if not is_finite(floor_y):
				lo = hi
				continue
			for _iteration in 10:
				var mid := (lo + hi) * 0.5
				var height := _floor_at(mid, ground, ceiling)
				if is_finite(height):
					hi = mid
					floor_y = height
				else:
					lo = mid
			_place(hi, path(hi))
			impact_position = body.global_position + hit_offset
			impact_position.y = floor_y
			_impact(hi, floor_y)
			return true
		return false

	func _impact(t: float, floor_y: float) -> void:
		burst_s = t
		_stop_s = minf(_stop_s, t)
		body.hide()
		if audio != null:
			audio.global_position = impact_position
		_play(Pop, -2.0, launch_s + t)
		if trail != null:
			trail.material_override.set_shader_parameter("stop_s", _stop_s)
		_floor_offset = maxf(-6.0, floor_y - impact_position.y + 0.03) if is_finite(floor_y) else -6.0

	func _make_confetti() -> void:
		confetti = _batch(Confetti, int(256 * Policy.effect_density()))
		confetti.global_position = impact_position
		confetti.custom_aabb = AABB(Vector3(-9, -7, -9), Vector3(18, 14, 18))
		var mat: ShaderMaterial = confetti.material_override
		mat.set_shader_parameter("duration", BURST_S)
		mat.set_shader_parameter("impact_clock", Clock.value(launch_s + burst_s))
		mat.set_shader_parameter("floor_offset", _floor_offset)
		mat.set_shader_parameter("drift", wind)

	func _make_trail() -> void:
		# No extra light, draw or shadow map. The imported material stays on
		# mounted toys and all daytime shots.
		if Exposure.last > Exposure.DAY * 1.5:
			var paint := body.mesh.surface_get_material(0) as StandardMaterial3D
			if paint != null:
				var warm := ShaderMaterial.new()
				warm.shader = Enamel
				warm.set_shader_parameter("launch_clock", Clock.value(launch_s))
				warm.set_shader_parameter("glow_s", _stop_s)
				warm.set_shader_parameter("roughness", paint.roughness)
				warm.set_shader_parameter("metal", paint.metallic)
				warm.set_shader_parameter("srgb", paint.vertex_color_is_srgb)
				body.material_override = warm
		var count := int(96 * Policy.effect_density())
		trail = _batch(Exhaust, count + 12)
		# Fixed emission interval. Include the maximum bow of the arc and puff
		# displacement once, avoiding a path evaluation and an AABB update per draw.
		trail.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).expand(path(_stop_s)).grow(
			4.0 + _curvature * _stop_s * _stop_s + (velocity.length() + 20.0) * 0.025)
		var mat: ShaderMaterial = trail.material_override
		mat.set_shader_parameter("puff_count", count)
		mat.set_shader_parameter("smoke", preload("res://assets/crash/smoke.png"))
		mat.set_shader_parameter("flame", preload("res://assets/crash/flame.png"))
		mat.set_shader_parameter("velocity", velocity)
		mat.set_shader_parameter("toy_scale", size_factor)
		mat.set_shader_parameter("launch_clock", Clock.value(launch_s))
		mat.set_shader_parameter("smoke_life", SMOKE_S)
		mat.set_shader_parameter("stop_s", _stop_s)
		mat.set_shader_parameter("wind", wind)
		mat.set_shader_parameter("boost", boost)
		mat.set_shader_parameter("drag", drag)
		mat.set_shader_parameter("burn_s", burn_s)

	# All toys share immutable quad buffers. The shader places each instance by ID.
	func _buffer(count: int) -> MultiMesh:
		if not _batches.has(count):
			var pool := MultiMesh.new()
			pool.transform_format = MultiMesh.TRANSFORM_3D
			pool.mesh = QuadMesh.new()
			pool.instance_count = count
			for i in count:
				pool.set_instance_transform(i, Transform3D.IDENTITY)
			_batches[count] = pool
		return _batches[count]

	func _batch(shader: Shader, count: int) -> MultiMeshInstance3D:
		var node := MultiMeshInstance3D.new()
		node.multimesh = _buffer(count)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("slot", _slot)
		mat.set_shader_parameter("rocket", rocket)
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		Magnifier.tag(node)
		return node
