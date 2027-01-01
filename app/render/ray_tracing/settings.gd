## VQ-RT-F4: optional ray-tracing settings. Pure normalization and effective-policy resolution with reasons,
## following render/shadow_settings.gd (docs/plans/optional-ray-tracing.md §4.6). No GPU objects, no file IO,
## no simulation access. Persistence lives in app_state/display_preferences.gd; the runtime facts, crash latch and
## self-test record live in render/ray_tracing/admission.gd.
extends RefCounted

## "full" traces every tier the running engine offers: with the ray-tracing engine lane's scene queries that is the
## engine caster scene, the static world and vegetation, night lamps, ambient and specular rays; on an engine
## without them it is the composited aircraft shadow, reported by the note `scene_queries_unavailable`.
const MODES: Array[String] = ["off", "aircraft_shadows", "full"]
const QUALITY: Array[String] = ["low", "medium", "high"]
## Vehicle activities whose main view may be ray traced: each starts through render/ray_tracing/flight_session.gd.
const ACTIVITIES: Array[String] = ["fixed_wing", "helicopter", "ground_vehicle", "multirotor", "airship"]
## Solar-disc samples per quality level (plan §4.4).
const SAMPLES := {"low": 4, "medium": 8, "high": 16}
## What "full" traces per quality level: solar-disc samples, ambient and specular rays per pixel, and how far tree
## batches are traced (static_casters.gd clamps the reach to its own limits). High keeps the 300 m reach: on the
## RTX 3090 the 3D front trees 300 to 600 m away added 0.28 ms at 1080p for ground shadows too far away to read
## (docs/research/ray-tracing/VQ-RT-S7/README.md); `--rt_vegetation=700` brings them back for measurements.
## `ambient_range_m` is how far the ambient (sky) rays look for an occluder: at 5 m a porch or shelter roof 2.5 to 3 m
## up blocks part of the sky, so covered spaces read as covered at golden hour and under overcast, for 0.12 ms over
## 1.5 m on an RTX 3090 at golden hour (docs/research/ray-tracing/VQ-RT-S8/README.md).
const FULL_PROFILE := {
	"low": {"samples": 4, "ambient": 2, "specular": 1, "vegetation_reach_m": 150.0, "ambient_range_m": 1.5},
	"medium": {"samples": 8, "ambient": 4, "specular": 1, "vegetation_reach_m": 300.0, "ambient_range_m": 3.0},
	"high": {"samples": 16, "ambient": 4, "specular": 1, "vegetation_reach_m": 300.0, "ambient_range_m": 5.0},
}
## The ambient rays' reach of the modes without a Full profile (the controller's default).
const DEFAULT_AMBIENT_RANGE_M := 1.5
## The tree-batch reach of the modes that trace no vegetation of their own choice: static_casters.gd's default.
const DEFAULT_VEGETATION_REACH_M := 300.0
## The official engine's defaults. `default_request()` is the request of a fresh profile: it differs on the
## ray-tracing engine lane, where everything is on by default (owner decision of 2026-12-12).
const DEFAULTS := {"ray_tracing": "off", "ray_tracing_quality": "high"}
## Keep a saved research request across builds. The base profile is High until
## Full owns a scene with the optional material and lighting path.
const CHOICES := {"ray_tracing": MODES, "ray_tracing_quality": QUALITY + ["maximum"]}
## Modes whose rendering effect exists in this build. A requested mode outside this list is kept as the request
## but resolves ineffective with `effect_unavailable`. VQ-RT-S3 (2026-12-12) admitted the aircraft's ray-traced
## shadow as an experimental option; "full" followed the same day with the lane's tiers.
const DELIVERED_MODES: Array[String] = ["aircraft_shadows", "full"]
## Notes produced by `resolve`: facts the player should read that do not stop ray tracing.
const NOTES: Array[String] = ["scene_queries_unavailable"]
## Reason codes produced by `resolve`, in evaluation order, then the capability reasons of
## render/ray_tracing/capabilities.gd. `capability_unknown` covers missing or malformed capability facts.
const SETTINGS_REASONS: Array[String] = ["off_requested", "effect_unavailable", "renderer_unsupported",
	"activity_unsupported", "viewport_unsupported", "native_shadows_inactive", "flight_shell", "capability_unknown"]
