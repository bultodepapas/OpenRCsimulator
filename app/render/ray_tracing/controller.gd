## VQ-RT-S1: per-flight owner of the ray-traced aircraft shadow (docs/plans/optional-ray-tracing.md §4). It builds the
## aircraft's caster scene, rebuilds the TLAS before every frame is drawn, hands it to the renderer (seam B, an engine
## built with the ray-tracing lane) or drives the composite on the flight camera (seam A2, the official engine), and
## takes the aircraft out of the shadow maps while the ray-traced shadow is effective. On seam B it also lists the
## night lamps near the aircraft, whose shadows the engine then traces (VQ-RT-N1). Rendering only: it reads
## presentation transforms and light state and never writes to the simulation.
##
## Ownership rule: an aircraft mesh casts into the shadow maps exactly when this controller does not own it.
## `owns_aircraft()` becomes true only after a traced frame has been confirmed, and false again at once on any
## failure, suspension or retirement, with the saved cast settings restored in the same call.
## The engine's traced scene is global: one controller at a time may be bound; a second one is refused.
extends Node

const Registry := preload("res://render/ray_tracing/scene_registry.gd")
const Composite := preload("res://render/ray_tracing/shadow_composite.gd")
const SelfTest := preload("res://render/ray_tracing/self_test.gd")
const Lights := preload("res://render/ray_tracing/light_selection.gd")
const Projected := preload("res://render/projected_shadow.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")

## Direct sun over ambient used while the environment's ambient light comes from the sky and has no single colour.
const SKY_AMBIENT_FALLBACK := Vector3(6.0, 5.0, 3.8)
const PRIOR_CAST_META := &"openrc_rt_prior_cast"
## Frames the composite must have traced before the aircraft leaves the shadow maps.
const CONFIRM_FRAMES := 2
## Engine status checks before seam B gives up on taking the aircraft; each check waits for the render thread.
const MAX_CONFIRM_ATTEMPTS := 3
## The engine treats a directional light at or below this shadow opacity as having no native shadow and would apply
## the traced term at full strength, so such a sun is not traced. The engine compares float32 values: the property
## reads 0.001 back as 0.0010000000475, so the test below keeps a small margin above it.
const MIN_SHADOW_OPACITY := 0.001
const SHADOW_OPACITY_MARGIN := 1e-6
## Frames between rescans of the lamp candidates: the night kit, LED spill and field lamps can appear in flight.
const LAMP_RESCAN_FRAMES := 120
## Owner of the aircraft's night lights (render/world/aircraft_lights.gd).
const NIGHT_KIT := ^"NightKit"
## World children that own field lamps (render/world/world.gd): floods, clubhouse fittings and the campfire.
const FIELD_LAMP_OWNERS: Array[String] = ["FieldLights", "AirfieldLighting", "Campfire"]

enum State { IDLE, BINDING, READY, ACTIVE, SUSPENDED, FAILED, RETIRED }

## VQ-RT-F4: emitted once when binding ends, on the main thread: an empty `error` when the controller reached READY,
## otherwise the bind failure (`self_test_failed` when the runtime self-test refused this device).
signal bind_finished(error: String)

## The controller bound to the engine's scene, if any (weak).
static var _claim: WeakRef = null

var state := State.IDLE
## True on an engine built with the ray-tracing lane and started with its scene queries enabled: the renderer's own
## lighting traces the sun (seam B) and no composite is attached. False on the official engine (seam A2).
var integrated := false
## Why the shadow is not effective, as a settings reason code or a short sentence; empty while effective.
var reason := "not_started"
var samples := 16
## VQ-RT-N1: list the lamps near the aircraft for traced shadows on seam B. The developer argument
## `--rt_lights=off` clears it before `configure`.
var trace_lights := true
## VQ-RT-O1: hemisphere samples for the ray-traced ambient term on seam B; zero leaves it off. Developer-only.
var ambient_samples := 0
var ambient_range_m := 1.5
## Optional: returns the cosine-weighted mean sky radiance (linear RGB) that lights an upward surface, for
## environments whose ambient light comes from the sky. Without it the fallback ratio is used.
var sky_ambient: Callable
## Developer override of sun over ambient; zero means derive it from the light state.
var sun_to_ambient_override := Vector3.ZERO

