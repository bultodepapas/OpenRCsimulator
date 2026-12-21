extends Node3D
## SC-SKY-01. Optional flight sibling. Only the owner of a verified physics
## flight may create it. All mutable state and resources die with this flight.
const Layers := preload("res://scenery/ambient/layers.gd")
const Scenery := preload("res://scenery/scenery.gd")
const Weather := preload("res://sim/native/weather_adapter.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Rain := preload("res://render/lens/rain_model.gd")
const World := preload("res://render/world/world.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const BlackbirdWitness := preload("res://scenery/ambient/blackbird_witness.gd")
const RB := preload("res://physics/rigid_body.gd")
const TICKS_PER_SECOND := 240
const WITNESS := 1
const BALLOON := 2
const TRAFFIC := 4
const FIREFLIES := 8
const SPRAY := 16
const RAINBOW := 32
const HABITAT := FIREFLIES | SPRAY | RAINBOW
const MODES := {"witness": WITNESS, "balloon": BALLOON, "traffic": TRAFFIC,
	"jet-east": TRAFFIC, "jet-west": TRAFFIC, "ice": TRAFFIC, "blackbird": TRAFFIC,
	"meteor": TRAFFIC, "disc": TRAFFIC, "fireflies": FIREFLIES, "spray": SPRAY,
	"rainbow": RAINBOW, "combined": BALLOON | TRAFFIC | HABITAT}
const FIXTURES := ["traffic", "jet-east", "jet-west", "ice", "blackbird", "meteor", "disc"]

var _session: Node
var _field: Node3D
var _native: RefCounted
var _balloon: Node3D
var _blackbird_witness: BlackbirdWitness
var _automatic_delay := 0
var _airborne_ticks := 0
var _blackbird_first_tick := 0
var _blackbird_end_tick := 0
var _flight_audio: Node
var _passes: Node3D
var _preparing_draw: SubViewport
var _habitat: Node3D
var _triangle: MeshInstance3D
var _anchors := PackedVector3Array()
var _features := 0
var _fixture := 0
var _seed := 0
var _random_route_seed := false
var _skin := -1
var _detail := 1
var _detailed_balloon := false
var _spare := 0
var _generation := 0
var _committed := -1
var _observed := -1
var _serial := 0
var _revision := 1
var _shown_tick := -1
var _fraction := 0.0
var _traffic_wind := Vector2.ZERO
var _view_id := 0
var _needs_bind := true
var _awaiting_restore := false
var _view := PackedFloat64Array()
var _ticket := PackedInt64Array()
var evaluations := 0
var accepted_batches := 0
var submitted_draws := 0
var last_failure := ""

## Draw once at launch, independently of the balloon, weather and flight RNGs.
## The native trajectory reaches its midpoint 12 seconds after its origin.
static func _roll_encounter(rng: RandomNumberGenerator) -> Dictionary:
	if rng.randi_range(1, 100) != 1:
		return {}
	return {delay = rng.randi_range(2, 32) * TICKS_PER_SECOND, seed = rng.randi()}


## Classic clouds start at 1,500 m, well above this surveyed segment.
static func _clear_corridor(sky: Dictionary) -> bool:
	return sky.get("preset") in ["clear", "classic"] and (sky.get("motion") != "aloft" \
		or sky.get("wind_aloft_speed_mps", 0.) == 0.)


static func install_flight(flight: Node, args: Dictionary, opts: Dictionary, model: String,
		rng: RandomNumberGenerator = null) -> Array[Node3D]:
	var views: Array[Node3D] = []
	if args.has("ambient-study") or model != "off":
		var scenery := _install(flight, args, opts, model)
		if scenery != null:
			views.append(scenery)
	# Reserve the balloon's single draw even while it is outside the camera.
	var budget := str(args.get("ambient-draws", "8"))
	if not budget.is_valid_int() or int(budget) <= views.size() or int(budget) > 8:
		return views
	if args.has("ambient-study") or args.has("capture") or args.has("trace") or args.has("visual_pose") \
			or args.has("approach") or not flight.landing_direction.is_empty() or flight._scripted \
			or flight._rig.view != "pilot" or not _clear_corridor(flight.sky_config) \
			or not flight.session.weather_is_calm() or _sun_elevation(flight._lighting, World.visual_state()) <= 3.:
		return views
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var encounter := _roll_encounter(rng)
	if not encounter.is_empty():
		# Separate native origins keep the balloon moving before and after the pass.
		var visitor := _install(flight, {}, opts, "off", encounter)
		if visitor != null:
			views.append(visitor)
	return views


static func _install(flight: Node, args: Dictionary, opts: Dictionary, model: String, encounter := {}) -> Node3D:
	var study := args.has("ambient-study")
	var mode := str(args.get("ambient-study", "balloon")) if encounter.is_empty() else "blackbird"
	if not MODES.has(mode) or (study and OS.has_feature("template_release")):
		return null
	if flight.session == null or flight._scripted or not flight.workshop_trial.is_empty() \
			or not flight.donor_visual.is_empty() or flight.landscape_id != "club_field" \
			or flight.field_path != flight.FieldLoader.DEFAULT_PATH or not is_instance_valid(flight._field_node) \
			or not opts.enabled or opts.file_explicit or not opts.theme.is_empty() \
			or not Scenery.layout_file_applies(flight.field, opts) or not flight._rc_track.is_empty() \
			or flight.session.stage_backend_identity().get("backend") != "native" \
			or not ClassDB.class_exists(&"OpenRCNativeAmbient"):
		print("ambient sky refused: stock Club flight and installed native class required")
		return null
	var skin_text := str(args.get("ambient-skin", "-1"))
	var seed_text := str(args.get("ambient-seed", "1" if study else "0"))
	var cap_text := str(args.get("ambient-draws", "8"))
	if not skin_text.is_valid_int() or not seed_text.is_valid_int() or not cap_text.is_valid_int() \
			or int(skin_text) < -1 or int(skin_text)>5 or int(seed_text)<0 or int(seed_text)>4294967295 \
			or int(cap_text)<0 or int(cap_text)>8:
		print("ambient sky refused: invalid seed, skin or draw allowance")
		return null
	var owner = load("res://scenery/ambient_sky.gd").new()
	owner.name = "AmbientSky" if encounter.is_empty() else "ClubFlyby"
	owner._automatic_delay = int(encounter.get("delay", 0))
	owner._features = MODES[mode]
	if owner._features & BALLOON and not load("res://scenery/ambient/balloon_route.gd").clear(flight._camera_obstacles):
		owner._features &= ~BALLOON
	if study and owner._features != WITNESS and mode != "blackbird" \
			and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		owner._features = 0
	if opts.quality != "high":
		owner._features &= ~FIREFLIES
	if owner._features == 0:
		print("ambient sky refused: route, renderer or detail")
		owner.free()
		return null
	owner._fixture = maxi(0, FIXTURES.find(mode))
	owner._detail = 3 if opts.quality == "high" else (1 if opts.quality == "low" else 2)
	if mode == "balloon" and not study:
		owner._detailed_balloon = model == "detailed"
		owner._detail = 3 if owner._detailed_balloon else 1
	owner._seed = int(encounter.get("seed", seed_text))
	owner._random_route_seed = study and mode == "blackbird" and not args.has("ambient-seed")
	owner._skin = int(skin_text)
	owner._spare = int(cap_text) if encounter.is_empty() else 1
	owner._field = flight._field_node
	owner._session = flight.session
	owner._view.resize(43)
	flight.add_child(owner)
	if not owner._bind():
		print("ambient sky refused: ", owner.last_failure)
		owner.free()
		return null
	if owner._blackbird_witness != null and owner._spare > 0:
		owner._preparing_draw = owner._passes.prepare_blackbird(flight._sun)
	elif mode == "balloon" and owner._balloon != null and owner._spare > 0:
		owner._preparing_draw = owner._balloon.prepare_draw(flight._sun, owner._seed, owner._skin)
	owner._session.resetting.connect(owner._transition)
	owner._session.sim.stepped.connect(owner._on_tick)
	print("ambient study bound class=OpenRCNativeAmbient mode=", mode, " tick=", owner._committed)
	return owner

## Direct launches can finish scene setup before the first loading frame.
func finish_preparation() -> void:
	if is_instance_valid(_preparing_draw) and not _preparing_draw.is_queued_for_deletion() \
			and RenderingServer.is_render_loop_enabled() and DisplayServer.window_can_draw():
		await RenderingServer.frame_post_draw
	_preparing_draw = null

func _bind() -> bool:
	_needs_bind = false
	var receipt: Dictionary = _session.last_transition()
	if _session.stage_backend_identity().get("backend") != "native" or receipt.get("kind") not in ["start", "restore"]:
		return _fail("unsupported flight transition")
	# Checkpoints carry current sky and aircraft state, but omit the original
	# traffic wind, schedule and eligibility history. Wait for a fresh start.
	var active := _features
	if receipt.kind == "restore":
		active &= ~TRAFFIC
	if active == 0:
		return _fail("traffic start context unavailable after restore")
	if active & TRAFFIC:
		var sky: Dictionary = get_parent().sky_config
		var speed := float(sky.get("wind_aloft_speed_mps", 0)) if sky.get("motion") == "aloft" else 0.0
		var bearing := deg_to_rad(float(sky.get("wind_aloft_from_deg", 0)))
		_traffic_wind = Vector2(-sin(bearing), -cos(bearing)) * speed
	var weather: Dictionary = {}
	if _features != WITNESS:
		var provider := Weather.provider_identity(_session)
		if not provider.get("ok", false):
			return _fail("weather provider unavailable")
		weather = provider.prepared_snapshot
	if _features & HABITAT and _habitat == null:
		_habitat = load("res://scenery/ambient/habitat.gd").new()
		add_child(_habitat)
		_anchors = _habitat.survey(_field, bool(_features & FIREFLIES), bool(_features & SPRAY), get_parent().field)
		_habitat.setup(Layers.PRIMARY)
	_native = ClassDB.instantiate(&"OpenRCNativeAmbient")
	if _random_route_seed and _generation != receipt.generation:
		var random := RandomNumberGenerator.new()
		random.randomize()
		_seed = random.randi()
	_generation = receipt.generation
	_observed = _session.sim.tick
	_committed = _observed + _automatic_delay
	var id := PackedInt64Array([1, _session.get_instance_id(), _generation, _committed,
		active, _fixture, _seed, _skin, _detail, _field.get_instance_id()])
	if not _native.configure(id, weather, _anchors):
		return _fail("native schema, weather or route refused")
	if _fixture == FIXTURES.find("blackbird"):
		if not _native.has_method(&"blackbird_tick_window"):
			return _fail("Blackbird study requires the matching native package")
		if not BlackbirdWitness.route_clear(get_parent()._camera_obstacles, _native.blackbird_route()):
			return _fail("Blackbird corridor obstructed or unavailable")
		# The straight-line acoustic model assumes still air.
		_blackbird_witness = BlackbirdWitness.new()
		_blackbird_witness.calm = weather.uniform[0] == 0 and _traffic_wind.is_zero_approx()
		if _automatic_delay and not _blackbird_witness.calm:
			return _fail("automatic flyby requires still air")
		var window: Vector2i = _native.blackbird_tick_window()
		_blackbird_first_tick = _committed + window.x
		_blackbird_end_tick = _committed + window.y
		_view.resize(49)
		print("Blackbird pass seed=", _seed)
	_ticket = PackedInt64Array([1, id[1], _generation, _field.get_instance_id(), active,
		_committed, 0, 0, _revision])
	if _features == WITNESS and _triangle == null:
		_triangle = _make_triangle()
		add_child(_triangle)
	if _features & BALLOON and _balloon == null:
		_balloon = load("res://scenery/ambient/balloon.gd").new(_detail, _detailed_balloon)
		add_child(_balloon)
		_balloon.configure(Layers.PRIMARY)
	if _features & TRAFFIC and _passes == null:
		_passes = load("res://scenery/ambient/passes.gd").new()
		add_child(_passes)
		if not _passes.setup(Layers.PRIMARY, _blackbird_witness != null):
			return _fail("pass mesh unavailable")
	_shown_tick = -1
	last_failure = ""
	return true

func bind_flight_audio(audio: Node) -> void:
	if _blackbird_witness == null or _passes == null:
		return
	_flight_audio = audio
	_bind_pass_voice()
	if not audio.soundscape.tree_entered.is_connected(_bind_pass_voice):
		audio.soundscape.tree_entered.connect(_bind_pass_voice, CONNECT_DEFERRED)
	if not _session.sim.paused_changed.is_connected(_passes.pause_sound):
		_session.sim.paused_changed.connect(_passes.pause_sound)


func _bind_pass_voice() -> void:
	if is_inside_tree() and is_instance_valid(_flight_audio) and _flight_audio.soundscape.is_inside_tree():
		_passes.bind_sound(_flight_audio.soundscape, _flight_audio.mix_updated)


func _retire() -> void:
	_native = null
	_needs_bind = false
	_clear()
	if _session.sim.stepped.is_connected(_on_tick):
		_session.sim.stepped.disconnect(_on_tick)
	# The flight may still be iterating over its views.
	_release.call_deferred()


func _release() -> void:
	if get_parent() != null:
		get_parent()._ambient_views.erase(self)
	queue_free()


func _transition() -> void:
	if _automatic_delay:
		_retire()
		return
	# Close the old epoch synchronously, including a restore with no tick signal.
	if _passes != null:
		_passes.pause_sound(true)
	_native = null
	_awaiting_restore = _session.last_transition().get("kind") == "restore"
	_needs_bind = not _awaiting_restore
	_revision += 1
	_clear()

func invalidate_view() -> void:
	if _blackbird_witness != null and _passes != null:
		_passes.pause_sound(true)
	_revision += 1
	_view_id = 0

func visual_restore_finished() -> void:
	if _awaiting_restore:
		_awaiting_restore = false
		_needs_bind = true

func _clear(stop_sound := true) -> void:
	hide()
	submitted_draws = 0
	if _passes != null:
		_passes.hide_all(stop_sound)
	if _habitat != null:
		_habitat.hide_all()
	if _balloon != null:
		_balloon.hide()

func _fail(reason: String) -> bool:
	last_failure = reason
	if _automatic_delay and _session.sim.stepped.is_connected(_on_tick):
		_retire()
	else:
		_native = null
		_clear()
	return false

func _on_tick(tick: int, _time: float, state: PackedFloat64Array, _loads: PackedFloat64Array,
		_inputs: PackedFloat64Array, _aux: PackedFloat64Array) -> void:
	if not is_inside_tree() or _native == null or tick == _observed:
		return
	if tick != _observed + 1:
		_fail("accepted tick gap")
	else:
		_observed = tick
		if _automatic_delay:
			# Only the flat Club disk has a known zero ground datum.
			var north := state[RB.POS]
			var east := state[RB.POS + 1]
			var airborne := -state[RB.POS + 2] > 10. and north * north + east * east < BlackbirdWitness.FLAT_RADIUS ** 2
			_airborne_ticks = _airborne_ticks + 1 if airborne else 0
			if not Engine.is_in_physics_frame() or _session.external_driver_enabled or not _session.crash.is_empty() \
					or (tick >= _blackbird_first_tick and _airborne_ticks < 5 * TICKS_PER_SECOND):
				_retire()

func flush() -> bool:
	if _native == null or _observed != _session.sim.tick:
		return false
	while _committed < _observed:
		var end := mini(_committed + 12, _observed)
		if not _native.accept(_generation, _committed + 1, end):
			return _fail("accepted interval refused")
		_committed = end
		accepted_batches += 1
	return true

func present(camera: Camera3D, lighting: Dictionary, sky: Dictionary, environment: Environment,
		capture := false) -> void:
	if _automatic_delay:
		if _native == null or _observed < _committed:
			return
		if _observed >= _blackbird_end_tick:
			_clear(false)
			if not _passes.pressure_playing():
				_retire()
			return
		if _observed >= _blackbird_first_tick and (capture or get_parent()._rig.view != "pilot" \
				or not _blackbird_witness.can_hear(camera.get_camera_transform().origin) \
				or not _clear_corridor(sky) or not _session.weather_is_calm()):
			_retire()
			return
	if _needs_bind and not _bind():
		return
	if not flush() or not is_inside_tree() or not camera.is_current() \
			or camera.projection != Camera3D.PROJECTION_PERSPECTIVE or not (camera.cull_mask & Layers.PRIMARY):
		_clear()
		_view_id = 0
		return
	var size := camera.get_viewport().get_visible_rect().size
	if size.x <= 0 or size.y <= 0:
		_clear()
		return
	# This fixture owns one event. Keep accepting simulation ticks outside its
	# window, but skip the listener, atmosphere and native presentation packet.
	if _blackbird_witness != null and (_committed < _blackbird_first_tick or _committed >= _blackbird_end_tick):
		if visible:
			_clear(false) # The pressure tail can outlast the visible aircraft.
		if capture:
			_log_capture()
		return
	var fraction := 0.0 if capture else Engine.get_physics_interpolation_fraction()
	if not capture and _committed == _shown_tick:
		fraction = _fraction if _session.sim.paused or not _session.holds.is_empty() else maxf(_fraction, fraction)
	var history := _shown_tick >= 0 and _committed - _shown_tick <= 12 and _view_id == camera.get_instance_id()
	_view_id = camera.get_instance_id()
	_view[0] = fraction
	var transform := camera.get_camera_transform()
	_put(1, transform.origin)
	_put(4, -transform.basis.z)
	_put(7, transform.basis.x)
	_put(10, transform.basis.y)
	_view[13] = camera.near
	_view[14] = camera.far
	_view[15] = camera.fov if camera.keep_aspect == Camera3D.KEEP_HEIGHT else rad_to_deg(2.0 * atan(tan(deg_to_rad(camera.fov) * 0.5) * size.y / size.x))
	_view[16] = size.x / size.y
	_view[17] = roundf(size.y * camera.get_viewport().scaling_3d_scale)
	_view[18] = _spare
	var visual := World.visual_state()
	var elevation := _sun_elevation(lighting, visual)
	var preset := str(sky.get("preset", "classic"))
	_view[19] = elevation
	_view[20] = float(_clear_corridor(sky) if _automatic_delay else preset == "clear")
	_view[21] = float(Policy.reduced_flashes or sky.get("flashes") in ["reduced", "off"])
	_view[22] = float(history)
	if _blackbird_witness != null:
		var live: bool = is_instance_valid(_flight_audio) and not capture and not _session.sim.paused \
			and _session.holds.is_empty() and not get_tree().paused
		_view[47] = 0.
		_view[48] = 0.
		if is_instance_valid(_flight_audio):
			var listener: Vector3 = _flight_audio.listener_position()
			var sound_speed: float = _flight_audio.sound_speed_mps()
			if listener.is_finite() and is_finite(sound_speed) and sound_speed > 0.:
				_put(43, listener)
				_view[46] = sound_speed
				_view[47] = float(live and _blackbird_witness.can_hear(listener))
				_view[48] = float(live)
			else:
				_view[46] = 0.
	_view[39] = _traffic_wind.x
	_view[40] = _traffic_wind.y
	_view[42] = clampf(float(visual.get("moon_phase_flux", 0)), 0, 1)
	if _features & HABITAT:
		var sun: Vector3 = visual.get("sun_dir", Atmosphere.disc_direction(lighting))
		var direct := Vector3.ZERO
		if _features & (SPRAY | RAINBOW) and environment != null and environment.sky != null:
			var material := environment.sky.sky_material as ShaderMaterial
			if material != null and float(material.get_shader_parameter(&"sun_disc")) > 0 and elevation > 0:
				var disc_key := &"disc_dir" if material.get_shader_parameter(&"disc_cloud_occlusion") else &"sun_dir"
				sun = material.get_shader_parameter(disc_key)
				direct = (material.get_shader_parameter(&"sun_lin") as Vector3) / (PI * Atmosphere.shadow_compensation())
		_put(23, sun)
		_put(26, direct)
		_view[35] = Rain.rate_for_preset(preset)
		if _features & (SPRAY | RAINBOW):
			var water: Dictionary = _habitat.light_sample(environment, transform.origin, sun,
				bool(_features & RAINBOW), bool(_features & SPRAY))
			_put(29, water.storm_center)
			_put(32, water.storm_radii)
			_view[36] = water.spray_incident
			_view[37] = water.storm_incident
			_view[38] = water.storm_wetness
	_serial += 1
	_ticket[5] = _committed
	_ticket[6] = _view_id
	_ticket[7] = _serial
	_ticket[8] = _revision
	var result: Array = _native.evaluate(_ticket, _view)
	evaluations += 1
	if result.size() != 5 or result[0] != _ticket or result[1] < 0 or result[1] > _spare:
		_fail("invalid presentation packet")
		return
	_shown_tick = _committed
	_fraction = fraction
	submitted_draws = result[1]
	if _triangle != null:
		_triangle.global_transform = transform.translated_local(Vector3(1.2, 0.75, -5))
	if _balloon != null:
		var b: PackedFloat64Array = result[2]
		if b.size() == 10:
			_balloon.publish(Vector3(b[0], b[1], b[2]), Vector2(b[3], b[4]), b[5], b[6], b[7], int(b[8]), int(b[9]))
		else:
			_balloon.hide()
	if _passes != null:
		_passes.present(result[3], camera)
	if _habitat != null:
		_habitat.present(result[4], camera)
	visible = submitted_draws > 0
	if capture:
		_log_capture()


func _log_capture() -> void:
	print("ambient capture tick=%d draws=%d calls=%d batches=%d" % [_committed, submitted_draws, evaluations, accepted_batches])

## Fixed-time lighting carries the true solar elevation separately from its
## clamped light. The flowing sky interpolates the sun direction between samples.
static func _sun_elevation(lighting: Dictionary, visual: Dictionary) -> float:
	if not lighting.has("solar"):
		var sun: Vector3 = visual.get("sun_dir", Vector3.ZERO)
		if sun.is_finite() and sun.length_squared() > 0.0:
			return rad_to_deg(asin(clampf(sun.normalized().y, -1.0, 1.0)))
	return World.aircraft_sun_elevation(lighting)


func _put(offset: int, vector: Vector3) -> void:
	_view[offset] = vector.x
	_view[offset+1] = vector.y
	_view[offset+2] = vector.z

func _exit_tree() -> void:
	_clear()
	_view_id = 0
	_revision += 1

static func _make_triangle() -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color.MAGENTA
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	mesh.surface_add_vertex(Vector3(-0.16, -0.1, 0))
	mesh.surface_add_vertex(Vector3(0.16, -0.1, 0))
	mesh.surface_add_vertex(Vector3(0, 0.18, 0))
	mesh.surface_end()
	var instance := MeshInstance3D.new()
	instance.name = "PrimaryWitness"
	instance.mesh = mesh
	instance.layers = Layers.PRIMARY
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return instance

## SC-BAL-02 detached fixed-camera study. A mismatched ticket cannot update either
## physical slot. A malformed current publication blanks the complete pair.
static func publish_transfer(views: Array[Node3D], ticket: PackedInt64Array, frame: Array) -> bool:
	if views.size() != 2 or frame.is_empty() or frame[0] != ticket:
		return false
	var valid: bool = frame.size() == 4 and frame[1] is int and frame[2] is PackedInt64Array \
		and frame[3] is PackedFloat64Array and frame[2].size() == 6 and frame[3].size() == 16
	if valid:
		var ids: PackedInt64Array = frame[2]
		var poses: PackedFloat64Array = frame[3]
		valid = ids[0] == 0 or ids[0] != ids[3]
		for i in 2:
			var h := i * 3
			var p := i * 8
			valid = valid and ids[h] >= 0 and ids[h+1] >= 0 and ids[h+1] < 6 and ids[h+2] in [0, 1]
			valid = valid and (ids[h+2] == 0 or (ids[h] > 0 and poses[p+7] > 0))
			for c in 8:
				valid = valid and is_finite(poses[p+c])
			for c in range(5, 8):
				valid = valid and poses[p+c] >= 0 and poses[p+c] <= 1
		valid = valid and frame[1] == ids[2] + ids[5]
	if not valid:
		for view in views:
			view.hide()
		return false
	for i in 2:
		var ids: PackedInt64Array = frame[2]
		var data: PackedFloat64Array = frame[3]
		var p := i * 8
		if ids[i*3+2] == 0:
			views[i].hide()
		else:
			views[i].publish(Vector3(data[p], data[p+1], data[p+2]), Vector2(data[p+3], data[p+4]),
				data[p+5], data[p+6], data[p+7], ids[i*3+1], ids[i*3+2])
	return true
