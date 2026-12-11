## VQ-RT-S1: per-flight owner of the ray-traced aircraft shadow on the official engine (seam A2,
## docs/plans/optional-ray-tracing.md §4). It builds the aircraft's caster scene, rebuilds the TLAS before every
## frame is drawn, drives the composite on the flight camera, and takes the aircraft out of the shadow maps while
## the ray-traced shadow is effective. Rendering only: it reads presentation transforms and light state and never
## writes to the simulation.
##
## Ownership rule: an aircraft mesh casts into the shadow maps exactly when this controller does not own it.
## `owns_aircraft()` becomes true only after a traced frame has been confirmed, and false again at once on any
## failure, suspension or retirement, with the saved cast settings restored in the same call.
extends Node

const Registry := preload("res://render/ray_tracing/scene_registry.gd")
const Composite := preload("res://render/ray_tracing/shadow_composite.gd")
const SelfTest := preload("res://render/ray_tracing/self_test.gd")
const Projected := preload("res://render/projected_shadow.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")

## Direct sun over ambient used while the environment's ambient light comes from the sky and has no single colour.
const SKY_AMBIENT_FALLBACK := Vector3(6.0, 5.0, 3.8)
const PRIOR_CAST_META := &"openrc_rt_prior_cast"
## Frames the composite must have traced before the aircraft leaves the shadow maps.
const CONFIRM_FRAMES := 2

enum State { IDLE, BINDING, READY, ACTIVE, SUSPENDED, FAILED, RETIRED }

## VQ-RT-F4: emitted once when binding ends, on the main thread: an empty `error` when the controller reached READY,
## otherwise the bind failure (`self_test_failed` when the runtime self-test refused this device).
signal bind_finished(error: String)

var state := State.IDLE
## True on an engine built with the ray-tracing lane and started with its scene queries enabled: the renderer's own
## lighting traces the sun (seam B) and no composite is attached. False on the official engine (seam A2).
var integrated := false
## Why the shadow is not effective, as a settings reason code or a short sentence; empty while effective.
var reason := "not_started"
var samples := 16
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
var _connected := false
var _frames_submitted := 0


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
	if RenderingServer.get_current_rendering_method() != "forward_plus" or RenderingServer.get_rendering_device() == null:
		return _refuse("renderer_unsupported")
	# The staged startup path may reach here before the flight has bound its own cue.
	Projected.tag_articulation(airplane)
	var shape := Projected.collect(_model)
	if shape.is_empty():
		return _refuse("aircraft has no casting geometry")
	integrated = RenderingServer.has_method(&"openrc_rt_is_available") and bool(RenderingServer.call(&"openrc_rt_is_available"))
	state = State.BINDING
	reason = "preparing"
	_registry = Registry.new()
	RenderingServer.call_on_render_thread(_bind.bind(shape))
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	_connected = true
	return true


## True while the ray-traced shadow is the aircraft's sun shadow. The projected Sun cue must not draw then.
func owns_aircraft() -> bool:
	return state == State.ACTIVE and not _owned.is_empty()


## Hands the aircraft back to the shadow maps without ending the flight's ray tracing. Call before anything that
## reads or copies the aircraft's cast settings (shadow rebind, wreck duplicate); `resume` takes it back.
func yield_ownership() -> void:
	if state == State.ACTIVE:
		_restore_casting()
		_set_tracing(false)
		state = State.SUSPENDED
		reason = "yielded"


func resume() -> void:
	if state == State.SUSPENDED and reason == "yielded":
		state = State.READY
		reason = "preparing"
		_confirmed_from = -1


## Ends ray tracing for this aircraft: restores casting now and frees GPU objects on the render thread.
func retire() -> void:
	if state == State.RETIRED:
		return
	_restore_casting()
	_set_tracing(false)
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
		RenderingServer.call_on_render_thread(_registry.release)
	_registry = null
	_effect = null
	state = State.RETIRED
	reason = "retired"


func describe() -> Dictionary:
	return {"state": State.keys()[state], "reason": reason, "owns_aircraft": owns_aircraft(), "samples": samples,
		"seam": "integrated" if integrated else "composite", "frames_submitted": _frames_submitted,
		"engine_status": RenderingServer.call(&"openrc_rt_get_status") if integrated else {},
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


## Render thread.
func _bind(shape: Dictionary) -> void:
	var rd := RenderingServer.get_rendering_device()
	var test := SelfTest.run(rd)
	if not bool(test.passed):
		_bind_error = "self_test_failed"
		return
	if not _registry.setup(rd):
		_bind_error = _registry.error
		return
	if not is_instance_valid(_model) or _registry.bind_aircraft(_model, shape) < 0:
		_bind_error = _registry.error if _registry.error != "" else "aircraft was freed while binding"
		return
	_bound = true


## Render thread.
func _commit() -> void:
	if _registry == null or not _registry.commit():
		_commit_failed = true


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
	var casting := _sun.is_inside_tree() and ShadowSettings.casting_sun(_sun.get_world_3d()) == _sun
	if not casting or not _model.is_visible_in_tree():
		if state == State.ACTIVE or state == State.READY:
			_restore_casting()
			_set_tracing(false)
			state = State.SUSPENDED
			reason = "native_shadows_inactive" if not casting else "aircraft hidden"
		return
	if state == State.SUSPENDED:
		if reason == "yielded":
			return
		state = State.READY
		_confirmed_from = -1
	_registry.snapshot()
	RenderingServer.call_on_render_thread(_commit)
	_set_tracing(true)
	var traced: int = _frames_submitted if integrated else int(_effect.traced_frames)
	if state == State.READY:
		# Tracing must be seen running before the aircraft leaves the shadow maps; until then both draw.
		if _confirmed_from < 0:
			_confirmed_from = traced
		elif traced - _confirmed_from >= CONFIRM_FRAMES:
			_take_casting()
			state = State.ACTIVE
			reason = ""


## Turns the frame's tracing on with the current light, or off. Seam B hands the scene to the renderer; seam A2
## drives the composite.
func _set_tracing(on: bool) -> void:
	if integrated:
		if on and _registry != null and is_instance_valid(_sun):
			var half_angle := deg_to_rad(maxf(_sun.light_angular_distance, 0.01) * 0.5)
			var spheres := PackedVector4Array(_registry.spheres())
			RenderingServer.call(&"openrc_rt_set_scene", _registry.tlas, _sun.global_transform.basis.z, tan(half_angle),
				samples, spheres, 0)
			_frames_submitted += 1
		else:
			RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
		return
	if _effect == null:
		return
	if on:
		_update_light()
	_effect.enabled = on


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
func _take_casting() -> void:
	_owned.clear()
	for item: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh := item as MeshInstance3D
		if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		mesh.set_meta(PRIOR_CAST_META, int(mesh.cast_shadow))
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_owned.append(mesh)


func _restore_casting() -> void:
	for mesh: MeshInstance3D in _owned:
		if is_instance_valid(mesh) and mesh.has_meta(PRIOR_CAST_META):
			mesh.cast_shadow = int(mesh.get_meta(PRIOR_CAST_META)) as GeometryInstance3D.ShadowCastingSetting
			mesh.remove_meta(PRIOR_CAST_META)
	_owned.clear()


func _fail(why: String) -> void:
	_restore_casting()
	_set_tracing(false)
	state = State.FAILED
	reason = why