var _model: Node3D
var _camera: Camera3D
var _sun: DirectionalLight3D
var _environment: Environment
var _registry: RefCounted
var _effect: CompositorEffect
var _owned: Array[MeshInstance3D] = []
var _bind_error := ""
var _bound := false
var _commit_failed := false
var _confirmed_from := -1
var _confirm_attempts := 0
var _connected := false
var _frames_submitted := 0
## Set by `yield_ownership` until `resume`: the aircraft must stay in the shadow maps.
var _held := false
## Whether this controller's scene is handed to the engine (seam B) or its composite is enabled (seam A2).
var _scene_live := false
## The sun light whose direction the last submitted frame carried; null for a lamps-only frame.
var _submitted_light: DirectionalLight3D
## The aircraft's bind-time bounds in its own frame, for the stop distance of the lamps it carries.
var _bounds := AABB()
var _lamp_api := false
var _lights_live := false
var _lamp_candidates: Array[Dictionary] = [] # {light: WeakRef, kind, stop}
var _lamp_scan_in := 0
var _lamps: Array[Dictionary] = [] # the last submitted selection, for describe()
var _lamp_frames := 0
## Lane-engine calls actually dispatched; stays zero on the official engine.
var _engine_calls := 0
var _ambient_api := false


## Starts binding `airplane` (the builder's Dictionary, already tagged for shadow articulation).
## Returns false with `reason` set when the request cannot proceed; nothing is retained in that case.
func configure(airplane: Dictionary, camera: Camera3D, sun: DirectionalLight3D, environment: Environment,
		sample_count: int = 16) -> bool:
	_model = airplane.get("root") as Node3D
	_camera = camera
	_sun = sun
	_environment = environment
	samples = clampi(sample_count, 1, 32)
	if _model == null or _camera == null or _sun == null:
		return _refuse("missing aircraft, camera or sun")
	if claim_conflict(self):
		return _refuse("another aircraft is ray traced")
	if RenderingServer.get_current_rendering_method() != "forward_plus" or RenderingServer.get_rendering_device() == null:
		return _refuse("renderer_unsupported")
	# The staged startup path may reach here before the flight has bound its own cue.
	Projected.tag_articulation(airplane)
	var shape := Projected.collect(_model)
	if shape.is_empty():
		return _refuse("aircraft has no casting geometry")
	_bounds = shape.get("bounds", AABB())
	integrated = _engine(&"openrc_rt_is_available") == true
	_lamp_api = integrated and RenderingServer.has_method(&"openrc_rt_set_lights")
	_ambient_api = integrated and RenderingServer.has_method(&"openrc_rt_set_ambient")
	state = State.BINDING
	reason = "preparing"
	_registry = Registry.new()
	_claim = weakref(self)
	RenderingServer.call_on_render_thread(_bind.bind(_registry, shape))
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	_connected = true
	return true


## True when another live, bound controller holds the engine's scene, so `candidate` must not bind.
static func claim_conflict(candidate: Object) -> bool:
	var holder: Object = _claim.get_ref() if _claim != null else null
	return holder != null and holder != candidate and holder.get("state") not in [State.RETIRED, State.FAILED]


## Whether `sun` is traced: it is the light whose native shadow is effective this frame (`caster`, from
## ShadowSettings.casting_sun) and its shadow opacity is one the engine treats as a native shadow.
static func sun_casts(sun: DirectionalLight3D, caster: DirectionalLight3D) -> bool:
	return sun != null and caster == sun and sun.shadow_opacity > MIN_SHADOW_OPACITY + SHADOW_OPACITY_MARGIN


## Whether the engine's status shows the handed-over scene in use. Older patches have no `active` key.
static func status_confirms(status: Dictionary) -> bool:
	return status.get("enabled", false) == true and status.get("active", true) == true


## True while the ray-traced shadow is the aircraft's sun shadow. The projected Sun cue must not draw then.
func owns_aircraft() -> bool:
	return state == State.ACTIVE and not _owned.is_empty()


## Hands the aircraft back to the shadow maps without ending the flight's ray tracing, and keeps it there until
## `resume`. Call before anything that reads or copies the aircraft's cast settings (shadow rebind, wreck duplicate).
func yield_ownership() -> void:
	if state == State.RETIRED or state == State.FAILED:
		return
	_held = true
	if state == State.ACTIVE:
		_restore_casting()
		_stop_tracing()
		state = State.SUSPENDED
		reason = "yielded"


