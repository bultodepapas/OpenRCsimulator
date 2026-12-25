## VQ-04b-S01/S02: one process-wide owner for directional shadow allocation.
## Pure resolution is separate from global commits and per-world light adaptation.
## No simulation, material energy, local-light or contact-shadow changes belong here.
extends RefCounted

const ShadowCore := preload("res://render/shadow_core.gd")
const QUALITY: Array[String] = ["current", "low", "medium", "high", "ultra"]
const TECHNIQUES: Array[String] = ["auto", "native", "projected", "off", "shadowcore"]
const AIRCRAFT_CUES: Array[String] = ["auto", "sun", "vertical", "off"]
const DISTANCES: Array[String] = ["auto", "near", "field", "far"]
const SOFTNESS: Array[String] = ["auto", "hard", "soft"]
## SA-15: spatial cloud occlusion of the ground, independent of the direct-shadow technique (plans/shadows.md §6).
const CLOUD: Array[String] = ["on", "off"]
const DEFAULTS := {
	"shadow_quality": "current", "shadow_technique": "auto", "shadow_aircraft_cue": "auto",
	"shadow_distance": "auto", "shadow_softness": "auto", "shadow_cloud": "on",
}
const CHOICES := {
	"shadow_quality": QUALITY, "shadow_technique": TECHNIQUES, "shadow_aircraft_cue": AIRCRAFT_CUES,
	"shadow_distance": DISTANCES, "shadow_softness": SOFTNESS, "shadow_cloud": CLOUD,
}
const DISTANCE_METRES := {"auto": 300.0, "near": 100.0, "field": 300.0, "far": 600.0}
# Candidate allocations are opt-in; Current reproduces the installed renderer profile.
const TIERS := {
	"low": {"atlas_size": 2048, "use_16_bits": true, "cascades": 2, "filter_quality": 1},
	"medium": {"atlas_size": 4096, "use_16_bits": true, "cascades": 2, "filter_quality": 2},
	"high": {"atlas_size": 4096, "use_16_bits": false, "cascades": 4, "filter_quality": 3},
	"ultra": {"atlas_size": 8192, "use_16_bits": false, "cascades": 4, "filter_quality": 4},
}
# Separate depth-map budgets. Current follows the active graphics profile.
# Grass is a small near-camera pass. Companions have at most three live maps.
const CORE_TIERS := {
	"low":    {player = 512, field = 1024, wind = 192, grass = 0, traffic = 0, range_m = 100.0},
	"medium": {player = 768, field = 1536, wind = 256, grass = 0, traffic = 256, range_m = 300.0},
	"high":   {player = 1024, field = 2048, wind = 384, grass = 1024, traffic = 384, range_m = 300.0},
	"ultra":  {player = 1536, field = 3072, wind = 512, grass = 1536, traffic = 512, range_m = 600.0},
}
const ATLAS_SETTING := "rendering/lights_and_shadows/directional_shadow/size"
const DEPTH_SETTING := "rendering/lights_and_shadows/directional_shadow/16_bits"
const FILTER_SETTING := "rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"
const LIGHT_BASE := &"openrc_shadow_base"
const LIGHT_REQUEST := &"openrc_shadow_requested"
const LIGHT_REVISION := &"openrc_shadow_revision"
const LIGHT_DISTANCE_CAP := &"openrc_shadow_distance_cap"
## SA-22: the directional atlas submitted while native shadows are disabled (256² 16-bit, 128 KiB if ever drawn).
const PARKED_ATLAS_SIZE := 256

static var revision := 0
static var _requested: Dictionary = DEFAULTS.duplicate(true)
static var _receipt: Dictionary = {}
static var _global_signature: Array = []
static var _lights: Array[WeakRef] = []
static var _lighting_refresh := Callable()
static var _cloud_refresh := Callable()


static func normalize(raw: Dictionary) -> Dictionary:
	var result := DEFAULTS.duplicate(true)
	for key: String in DEFAULTS:
		var value: Variant = raw.get(key, DEFAULTS[key])
		if value is String and CHOICES[key].has(value):
			result[key] = value
	return result


