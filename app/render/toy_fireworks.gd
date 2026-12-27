## Detachable display toys. Analytic animation on the flight clock, with no vehicle or damage inputs.
extends RefCounted

const LakeSurface := preload("res://physics/lake_surface.gd")
const Choice := preload("res://app_state/firework_choice.gd")
const Models := preload("res://assets/toy_fireworks/show.glb")
const Magnifier := preload("res://render/camera/magnifier.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Obstacles := preload("res://render/camera/camera_collision.gd")
const Clock := preload("res://render/shader_clock.gd")
const Exhaust := preload("res://render/toy_exhaust.gdshader")
const Confetti := preload("res://render/toy_confetti.gdshader")
const Whistle := preload("res://assets/toy_fireworks/whistle.wav")
const Whoosh := preload("res://assets/toy_fireworks/whoosh.wav")
const Pop := preload("res://assets/toy_fireworks/pop.wav")
const KeyLabels := preload("res://ui/key_labels.gd")
const MAX_FLIGHT_S := 20.0
const BURST_S := 2.8
const SMOKE_S := 0.48
const RADIUS := 0.04
const SURFACE_STEP_M := 0.08
const CUE_WINDOW_S := 0.06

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


func try_release(world: Node3D, rocket: bool, clock_s: float, velocity: Vector3, height_agl: float) -> String:
	if not is_finite(height_agl) or height_agl <= 1.0:
		return tr("Fly more than 1 m above the surface.")
	if not release(world, rocket, clock_s, velocity):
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
	# Rigid aircraft use the model frame, independent of the painted or batched skin.
	# The Corsair's folding panels share that frame at rest and move with their mounts.
	if id == "f4u-corsair-250":
		_toys = mount(id, choice, model.find_child("wing_left_fixed", true, false),
			model.find_child("wing_right_fixed", true, false), skin)
	else:
		_toys = mount(id, choice, model, model, skin)
	return not _toys.is_empty()


## A terminal crash stops the flight clock. Clear airborne displays without rearming.
func retire() -> void:
	for show in _active:
		show.free()
	_active.clear()


func reset() -> void:
	retire()
	for toy in _toys:
		toy.show()


func release(world: Node3D, rocket: bool, clock_s: float, velocity: Vector3) -> bool:
	for slot in _toys.size():
		var toy := _toys[slot]
		if toy.visible and (toy.name == &"Rocket") == rocket:
			var show := Display.new()
			world.add_child(show)
			_active.append(show)
			show.cue_started.connect(_balance_cues)
			show.start(toy, rocket, clock_s, velocity, soundscape, slot, _batches, allow_master_audio)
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
	for i in range(_active.size() - 1, -1, -1):
		var show := _active[i]
		if show.finished(clock_s, ground, obstacles, paused, ceiling):
			_active.remove_at(i)
			show.free()


## One display per released toy. Only the body is stepped on the CPU.
class Display extends Node3D:
	signal cue_started(clock_s: float)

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
			mixer: Node, slot: int, batches: Dictionary, master_audio := false) -> void:
		name = "Firework"
		global_position = toy.global_position
		rocket = powered
		launch_s = clock_s
		_slot = slot
		_batches = batches
		body.mesh = toy.mesh
		body.basis = toy.global_basis
		size_factor = body.basis.x.length()
		add_child(body)
		Magnifier.tag(body)
		velocity = inherited - body.basis.y.normalized() * 1.5
		if rocket:
			velocity -= body.basis.z.normalized() * 19.0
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
		return velocity * t + Vector3.DOWN * (4.905 * t * t)

	func finished(clock_s: float, ground: Callable, obstacles: Dictionary, paused: bool, ceiling: float) -> bool:
		var age := clock_s - launch_s
		if age < 0.0:
			return true
		if audio != null and _paused != paused:
			_paused = paused
			audio.stream_paused = paused
		if body.visible and age > _last_s:
			_advance(minf(age, MAX_FLIGHT_S), ground, obstacles, ceiling)
		if body.visible and age >= MAX_FLIGHT_S:
			return true # Left the field without contact.
		if age >= burst_s + BURST_S:
			return true
		if not Policy.effects_allowed():
			if trail != null:
				trail.free()
				trail = null
			if confetti != null:
				confetti.free()
				confetti = null
			return false
		var density := Policy.effect_density()
		if body.visible and trail == null:
			_make_trail()
		if not body.visible and confetti == null:
			_make_confetti()
		# Switch the immutable buffers in place. Keep the original clocks and audio.
		if confetti != null and confetti.multimesh.instance_count != int(256 * density):
			confetti.multimesh = _buffer(int(256 * density))
		if trail != null:
			if age >= burst_s + SMOKE_S:
				trail.free()
				trail = null
			else:
				var puffs := int(96 * density)
				if trail.multimesh.instance_count != puffs + 12:
					trail.multimesh = _buffer(puffs + 12)
					trail.material_override.set_shader_parameter("puff_count", puffs)
				var tail := path(maxf(0.0, minf(age, burst_s) - SMOKE_S))
				trail.custom_aabb = AABB(tail, Vector3.ZERO).expand(body.position).grow(4.0)
		return false

	# Trace the arc in short chords against solids. Only sample the ground near
	# its upper bound. The downward parabola cannot dip below both endpoints.
	func _advance(age: float, ground: Callable, obstacles: Dictionary, ceiling: float) -> void:
		while _last_s < age:
			var next := minf(age, _last_s + 0.05)
			var start := body.global_position
			var hit := Obstacles.sweep(obstacles, start, global_position + path(next), RADIUS * size_factor, 0.0)
			var t := lerpf(_last_s, next, hit.fraction)
			var end := global_position + path(t)
			if minf(start.y, end.y) <= ceiling + RADIUS * size_factor and _surface_hit(t, ground):
				return
			body.position = path(t)
			if hit.has("proxy"):
				contact_proxy = hit.proxy
				_impact(t, ground.call(end.x, end.z, launch_s + t))
				return
			_last_s = next
		var direction := velocity + Vector3.DOWN * (9.81 * age)
		if direction.length_squared() > 0.001:
			var vertical := direction.cross(Vector3.UP).length_squared() < 0.001
			body.basis = Basis.looking_at(direction, Vector3.FORWARD if vertical else Vector3.UP).scaled(Vector3.ONE * size_factor)

	# Bound horizontal spacing independently of render rate. Search for the
	# earliest support crossing up to the first solid, including banks and waves.
	func _surface_hit(until_s: float, ground: Callable) -> bool:
		var distance := Vector2(velocity.x, velocity.z).length() * (until_s - _last_s)
		var steps := maxi(1, ceili(distance / SURFACE_STEP_M))
		var lo := _last_s
		for i in range(1, steps + 1):
			var hi := lerpf(_last_s, until_s, float(i) / steps)
			var point := global_position + path(hi)
			var floor_y: float = ground.call(point.x, point.z, launch_s + hi)
			if not is_finite(floor_y) or point.y > floor_y + RADIUS * size_factor:
				lo = hi
				continue
			for _iteration in 10:
				var mid := (lo + hi) * 0.5
				var probe := global_position + path(mid)
				var height: float = ground.call(probe.x, probe.z, launch_s + mid)
				if is_finite(height) and probe.y <= height + RADIUS * size_factor:
					hi = mid
					floor_y = height
				else:
					lo = mid
			body.position = path(hi)
			body.global_position.y = floor_y + RADIUS * size_factor
			_impact(hi, floor_y)
			return true
		return false

	func _impact(t: float, floor_y: float) -> void:
		burst_s = t
		body.hide()
		_play(Pop, -2.0, launch_s + t)
		if trail != null:
			trail.material_override.set_shader_parameter("stop_s", t)
		_floor_offset = maxf(-6.0, floor_y - body.global_position.y + 0.03) if is_finite(floor_y) else -6.0

	func _make_confetti() -> void:
		confetti = _batch(Confetti, int(256 * Policy.effect_density()))
		confetti.position = body.position
		confetti.custom_aabb = AABB(Vector3(-9, -7, -9), Vector3(18, 14, 18))
		var mat: ShaderMaterial = confetti.material_override
		mat.set_shader_parameter("duration", BURST_S)
		mat.set_shader_parameter("impact_clock", Clock.value(launch_s + burst_s))
		mat.set_shader_parameter("floor_offset", _floor_offset)

	func _make_trail() -> void:
		var count := int(96 * Policy.effect_density())
		trail = _batch(Exhaust, count + 12)
		var mat: ShaderMaterial = trail.material_override
		mat.set_shader_parameter("puff_count", count)
		mat.set_shader_parameter("smoke", preload("res://assets/crash/smoke.png"))
		mat.set_shader_parameter("flame", preload("res://assets/crash/flame.png"))
		mat.set_shader_parameter("velocity", velocity)
		mat.set_shader_parameter("toy_scale", size_factor)
		mat.set_shader_parameter("launch_clock", Clock.value(launch_s))
		mat.set_shader_parameter("smoke_life", SMOKE_S)
		mat.set_shader_parameter("stop_s", MAX_FLIGHT_S)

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