## Ends the hold of `yield_ownership`; the aircraft leaves the shadow maps again only after a new confirmation.
func resume() -> void:
	_held = false
	_confirmed_from = -1
	if state == State.SUSPENDED and reason == "yielded":
		state = State.READY
		reason = "preparing"


## Ends ray tracing for this aircraft: restores casting now and frees GPU objects on the render thread.
func retire() -> void:
	if state == State.RETIRED:
		return
	_restore_casting()
	_stop_tracing()
	if _effect != null:
		_effect.registry = null
	if is_instance_valid(_camera) and _camera.compositor != null and _effect != null:
		var effects := _camera.compositor.compositor_effects
		effects.erase(_effect)
		_camera.compositor.compositor_effects = effects
	if _connected:
		RenderingServer.frame_pre_draw.disconnect(_pre_draw)
		_connected = false
	if _registry != null:
		var registry: RefCounted = _registry
		# The lambda keeps the registry alive until the render thread has released it.
		RenderingServer.call_on_render_thread(func() -> void: registry.release())
	_registry = null
	_effect = null
	_lamp_candidates.clear()
	_release_claim()
	state = State.RETIRED
	reason = "retired"


func describe() -> Dictionary:
	return {"state": State.keys()[state], "reason": reason, "owns_aircraft": owns_aircraft(), "samples": samples,
		"seam": "integrated" if integrated else "composite", "frames_submitted": _frames_submitted, "held": _held,
		"engine_status": _engine_status() if integrated else {}, "lights": _describe_lamps(),
		"owned_meshes": _owned.size(), "registry": _registry.describe() if _registry != null else {},
		"traced_frames": _effect.traced_frames if _effect != null else 0,
		"sun_to_ambient": [_effect.sun_to_ambient.x, _effect.sun_to_ambient.y, _effect.sun_to_ambient.z] if _effect != null else [],
		"sky_ambient": sky_ambient.call() if sky_ambient.is_valid() else Vector3.ZERO,
		"light": {"energy": _sun.light_energy, "shadow_opacity": _sun.shadow_opacity,
			"color": _sun.light_color.to_html(false), "angular_distance": _sun.light_angular_distance,
			"ambient_source": _environment.ambient_light_source if _environment != null else -1,
			"ambient_color": _environment.ambient_light_color.to_html(false) if _environment != null else "",
			"ambient_energy": _environment.ambient_light_energy if _environment != null else 0.0,
			"ambient_sky_contribution": _environment.ambient_light_sky_contribution if _environment != null else 0.0} if is_instance_valid(_sun) else {},
		"effect_error": _effect.last_error if _effect != null else ""}


func _exit_tree() -> void:
	retire()


func _refuse(why: String) -> bool:
	state = State.FAILED
	reason = why
	return false


func _release_claim() -> void:
	if _claim != null and _claim.get_ref() == self:
		_claim = null


## Calls a method of the ray-tracing lane engine. The official engine has none of them: nothing is called there.
func _engine(method: StringName, arguments: Array = []) -> Variant:
	if not RenderingServer.has_method(method):
		return null
	_engine_calls += 1
	return RenderingServer.callv(method, arguments)


## Main thread; waits for the render thread.
func _engine_status() -> Dictionary:
	var status: Variant = _engine(&"openrc_rt_get_status")
	return status if status is Dictionary else {}


## Render thread. `registry` is the controller's registry when binding was requested; retire may have run since.
func _bind(registry: RefCounted, shape: Dictionary) -> void:
	if registry == null or state == State.RETIRED:
		return
	var rd := RenderingServer.get_rendering_device()
	var test := SelfTest.run(rd)
	if not bool(test.passed):
		_bind_error = "self_test_failed"
		return
	if not registry.setup(rd):
		_bind_error = registry.error
		return
	if not is_instance_valid(_model) or registry.bind_aircraft(_model, shape) < 0:
		_bind_error = registry.error if registry.error != "" else "aircraft was freed while binding"
		return
	_bound = true