## Explicit arguments allow capability and malformed-input checks without a renderer.
static func resolve(raw: Dictionary, renderer: String, high_profile: bool,
		project_defaults: Dictionary = {}) -> Dictionary:
	var requested := normalize(raw)
	var reasons: Array[String] = []
	var quality: String = requested.shadow_quality
	var allocation: Dictionary = TIERS.get(quality, {}).duplicate(true)
	if quality == "current":
		allocation = {"atlas_size": 8192 if high_profile else int(project_defaults.get("atlas_size", 4096)),
			"use_16_bits": false if high_profile else bool(project_defaults.get("use_16_bits", true)),
			"cascades": 4 if high_profile else 2,
			"filter_quality": 3 if high_profile else int(project_defaults.get("filter_quality", 2))}
	var technique: String = requested.shadow_technique
	var native := technique in ["auto", "native"]
	var projected := technique in ["auto", "projected", "shadowcore"]
	if renderer not in ["gl_compatibility", "forward_plus", "mobile"]:
		if technique == "native":
			technique = "projected"
			projected = true
			reasons.append("Native shadows unavailable; using projected shadows.")
		native = false
	var cue: String = requested.shadow_aircraft_cue
	if not projected:
		if cue != "off":
			reasons.append("The selected technique suppresses the planar aircraft cue.")
		cue = "off"
	if technique == "auto":
		reasons.append("Native shadows own the aircraft's ground shadow in range; the planar cue takes over beyond it.")
	var softness: String = requested.shadow_softness
	if softness == "auto" and technique == "shadowcore":
		softness = "hard" if quality == "low" else "soft"
	if softness == "auto":
		softness = "hard" if int(allocation.filter_quality) == 0 else "soft"
	if softness == "hard":
		allocation.filter_quality = 0
	elif int(allocation.filter_quality) == 0:
		allocation.filter_quality = 2
	# Angular size must also be zero for hard shadows; a Hard filter alone does not disable PCSS.
	var angular_distance := 0.53 if high_profile and softness == "soft" else 0.0
	var filter_technique := "pcss" if angular_distance > 0.0 else ("pcf" if softness == "soft" else "hard")
	if native and softness == "soft" and not high_profile:
		reasons.append("This profile uses PCF filtering; solar PCSS requires High.")
	if not native and technique != "shadowcore":
		reasons.append("Native quality, distance and softness apply when native shadows are enabled.")
	var effective := {"technique": technique, "quality": quality, "native": native, "projected": projected,
		"aircraft_cue": cue, "distance_m": float(DISTANCE_METRES[requested.shadow_distance]),
		"softness": softness, "filter_technique": filter_technique, "angular_distance": angular_distance,
		"renderer": renderer, "high_profile": high_profile, "contact_shadows": false,
		"cloud_shadows": requested.shadow_cloud == "on"}
	if technique == "shadowcore":
		var tier := ("high" if high_profile else "medium") if quality == "current" else quality
		var profile: Dictionary = CORE_TIERS[tier].duplicate()
		if requested.shadow_distance != "auto":
			profile.range_m = effective.distance_m
		profile["soft"] = softness == "soft"
		effective.quality = tier
		effective["core"] = profile
		effective.distance_m = profile.range_m
		effective.filter_technique = "pcf" if profile.soft else "hard"
		effective.angular_distance = 0.0
	effective.merge(allocation)
	return {"requested": requested, "effective": effective, "reasons": reasons}


static func _high_active() -> bool:
	return OS.get_environment("OPENRC_GRAPHICS_PROFILE").strip_edges().to_lower() in ["", "high"] \
		and RenderingServer.get_current_rendering_method() == "forward_plus" and DisplayServer.get_name() != "headless"


static func _project_defaults() -> Dictionary:
	return {"atlas_size": ProjectSettings.get_setting_with_override(ATLAS_SETTING),
		"use_16_bits": ProjectSettings.get_setting_with_override(DEPTH_SETTING),
		"filter_quality": ProjectSettings.get_setting_with_override(FILTER_SETTING)}


## Only this owner writes global atlas/filter state. World constructors merely ensure initialization.
static func apply(raw: Dictionary) -> Dictionary:
	_requested = normalize(raw)
	_commit(_high_active())
	return describe()


static func ensure_configured(high_profile: bool) -> void:
	if _receipt.is_empty() or bool(_receipt.effective.high_profile) != high_profile:
		_commit(high_profile)