const FLIGHT_REASONS: Array[String] = ["latch_write_failed", "bind_failed", "aircraft_only", "shadow_suspended",
	"starting", "memory_unknown"]
const CAPABILITY_REASONS: Array[String] = ["policy_invalid", "ray_query_unsupported", "pipeline_unsupported",
	"software_adapter", "adapter_type_unsupported", "driver_too_old", "memory_insufficient", "self_test_pending",
	"self_test_failed", "crash_latch_open"]

## Test seam only: an Array of modes that stands in for DELIVERED_MODES (Settings rows and admission); null uses
## DELIVERED_MODES. Production code never writes it.
static var test_delivered_modes: Variant = null
## Test seam only: a bool that stands in for the engine's answer in `engine_offers_scene_queries`; null asks the
## engine. Production code never writes it.
static var test_scene_queries: Variant = null
static var test_maximum: Variant = null
## The engine's answer, asked once: it follows a startup setting and the device, which do not change in a process.
static var _scene_queries: Variant = null


## Whether the running engine is the ray-tracing lane with its scene queries on (lane patch 0001's
## `RenderingServer.openrc_rt_is_available`). The official engine has no such method.
static func engine_offers_scene_queries() -> bool:
	if test_scene_queries is bool:
		return test_scene_queries
	if not (_scene_queries is bool):
		_scene_queries = RenderingServer.has_method(&"openrc_rt_is_available") \
			and RenderingServer.call(&"openrc_rt_is_available") == true
	return _scene_queries


## VQ-RTL-D7. This switch exposes a comparison only on opt-in research builds.
## It never changes device admission, the profile default or Scene lights.
static func offers_maximum() -> bool:
	if test_maximum is bool:
		return test_maximum and engine_offers_scene_queries()
	if OS.get_environment("OPENRC_RT_MAXIMUM") != "1" or not engine_offers_scene_queries() \
			or not RenderingServer.has_method(&"openrc_rt_get_status") or not RenderingServer.has_method(&"openrc_rt_set_debug_flags"):
		return false
	var status: Variant = RenderingServer.call(&"openrc_rt_get_status")
	return status is Dictionary and status.get("surface_table_available", false) == true \
		and status.has("baked_albedo_available")


## The request of a fresh profile and of Restore defaults: DEFAULTS, with "full" on an engine that offers the
## lane's scene queries.
static func default_request() -> Dictionary:
	var result := DEFAULTS.duplicate(true)
	if engine_offers_scene_queries():
		result.ray_tracing = "full"
	return result


## The modes whose effect this build delivers.
static func delivered_modes() -> Array:
	return test_delivered_modes if test_delivered_modes is Array else DELIVERED_MODES


static func delivered(mode: String) -> bool:
	return delivered_modes().has(mode)


## Settings shows the ray-tracing rows only while some mode has an effect: the game never offers an option that
## does nothing. The saved keys load, validate, save and reset either way.
static func any_delivered() -> bool:
	return not delivered_modes().is_empty()


## Unknown keys are dropped; missing, invalid or wrongly typed values take their defaults (`default_request`)
## independently.
static func normalize(raw: Dictionary) -> Dictionary:
	var result := default_request()
	for key: String in DEFAULTS:
		var value: Variant = raw.get(key, null)
		if value is String and CHOICES[key].has(value):
			result[key] = value
	return result