## Render thread. Rebuilds the TLAS from the main thread's snapshot. On seam B it then hands the frame's scene and
## lamps (`frame`, captured on the main thread) to the engine, or the disabled state when the build failed, so the
## renderer never traces a TLAS that is not valid for the frame. Seam A2 passes an empty `frame`.
func _commit_frame(registry: RefCounted, frame: Dictionary) -> void:
	if registry == null:
		return
	var built: bool = registry.commit()
	if not built:
		_commit_failed = true
	if frame.is_empty():
		return
	if built:
		_engine(&"openrc_rt_set_scene", [registry.tlas, frame.direction, frame.tan_radius, frame.samples, frame.spheres, 0])
		if frame.has("lights"):
			_engine(&"openrc_rt_set_lights", [frame.lights, frame.light_samples])
		if frame.has("ambient"):
			_engine(&"openrc_rt_set_ambient", [frame.ambient, frame.ambient_range, 1.0])
	else:
		_engine(&"openrc_rt_set_scene", [RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0])
		_engine(&"openrc_rt_set_lights", [PackedVector4Array(), 1])
		if frame.has("ambient"):
			_engine(&"openrc_rt_set_ambient", [0, 1.0, 0.0])


## Main thread, after every presentation update of the frame and before the viewport is drawn.
func _pre_draw() -> void:
	match state:
		State.BINDING:
			if _bind_error != "":
				_fail(_bind_error)
				bind_finished.emit(_bind_error)
				return # nothing was attached: the frame below needs a bound registry and effect
			elif _bound:
				if not integrated:
					_attach_effect()
				state = State.READY
				bind_finished.emit("")
		State.FAILED, State.RETIRED, State.IDLE:
			return
	if state == State.BINDING:
		return
	if _commit_failed or (_effect != null and _effect.last_error != ""):
		_fail(_effect.last_error if _effect != null and _effect.last_error != "" else "scene commit failed")
		return
	if not is_instance_valid(_model) or not is_instance_valid(_camera) or not is_instance_valid(_sun):
		_fail("flight objects were freed")
		return
	# Ray tracing refines the native sun shadow; it does not override the player's shadow choice.
	var caster: DirectionalLight3D = ShadowSettings.casting_sun(_sun.get_world_3d()) if _sun.is_inside_tree() else null
	var casting := sun_casts(_sun, caster)
	var shown := _model.is_visible_in_tree()
	if not casting or not shown:
		if state == State.ACTIVE or state == State.READY:
			_restore_casting()
			state = State.SUSPENDED
		if reason != "yielded":
			reason = "native_shadows_inactive" if not casting else "aircraft hidden"
		# VQ-RT-N1: the lamps keep tracing while only the sun is out (at night, or with its shadow faded or off).
		if shown and reason != "yielded" and (_lamps_supported() or _ambient_wanted()):
			_submit_frame(null)
		elif _scene_live:
			_stop_tracing()
		return
	if state == State.SUSPENDED:
		if reason == "yielded":
			return
		state = State.READY
		_confirmed_from = -1
	_submit_frame(caster)
	var traced: int = _frames_submitted if integrated else int(_effect.traced_frames)
	if state == State.READY:
		# Tracing must be seen running before the aircraft leaves the shadow maps; until then both draw.
		if _confirmed_from < 0:
			_confirmed_from = traced
		elif traced - _confirmed_from >= CONFIRM_FRAMES and not _held:
			_confirm(traced, caster)


## Takes the aircraft out of the shadow maps once tracing has been seen running. Seam B also requires the engine to
## report the scene in use, for the sun light that cast this frame; the status query waits for the render thread,
## so it runs once per attempt, and a scene that never confirms ends ray tracing.
func _confirm(traced: int, caster: DirectionalLight3D) -> void:
	if integrated and (_submitted_light != caster or not status_confirms(_engine_status())):
		_confirm_attempts += 1
		_confirmed_from = traced
		if _confirm_attempts >= MAX_CONFIRM_ATTEMPTS:
			_fail("engine did not confirm the traced scene")
		return
	if _take_casting():
		_confirm_attempts = 0
		state = State.ACTIVE
		reason = ""