static func _commit(high_profile: bool) -> void:
	var receipt := resolve(_requested, RenderingServer.get_current_rendering_method(), high_profile, _project_defaults())
	if receipt.effective.technique == "shadowcore":
		receipt.effective["shadow_core_fit"] = "C++" if ShadowCore.ensure_native() else "GDScript"
	receipt["rendering_available"] = DisplayServer.get_name() != "headless"
	if receipt == _receipt:
		return
	var previous_native := bool(_receipt.effective.native) if not _receipt.is_empty() else bool(receipt.effective.native)
	var previous_cloud := bool(_receipt.effective.cloud_shadows) if not _receipt.is_empty() else bool(receipt.effective.cloud_shadows)
	if receipt.effective.has("core"):
		receipt.effective.core.make_read_only()
	_receipt = receipt
	revision += 1
	var state: Dictionary = _receipt.effective
	# SA-22: engines allocate the directional atlas on the first native shadow frame and keep it until its size
	# changes. A disabled native route parks it at the minimum, so turning Native off returns that memory; this runs
	# before the lights below, so re-enabling restores the selected size before any light casts again.
	var native := bool(state.native)
	# ShadowCore filtering is local to its receiver. Changing its quality
	# must not rebuild the engine's native shadow shader permutations.
	var engine_filter := int(state.filter_quality)
	if state.technique == "shadowcore" and _global_signature.size() == 3:
		engine_filter = int(_global_signature[2])
	var signature: Array = [int(state.atlas_size) if native else PARKED_ATLAS_SIZE,
		bool(state.use_16_bits) if native else true, engine_filter]
	if signature != _global_signature:
		if DisplayServer.get_name() != "headless":
			if _global_signature.size() != 3 or signature.slice(0, 2) != _global_signature.slice(0, 2):
				RenderingServer.directional_shadow_atlas_set_size(int(signature[0]), bool(signature[1]))
			# RD rebuilds its scene-shader specialization on a filter change; submit only real changes.
			if _global_signature.size() != 3 or signature[2] != _global_signature[2]:
				RenderingServer.directional_soft_shadow_filter_set_quality(int(signature[2]) as RenderingServer.ShadowQuality)
		_global_signature = signature
	var alive: Array[WeakRef] = []
	for reference in _lights:
		var light := reference.get_ref() as DirectionalLight3D
		if light != null:
			alive.append(reference)
			_apply_light(light, bool(light.get_meta(LIGHT_REQUEST, light.shadow_enabled)))
	_lights = alive
	if previous_native != bool(state.native) and _lighting_refresh.is_valid():
		_lighting_refresh.call(bool(state.native))
	if previous_cloud != bool(state.cloud_shadows) and _cloud_refresh.is_valid():
		_cloud_refresh.call()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.call_group(&"shadow_policy_consumers", &"apply_shadow_policy")


static func describe() -> Dictionary:
	ensure_configured(_high_active())
	var result := _receipt.duplicate(true)
	# Research tools may explicitly enable this outside the user settings; report the actual state.
	result.effective.contact_shadows = _high_active() and bool(ProjectSettings.get_setting(
		"rendering/lights_and_shadows/contact_shadow/enabled", false))
	return result


static func effective() -> Dictionary:
	ensure_configured(_high_active())
	return _receipt.effective.duplicate(true)


## SA-13: the global atlas/filter values this owner last submitted to the RenderingServer, which live setting changes
## never write back to ProjectSettings. `submitted` is false where no renderer accepted them (headless). This is the
## requested configuration, not a measured GPU allocation. `parked` marks the SA-22 minimum while native is disabled.
static func applied_global() -> Dictionary:
	ensure_configured(_high_active())
	var result := {"atlas_size": 0, "use_16_bits": false, "filter_quality": 0,
		"submitted": DisplayServer.get_name() != "headless", "revision": revision,
		"parked": not bool(_receipt.effective.native)}
	if _global_signature.size() == 3:
		result.atlas_size = int(_global_signature[0])
		result.use_16_bits = bool(_global_signature[1])
		result.filter_quality = int(_global_signature[2])
	return result


## SA-14: what each registered world sun actually does, beside the global policy. A source veto (`source_requested`
## false) or an activity cap explains why a light casts less than the configured technique and distance suggest.
static func light_receipts() -> Array:
	var rows: Array = []
	for reference in _lights:
		var light := reference.get_ref() as DirectionalLight3D
		if light == null:
			continue
		var source_requested := bool(light.get_meta(LIGHT_REQUEST, light.shadow_enabled))
		var cap := float(light.get_meta(LIGHT_DISTANCE_CAP, INF))
		var visible := light.is_visible_in_tree() if light.is_inside_tree() else light.visible
		var reason := ""
		if not source_requested:
			reason = "source_disabled"
		elif not bool(_receipt.get("effective", {}).get("native", false)):
			reason = "technique"
		elif not visible:
			reason = "hidden"
		rows.append({"path": str(light.get_path()) if light.is_inside_tree() else str(light.name),
			"casting": light.shadow_enabled and light.light_energy > 0.0 and reason.is_empty(),
			"shadow_enabled": light.shadow_enabled, "source_requested": source_requested,
			"max_distance_m": light.directional_shadow_max_distance, "distance_cap_m": cap if is_finite(cap) else null,
			"opacity": light.shadow_opacity, "energy": light.light_energy,
			"policy_revision": int(light.get_meta(LIGHT_REVISION, -1)), "inactive_reason": reason})
	return rows


## Atmosphere registers the owner of existing light/fog/material compensation.
## SA-15: Atmosphere re-applies the cloud-shadow choice to its live ground materials.
static func set_cloud_refresh(callback: Callable) -> void:
	_cloud_refresh = callback


static func cloud_shadows_enabled() -> bool:
	if _receipt.is_empty():
		ensure_configured(_high_active())
	return bool(_receipt.effective.cloud_shadows)


