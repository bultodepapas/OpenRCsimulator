extends RefCounted
## Bounded render-only aircraft sparks, ribbon trails and nearby light spill.
## All motion is analytic from the caller's displayed-pose clock; this class never reads simulation state.

const RGB_LAMP_SHADER := preload("res://render/lighting/rgb_lamp.gdshader")
const Patterns := preload("res://render/lighting/lighting_patterns.gd")
const SceneLightPolicy := preload("res://render/lighting/scene_light_policy.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const SceneBudget := preload("res://render/lighting/lighting_scene_budget.gd")
const Magnifier := preload("res://render/camera/magnifier.gd")
const LampWash := preload("res://render/lighting/lamp_wash.gd") # FW-RGB-18C: unhashed wash logic
const MAX_EFFECTS := 2
const SPARK_POOL_CAPACITY := 32
const SPARKS_PER_EVENT := 20
const BURST_SPARKS_PER_EVENT := 32
const MAX_TRAIL_SEGMENTS := 63
const MAX_TRAIL_SAMPLES := MAX_TRAIL_SEGMENTS + 1
const TRAIL_SAMPLE_INTERVAL := 1.0 / 30.0
const TRAIL_BASE_WIDTH_M := 0.035
const TRAIL_MIN_WIDTH_PX := 1.25
const TRAIL_MAX_WIDTH_M := 0.35
const TRAIL_MAX_WIDTH_BOUNDS_PAD_M := (TRAIL_MAX_WIDTH_M - TRAIL_BASE_WIDTH_M) * 0.5
const MANEUVER_TRIGGER := 0.72
const TRAIL_MANEUVER_THRESHOLD := 0.35
const SPARK_COOLDOWN_S := 0.45
const SPILL_RANGE_M := 2.7
const SPILL_ENERGY := 0.08
const SPILL_LIMIT := 2
const SPILL_MAX_EXPOSED_ENERGY := 0.05
const SPILL_FULL_DISTANCE_M := 20.0
const SPILL_OFF_DISTANCE_M := 40.0
const SPILL_SPECULAR := 0.35
const SPILL_MIN_CLEARANCE_M := 0.002
const SPILL_MAX_PATH_POINTS := 192 # Internal surface fitting; authored layout input remains limited to 32.
const VFX_FULL_DISTANCE_M := 60.0
const VFX_OFF_DISTANCE_M := 120.0
const EFFECT_BOUNDS_PADDING_M := 0.01
const LOD_NEAR_ENTER_PX := 198.0
const LOD_NEAR_EXIT_PX := 162.0
const LOD_MEDIUM_ENTER_PX := 66.0
const LOD_MEDIUM_EXIT_PX := 54.0
const LOD_FAR_ENTER_PX := 13.2
const LOD_FAR_EXIT_PX := 10.8
const LOD_NEAR := "near"
const LOD_MEDIUM := "medium"
const LOD_FAR := "far"
const LOD_TINY := "tiny"
const TIP_ANCHORS := {"vfx_tip_left": "nav_left", "vfx_tip_right": "nav_right"}
const GOLD := Color("#FFD17A")
const EFFECT_QUAD_LOCAL_AABB := AABB(Vector3(-0.5, -0.5, 0.0), Vector3(1.0, 1.0, 0.0))

var _root: Node3D
var _kit: Node3D
var _world_host: Node3D
var _world_root: Node3D
var _profile: Dictionary = {}
var _effects: Array[Dictionary] = []
var _spills: Array[Dictionary] = []
var _warnings: Array[String] = []
var _mode := "off"
var _gain := 1.0
var _last_seconds := -1.0
var _last_maneuver := false
var _last_cue_key := ""
var _event_serial := 0
var _spill_fade := 1.0
## Compatibility's shadow pass adds sRGB-encoded lighting to the base pass and
## changes exposed paint brightness. Keep its calibrated single-pass spill.
var _supports_spill_shadows := DisplayServer.get_name() != "headless" \
	and RenderingServer.get_current_rendering_method() in ["forward_plus", "mobile"]
var _distance_fade := 1.0
var _scene_budget: RefCounted
var _scene_grant := {"spill_lights": 0, "vfx_anchors": 0}
var _budget_distance := 1000000.0
var _budget_priority := 0
var _aircraft_bounds_local := AABB()
var _has_aircraft_bounds := false
var _lod_camera_id := 0
var _lod_tier := LOD_NEAR
var _lod_birth_density := 1.0
var _lod_projected_span_px := 0.0
var _aircraft_in_view := true
var _main_projection: Dictionary = {}
var _inset_projection: Dictionary = {}
var _main_lod_camera_id := 0
var _main_lod_tier := LOD_NEAR
var _inset_lod_camera_id := 0
var _inset_lod_tier := LOD_NEAR
var _inset_view_distance_m := -1.0
var _wash: RefCounted = LampWash.new()
# Explicit installations reserve one directional source at each visible navigation aperture.
var _tip_sources: Array[Dictionary] = []
var _tail_source: Dictionary = {}
var _selected_strobe: Dictionary = {}
var _tip_exposure := 1.0
var _raster_navigation := true


func configure(aircraft_root: Node3D, kit: Node3D, profile: Dictionary) -> Dictionary:
	dispose()
	if aircraft_root == null or not is_instance_valid(aircraft_root) or kit == null or not is_instance_valid(kit):
		return {"ok": false, "errors": ["lighting VFX requires a live aircraft root and NightKit"], "warnings": []}
	_root = aircraft_root
	_kit = kit
	_profile = profile.duplicate(true)
	_cache_aircraft_bounds()
	var entries: Array = []
	var errors: Array[String] = []
	var effects: Variant = profile.get("effects", [])
	if effects is Array and profile.get("installation") != "none":
		for effect: Variant in effects:
			if not effect is Dictionary or not bool(effect.get("enabled", false)):
				continue
			var anchor_id := str(effect.get("anchor_id", ""))
			var kit_name := str(TIP_ANCHORS.get(anchor_id, ""))
			var anchor := kit.get_node_or_null(NodePath(kit_name)) as Node3D if not kit_name.is_empty() else null
			if anchor == null:
				var message := "effect anchor '%s' is unavailable; effect was skipped" % anchor_id
				if bool(effect.get("required", true)):
					errors.append(message)
				else:
					_warnings.append(message)
				continue
			entries.append({"effect": effect, "anchor": anchor})
	if not errors.is_empty():
		var failure_warnings := _warnings.duplicate()
		dispose()
		return {"ok": false, "errors": errors, "warnings": failure_warnings}
	if entries.size() > MAX_EFFECTS:
		var overflow := "lighting VFX exceeds the two-effect runtime budget"
		dispose()
		return {"ok": false, "errors": [overflow], "warnings": []}
	_create_spill_lights(profile)
	if profile.has("installation"):
		_bind_navigation(kit)
	else:
		_wash.bind(_root, kit)
	if not entries.is_empty():
		_create_world_root()
		for entry: Dictionary in entries:
			_create_effect_pool(entry.effect, entry.anchor)
	if is_instance_valid(_world_root):
		_root.set_meta(Magnifier.VFX_ROOT_META, weakref(_world_root))
	_register_scene_budget()
	return {"ok": true, "errors": [], "warnings": _warnings.duplicate()}


func _register_scene_budget() -> void:
	if _root.is_inside_tree():
		_scene_budget = SceneBudget.for_world(_root.get_world_3d())
		if _scene_budget != null:
			var identity := "aircraft:" + str(_root.get_path()).sha256_text().substr(0, 32)
			if not _scene_budget.register_owner(self, identity, SceneBudget.PUBLISH_METHOD, _profile.get("installation") == "fitted"):
				_warnings.append("scene lighting budget unavailable; decorative effects remain hidden")


func _bind_navigation(kit: Node3D) -> void:
	for id: String in ["nav_left", "nav_right", "nav_tail", "strobe_ventral", "strobe_dorsal", "strobe_left", "strobe_right"]:
		var lamp := kit.get_node_or_null(NodePath(id)) as MeshInstance3D
		if lamp != null and lamp.mesh != null and lamp.mesh.get_surface_count() > 0:
			var offset := float(lamp.get_meta("lamp_aperture_offset_m", 0.0))
			if not lamp.has_meta("lamp_aperture_offset_m") and bool(lamp.get_meta("lighting_physical", false)):
				var shader := lamp.get_active_material(0) as ShaderMaterial
				if shader != null: offset = 0.54 * _number_or(shader.get_shader_parameter("size_m"), 0.0, 0.0, 1.0)
			var source := {"lamp": lamp, "mesh_id": lamp.mesh.get_instance_id(), "offset": offset, "light": null,
				"strobe": id.begins_with("strobe_"), "tail": id == "nav_tail", "power": 0.0, "color": Color.WHITE, "pose": Transform3D.IDENTITY}
			_tip_sources.append(source)
			if source.tail: _tail_source = source


## Stock flight and the parked Home view share the two aperture lights. Neither needs RGB pools or projected LOD.
func drive_stock(model: Node3D, kit: Node3D, seconds: float, exposure: float, distance_m: float,
		gain: float, priority: int) -> void:
	if not LampWash.kit_live(model, kit) or not is_finite(seconds) or LampWash.distance_fade(distance_m) <= 0.0:
		if _mode != "off":
			_mode = "off"
			_refresh_scene_budget()
		return
	if _kit != kit or _root != model:
		dispose()
		_root = model
		_kit = kit
		_bind_navigation(kit)
		_register_scene_budget()
	_mode = str(kit.get_meta("mode", "all"))
	_gain = gain
	_last_seconds = seconds
	_tip_exposure = exposure
	_spill_fade = LampWash.distance_fade(distance_m)
	_budget_distance = distance_m
	_budget_priority = priority
	_refresh_scene_budget()


func _spill_allowed() -> bool:
	if SceneLightPolicy.level > 0:
		return SceneLightPolicy.aircraft_spill_limit(LightingPolicy.quality) > 0
	return LightingPolicy.quality != "low"


func set_mode(mode: String, gain := 1.0) -> void:
	if mode not in ["all", "nav", "off"] or not is_finite(gain):
		return
	_mode = mode
	_gain = clampf(gain, 0.0, 2.0)
	var show_all := _mode == "all" and _gain > 0.0 and is_instance_valid(_kit) and _kit.visible
	for binding: Dictionary in _spills:
		var spill: Light3D = binding.get("light") if is_instance_valid(binding.get("light")) else null
		if is_instance_valid(spill):
			binding["wants_visible"] = (SceneLightPolicy.level == 0 or SceneLightPolicy.level >= 4) and show_all and _spill_allowed() and _spill_fade > 0.0 \
				and _update_spill_attachment(binding)
	for pool: Dictionary in _effects:
		var instance: MultiMeshInstance3D = pool.get("instance") if is_instance_valid(pool.get("instance")) else null
		if is_instance_valid(instance):
			pool["wants_visible"] = show_all and LightingPolicy.effects_allowed()
	if not show_all:
		_clear_transients()
	_wash.set_wanted(_mode, _gain, _spill_allowed() and _spill_fade > 0.0)
	_refresh_scene_budget()


func advance(presentation_seconds: float, telemetry: Dictionary = {}) -> void:
	if not is_finite(presentation_seconds) or not is_instance_valid(_root) or not is_instance_valid(_kit):
		return
	var seconds := maxf(0.0, presentation_seconds)
	if _last_seconds >= 0.0 and seconds < _last_seconds:
		reset()
	var exposure := _number_or(telemetry.get("exposure", 1.0), 1.0, 0.0001, 1000000.0)
	var distance := _number_or(telemetry.get("distance_m", 0.0), 0.0, 0.0, 1000000.0)
	_budget_distance = distance
	_budget_priority = clampi(int(telemetry.get("lighting_priority", 0)), -1000, 1000)
	_update_projected_lod()
	_spill_fade = 1.0 - _smoothstep(SPILL_FULL_DISTANCE_M, SPILL_OFF_DISTANCE_M, distance)
	if not _spill_allowed(): _spill_fade = 0.0
	var vfx_distance := minf(distance, _inset_view_distance_m) if _inset_view_distance_m >= 0.0 else distance
	_distance_fade = 1.0 - _smoothstep(VFX_FULL_DISTANCE_M, VFX_OFF_DISTANCE_M, vfx_distance)
	var maneuver := _number_or(telemetry.get("maneuver", 0.0), 0.0, 0.0, 1.0)
	var maneuver_high := maneuver >= MANEUVER_TRIGGER
	var maneuver_rising := maneuver_high and not _last_maneuver
	_last_maneuver = maneuver_high
	var effects_allowed := bool(telemetry.get("effects_allowed", false))
	var show_all := _mode == "all" and _gain > 0.0 and _kit.visible
	var active := show_all and effects_allowed and LightingPolicy.effects_allowed()
	if not LightingPolicy.effects_allowed(): _clear_transients()
	for pool: Dictionary in _effects:
		var instance: MultiMeshInstance3D = pool.get("instance") if is_instance_valid(pool.get("instance")) else null
		if is_instance_valid(instance): pool["wants_visible"] = show_all and LightingPolicy.effects_allowed()
	var cue_state := _sequence_state(seconds)
	var cue := cue_state.get("cue", {}) as Dictionary
	var cue_key := "%d:%d" % [int(cue_state.get("sequence_cycle", 0)), int(cue_state.get("cue_index", -1))]
	var cue_changed := cue_key != _last_cue_key
	_last_cue_key = cue_key
	var cue_anchors: Array = cue.get("effect_anchor_ids", []) if cue_changed else []
	var cue_active_anchors: Array = cue.get("effect_anchor_ids", [])
	var cue_start := float(cue_state.get("cue_start_seconds", -1.0))
	for pool: Dictionary in _effects:
		var anchor: Node3D = pool.get("anchor") if is_instance_valid(pool.get("anchor")) else null
		# Missing/detached emitters stop births; detached world-space residuals still age.
		var can_emit := active and anchor != null and anchor.is_inside_tree() and _kit.is_ancestor_of(anchor)
		var kind := str(pool.get("kind", "spark"))
		var cue_trigger := str(pool.get("anchor_id", "")) in cue_anchors
		var cue_active := str(pool.get("anchor_id", "")) in cue_active_anchors
		if can_emit and _distance_fade > 0.0 and cue_trigger and kind in ["spark", "burst"] and cue_start >= 0.0:
			_trigger_sparks(pool, cue_start, seconds, true, _distance_fade)
		elif can_emit and _distance_fade > 0.0 and maneuver_rising and kind in ["spark", "burst"]:
			_trigger_sparks(pool, seconds, seconds, false, _distance_fade)
		if kind == "trail":
			var trail_active := can_emit and _lod_birth_density > 0.0 and _distance_fade > 0.0 \
				and (cue_active or maneuver >= TRAIL_MANEUVER_THRESHOLD)
			var trail_head := Vector3.ZERO
			var trail_head_active := false
			if trail_active:
				pool["trail_until"] = seconds + float(pool.get("lifetime_s", 0.6))
				trail_head = anchor.global_position
				trail_head_active = trail_head.is_finite()
				_sample_trail(pool, seconds, trail_head)
			_update_trail(pool, seconds, exposure, _distance_fade, trail_head, trail_head_active)
		else:
			_update_sparks(pool, seconds, exposure, _distance_fade)
	_raster_navigation = bool(telemetry.get("raster_navigation", true))
	_update_spills(seconds, telemetry, exposure)
	_tip_exposure = exposure
	_last_seconds = seconds
	_wash.advance(_mode, _gain, seconds, minf(SPILL_ENERGY, SPILL_MAX_EXPOSED_ENERGY / maxf(exposure, 0.0001)), _spill_fade)
	_refresh_scene_budget()
	if _wash.ensure_node(): apply_scene_budget(_scene_grant) # created only once the tape leaves a grant free


func reset() -> void:
	_last_seconds = -1.0
	_last_maneuver = false
	_last_cue_key = ""
	_event_serial = 0
	_spill_fade = 1.0
	_distance_fade = 1.0
	for pool: Dictionary in _effects:
		pool["last_event_time"] = -INF
		pool["last_sample_time"] = -INF
		pool["trail_until"] = -INF
		pool["samples"] = []
		_clear_trail_head(pool)
		pool["particles"] = []
		_clear_pool_visuals(pool)
	_refresh_scene_budget()


func dispose(defer_node_free := false) -> void:
	_clear_world_root_link()
	if _scene_budget != null:
		_scene_budget.unregister_owner(self)
	_scene_budget = null
	_scene_grant = {"spill_lights": 0, "vfx_anchors": 0}
	for binding: Dictionary in _spills:
		var spill: Light3D = binding.get("light") if is_instance_valid(binding.get("light")) else null
		if is_instance_valid(spill):
			spill.visible = false
			if defer_node_free:
				spill.queue_free()
			else:
				spill.free()
	_spills.clear()
	for source: Dictionary in _tip_sources:
		if is_instance_valid(source.light):
			var light := source.light as SpotLight3D
			light.visible = false
			if defer_node_free: light.queue_free()
			else: light.free()
	_tip_sources.clear()
	_tail_source = {}
	_selected_strobe = {}
	_raster_navigation = true
	_wash.release(defer_node_free)
	if is_instance_valid(_world_root):
		_world_root.visible = false
		if defer_node_free:
			_world_root.queue_free()
		else:
			_world_root.free()
	_world_root = null
	_world_host = null
	_effects.clear()
	_profile.clear()
	_warnings.clear()
	_root = null
	_kit = null
	_mode = "off"
	_gain = 1.0
	_last_seconds = -1.0
	_last_maneuver = false
	_last_cue_key = ""
	_event_serial = 0
	_spill_fade = 1.0
	_distance_fade = 1.0
	_aircraft_bounds_local = AABB()
	_has_aircraft_bounds = false
	_lod_camera_id = 0
	_lod_tier = LOD_NEAR
	_lod_birth_density = 1.0
	_lod_projected_span_px = 0.0
	_aircraft_in_view = true
	_main_projection.clear()
	_inset_projection.clear()
	_main_lod_camera_id = 0
	_main_lod_tier = LOD_NEAR
	_inset_lod_camera_id = 0
	_inset_lod_tier = LOD_NEAR
	_inset_view_distance_m = -1.0


func _clear_world_root_link() -> void:
	if not is_instance_valid(_root) or not _root.has_meta(Magnifier.VFX_ROOT_META):
		return
	var link: Variant = _root.get_meta(Magnifier.VFX_ROOT_META)
	if link is WeakRef:
		var linked_root: Variant = link.get_ref()
		if not is_instance_valid(linked_root) or linked_root == _world_root:
			_root.remove_meta(Magnifier.VFX_ROOT_META)


func budget_info() -> Dictionary:
	var spill_allocated := 0
	for binding: Dictionary in _spills:
		if is_instance_valid(binding.get("light")):
			spill_allocated += 1
	var nav_allocated := 0
	var strobe_allocated := 0
	for source: Dictionary in _tip_sources:
		if is_instance_valid(source.light):
			if source.strobe: strobe_allocated += 1
			else: nav_allocated += 1
	var spark_particles := 0
	var trail_samples := 0
	var spark_gpu_capacity := 0
	var trail_gpu_capacity := 0
	var gpu_anchors := 0
	var gpu_instance_writes := 0
	for pool: Dictionary in _effects:
		var kind := str(pool.get("kind", ""))
		var particle_state: Variant = pool.get("particles", [])
		var sample_state: Variant = pool.get("samples", [])
		if kind == "trail":
			if sample_state is Array:
				trail_samples += sample_state.size()
		else:
			if particle_state is Array:
				spark_particles += particle_state.size()
		gpu_instance_writes += int(pool.get("gpu_instance_writes", 0))
		var instance: MultiMeshInstance3D = pool.get("instance") if is_instance_valid(pool.get("instance")) else null
		if not is_instance_valid(instance) or instance.multimesh == null:
			continue
		var allocated_instances := instance.multimesh.instance_count
		if allocated_instances <= 0:
			continue
		gpu_anchors += 1
		if kind == "trail":
			trail_gpu_capacity += allocated_instances
		else:
			spark_gpu_capacity += allocated_instances
	return {
		"effects_allocated": _effects.size(), # CPU effect-pool records, independent of GPU grants.
		"effects_cpu_allocated": _effects.size(),
		"effects_gpu_allocated": gpu_anchors,
		"sparks_allocated": spark_gpu_capacity,
		"trails_allocated": trail_gpu_capacity,
		"sparks_cpu_live": spark_particles,
		"trails_cpu_live": trail_samples,
		"sparks_gpu_instance_capacity": spark_gpu_capacity,
		"trails_gpu_instance_capacity": trail_gpu_capacity,
		"gpu_anchors_allocated": gpu_anchors,
		"gpu_instance_capacity_allocated": spark_gpu_capacity + trail_gpu_capacity,
		"gpu_instance_writes": gpu_instance_writes,
		"spill_lights_allocated": spill_allocated,
		"nav_spots_allocated": nav_allocated,
		"strobe_spots_allocated": strobe_allocated,
		"spark_limit": MAX_EFFECTS * SPARK_POOL_CAPACITY,
		"trail_sample_limit": MAX_EFFECTS * MAX_TRAIL_SAMPLES,
		"spill_light_limit": SceneBudget.MAX_FITTED_SPILL if _profile.get("installation") == "fitted" else SPILL_LIMIT,
		"lamp_wash": _wash.info(),
		"projected_vfx_tier": _lod_tier,
		"projected_aircraft_span_px": _lod_projected_span_px,
		"projected_vfx_birth_density": _lod_birth_density,
		"projected_aircraft_in_view": _aircraft_in_view,
		"warnings": _warnings.duplicate(),
		"scene_grant": _scene_grant.duplicate(),
		"scene_budget": _scene_budget.receipt() if _scene_budget != null else {},
	}


## The shared World3D coordinator revokes all old grants before enabling new owners.
func apply_scene_budget(grant: Dictionary) -> void:
	_scene_grant = grant.duplicate()
	var spill_left := int(grant.get("spill_lights", 0))
	for source: Dictionary in _tip_sources:
		if source.strobe:
			_apply_tip(source, grant.has("strobe") and is_same(source, _selected_strobe))
		elif not source.tail and _apply_tip(source, spill_left > 0):
			spill_left -= 1
	for binding: Dictionary in _spills:
		var light: Light3D = binding.get("light") if is_instance_valid(binding.get("light")) else null
		if not is_instance_valid(light): continue
		light.visible = bool(binding.get("wants_visible", false)) and spill_left > 0 and _spill_source_live(binding)
		# Budget revocations precede grants. Only a granted High spill may draw
		# native positional shadows, subject to the user's native-shadow setting.
		var casts_shadow := light.visible and _supports_spill_shadows and SceneLightPolicy.admits_detail(5) and LightingPolicy.quality == "high" \
			and ShadowSettings.native_enabled()
		if light.shadow_enabled != casts_shadow:
			light.shadow_enabled = casts_shadow
		if light.visible: spill_left -= 1
	if not _tail_source.is_empty() and _apply_tip(_tail_source, spill_left > 0):
		spill_left -= 1
	_wash.apply(spill_left > 0) # the owner's lowest-priority spill
	var desired_pool_ids: Dictionary = {}
	var effects_left := mini(MAX_EFFECTS, maxi(0, int(grant.get("vfx_anchors", 0))))
	for pool: Dictionary in _effects:
		if effects_left <= 0:
			break
		var instance: MultiMeshInstance3D = pool.get("instance") if is_instance_valid(pool.get("instance")) else null
		if instance != null and instance.is_inside_tree() \
				and bool(pool.get("wants_visible", false)) and int(pool.get("live_visual_count", 0)) > 0:
			desired_pool_ids[int(pool.get("pool_id", -1))] = true
			effects_left -= 1

	# Drop every revoked buffer before allocating any newly granted buffer on this rig.
	for pool: Dictionary in _effects:
		var instance: MultiMeshInstance3D = pool.get("instance") if is_instance_valid(pool.get("instance")) else null
		if not is_instance_valid(instance) or instance.multimesh == null:
			continue
		if not desired_pool_ids.has(int(pool.get("pool_id", -1))):
			_release_effect_buffer(instance)

	# Grant callbacks allocate capacity only. The next advance repopulates it from CPU state.
	for pool: Dictionary in _effects:
		var instance: MultiMeshInstance3D = pool.get("instance") if is_instance_valid(pool.get("instance")) else null
		if not is_instance_valid(instance) or instance.multimesh == null:
			continue
		var desired := desired_pool_ids.has(int(pool.get("pool_id", -1)))
		if desired and instance.multimesh.instance_count == 0:
			_allocate_effect_buffer(instance, pool)
		instance.visible = desired and bool(pool.get("wants_visible", false)) \
			and instance.multimesh.instance_count > 0 and instance.multimesh.visible_instance_count > 0


func _tip_requested(source: Dictionary) -> bool:
	if source.strobe and SceneLightPolicy.level > 0 and not SceneLightPolicy.aircraft_strobe_allowed(LightingPolicy.quality):
		return false
	if source.tail and SceneLightPolicy.level in [1, 2, 3]:
		return false
	if not _raster_navigation or _last_seconds < 0.0 or _mode == "off" or _gain <= 0.0 or _spill_fade <= 0.0 or not _spill_allowed():
		return false
	var lamp: MeshInstance3D = source.lamp if is_instance_valid(source.lamp) else null
	return lamp != null and lamp.mesh != null and lamp.mesh.get_instance_id() == int(source.mesh_id) \
		and LampWash.kit_live(_root, _kit) and LampWash.shown(lamp, _kit)


func _apply_tip(source: Dictionary, granted: bool) -> bool:
	var light: SpotLight3D = source.light if is_instance_valid(source.light) else null
	if not granted or source.power <= 0.0 or not _tip_requested(source):
		if light != null:
			if light.visible: light.visible = false
			if light.light_energy != 0.0: light.light_energy = 0.0
			if light.shadow_enabled: light.shadow_enabled = false
		return false
	var lamp := source.lamp as MeshInstance3D
	if light == null:
		light = SpotLight3D.new()
		light.name = "strobe_spill" if source.strobe else "nav_spill"
		light.spot_range = LampWash.RANGE_M
		light.spot_angle = 75.0
		light.spot_attenuation = 2.0
		light.light_specular = LampWash.SPECULAR
		light.set_disable_scale(true)
		lamp.add_child(light, false, Node.INTERNAL_MODE_BACK)
		source.light = light
	var target: Transform3D = source.pose
	if not light.global_transform.is_equal_approx(target):
		light.global_transform = target
	if light.light_color != source.color: light.light_color = source.color
	var energy := LampWash.exposure_cap(_tip_exposure) * _spill_fade * minf(source.power, LampWash.MAX_EMISSION)
	# Compare in proportion: night energies sit below is_equal_approx()'s fixed 0.00001 tolerance.
	if absf(light.light_energy - energy) > 0.0001 * maxf(light.light_energy, energy): light.light_energy = energy
	var casts_shadow := energy > 0.0 and _supports_spill_shadows and SceneLightPolicy.admits_detail(5) and LightingPolicy.quality == "high" and ShadowSettings.native_enabled()
	if light.shadow_enabled != casts_shadow: light.shadow_enabled = casts_shadow
	if light.visible != (energy > 0.0): light.visible = energy > 0.0
	return true


## Sample the same material, flash gate and displayed clock as each optical aperture.
func _sample_aperture(source: Dictionary) -> void:
	source.power = 0.0
	if not _tip_requested(source): return
	var lamp := source.lamp as MeshInstance3D
	var pose := lamp.global_transform
	var material := lamp.get_active_material(0) as ShaderMaterial
	if material == null or not pose.is_finite() or absf(pose.basis.determinant()) < 1e-12: return
	var gain := _number_or(material.get_shader_parameter("effect_gain"), _gain, 0.0, 8.0)
	var radiance := _number_or(material.get_shader_parameter("radiance"), LampWash.REFERENCE_RADIANCE, 0.0, 100.0)
	source.power = gain * radiance / LampWash.REFERENCE_RADIANCE * LampWash.flash_on(material.get_shader_parameter("flash"), _last_seconds)
	if source.power <= 0.0: return
	var tint: Variant = material.get_shader_parameter("light_color")
	source.color = tint if tint is Color else Color.WHITE
	if (source.color as Color).get_luminance() <= 0.0:
		source.power = 0.0
		return
	var outward := (pose.basis.inverse().transposed() * Vector3.UP).normalized()
	var up := Vector3.RIGHT if absf(outward.y) > 0.99 else Vector3.UP
	source.pose = Transform3D(Basis.looking_at(outward, up), pose.origin + outward * float(source.offset))


## Co-located, co-directed dies share radiance. The scene grants one separate flash to the most
## camera-facing active beacon. Its own origin, axis and time gate remain independent of the tips.
func _sample_apertures() -> void:
	if _tip_sources.is_empty(): return
	_selected_strobe = {}
	for source: Dictionary in _tip_sources:
		_sample_aperture(source)
	var best_score := -INF
	var camera: Camera3D = null
	if not _tip_sources.is_empty() and is_instance_valid(_root) and _root.is_inside_tree():
		camera = _root.get_viewport().get_camera_3d()
	for flash: Dictionary in _tip_sources:
		if not flash.strobe or flash.power <= 0.0: continue
		var fp: Transform3D = flash.pose
		for nav: Dictionary in _tip_sources:
			if nav.strobe or nav.tail or nav.power <= 0.0: continue
			var np: Transform3D = nav.pose
			if np.origin.distance_squared_to(fp.origin) > 0.003 * 0.003 or np.basis.z.dot(fp.basis.z) < 0.985: continue
			var sum := float(nav.power) + float(flash.power)
			var nav_color: Color = nav.color
			var flash_color: Color = flash.color
			nav.color = nav_color.srgb_to_linear().lerp(flash_color.srgb_to_linear(), float(flash.power) / sum).linear_to_srgb()
			nav.power = sum
			flash.power = 0.0
			break
		if flash.power <= 0.0: continue
		var score := (-fp.basis.z).dot(fp.origin.direction_to(camera.global_position)) if camera != null else 0.0
		if score > best_score:
			_selected_strobe = flash
			best_score = score


func _refresh_scene_budget() -> void:
	_sample_apertures()
	var spill_count := 0
	for binding: Dictionary in _spills:
		var light: Light3D = binding.get("light") if is_instance_valid(binding.get("light")) else null
		if light != null and light.is_inside_tree() and bool(binding.get("wants_visible", false)) and _spill_source_live(binding):
			spill_count += 1
	for source: Dictionary in _tip_sources:
		if not source.strobe and source.power > 0.0:
			spill_count += 1
	spill_count = mini(spill_count, SceneBudget.MAX_FITTED_SPILL if _profile.get("installation") == "fitted" else SPILL_LIMIT)
	if _wash.requests(): spill_count = mini(spill_count + 1, SPILL_LIMIT)
	var effects_count := 0
	for pool: Dictionary in _effects:
		var instance: MultiMeshInstance3D = pool.get("instance") if is_instance_valid(pool.get("instance")) else null
		if instance != null and instance.is_inside_tree() \
				and bool(pool.get("wants_visible", false)) and int(pool.get("live_visual_count", 0)) > 0:
			effects_count += 1
	if _scene_budget == null:
		apply_scene_budget({"spill_lights": 0, "vfx_anchors": 0})
		return
	_scene_budget.set_quality(LightingPolicy.quality)
	var grant: Dictionary = _scene_budget.submit(self, {"priority": _budget_priority, "distance_m": _budget_distance,
		"spill_lights": spill_count, "vfx_anchors": effects_count, "strobe": not _selected_strobe.is_empty()})
	# A numerically unchanged grant still needs to apply new per-pool eligibility.
	apply_scene_budget(grant)


func warnings() -> Array[String]:
	return _warnings.duplicate()


func _create_world_root() -> void:
	var host: Node3D = null
	var cursor: Node = _root.get_parent() if is_instance_valid(_root) else null
	while cursor != null and host == null:
		host = cursor as Node3D
		cursor = cursor.get_parent()
	if host == null:
		host = _root
	_world_host = host
	_world_root = Node3D.new()
	_world_root.name = "AircraftLightingWorldVfx"
	_world_root.top_level = true
	_world_host.add_child(_world_root)
	_world_root.global_transform = Transform3D.IDENTITY


func _create_effect_pool(effect: Dictionary, anchor: Node3D) -> void:
	var kind := str(effect.get("kind", "spark"))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.instance_count = 0
	multi.visible_instance_count = 0
	multi.mesh = quad
	var material := ShaderMaterial.new()
	material.shader = RGB_LAMP_SHADER
	material.set_shader_parameter("vfx_mode", 1.0)
	material.set_shader_parameter("radial_shape", 0.0 if kind == "trail" else 1.0)
	material.set_shader_parameter("radiance", 1.8 if kind == "trail" else 2.4)
	if kind == "trail":
		material.set_shader_parameter("ribbon_min_width_px", TRAIL_MIN_WIDTH_PX)
		material.set_shader_parameter("ribbon_max_width_m", TRAIL_MAX_WIDTH_M)
	var instance := MultiMeshInstance3D.new()
	instance.name = "show_%s" % str(effect.get("anchor_id", "tip"))
	instance.multimesh = multi
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	_world_root.add_child(instance)
	var lifetime := float(maxi(12, int(effect.get("lifetime_ticks", 96)))) / 240.0
	_effects.append({
		"pool_id": _effects.size(),
		"anchor_id": str(effect.get("anchor_id", "")),
		"anchor": anchor,
		"kind": kind,
		"intensity": clampf(_number_or(effect.get("intensity", 0.5), 0.5, 0.0, 1.0), 0.0, 1.0),
		"lifetime_s": lifetime,
		"seed": int(_profile.get("visual_seed", 0)),
		"event_count": 0,
		"last_event_time": -INF,
		"last_sample_time": -INF,
		"trail_until": -INF,
		"samples": [],
		"trail_head_position": Vector3.ZERO,
		"trail_head_time": -INF,
		"trail_head_valid": false,
		"particles": [],
		"visual_transforms": [],
		"visual_colors": [],
		"visual_bounds": AABB(),
		"live_visual_count": 0,
		"gpu_instance_writes": 0,
		"instance": instance,
		"material": material,
	})


func _create_spill_lights(profile: Dictionary) -> void:
	var zones: Variant = profile.get("zones", [])
	var strip_zones: Dictionary = {}
	if zones is Array:
		for zone: Variant in zones:
			if zone is Dictionary and str(zone.get("id", "")).begins_with("strip_") and bool(zone.get("enabled", true)):
				strip_zones[str(zone.get("id", ""))] = zone
	if strip_zones.is_empty() or not is_instance_valid(_kit):
		return
	var supported: Array = _kit.get_meta("supported_light_groups", ["navigation", "strobe", "landing", "orientation"])
	if not supported.has("orientation"):
		return # Authored aircraft that do not support orientation strips cannot receive decorative spill.
	var brightness := clampf(_number_or(profile.get("brightness", 1.0), 1.0, 0.0, 2.0), 0.0, 2.0)
	for side in ["left", "right"]:
		if _spills.size() >= SPILL_LIMIT:
			break
		var zone_id := ""
		var zone: Dictionary = {}
		var strip: MeshInstance3D = null
		var mount: Dictionary = {}
		for candidate_id in ["strip_%s" % side, "strip_top_%s" % side]:
			var candidate_zone: Dictionary = strip_zones.get(candidate_id, {})
			var candidate_node := _kit.get_node_or_null(candidate_id) as MeshInstance3D
			if not candidate_zone.is_empty() and candidate_node != null and candidate_node.mesh != null and candidate_node.mesh.get_surface_count() > 0:
				var candidate_mount := _spill_mount(candidate_node)
				if candidate_mount.is_empty():
					_warnings.append("spill strip '%s' has no finite attachment; local spill was skipped" % candidate_id)
					continue
				zone_id = candidate_id
				zone = candidate_zone
				strip = candidate_node
				mount = candidate_mount
				break
		if zone.is_empty():
			continue
		var pattern: Dictionary = zone.get("pattern", {})
		var color := LightingPolicy.sample(pattern, 0.0, float(mount.sample_u), profile.get("sequence", []), zone_id)
		var zone_brightness := clampf(_number_or(zone.get("brightness", 1.0), 1.0, 0.0, 2.0), 0.0, 2.0)
		var light: Light3D
		if profile.get("installation") == "fitted":
			var spot := SpotLight3D.new()
			spot.spot_range = SPILL_RANGE_M
			spot.spot_angle = 82.0
			spot.spot_attenuation = 2.0
			light = spot
		else:
			var omni := OmniLight3D.new()
			omni.omni_range = SPILL_RANGE_M
			omni.omni_attenuation = 2.0
			light = omni
		light.name = "strip_spill_%s" % side
		light.light_color = color
		light.light_energy = 0.0 # Wait for the displayed exposure sample before enabling local spill.
		light.shadow_enabled = false
		# A restrained highlight lets a colored tape light glossy aircraft surfaces.
		# It shares the diffuse light's exposure/distance caps and scene grant.
		light.light_specular = SPILL_SPECULAR
		light.visible = false
		# Articulated hosts may update after the rig's advance in the same frame.
		# Inherit that final strip pose directly, without scaling the bounded light volume.
		light.set_disable_scale(true)
		# The rig owns this budgeted light. Duplicating the aircraft for a wreck
		# must copy the hardware without copying a second, unregistered light.
		strip.add_child(light, false, Node.INTERNAL_MODE_BACK)
		# Remember identity without extending mesh/material lifetimes beyond the source node.
		_spills.append({"light": light, "strip": strip, "source_mesh_id": strip.mesh.get_instance_id(), "mount": mount,
			"zone": zone, "zone_id": zone_id, "base_energy": SPILL_ENERGY * brightness * zone_brightness})


## Resolve immutable local geometry once; each displayed update follows the actual strip node.
## Historical kits without centerline metadata retain a bounds-center fallback. Invalid explicit
## metadata fails closed instead of falling back to an unrelated navigation lamp.
func _spill_mount(strip: MeshInstance3D) -> Dictionary:
	var material := strip.get_active_material(0) as ShaderMaterial
	var face_value: Variant = strip.get_meta("lighting_face", Vector3.ZERO)
	if not strip.has_meta("lighting_face") and material != null:
		face_value = material.get_shader_parameter("face_dir")
	if not face_value is Vector3 or not face_value.is_finite() or face_value.length_squared() < 0.000001:
		return {}
	var face: Vector3 = face_value.normalized()
	if not face.is_finite() or face.length_squared() < 0.000001:
		return {}
	var width_value: Variant = strip.get_meta("lighting_width_m", 0.015)
	if strip.has_meta("lighting_width_m") and (not (width_value is int or width_value is float) \
			or not is_finite(float(width_value)) or float(width_value) < 0.001 or float(width_value) > 0.05):
		return {}
	if not strip.has_meta("lighting_width_m") and material != null:
		width_value = material.get_shader_parameter("width_m")
	var width := _number_or(width_value, 0.015, 0.001, 0.05)
	var center := Vector3.ZERO
	var has_path := strip.has_meta("lighting_centerline")
	if has_path:
		var raw_line: Variant = strip.get_meta("lighting_centerline")
		if not raw_line is PackedVector3Array or raw_line.size() < 2 or raw_line.size() > SPILL_MAX_PATH_POINTS:
			return {}
		var line: PackedVector3Array = raw_line
		var normals := PackedVector3Array()
		if strip.has_meta("lighting_surface_normals"):
			var raw_normals: Variant = strip.get_meta("lighting_surface_normals")
			if not raw_normals is PackedVector3Array or raw_normals.size() != line.size():
				return {}
			normals = raw_normals
			for normal: Vector3 in normals:
				if not normal.is_finite() or absf(normal.length_squared() - 1.0) > 0.002001:
					return {}
		var length := 0.0
		for i in range(1, line.size()):
			if not line[i - 1].is_finite() or not line[i].is_finite():
				return {}
			var segment_length := line[i - 1].distance_to(line[i])
			if not is_finite(segment_length) or segment_length < 0.00001:
				return {}
			length += segment_length
		if not is_finite(length):
			return {}
		var remaining := length * 0.5
		for i in range(1, line.size()):
			var segment_length := line[i - 1].distance_to(line[i])
			if remaining <= segment_length:
				var blend := remaining / segment_length
				center = line[i - 1].lerp(line[i], blend)
				if not normals.is_empty():
					var interpolated := normals[i - 1].lerp(normals[i], blend)
					if not interpolated.is_finite() or interpolated.length_squared() < 0.000001:
						return {}
					face = interpolated.normalized()
				break
			remaining -= segment_length
	else:
		if strip.has_meta("lighting_surface_normals"):
			return {} # Normals without their corresponding stations do not identify a surface mount.
		var bounds := strip.mesh.get_aabb()
		if not bounds.is_finite() or bounds.size.length_squared() <= 0.00000001:
			return {}
		center = bounds.get_center()
	var use_path_uv := bool(strip.get_meta("lighting_path_uv", false))
	if material != null:
		var path_value: Variant = material.get_shader_parameter("use_path_uv")
		if path_value is bool: use_path_uv = path_value
	if use_path_uv and not has_path:
		return {} # The center of a bounding box does not identify a station on an authored path.
	var sample_u := 0.5
	if not use_path_uv and material != null:
		var axis_value: Variant = material.get_shader_parameter("axis_dir")
		var range_value: Variant = material.get_shader_parameter("axis_range")
		if axis_value is Vector3 and range_value is Vector2:
			if not axis_value.is_finite() or axis_value.length_squared() < 0.000001 \
					or not range_value.is_finite() or range_value.y < 0.00001:
				return {}
			sample_u = clampf((center.dot(axis_value) - range_value.x) / range_value.y, 0.0, 1.0)
	if not center.is_finite() or not is_finite(sample_u):
		return {}
	return {"center": center, "face": face, "clearance": maxf(SPILL_MIN_CLEARANCE_M, width * 0.5), "sample_u": sample_u}


func _spill_source_live(binding: Dictionary) -> bool:
	var strip: MeshInstance3D = binding.get("strip") if is_instance_valid(binding.get("strip")) else null
	var light: Light3D = binding.get("light") if is_instance_valid(binding.get("light")) else null
	return strip != null and light != null and is_instance_valid(_root) and is_instance_valid(_kit) \
		and _root.is_inside_tree() and _kit.is_inside_tree() and _root.is_ancestor_of(_kit) \
		and strip.is_inside_tree() and light.is_inside_tree() \
		and _kit.is_ancestor_of(strip) and light.get_parent() == strip and strip.is_visible_in_tree() \
		and strip.get_world_3d() == _kit.get_world_3d() and light.get_world_3d() == _kit.get_world_3d() \
		and strip.mesh != null and strip.mesh.get_instance_id() == int(binding.get("source_mesh_id", 0)) \
		and bool(strip.get_meta("gate_open", true)) and bool(light.get_meta("gate_open", true))


func _update_spill_attachment(binding: Dictionary) -> bool:
	if not _spill_source_live(binding):
		return false
	var strip: MeshInstance3D = binding.strip
	var light: Light3D = binding.light
	var mount: Dictionary = binding.mount
	var strip_transform := strip.global_transform
	if not strip_transform.is_finite() or absf(strip_transform.basis.determinant()) < 0.000000000001:
		return false
	# Normals use inverse transpose, including a rotated nonuniformly scaled host.
	var inverse_basis := strip_transform.basis.inverse()
	var outward: Vector3 = inverse_basis.transposed() * Vector3(mount.face)
	var normal_length := outward.length()
	if not outward.is_finite() or not is_finite(normal_length) or normal_length < 0.000001:
		return false
	var clearance := clampf(float(mount.clearance) / normal_length, 0.001, 0.05)
	# Translation cancels for a child of the emitting strip. Transform only the
	# clearance vector; a world-space round trip loses millimetres far from the origin.
	var local_position := Vector3(mount.center) + inverse_basis * (outward * (clearance / normal_length))
	if not local_position.is_finite():
		return false
	if light is SpotLight3D:
		if not _raster_navigation: return false
		var normal := outward / normal_length
		var look := Basis.looking_at(normal, Vector3.RIGHT if absf(normal.y) > 0.99 else Vector3.UP)
		if not light.global_basis.is_equal_approx(look): light.global_basis = look
	if light.position != local_position:
		light.position = local_position
	return true


func _trigger_sparks(pool: Dictionary, birth_seconds: float, current_seconds: float, burst: bool, distance_fade: float) -> void:
	var lifetime := maxf(0.001, float(pool.get("lifetime_s", 0.5)))
	var age_at_birth := current_seconds - birth_seconds
	if age_at_birth < 0.0 or age_at_birth >= lifetime:
		return
	if birth_seconds - float(pool.get("last_event_time", -INF)) < SPARK_COOLDOWN_S:
		return
	var base_count := BURST_SPARKS_PER_EVENT if burst else SPARKS_PER_EVENT
	var count := clampi(roundi(float(base_count) * distance_fade * LightingPolicy.effect_density()
		* _lod_birth_density), 0, SPARK_POOL_CAPACITY)
	if count <= 0:
		return
	pool["last_event_time"] = birth_seconds
	var anchor: Node3D = pool.get("anchor") if is_instance_valid(pool.get("anchor")) else null
	if not is_instance_valid(anchor):
		return
	var particles: Array = []
	var rng := RandomNumberGenerator.new()
	_event_serial += 1
	var serial := int(pool.get("event_count", 0)) + _event_serial
	pool["event_count"] = serial
	rng.seed = posmod(int(pool.get("seed", 0)) + serial * 104729 + str(pool.get("anchor_id", "")).hash(), 2147483647)
	var x_axis := _safe_axis(_root.global_transform.basis.x, Vector3.RIGHT)
	var y_axis := _safe_axis(_root.global_transform.basis.y, Vector3.UP)
	var z_axis := _safe_axis(_root.global_transform.basis.z, Vector3.BACK)
	for _index in count:
		var direction := (x_axis * rng.randf_range(-1.0, 1.0) + y_axis * rng.randf_range(0.0, 1.0) + z_axis * rng.randf_range(-1.0, 1.0)).normalized()
		if direction.length_squared() < 0.5:
			direction = y_axis
		particles.append({
			"origin": anchor.global_position,
			"velocity": direction * rng.randf_range(0.7, 2.1),
			"size": rng.randf_range(0.018, 0.045) * (1.25 if burst else 1.0),
			"start": birth_seconds,
			"life": lifetime,
			"color": GOLD,
		})
	pool["particles"] = particles


func _update_sparks(pool: Dictionary, seconds: float, exposure: float, distance_fade: float) -> void:
	var material: ShaderMaterial = pool.get("material")
	_set_exposure(material, pool, exposure)
	var particles: Array = pool.get("particles", [])
	var retained_particles: Array = []
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var live_bounds := AABB()
	var has_live_bounds := false
	var camera_basis := _camera_basis()
	# FW-RGB-11 U12: invert the world root once per live pool, after the fade guard, instead of per particle.
	var has_world_root := is_instance_valid(_world_root)
	var inverse_ready := false
	var world_to_local := Transform3D.IDENTITY
	for particle_value: Variant in particles:
		if not particle_value is Dictionary:
			continue
		var particle: Dictionary = particle_value
		var age := maxf(0.0, seconds - float(particle.get("start", seconds)))
		var life := maxf(0.001, float(particle.get("life", 0.5)))
		if age >= life:
			continue
		retained_particles.append(particle)
		var origin: Vector3 = particle.get("origin", Vector3.ZERO)
		var velocity: Vector3 = particle.get("velocity", Vector3.ZERO)
		var point := origin + velocity * age + Vector3.DOWN * (0.5 * 1.4 * age * age)
		var fade := clampf(1.0 - age / life, 0.0, 1.0) * float(pool.get("intensity", 0.5)) * _gain * distance_fade
		if fade <= 0.0:
			continue
		var size := float(particle.get("size", 0.025)) * (0.7 + 0.3 * fade)
		var basis := Basis(camera_basis.x * size, camera_basis.y * size, camera_basis.z * size)
		var local_transform := Transform3D(basis, point)
		if has_world_root:
			if not inverse_ready:
				world_to_local = _world_root.global_transform.affine_inverse()
				inverse_ready = true
			local_transform = world_to_local * local_transform
		if not local_transform.is_finite():
			continue
		var particle_bounds := local_transform * EFFECT_QUAD_LOCAL_AABB
		if not particle_bounds.is_finite():
			continue
		transforms.append(local_transform)
		live_bounds = particle_bounds if not has_live_bounds else live_bounds.merge(particle_bounds)
		has_live_bounds = true
		var color: Color = particle.get("color", GOLD)
		colors.append(Color(color.r, color.g, color.b, fade))
	pool["particles"] = retained_particles
	pool["visual_transforms"] = transforms
	pool["visual_colors"] = colors
	pool["visual_bounds"] = live_bounds if has_live_bounds else AABB()
	pool["live_visual_count"] = transforms.size()
	_write_pool_visuals(pool)


func _sample_trail(pool: Dictionary, seconds: float, point: Vector3) -> void:
	var samples: Array = pool.get("samples", [])
	if not is_finite(seconds) or not point.is_finite():
		samples.clear()
		pool["samples"] = samples
		pool["last_sample_time"] = -INF
		_clear_trail_head(pool)
		return
	var last_sample_time := float(pool.get("last_sample_time", -INF))
	var sample_interval := TRAIL_SAMPLE_INTERVAL / maxf(LightingPolicy.effect_density() * _lod_birth_density, 0.01)
	var restart_after_discontinuity := false
	if not samples.is_empty():
		var previous: Dictionary = samples[-1]
		var previous_point: Variant = previous.get("position", point)
		var previous_time := float(previous.get("time", seconds))
		if not (previous_point is Vector3) or not previous_point.is_finite() or not is_finite(previous_time):
			samples.clear() # A camera/aircraft teleport never draws a bridge across the world.
			pool["last_sample_time"] = -INF
			_clear_trail_head(pool)
			restart_after_discontinuity = true
		else:
			var distance: float = previous_point.distance_to(point)
			if not is_finite(distance) or distance > 5.0:
				samples.clear() # A camera/aircraft teleport never draws a bridge across the world.
				pool["last_sample_time"] = -INF
				_clear_trail_head(pool)
				restart_after_discontinuity = true
			elif seconds - previous_time < TRAIL_SAMPLE_INTERVAL * 0.5:
				return
	if not restart_after_discontinuity and is_finite(last_sample_time) and seconds - last_sample_time < sample_interval:
		return
	samples.append({"time": seconds, "position": point})
	while samples.size() > MAX_TRAIL_SAMPLES:
		samples.pop_front()
	pool["samples"] = samples
	pool["last_sample_time"] = seconds


func _update_trail(pool: Dictionary, seconds: float, exposure: float, distance_fade: float,
		head_position := Vector3.ZERO, head_active := false) -> void:
	var material: ShaderMaterial = pool.get("material")
	_set_exposure(material, pool, exposure)
	var samples: Array = pool.get("samples", [])
	var life := maxf(0.001, float(pool.get("lifetime_s", 0.6)))
	while not samples.is_empty():
		var first: Dictionary = samples[0]
		var first_time := float(first.get("time", seconds))
		if not is_finite(first_time) or seconds - first_time > life:
			samples.pop_front()
		else:
			break
	pool["samples"] = samples
	if head_active and head_position.is_finite():
		pool["trail_head_position"] = head_position
		pool["trail_head_time"] = seconds
		pool["trail_head_valid"] = true
	var rendered_head: Variant = pool.get("trail_head_position", Vector3.ZERO)
	var rendered_head_time := float(pool.get("trail_head_time", -INF))
	var rendered_head_active: bool = bool(pool.get("trail_head_valid", false)) \
		and rendered_head is Vector3 and rendered_head.is_finite() and is_finite(rendered_head_time) \
		and seconds >= rendered_head_time and seconds - rendered_head_time <= life
	if not rendered_head_active:
		_clear_trail_head(pool)
	# A distant trail still ages and retains its head for a camera cut.
	if distance_fade <= 0.0:
		_clear_pool_visuals(pool)
		_write_pool_visuals(pool)
		return
	var camera_position := _camera_position()
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var live_bounds := AABB()
	var has_live_bounds := false
	var history_segments := maxi(0, samples.size() - 1)
	var head_segment := false
	if rendered_head_active and not samples.is_empty():
		var last_sample: Dictionary = samples[-1]
		var last_position: Variant = last_sample.get("position", Vector3.ZERO)
		if last_position is Vector3 and last_position.is_finite() and rendered_head is Vector3:
			var head_length: float = last_position.distance_to(rendered_head)
			head_segment = is_finite(head_length) and head_length >= 0.001 and head_length <= 5.0
	var segment_count := history_segments + int(head_segment)
	var first_segment := maxi(0, segment_count - MAX_TRAIL_SEGMENTS)
	# FW-RGB-11 U12: invert the world root once per live trail, after the fade guard, instead of per segment.
	var has_world_root := is_instance_valid(_world_root)
	var inverse_ready := false
	var world_to_local := Transform3D.IDENTITY
	for segment_index in range(first_segment, segment_count):
		var before: Dictionary
		var after: Dictionary
		var from_value: Variant
		var to_value: Variant
		var after_time: float
		if segment_index < history_segments:
			before = samples[segment_index]
			after = samples[segment_index + 1]
			from_value = before.get("position", Vector3.ZERO)
			to_value = after.get("position", Vector3.ZERO)
			after_time = float(after.get("time", seconds))
		else:
			before = samples[-1]
			from_value = before.get("position", Vector3.ZERO)
			to_value = rendered_head
			after_time = rendered_head_time
		if not (from_value is Vector3) or not from_value.is_finite() \
				or not (to_value is Vector3) or not to_value.is_finite() or not is_finite(after_time):
			continue
		var from: Vector3 = from_value
		var to: Vector3 = to_value
		var delta := to - from
		var length := delta.length()
		if not is_finite(length) or length < 0.001 or length > 5.0:
			continue
		var tangent := delta / length
		var midpoint := (from + to) * 0.5
		var side := (camera_position - midpoint).cross(tangent)
		if side.length_squared() < 1e-8:
			side = Vector3.UP.cross(tangent)
		if side.length_squared() < 1e-8:
			side = Vector3.RIGHT.cross(tangent)
		side = side.normalized()
		var normal := tangent.cross(side).normalized()
		var fade := clampf(1.0 - maxf(0.0, seconds - after_time) / life, 0.0, 1.0)
		fade *= float(pool.get("intensity", 0.5)) * _gain * distance_fade
		if fade <= 0.0:
			continue
		var basis := Basis(tangent * length, side * TRAIL_BASE_WIDTH_M, normal)
		var local_transform := Transform3D(basis, midpoint)
		if has_world_root:
			if not inverse_ready:
				world_to_local = _world_root.global_transform.affine_inverse()
				inverse_ready = true
			local_transform = world_to_local * local_transform
		if not local_transform.is_finite():
			continue
		var segment_bounds := local_transform * EFFECT_QUAD_LOCAL_AABB
		if not segment_bounds.is_finite():
			continue
		segment_bounds = segment_bounds.grow(TRAIL_MAX_WIDTH_BOUNDS_PAD_M)
		transforms.append(local_transform)
		live_bounds = segment_bounds if not has_live_bounds else live_bounds.merge(segment_bounds)
		has_live_bounds = true
		colors.append(Color(GOLD.r, GOLD.g, GOLD.b, fade))
	pool["visual_transforms"] = transforms
	pool["visual_colors"] = colors
	pool["visual_bounds"] = live_bounds if has_live_bounds else AABB()
	pool["live_visual_count"] = transforms.size()
	_write_pool_visuals(pool)


func _update_spills(seconds: float, telemetry: Dictionary, exposure: float) -> void:
	for binding: Dictionary in _spills:
		var light: Light3D = binding.get("light") if is_instance_valid(binding.get("light")) else null
		if light == null or SceneLightPolicy.level in [1, 2, 3] or _mode != "all" or _gain <= 0.0 or _spill_fade <= 0.0 or not _kit.visible \
				or not _update_spill_attachment(binding):
			binding["wants_visible"] = false
			if light != null and light.light_energy != 0.0: light.light_energy = 0.0
			continue
		var zone: Dictionary = binding.get("zone", {})
		var zone_id := str(binding.get("zone_id", ""))
		var pattern: Dictionary = zone.get("pattern", {})
		light.light_color = LightingPolicy.sample(pattern, seconds, float(binding.mount.sample_u), _profile.get("sequence", []), zone_id)
		var reaction := LightingPolicy.reaction(zone.get("reactive", {}), telemetry)
		var modulation := float(binding.get("base_energy", SPILL_ENERGY)) / SPILL_ENERGY * _gain * _spill_fade * float(reaction.get("multiplier", 1.0))
		# Preserve user brightness and telemetry response after adapting to night exposure.
		light.light_energy = minf(SPILL_ENERGY, SPILL_MAX_EXPOSED_ENERGY / maxf(exposure, 0.0001)) * modulation
		binding["wants_visible"] = _mode == "all" and _gain > 0.0 and _spill_fade > 0.0 and _kit.visible and bool(light.get_meta("gate_open", true))


func _sequence_state(seconds: float) -> Dictionary:
	var sequence: Variant = _profile.get("sequence", [])
	if not sequence is Array or sequence.is_empty():
		return {"cue_index": -1, "sequence_cycle": 0, "cue_start_seconds": -1.0, "cue": {}}
	return Patterns.sequence_state(sequence, seconds)


func _set_exposure(material: ShaderMaterial, pool: Dictionary, exposure: float) -> void:
	if not is_instance_valid(material):
		return
	if absf(float(pool.get("last_exposure", -1.0)) - exposure) <= 0.0001:
		return
	material.set_shader_parameter("local_exposure", exposure)
	pool["last_exposure"] = exposure


func _active_camera() -> Camera3D:
	if not is_instance_valid(_world_root):
		return null
	var viewport := _world_root.get_viewport()
	return viewport.get_camera_3d() if viewport != null else null


func _active_inset_camera() -> Camera3D:
	if not is_instance_valid(_root) or not _root.is_inside_tree():
		return null
	var camera := Magnifier.camera_for_actor(_root)
	if camera == null or not camera.is_inside_tree() or not camera.current:
		return null
	var viewport := camera.get_viewport()
	if not viewport is SubViewport or viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return null
	var actor_world := _root.get_world_3d()
	if actor_world == null or camera.get_world_3d() != actor_world:
		return null
	if is_instance_valid(_world_root) and _world_root.get_world_3d() != actor_world:
		return null
	if (camera.cull_mask & Magnifier.LAYER) == 0:
		return null
	return camera


func _camera_basis() -> Basis:
	var camera := _active_camera()
	return camera.global_transform.basis.orthonormalized() if camera != null else Basis.IDENTITY


func _camera_position() -> Vector3:
	var camera := _active_camera()
	return camera.global_position if camera != null else Vector3.ZERO


func _cache_aircraft_bounds() -> void:
	_aircraft_bounds_local = AABB()
	_has_aircraft_bounds = false
	if not is_instance_valid(_kit):
		return
	var layout: Variant = _kit.get_meta("geometry_layout", {})
	if not layout is Dictionary:
		return
	var raw_bounds: Variant = layout.get("bounds")
	if typeof(raw_bounds) != TYPE_AABB:
		return
	var bounds: AABB = raw_bounds
	if not bounds.is_finite() or bounds.size.x <= 0.0 or bounds.size.y <= 0.0 or bounds.size.z <= 0.0:
		return
	_aircraft_bounds_local = bounds
	_has_aircraft_bounds = true


func _measure_projected_view() -> Dictionary:
	return _measure_projected_view_for_camera(_active_camera(), _main_projection)


func _measure_projected_view_for_camera(camera: Camera3D, result: Dictionary) -> Dictionary:
	result.clear()
	if not _has_aircraft_bounds or not is_instance_valid(_root) or not is_instance_valid(camera):
		result["ok"] = false
		return result
	var viewport := camera.get_viewport()
	if viewport == null:
		result["ok"] = false
		return result
	var viewport_size := viewport.get_visible_rect().size
	if not is_finite(viewport_size.x) or not is_finite(viewport_size.y) \
			or viewport_size.x < 1.0 or viewport_size.y < 1.0:
		result["ok"] = false
		return result
	var world_bounds: AABB = _root.global_transform * _aircraft_bounds_local
	if not world_bounds.is_finite():
		result["ok"] = false
		return result
	var camera_inverse := camera.global_transform.affine_inverse()
	var center_camera := camera_inverse * world_bounds.get_center()
	var center_depth := -center_camera.z
	var radius := world_bounds.size.length() * 0.5
	if not is_finite(center_depth) or not is_finite(radius) or radius <= 0.0:
		result["ok"] = false
		return result
	var camera_id := camera.get_instance_id()
	if center_depth + radius < camera.near or center_depth - radius > camera.far:
		result["ok"] = true
		result["camera_id"] = camera_id
		result["span_px"] = 0.0
		result["visible"] = false
		return result
	# Bounds touching the near plane conservatively occupy the view. This avoids
	# unstable divisions while zooming through the aircraft or orbiting inside it.
	if center_depth - radius <= camera.near:
		result["ok"] = true
		result["camera_id"] = camera_id
		result["span_px"] = maxf(viewport_size.x, viewport_size.y)
		result["visible"] = true
		return result

	var projection: Projection = camera.get_camera_projection()
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for x_index in 2:
		for y_index in 2:
			for z_index in 2:
				var corner := world_bounds.position + Vector3(
					world_bounds.size.x if x_index > 0 else 0.0,
					world_bounds.size.y if y_index > 0 else 0.0,
					world_bounds.size.z if z_index > 0 else 0.0)
				var camera_point := camera_inverse * corner
				var depth := -camera_point.z
				if not is_finite(depth) or depth < camera.near:
					result["ok"] = true
					result["camera_id"] = camera_id
					result["span_px"] = maxf(viewport_size.x, viewport_size.y)
					result["visible"] = true
					return result
				var clip: Vector4 = projection * Vector4(camera_point.x, camera_point.y, camera_point.z, 1.0)
				if not is_finite(clip.x) or not is_finite(clip.y) or not is_finite(clip.w) or clip.w <= 0.000001:
					result["ok"] = false
					return result
				var ndc := Vector2(clip.x / clip.w, clip.y / clip.w)
				var screen := Vector2((ndc.x * 0.5 + 0.5) * viewport_size.x,
					(0.5 - ndc.y * 0.5) * viewport_size.y)
				if not is_finite(screen.x) or not is_finite(screen.y):
					result["ok"] = false
					return result
				minimum.x = minf(minimum.x, screen.x)
				minimum.y = minf(minimum.y, screen.y)
				maximum.x = maxf(maximum.x, screen.x)
				maximum.y = maxf(maximum.y, screen.y)
	var span_px := maxf(maximum.x - minimum.x, maximum.y - minimum.y)
	if not is_finite(span_px):
		result["ok"] = false
		return result
	var visible := maximum.x >= 0.0 and minimum.x <= viewport_size.x \
		and maximum.y >= 0.0 and minimum.y <= viewport_size.y
	result["ok"] = true
	result["camera_id"] = camera_id
	result["span_px"] = maxf(0.0, span_px)
	result["visible"] = visible
	return result


func _update_projected_lod() -> void:
	_inset_view_distance_m = -1.0
	var main_camera := _active_camera()
	var inset_camera := _active_inset_camera()
	var main_measurement := _measure_projected_view_for_camera(main_camera, _main_projection)
	if inset_camera == null:
		_inset_lod_camera_id = 0
		_inset_lod_tier = LOD_NEAR
		if not bool(main_measurement.get("ok", false)):
			# Editor previews and headless fixtures without a camera keep the previous near behavior.
			_reset_projected_lod_fallback()
			_main_lod_camera_id = 0
			_main_lod_tier = LOD_NEAR
			return
		var span_px := maxf(0.0, float(main_measurement.get("span_px", 0.0)))
		var camera_id := int(main_measurement.get("camera_id", 0))
		if not is_finite(span_px) or camera_id == 0:
			_reset_projected_lod_fallback()
			_main_lod_camera_id = 0
			_main_lod_tier = LOD_NEAR
			return
		_apply_projected_view(span_px, bool(main_measurement.get("visible", false)), camera_id)
		_main_lod_camera_id = camera_id
		_main_lod_tier = _lod_tier
		return

	var inset_measurement := _measure_projected_view_for_camera(inset_camera, _inset_projection)
	var main_ok := bool(main_measurement.get("ok", false))
	var inset_ok := bool(inset_measurement.get("ok", false))
	var main_tier := LOD_NEAR
	var inset_tier := LOD_NEAR
	var main_span := 0.0
	var inset_span := 0.0
	var main_visible := false
	var inset_visible := false
	if main_ok:
		main_span = maxf(0.0, float(main_measurement.get("span_px", 0.0)))
		main_visible = bool(main_measurement.get("visible", false))
		main_tier = _advance_view_lod_history(main_span, int(main_measurement.get("camera_id", 0)), false)
	else:
		_main_lod_camera_id = 0
		_main_lod_tier = LOD_NEAR
	if inset_ok:
		inset_span = maxf(0.0, float(inset_measurement.get("span_px", 0.0)))
		inset_visible = bool(inset_measurement.get("visible", false))
		inset_tier = _advance_view_lod_history(inset_span, int(inset_measurement.get("camera_id", 0)), true)
	else:
		_inset_lod_camera_id = 0
		_inset_lod_tier = LOD_NEAR

	if inset_visible:
		var world_bounds: AABB = _root.global_transform * _aircraft_bounds_local
		var inset_distance := inset_camera.global_position.distance_to(world_bounds.get_center())
		if is_finite(inset_distance):
			_inset_view_distance_m = maxf(0.0, inset_distance)
	var choose_inset := inset_ok and not main_ok
	if inset_visible and not main_visible:
		choose_inset = true
	elif inset_visible and main_visible:
		var inset_density := _density_for_lod_tier(inset_tier)
		var main_density := _density_for_lod_tier(main_tier)
		choose_inset = inset_density > main_density \
			or (is_equal_approx(inset_density, main_density) and inset_span > main_span)
	if not main_ok and not inset_ok:
		_reset_projected_lod_fallback()
		return
	var selected: Dictionary = _inset_projection if choose_inset else _main_projection
	_lod_camera_id = int(selected.get("camera_id", 0))
	_lod_tier = inset_tier if choose_inset else main_tier
	_lod_projected_span_px = inset_span if choose_inset else main_span
	_aircraft_in_view = inset_visible if choose_inset else main_visible
	_lod_birth_density = _density_for_lod_tier(_lod_tier) if _aircraft_in_view else 0.0


func _reset_projected_lod_fallback() -> void:
	_lod_camera_id = 0
	_lod_tier = LOD_NEAR
	_lod_birth_density = 1.0
	_lod_projected_span_px = 0.0
	_aircraft_in_view = true


func _advance_view_lod_history(span_px: float, camera_id: int, inset: bool) -> String:
	if not is_finite(span_px) or span_px < 0.0 or camera_id == 0:
		if inset:
			_inset_lod_camera_id = 0
			_inset_lod_tier = LOD_NEAR
			return _inset_lod_tier
		_main_lod_camera_id = 0
		_main_lod_tier = LOD_NEAR
		return _main_lod_tier
	if inset:
		_inset_lod_tier = _tier_for_projected_span(span_px) if camera_id != _inset_lod_camera_id \
			else _tier_with_hysteresis(_inset_lod_tier, span_px)
		_inset_lod_camera_id = camera_id
		return _inset_lod_tier
	_main_lod_tier = _tier_for_projected_span(span_px) if camera_id != _main_lod_camera_id \
		else _tier_with_hysteresis(_main_lod_tier, span_px)
	_main_lod_camera_id = camera_id
	return _main_lod_tier


func _apply_projected_view(span_px: float, visible: bool, camera_id: int) -> void:
	if not is_finite(span_px) or span_px < 0.0 or camera_id == 0:
		_lod_camera_id = 0
		_lod_tier = LOD_NEAR
		_lod_birth_density = 1.0
		_lod_projected_span_px = 0.0
		_aircraft_in_view = true
		return
	if camera_id != _lod_camera_id:
		_lod_tier = _tier_for_projected_span(span_px)
	else:
		_lod_tier = _tier_with_hysteresis(_lod_tier, span_px)
	_lod_camera_id = camera_id
	_lod_projected_span_px = span_px
	_aircraft_in_view = visible
	_lod_birth_density = _density_for_lod_tier(_lod_tier) if _aircraft_in_view else 0.0


func _tier_for_projected_span(span_px: float) -> String:
	if span_px > 180.0:
		return LOD_NEAR
	if span_px >= 60.0:
		return LOD_MEDIUM
	if span_px >= 12.0:
		return LOD_FAR
	return LOD_TINY


func _tier_with_hysteresis(current: String, span_px: float) -> String:
	match current:
		LOD_NEAR:
			return LOD_MEDIUM if span_px < LOD_NEAR_EXIT_PX else LOD_NEAR
		LOD_MEDIUM:
			if span_px > LOD_NEAR_ENTER_PX:
				return LOD_NEAR
			if span_px < LOD_MEDIUM_EXIT_PX:
				return LOD_FAR
			return LOD_MEDIUM
		LOD_FAR:
			if span_px > LOD_MEDIUM_ENTER_PX:
				return LOD_MEDIUM
			if span_px < LOD_FAR_EXIT_PX:
				return LOD_TINY
			return LOD_FAR
		LOD_TINY:
			return LOD_FAR if span_px > LOD_FAR_ENTER_PX else LOD_TINY
	return LOD_NEAR


func _density_for_lod_tier(tier: String) -> float:
	match tier:
		LOD_NEAR: return 1.0
		LOD_MEDIUM: return 0.5
		LOD_FAR: return 0.25
		LOD_TINY: return 0.0
	return 1.0


func _set_live_effect_bounds(instance: MultiMeshInstance3D, multi: MultiMesh, bounds: AABB, has_bounds: bool) -> void:
	var live_bounds := bounds.grow(EFFECT_BOUNDS_PADDING_M) if has_bounds and bounds.is_finite() else AABB()
	if not live_bounds.is_finite():
		live_bounds = AABB()
	multi.custom_aabb = live_bounds
	instance.custom_aabb = live_bounds


func _clear_transients() -> void:
	for pool: Dictionary in _effects:
		pool["particles"] = []
		pool["samples"] = []
		pool["last_sample_time"] = -INF
		pool["trail_until"] = -INF
		_clear_trail_head(pool)
		_clear_pool_visuals(pool)


func _clear_trail_head(pool: Dictionary) -> void:
	pool["trail_head_position"] = Vector3.ZERO
	pool["trail_head_time"] = -INF
	pool["trail_head_valid"] = false


func _clear_pool_visuals(pool: Dictionary) -> void:
	pool["visual_transforms"] = []
	pool["visual_colors"] = []
	pool["visual_bounds"] = AABB()
	pool["live_visual_count"] = 0


func _write_pool_visuals(pool: Dictionary) -> void:
	var instance: MultiMeshInstance3D = pool.get("instance") if is_instance_valid(pool.get("instance")) else null
	if not is_instance_valid(instance) or instance.multimesh == null:
		return
	var multi := instance.multimesh
	if multi.instance_count <= 0:
		return
	var transforms: Array = pool.get("visual_transforms", [])
	var colors: Array = pool.get("visual_colors", [])
	var write_count := mini(multi.instance_count, mini(transforms.size(), colors.size()))
	for index in write_count:
		multi.set_instance_transform(index, transforms[index])
		multi.set_instance_color(index, colors[index])
		pool["gpu_instance_writes"] = int(pool.get("gpu_instance_writes", 0)) + 2
	multi.visible_instance_count = write_count
	var bounds: AABB = pool.get("visual_bounds", AABB())
	_set_live_effect_bounds(instance, multi, bounds, write_count > 0)


func _allocate_effect_buffer(instance: MultiMeshInstance3D, pool: Dictionary) -> void:
	var multi := instance.multimesh
	if multi == null or multi.instance_count > 0:
		return
	instance.visible = false
	multi.visible_instance_count = 0
	_set_live_effect_bounds(instance, multi, AABB(), false)
	multi.instance_count = MAX_TRAIL_SEGMENTS if str(pool.get("kind", "")) == "trail" else SPARK_POOL_CAPACITY


func _release_effect_buffer(instance: MultiMeshInstance3D) -> void:
	var multi := instance.multimesh
	if multi == null:
		instance.visible = false
		return
	instance.visible = false
	multi.visible_instance_count = 0
	multi.instance_count = 0
	_set_live_effect_bounds(instance, multi, AABB(), false)


func _safe_axis(axis: Vector3, fallback: Vector3) -> Vector3:
	return axis.normalized() if axis.is_finite() and axis.length_squared() > 1e-8 else fallback


func _smoothstep(edge0: float, edge1: float, value: float) -> float:
	var t := clampf((value - edge0) / maxf(edge1 - edge0, 0.00001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _number_or(value: Variant, fallback: float, low: float, high: float) -> float:
	if not (value is int or value is float) or not is_finite(float(value)):
		return fallback
	return clampf(float(value), low, high)
