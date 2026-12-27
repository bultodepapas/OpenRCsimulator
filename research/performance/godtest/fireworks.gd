## Observe the live flight controls. Never step a display or the flight here.
extends Node

const Policy := preload("res://render/lighting/lighting_policy.gd")
const Lake := preload("res://physics/lake_surface.gd")
var reason := ""
var done := false
var receipt := {launches = [], photos = [], cleared = false}
var _flight: Node
var _kit: RefCounted
var _config: Dictionary
var _pending: Array[bool] = []
var _toys: Array[Node] = []
var _parts: Array[Array] = []
var _next_s := 0.0
var _camera: Camera3D
var _original: Camera3D
var _writer: RefCounted
var _scheduled := false
var _shots := {}
var _audio_bus: StringName
var _obstacles: Dictionary


func start(flight: Node, config: Dictionary) -> void:
	_flight = flight
	_config = config
	_kit = flight._fireworks
	var mode: String = config.firework_vfx
	receipt.loadout = config.fireworks
	receipt.salvo = config.salvo
	receipt.vfx = mode
	if _kit == null or flight.firework_choice != config.fireworks:
		reason = "firework racks missing or wrong load"
		return
	if config.aircraft == "rc-blimp-5m":
		if not _kit.allow_master_audio:
			reason = "airship firework audio disabled"
			return
		_audio_bus = &"Master"
		_obstacles = flight._obstacle_world
	elif is_instance_valid(_kit.soundscape):
		_audio_bus = _kit.soundscape.output_bus()
		_obstacles = flight._camera_obstacles
	else:
		reason = "firework flight audio missing"
		return
	if Policy.reduced_flashes != (mode == "reduced") or Policy.show_vfx != (mode != "off") \
			or Policy.quality != ("high" if mode == "high" else "standard"):
		reason = "effective firework lighting differs from the requested profile"
		return
	var mounted := 0
	for rocket in [false, true]:
		if config.fireworks == ("bombs" if rocket else "rockets"): continue
		var count := 4 if rocket else 2
		mounted += count
		for i in (count if config.salvo else 1):
			_pending.append(rocket)
	if _kit._toys.size() != mounted or not _kit._active.is_empty():
		reason = "unexpected initial firework inventory"
		return
	process_priority = 1000 # Read this frame's finished presentation before the draw.
	# Helicopter takeoff ends on entry into the hover band. Let it settle above 1 m.
	_next_s = flight.session.sim.time() + (1.5 if config.aircraft == "xcell-60-research" else 0.25)
	if config.captures:
		_original = flight.get_viewport().get_camera_3d()
		_camera = Camera3D.new()
		_camera.environment = _original.environment
		_camera.cull_mask = _original.cull_mask
		_camera.fov = 42.0
		add_child(_camera)


func _process(_delta: float) -> void:
	if done or not reason.is_empty(): return
	var now: float = _flight.session.sim.time()
	if _writer != null and not _scheduled and _writer.finish(false):
		reason = _writer.error
		_writer = null
		if not reason.is_empty(): return
	while not _pending.is_empty() and now >= _next_s:
		_launch(_pending.pop_front())
		if not reason.is_empty(): return
		if not _config.salvo: _next_s = now + 0.7
	for index in _toys.size():
		var toy := _toys[index]
		var record: Dictionary = receipt.launches[index]
		if record.has("cleared_tick"): continue
		if not is_instance_valid(toy):
			if not record.has("impact_s") or not record.has("pop"):
				reason = "toy disappeared without a confirmed impact and pop"
				return
			for part: WeakRef in _parts[index]:
				if part.get_ref() != null:
					reason = "firework mesh, particle batch or voice survived display cleanup"
					return
			record.cleared_tick = _flight.session.sim.tick
			record.voice_freed = true
			continue
		_observe(toy, record, now, _parts[index])
		if not reason.is_empty(): return
	if _pending.is_empty() and _kit._active.is_empty() and _writer == null:
		for record: Dictionary in receipt.launches:
			if not record.has("cleared_tick"):
				reason = "firework removed from active list before display cleanup"
				return
		receipt.cleared = true
		if _config.captures and receipt.photos.size() != (4 if _config.fireworks == "both" else 2):
			reason = "missing firework launch or impact capture"
		done = true


func _launch(rocket: bool) -> void:
	# Synchronous dispatch through the shell and GUI keeps a salvo on one accepted tick.
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_M if rocket else KEY_X
		event.keycode = event.physical_keycode
		event.pressed = pressed
		_flight.get_viewport().push_input(event, true)
	if _kit._active.size() != _toys.size() + 1 or _kit._active.back().rocket != rocket:
		reason = "firework key was refused or released the wrong toy"
		return
	var toy: Node = _kit._active.back()
	var mounted: Node3D = _kit._toys[toy._slot]
	if not is_instance_valid(toy.audio) or mounted.visible:
		reason = "firework launch did not empty the rack and create a voice"
		return
	var size_factor: float = toy.size_factor
	if not is_finite(size_factor) or size_factor <= 0.0 \
			or not mounted.global_basis.get_scale().abs().is_equal_approx(Vector3.ONE * size_factor) \
			or mounted.global_position.distance_to(toy.global_position) > 0.002:
		reason = "firework release differs from the mounted toy"
		return
	_toys.append(toy)
	_parts.append([weakref(toy.body), weakref(toy.audio)])
	receipt.launches.append({kind = "rocket" if rocket else "bomb", slot = toy._slot, size_factor = size_factor,
		launch_s = toy.launch_s, launch_tick = _flight.session.sim.tick,
		launch_m = _xyz(toy.global_position), velocity_mps = _xyz(toy.velocity)})