## What a mode traces at a quality level; pure. `caster_scene` is "engine" for the lane's own caster scene and
## "script" for the application registry; `trace_whole_field` asks for the field's buildings under every shadow
## technique. An unknown mode or quality takes "aircraft_shadows" or the default quality.
static func profile(mode: String, quality: String) -> Dictionary:
	var level := quality if QUALITY.has(quality) else str(DEFAULTS.ray_tracing_quality)
	if mode == "full":
		var full: Dictionary = FULL_PROFILE[level]
		return {"samples": int(full.samples), "ambient_samples": int(full.ambient), "specular_samples": int(full.specular),
			"world_casters": true, "trace_lights": true, "caster_scene": "engine",
			"vegetation_reach_m": float(full.vegetation_reach_m), "trace_whole_field": true,
			"ambient_range_m": float(full.ambient_range_m)}
	return {"samples": int(SAMPLES[level]), "ambient_samples": 0, "specular_samples": 0, "world_casters": false,
		"trace_lights": true, "caster_scene": "script", "vegetation_reach_m": DEFAULT_VEGETATION_REACH_M,
		"trace_whole_field": false, "ambient_range_m": DEFAULT_AMBIENT_RANGE_M}


## The script registry has no per-part meshes for a batched flight shell.
static func supports_flight_shell(caster_scene: String, scene_queries: bool) -> bool:
	return caster_scene == "engine" and scene_queries


## Pure. `facts` keys are optional; a missing or wrongly typed fact is unknown and therefore not admitted:
## renderer (String "forward_plus"), activity (String, one of ACTIVITIES), main_viewport (bool),
## native_sun_shadow_effective (bool), capability (Dictionary from Capabilities.evaluate), scene_queries (bool,
## the lane engine's scene queries; missing means not offered), flight_shell (optional bool).
## Every applicable reason is listed in evaluation order. The receipt prioritizes blockers. An Off request lists only
## `off_requested`. The request is never rewritten: `requested` always echoes the normalized request.
## "full" on an engine without scene queries is effective as "aircraft_shadows", when that mode is delivered, and
## says so in `notes`; a note never blocks.
static func resolve(raw: Dictionary, facts: Dictionary, delivered_modes: Array = DELIVERED_MODES) -> Dictionary:
	var requested := normalize(raw)
	var mode: String = requested.ray_tracing
	var reasons: Array[String] = []
	var notes: Array[String] = []
	var tested := false
	var effective_mode := mode
	if mode == "full" and delivered_modes.has(mode) and not _fact_is(facts, "scene_queries", true):
		effective_mode = "aircraft_shadows"
		notes.append("scene_queries_unavailable")
	if mode == "off":
		reasons.append("off_requested")
	else:
		if not delivered_modes.has(effective_mode):
			reasons.append("effect_unavailable")
		if not _fact_is(facts, "renderer", "forward_plus"):
			reasons.append("renderer_unsupported")
		var activity: Variant = facts.get("activity", null)
		# Only a seated Home model in the main camera can use the integrated scene.
		var workbench: bool = activity is String and activity == "home_workbench" and effective_mode == "full"
		if not workbench and not (activity is String and ACTIVITIES.has(activity)):
			reasons.append("activity_unsupported")
		if not _fact_is(facts, "main_viewport", true):
			reasons.append("viewport_unsupported")
		if not _fact_is(facts, "native_sun_shadow_effective", true):
			reasons.append("native_shadows_inactive")
		if _fact_is(facts, "flight_shell", true) and not supports_flight_shell(
				profile(effective_mode, requested.ray_tracing_quality).caster_scene, _fact_is(facts, "scene_queries", true)):
			reasons.append("flight_shell")
		var capability: Variant = facts.get("capability", null)
		if capability is Dictionary and capability.get("admitted") is bool:
			tested = capability.get("tested_hardware") is bool and bool(capability.tested_hardware)
			var own_reasons: Variant = capability.get("reasons", [])
			var added := false
			if own_reasons is Array:
				for code: Variant in own_reasons:
					if code is String and not reasons.has(code):
						reasons.append(code)
						added = true
			if not bool(capability.admitted) and not added:
				reasons.append("capability_unknown")
		else:
			reasons.append("capability_unknown")
	var effective := {"mode": "off", "samples": 0}
	if reasons.is_empty():
		effective = {"mode": effective_mode,
			"samples": int(profile(effective_mode, requested.ray_tracing_quality).samples)}
	return {"requested": requested, "effective": effective, "reasons": reasons, "notes": notes,
		"tested_hardware": tested}