static func set_lighting_refresh(callback: Callable) -> void:
	_lighting_refresh = callback


static func native_enabled() -> bool:
	if _receipt.is_empty():
		ensure_configured(_high_active())
	return bool(_receipt.effective.native)


static func projected_enabled() -> bool:
	if _receipt.is_empty():
		ensure_configured(_high_active())
	return bool(_receipt.effective.projected)


static func shadow_core_enabled() -> bool:
	if _receipt.is_empty():
		ensure_configured(_high_active())
	return _receipt.effective.technique == "shadowcore"


## Immutable settings for the per-frame draw path.
static func core_profile() -> Dictionary:
	return _receipt.effective.core


static func aircraft_cue() -> String:
	if _receipt.is_empty():
		ensure_configured(_high_active())
	return str(_receipt.effective.aircraft_cue)


## SA-02: the registered world sun currently drawing native shadow maps into `world`, or null. With `any`, also a sun
## without shadow maps.
static func casting_sun(world: World3D, any: bool = false) -> DirectionalLight3D:
	if world == null:
		return null
	for reference in _lights:
		var light := reference.get_ref() as DirectionalLight3D
		if light != null and (any or light.shadow_enabled) and light.light_energy > 0.0 and light.is_inside_tree() \
				and light.is_visible_in_tree() and light.get_world_3d() == world:
			return light
	return null


## Called after the atmosphere/profile has established its original per-light values.
static func apply_sun(light: DirectionalLight3D, source_enabled: bool) -> void:
	ensure_configured(_high_active())
	if not light.has_meta(LIGHT_BASE):
		# World churn must remain bounded even when the user never changes a setting.
		var alive: Array[WeakRef] = []
		for reference in _lights:
			if reference.get_ref() != null:
				alive.append(reference)
		_lights = alive
		light.set_meta(LIGHT_BASE, {"mode": light.directional_shadow_mode,
			"blend": light.directional_shadow_blend_splits, "split_1": light.directional_shadow_split_1,
			"split_2": light.directional_shadow_split_2, "split_3": light.directional_shadow_split_3,
			"distance": light.directional_shadow_max_distance, "angular_distance": light.light_angular_distance})
		_lights.append(weakref(light))
	light.set_meta(LIGHT_REQUEST, source_enabled)
	_apply_light(light, source_enabled)


## A close activity can cap its own shadow range without changing global allocation.
static func set_distance_cap(light: DirectionalLight3D, metres: float) -> void:
	if is_finite(metres) and metres > 0.0:
		light.set_meta(LIGHT_DISTANCE_CAP, metres)
		light.remove_meta(LIGHT_REVISION)
		if light.has_meta(LIGHT_BASE):
			_apply_light(light, bool(light.get_meta(LIGHT_REQUEST, light.shadow_enabled)))


static func _apply_light(light: DirectionalLight3D, source_enabled: bool) -> void:
	var state: Dictionary = _receipt.effective
	light.shadow_enabled = source_enabled and bool(state.native)
	# High's adapter reapplies its values during time flow, so restore this local policy too.
	var base: Dictionary = light.get_meta(LIGHT_BASE)
	if state.quality == "current":
		light.directional_shadow_mode = int(base.mode) as DirectionalLight3D.ShadowMode
		light.directional_shadow_blend_splits = bool(base.blend)
		light.directional_shadow_split_1 = float(base.split_1)
		light.directional_shadow_split_2 = float(base.split_2)
		light.directional_shadow_split_3 = float(base.split_3)
	else:
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(state.cascades) == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		light.directional_shadow_blend_splits = int(state.cascades) == 4
		light.directional_shadow_split_1 = 0.06 if int(state.cascades) == 4 else 0.1
		light.directional_shadow_split_2 = 0.20
		light.directional_shadow_split_3 = 0.50
	var distance: float = float(base.distance) if _requested.shadow_distance == "auto" else float(state.distance_m)
	light.directional_shadow_max_distance = minf(distance, float(light.get_meta(LIGHT_DISTANCE_CAP, INF)))
	# RC-scale detail without another cascade. A long-range first split
	# covered 18 m at Club, wasting most texels outside a close vehicle view.
	# Leave short course caps and the two-split profiles alone.
	if state.high_profile and light.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS \
			and light.directional_shadow_max_distance >= 200.0:
		light.directional_shadow_split_1 = 0.02
		light.directional_shadow_split_2 = 0.10
		light.directional_shadow_split_3 = 0.36
	light.light_angular_distance = float(base.angular_distance) if _requested.shadow_softness == "auto" else float(state.angular_distance)
	if _requested.shadow_softness == "hard":
		light.light_angular_distance = 0.0
	light.set_meta(LIGHT_REVISION, revision)
