## VQ-RT-F4: optional ray-tracing settings. Pure normalization and effective-policy resolution with reasons,
## following render/shadow_settings.gd (docs/plans/optional-ray-tracing.md §4.6). No GPU objects, no file IO,
## no simulation access. Persistence lives in app_state/display_preferences.gd; the runtime facts, crash latch and
## self-test record live in render/ray_tracing/admission.gd.
extends RefCounted

const MODES: Array[String] = ["off", "aircraft_shadows"]
const QUALITY: Array[String] = ["low", "medium", "high"]
## Solar-disc samples per quality level (plan §4.4).
const SAMPLES := {"low": 4, "medium": 8, "high": 16}
const DEFAULTS := {"ray_tracing": "off", "ray_tracing_quality": "high"}
const CHOICES := {"ray_tracing": MODES, "ray_tracing_quality": QUALITY}
## Modes whose rendering effect exists in this build. A requested mode outside this list is kept as the request
## but resolves ineffective with `effect_unavailable`. VQ-RT-S3 (2026-12-12) admitted the aircraft's ray-traced
## shadow as an experimental option, off by default: docs/research/ray-tracing/VQ-RT-S3/README.md.
const DELIVERED_MODES: Array[String] = ["aircraft_shadows"]
## Reason codes produced by `resolve`, in evaluation order, then the capability reasons of
## render/ray_tracing/capabilities.gd. `capability_unknown` covers missing or malformed capability facts.
const SETTINGS_REASONS: Array[String] = ["off_requested", "effect_unavailable", "renderer_unsupported",
	"activity_unsupported", "viewport_unsupported", "native_shadows_inactive", "capability_unknown"]
const CAPABILITY_REASONS: Array[String] = ["policy_invalid", "ray_query_unsupported", "pipeline_unsupported",
	"software_adapter", "adapter_type_unsupported", "driver_too_old", "memory_insufficient", "self_test_pending",
	"self_test_failed", "crash_latch_open"]

## Test seam only: an Array of modes that stands in for DELIVERED_MODES (Settings rows and admission); null uses
## DELIVERED_MODES. Production code never writes it.
static var test_delivered_modes: Variant = null


## The modes whose effect this build delivers.
static func delivered_modes() -> Array:
	return test_delivered_modes if test_delivered_modes is Array else DELIVERED_MODES


static func delivered(mode: String) -> bool:
	return delivered_modes().has(mode)


## Settings shows the ray-tracing rows only while some mode has an effect: the game never offers an option that
## does nothing. The saved keys load, validate, save and reset either way.
static func any_delivered() -> bool:
	return not delivered_modes().is_empty()


## Unknown keys are dropped; missing, invalid or wrongly typed values take their defaults independently.
static func normalize(raw: Dictionary) -> Dictionary:
	var result := DEFAULTS.duplicate(true)
	for key: String in DEFAULTS:
		var value: Variant = raw.get(key, DEFAULTS[key])
		if value is String and CHOICES[key].has(value):
			result[key] = value
	return result


## Pure. `facts` keys are optional; a missing or wrongly typed fact is unknown and therefore not admitted:
## renderer (String "forward_plus"), activity (String "fixed_wing"), main_viewport (bool),
## native_sun_shadow_effective (bool), capability (Dictionary from Capabilities.evaluate).
## Every applicable reason is listed in evaluation order; the first is the primary one. An Off request lists only
## `off_requested`. The request is never rewritten: `requested` always echoes the normalized request.
static func resolve(raw: Dictionary, facts: Dictionary, delivered_modes: Array = DELIVERED_MODES) -> Dictionary:
	var requested := normalize(raw)
	var mode: String = requested.ray_tracing
	var reasons: Array[String] = []
	var tested := false
	if mode == "off":
		reasons.append("off_requested")
	else:
		if not delivered_modes.has(mode):
			reasons.append("effect_unavailable")
		if not _fact_is(facts, "renderer", "forward_plus"):
			reasons.append("renderer_unsupported")
		if not _fact_is(facts, "activity", "fixed_wing"):
			reasons.append("activity_unsupported")
		if not _fact_is(facts, "main_viewport", true):
			reasons.append("viewport_unsupported")
		if not _fact_is(facts, "native_sun_shadow_effective", true):
			reasons.append("native_shadows_inactive")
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
		effective = {"mode": mode, "samples": int(SAMPLES[requested.ray_tracing_quality])}
	return {"requested": requested, "effective": effective, "reasons": reasons, "tested_hardware": tested}


static func _fact_is(facts: Dictionary, key: String, expected: Variant) -> bool:
	var value: Variant = facts.get(key, null)
	return value != null and typeof(value) == typeof(expected) and value == expected


## A compact receipt for UI and telemetry.
static func describe(resolved: Dictionary) -> Dictionary:
	var requested: Variant = resolved.get("requested", {})
	var effective: Variant = resolved.get("effective", {})
	var reasons: Variant = resolved.get("reasons", [])
	return {
		"requested_mode": str(requested.get("ray_tracing", "off")) if requested is Dictionary else "off",
		"effective_mode": str(effective.get("mode", "off")) if effective is Dictionary else "off",
		"reason": str(reasons[0]) if reasons is Array and not reasons.is_empty() else "",
		"tested_hardware": bool(resolved.get("tested_hardware", false)),
	}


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
		"self_test_pending":
			return "Ray tracing will run a short self-test before it is enabled."
		"self_test_failed":
			return "Ray tracing failed its self-test on this graphics device."
		"crash_latch_open":
			return "Ray tracing was disabled because the last session using it did not end cleanly. Turn it off and keep the change to try again."
	return "Ray tracing is unavailable."