## Publishes this frame. `caster` is the sun light ShadowSettings selected this frame, or null when only lamps trace;
## a lamps-only frame without lamps turns the scene off. Nodes are read here; the build and hand-over run on the
## render thread.
func _submit_frame(caster: DirectionalLight3D) -> void:
	var lamps: Array[Dictionary] = []
	if _lamps_supported():
		lamps = _select_lamps()
	if caster == null and lamps.is_empty() and not _ambient_wanted():
		if _scene_live:
			_stop_tracing()
		return
	_registry.snapshot()
	_scene_live = true
	_submitted_light = caster
	if not integrated:
		RenderingServer.call_on_render_thread(_commit_frame.bind(_registry, {}))
		_update_light()
		_effect.enabled = true
		return
	var frame := {"spheres": PackedVector4Array(_registry.spheres())}
	if caster != null:
		# The direction of the very light that casts this frame: the engine applies the traced term to the
		# directional light whose direction matches it.
		frame.direction = caster.global_transform.basis.z
		frame.tan_radius = tan(deg_to_rad(maxf(caster.light_angular_distance, 0.01) * 0.5))
		frame.samples = samples
		_frames_submitted += 1
	else:
		# Matches no directional light, so the sun keeps its shadow-map shadow and only the listed lamps trace.
		frame.direction = Lights.decoy_direction([_sun.global_transform.basis.z] if _sun.is_inside_tree() else [])
		frame.tan_radius = 0.0
		frame.samples = 1
	if not lamps.is_empty() or _lights_live:
		frame.lights = Lights.pack(lamps)
		frame.light_samples = Lights.light_samples(samples)
		_lights_live = not lamps.is_empty()
	if not lamps.is_empty():
		_lamp_frames += 1
	if _ambient_api:
		frame.ambient = ambient_samples
		frame.ambient_range = ambient_range_m
	_lamps = lamps
	RenderingServer.call_on_render_thread(_commit_frame.bind(_registry, frame))


## The ambient term needs the scene alive even when neither the sun nor a lamp traces.
func _ambient_wanted() -> bool:
	return _ambient_api and ambient_samples > 0


## Turns tracing off: seam B's scene and lamps (the lamp list is cleared once), or seam A2's composite.
func _stop_tracing() -> void:
	_scene_live = false
	_submitted_light = null
	_lamps = []
	if integrated:
		_engine(&"openrc_rt_set_scene", [RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0])
		if _lights_live:
			_lights_live = false
			_engine(&"openrc_rt_set_lights", [PackedVector4Array(), 1])
		if _ambient_api:
			_engine(&"openrc_rt_set_ambient", [0, 1.0, 0.0])
		return
	if _effect != null:
		_effect.enabled = false


func _lamps_supported() -> bool:
	return integrated and trace_lights and _lamp_api


## This frame's lamps by the VQ-RT-N1 priority (render/ray_tracing/light_selection.gd). Reads only the short
## candidate list; the candidates are rescanned every LAMP_RESCAN_FRAMES frames and after one was freed.
func _select_lamps() -> Array[Dictionary]:
	if not _model.is_inside_tree():
		return []
	_lamp_scan_in -= 1
	if _lamp_scan_in <= 0:
		_scan_lamps()
	var candidates: Array = []
	for entry: Dictionary in _lamp_candidates:
		var light := (entry.light as WeakRef).get_ref() as Light3D
		if light == null:
			_lamp_scan_in = 0
			continue
		if light.is_inside_tree() and light.is_visible_in_tree() and light.light_energy > 0.0:
			# The rendered origin: read after every presentation update, as the engine matches it within 2 cm.
			candidates.append({"kind": entry.kind, "stop": entry.stop, "position": light.global_transform.origin,
				"active": true})
	return Lights.select(candidates, _model.global_transform.origin)


## Rebuilds the lamp candidates: spot (landing) and omni (LED spill) lights under the aircraft's night kit, and the
## omni and spot lights of the field's lamp owners. Carried lamps get their stop distance here, from the bind-time
## bounds, so the ray toward a lamp inside the airframe stops outside it.
func _scan_lamps() -> void:
	_lamp_scan_in = LAMP_RESCAN_FRAMES
	_lamp_candidates.clear()
	var kit := _model.get_node_or_null(NIGHT_KIT) if is_instance_valid(_model) and _model.is_inside_tree() else null
	if kit != null:
		var to_model := _model.global_transform.affine_inverse()
		var model_scale := _model.global_transform.basis.get_scale().abs()
		var metres_per_unit := (model_scale.x + model_scale.y + model_scale.z) / 3.0
		for node: Node in kit.find_children("*", "Light3D", true, false):
			var light := node as Light3D
			var spot := light is SpotLight3D
			if not light.is_inside_tree() or not (spot or light is OmniLight3D):
				continue
			var local := to_model * light.global_transform
			var forward := (local.basis * Vector3.FORWARD).normalized() if spot else Vector3.ZERO
			_lamp_candidates.append({"light": weakref(light), "kind": Lights.Kind.LANDING if spot else Lights.Kind.SPILL,
				"stop": Lights.carried_stop(local.origin, forward, _bounds, metres_per_unit)})
	var world: Node = _sun.get_parent() if is_instance_valid(_sun) else null
	if world == null:
		return
	for owner_name: String in FIELD_LAMP_OWNERS:
		var lamp_owner := world.get_node_or_null(owner_name)
		if lamp_owner == null:
			continue
		for node: Node in lamp_owner.find_children("*", "Light3D", true, false):
			if node is SpotLight3D or node is OmniLight3D:
				_lamp_candidates.append({"light": weakref(node), "kind": Lights.Kind.FIELD, "stop": Lights.FIELD_STOP_M})