static func _xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


## Sample the installed field independently of the display's height callback.
## Keep proxy dimensions so the offline reducer can test the actual contact point.
func _contact(toy: Node, record: Dictionary) -> void:
	var p: Vector3 = toy.body.global_position
	record.impact_s = toy.launch_s + toy.burst_s
	record.impact_tick = _flight.session.sim.tick
	record.impact_m = _xyz(p)
	var field: RefCounted = _flight.session.environment
	var height: float = field.ground(-p.z, p.x)[0]
	record.surface = "ground"
	if not field.lake.is_empty():
		var water := -Lake.water_height_down(field.lake, -p.z, p.x, record.impact_s)
		if is_finite(water) and water > height:
			height = water
			record.surface = "water"
	record.surface_y_m = height
	var proxy: Dictionary = toy.contact_proxy
	if not proxy.is_empty():
		if not _obstacles.proxies.has(proxy):
			reason = "firework contacted a proxy outside the installed field"
			return
		record.surface = "obstacle"
		record.proxy = proxy
	elif not is_finite(height) or absf(p.y - height - 0.04 * record.size_factor) > 0.002:
		reason = "firework burst away from the field surface"


func _observe(toy: Node, record: Dictionary, now: float, parts: Array) -> void:
	var enabled := Policy.effects_allowed()
	var age: float = now - toy.launch_s
	if age <= 0.0: return
	if toy.audio == null or toy.audio.bus != _audio_bus:
		reason = "firework voice missing or on the wrong bus"
		return
	if toy.body.visible:
		if not toy.body.global_basis.get_scale().abs().is_equal_approx(Vector3.ONE * record.size_factor):
			reason = "firework changed size in flight"
			return
		if not record.has("trail"):
			record.trail = toy.trail.multimesh.instance_count if toy.trail != null else 0
			if toy.trail != null: parts.append(weakref(toy.trail))
			if (record.trail > 0) != enabled:
				reason = "unexpected firework exhaust"
				return
		if not record.has("cue") and toy.audio.playing:
			record.cue = toy.audio.stream.resource_path.get_file()
		if age >= 0.12: _photo(record.kind, "launch", toy, now)
		return
	if not record.has("impact_s"):
		if not record.has("cue"):
			reason = "no playing launch cue before impact"
			return
		_contact(toy, record)
		if not reason.is_empty(): return
		record.confetti = toy.confetti.multimesh.instance_count if toy.confetti != null else 0
		if toy.confetti != null:
			parts.append(weakref(toy.confetti))
			if toy.confetti.global_position.distance_to(toy.body.global_position) > 0.002:
				reason = "confetti origin differs from firework contact"
				return
		if (record.confetti > 0) != enabled:
			reason = "unexpected firework confetti"
			return
	if not record.has("pop") and toy.audio.playing:
		record.pop = toy.audio.stream.resource_path.get_file()
	if now - record.impact_s >= 0.35: _photo(record.kind, "impact", toy, now)


func _photo(kind: String, stage: String, toy: Node, now: float) -> void:
	var key := kind + "-" + stage
	if _camera == null or _writer != null or _shots.has(key): return
	_shots[key] = true
	var target: Vector3 = toy.body.global_position
	var side := Vector3.UP.cross(toy.velocity).normalized()
	if side.is_zero_approx(): side = Vector3.RIGHT
	if stage == "launch":
		target -= toy.velocity.normalized() * (0.8 * toy.size_factor)
		_camera.look_at_from_position(target + (side * 3.8 + Vector3.DOWN * 0.4) * toy.size_factor, target)
	else:
		target.y += 1.7
		_camera.look_at_from_position(target + side * 10.0 + Vector3.UP * 2.2, target)
	_camera.make_current()
	var script: Script = load(get_script().resource_path.get_base_dir().path_join("club_capture.gd"))
	_writer = script.new()
	_scheduled = true
	var sample := {file = "firework-" + key + ".jpg", time_s = now, slot = toy._slot,
		frame = Engine.get_frames_drawn()}
	RenderingServer.frame_post_draw.connect(_drawn.bind(sample), CONNECT_ONE_SHOT)


func _drawn(sample: Dictionary) -> void:
	_scheduled = false
	if get_viewport().get_camera_3d() != _camera:
		reason = "firework camera was replaced before capture"
	else:
		_writer.start(get_viewport(), _config.output_dir, sample)
		receipt.photos.append(sample)
	_original.make_current()


func stop() -> void:
	if is_instance_valid(_camera) and _camera.current and is_instance_valid(_original):
		_original.make_current()
	if _writer != null and not _scheduled: _writer.finish(true)
	set_process(false)
	queue_free()