static func _fact_is(facts: Dictionary, key: String, expected: Variant) -> bool:
	var value: Variant = facts.get(key, null)
	return value != null and typeof(value) == typeof(expected) and value == expected


## A compact receipt for UI and telemetry.
static func describe(resolved: Dictionary) -> Dictionary:
	var requested: Variant = resolved.get("requested", {})
	var effective: Variant = resolved.get("effective", {})
	var reasons: Variant = resolved.get("reasons", [])
	var notes: Variant = resolved.get("notes", [])
	# Only a pending self-test on its own permits startup. Keep diagnostic order intact.
	var reason := ""
	if reasons is Array:
		for code: Variant in reasons:
			reason = str(code)
			if reason != "self_test_pending":
				break
	return {
		"requested_mode": str(requested.get("ray_tracing", "off")) if requested is Dictionary else "off",
		"effective_mode": str(effective.get("mode", "off")) if effective is Dictionary else "off",
		"reason": reason,
		"note": str(notes[0]) if notes is Array and not notes.is_empty() and not (reasons is Array and reasons.has("flight_shell")) else "",
		"tested_hardware": bool(resolved.get("tested_hardware", false)),
	}


## Short player-facing sentence for a note code, in English; Settings translates it with tr().
static func note_text(code: String) -> String:
	match code:
		"scene_queries_unavailable":
			return "This build has no ray-tracing engine; only the aircraft shadow is ray traced."
	return ""


## Short player-facing sentence for a reason code, in English. Settings translates it with tr(); every sentence has
## an entry in each i18n/*.po catalog.
static func reason_text(code: String) -> String:
	match code:
		"off_requested":
			return "Ray tracing is turned off."
		"effect_unavailable":
			return "This ray-tracing mode is not available in this build yet."
		"renderer_unsupported":
			return "Ray tracing needs the Forward+ renderer."
		"flight_shell":
			return "This aircraft requires Full mode and the ray-tracing build."
		"activity_unsupported":
			return "Ray tracing is not available for this activity yet."
		"viewport_unsupported":
			return "Ray tracing applies only to the main view."
		"native_shadows_inactive":
			return "Ray tracing needs native sun shadows to be active."
		"capability_unknown":
			return "This graphics device has not been checked for ray tracing."
		"policy_invalid":
			return "The ray-tracing device policy is missing or invalid."
		"ray_query_unsupported":
			return "This graphics device does not support ray queries."
		"pipeline_unsupported":
			return "This graphics device does not support the ray-tracing pipeline this build needs."
		"software_adapter":
			return "Ray tracing is not offered on software or emulated graphics devices."
		"adapter_type_unsupported":
			return "Ray tracing currently needs a discrete graphics card."
		"driver_too_old":
			return "The graphics driver is too old for ray tracing; update it to enable this option."
		"memory_insufficient":
			return "The graphics card does not have enough video memory for ray tracing."
		"latch_write_failed":
			return "Ray tracing could not save its recovery marker. Check that the settings folder is writable."
		"bind_failed":
			return "Ray tracing could not start for this scene. Raster shadows remain available."
		"aircraft_only":
			return "Full scene tracing is unavailable. Only aircraft shadows are enabled."
		"shadow_suspended":
			return "The aircraft shadow is temporarily using raster rendering."
		"starting":
			return "Ray tracing is starting."
		"memory_unknown":
			return "Video memory headroom could not be verified."
		"self_test_pending":
			return "Ray tracing will run a short self-test before it is enabled."
		"self_test_failed":
			return "Ray tracing failed its self-test on this graphics device."
		"crash_latch_open":
			return "Ray tracing was disabled because the last session using it did not end cleanly. Turn it off and keep the change to try again."
	return "Ray tracing is unavailable."