func _describe_lamps() -> Dictionary:
	var listed := []
	for lamp: Dictionary in _lamps:
		listed.append({"class": Lights.KIND_NAMES[int(lamp.kind)], "stop_m": snappedf(float(lamp.stop), 0.01),
			"distance_m": snappedf(float(lamp.distance), 0.01)})
	return {"enabled": _lamps_supported(), "count": _lamps.size(), "samples": Lights.light_samples(samples),
		"frames": _lamp_frames, "candidates": _lamp_candidates.size(), "list": listed}


func _attach_effect() -> void:
	_effect = Composite.new()
	_effect.registry = _registry
	_effect.samples = samples
	_effect.enabled = false
	if _camera.compositor == null:
		_camera.compositor = Compositor.new()
	var effects := _camera.compositor.compositor_effects
	effects.append(_effect)
	_camera.compositor.compositor_effects = effects


## Direction, disc size and the share of sunlight on a diffuse surface, from the nodes the renderer uses.
func _update_light() -> void:
	_effect.light_direction = _sun.global_transform.basis.z
	_effect.light_tan_radius = tan(deg_to_rad(maxf(_sun.light_angular_distance, 0.01) * 0.5))
	var sun_color := _sun.light_color.srgb_to_linear()
	var direct := Vector3(sun_color.r, sun_color.g, sun_color.b) * _sun.light_energy * clampf(_sun.shadow_opacity, 0.0, 1.0)
	var ratio := SKY_AMBIENT_FALLBACK
	if _environment != null and _environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR:
		var ambient_color := _environment.ambient_light_color.srgb_to_linear()
		var ambient := Vector3(ambient_color.r, ambient_color.g, ambient_color.b) * _environment.ambient_light_energy
		ratio = Vector3(direct.x / maxf(ambient.x, 1e-4), direct.y / maxf(ambient.y, 1e-4), direct.z / maxf(ambient.z, 1e-4))
	elif sky_ambient.is_valid():
		var sky: Vector3 = sky_ambient.call()
		var scale := _environment.ambient_light_energy if _environment != null else 1.0
		ratio = Vector3(direct.x / maxf(sky.x * scale, 1e-4), direct.y / maxf(sky.y * scale, 1e-4), direct.z / maxf(sky.z * scale, 1e-4))
	if sun_to_ambient_override != Vector3.ZERO:
		ratio = sun_to_ambient_override
	_effect.sun_to_ambient = ratio


## The aircraft leaves the shadow maps: every mesh that casts now is switched off and remembers its setting.
## Refused while `yield_ownership` holds the aircraft in the shadow maps.
func _take_casting() -> bool:
	if _held or not is_instance_valid(_model):
		return false
	_owned.clear()
	for item: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh := item as MeshInstance3D
		if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		mesh.set_meta(PRIOR_CAST_META, int(mesh.cast_shadow))
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_owned.append(mesh)
	return true


func _restore_casting() -> void:
	for mesh: MeshInstance3D in _owned:
		if is_instance_valid(mesh) and mesh.has_meta(PRIOR_CAST_META):
			mesh.cast_shadow = int(mesh.get_meta(PRIOR_CAST_META)) as GeometryInstance3D.ShadowCastingSetting
			mesh.remove_meta(PRIOR_CAST_META)
	_owned.clear()


func _fail(why: String) -> void:
	_restore_casting()
	_stop_tracing()
	_release_claim()
	state = State.FAILED
	reason = why
