## DT-MAC-07: MetalFX policy only. The engine owns Metal resources and execution.
extends RefCounted

const TRIAL_ENVIRONMENT := "OPENRC_METALFX_TRIAL"
const PROVIDERS := ["metalfx_spatial", "metalfx_temporal"]
const SPATIAL_QUALITY_SCALE := 2.0 / 3.0
const SPATIAL_85_SCALE := 0.85
const AUTO_MIN_INPUT_HEIGHT := 1000
## DT-MAC-07a: Spatial is a regular option on supported Metal; Temporal stays behind the trial
## until an engine-acknowledged history reset exists. A non-empty reason (set by the renderer guard
## after an unconfirmed MetalFX session of this build) blocks both providers for the process.
static var blocked_reason := ""

## Prefer the smallest Spatial input that retains at least 1000 rows.
static func automatic_spatial_scale(height: int) -> float:
	if float(height) * SPATIAL_QUALITY_SCALE >= AUTO_MIN_INPUT_HEIGHT:
		return SPATIAL_QUALITY_SCALE
	if float(height) * SPATIAL_85_SCALE >= AUTO_MIN_INPUT_HEIGHT:
		return SPATIAL_85_SCALE
	return 1.0

static func runtime_capabilities() -> Dictionary:
	var facts := {
		"trial": OS.get_environment(TRIAL_ENVIRONMENT) == "1",
		"blocked": blocked_reason,
		"headless": DisplayServer.get_name() == "headless",
		"method": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"rd_available": false,
	}
	for provider: String in PROVIDERS:
		facts[provider + "_mode"] = _constant("Viewport", "SCALING_3D_MODE_" + provider.to_upper())
		facts[provider + "_supported"] = false
	# Compatibility/headless cannot supply a usable RenderingDevice.
	if not facts.headless and facts.method in ["mobile", "forward_plus"] and facts.driver == "metal":
		var rd := RenderingServer.get_rendering_device()
		if rd != null:
			facts.rd_available = true
			for provider: String in PROVIDERS:
				var feature: Variant = _constant("RenderingDevice", "SUPPORTS_" + provider.to_upper())
				facts[provider + "_supported"] = feature != null and rd.has_feature(int(feature))
			for bound: String in ["min", "max"]:
				var limit: Variant = _constant("RenderingDevice", "LIMIT_METALFX_TEMPORAL_SCALER_" + bound.to_upper() + "_SCALE")
				facts[bound + "_scale"] = float(rd.limit_get(int(limit))) / 1000000.0 if limit != null else 0.0
	return from_facts(facts)

## Pure seam: tests inject facts, never pretend a Windows device can execute MetalFX.
static func from_facts(facts: Dictionary) -> Dictionary:
	var result := {
		"metalfx_trial": bool(facts.get("trial", false)),
		"metalfx_min_scale": facts.get("min_scale", 0.0),
		"metalfx_max_scale": facts.get("max_scale", 0.0),
		"metalfx_method": str(facts.get("method", "")),
		"metalfx_driver": str(facts.get("driver", "")),
	}
	for provider: String in PROVIDERS:
		var reason := ""
		if not str(facts.get("blocked", "")).is_empty():
			reason = str(facts.blocked)
		elif provider == "metalfx_temporal" and not bool(facts.get("trial", false)):
			reason = "metalfx_trial_disabled"
		elif bool(facts.get("headless", true)):
			reason = "metalfx_headless"
		elif facts.get("driver", "") != "metal":
			reason = "metalfx_requires_metal"
		elif facts.get("method", "") not in ["mobile", "forward_plus"]:
			reason = "metalfx_renderer_unavailable"
		elif provider == "metalfx_temporal" and facts.get("method", "") != "forward_plus":
			reason = "metalfx_requires_forward_plus"
		elif not bool(facts.get("rd_available", false)):
			reason = "metalfx_device_unavailable"
		elif facts.get(provider + "_mode") == null:
			reason = "engine_mode_missing"
		elif not bool(facts.get(provider + "_supported", false)):
			reason = "metalfx_device_unsupported"
		elif provider == "metalfx_temporal" and not valid_limits(result):
			reason = "metalfx_invalid_scale_limits"
		result[provider] = reason.is_empty()
		result[provider + "_reason"] = reason
		result[provider + "_mode"] = facts.get(provider + "_mode")
	return result

static func valid_limits(capabilities: Dictionary) -> bool:
	var lower: Variant = capabilities.get("metalfx_min_scale")
	var upper: Variant = capabilities.get("metalfx_max_scale")
	return typeof(lower) in [TYPE_FLOAT, TYPE_INT] and typeof(upper) in [TYPE_FLOAT, TYPE_INT] \
		and is_finite(float(lower)) and is_finite(float(upper)) \
		and float(lower) > 0.0 and float(upper) >= float(lower) and float(lower) <= 1.0

static func scale_available(provider: String, scale: float, capabilities: Dictionary) -> bool:
	if provider != "metalfx_temporal":
		return is_finite(scale) and scale > 0.0 and scale < 1.0
	return valid_limits(capabilities) and is_finite(scale) \
		and scale >= float(capabilities.metalfx_min_scale) and scale <= minf(1.0, float(capabilities.metalfx_max_scale))


## Interpret only coherent failures for the current viewport configuration.
## Created/enqueued and not-attempted are not evidence of GPU completion.
static func runtime_failure(status: Dictionary, provider: String, mode: int, minimum_generation: int) -> String:
	if provider not in PROVIDERS or typeof(status.get("generation")) != TYPE_INT \
			or int(status.generation) < maxi(0, minimum_generation) \
			or typeof(status.get("requested_mode")) != TYPE_INT or int(status.requested_mode) != mode \
			or typeof(status.get("configured_mode")) != TYPE_INT or int(status.configured_mode) != mode \
			or typeof(status.get("render_buffers_available")) != TYPE_BOOL or not status.render_buffers_available:
		return ""
	var expected_provider := "spatial" if provider == "metalfx_spatial" else "temporal"
	if typeof(status.get("provider")) != TYPE_STRING or status.provider != expected_provider \
			or typeof(status.get("allocation")) != TYPE_STRING or typeof(status.get("submission")) != TYPE_STRING:
		return ""
	if status.allocation in ["descriptor_unavailable", "scaler_unavailable"] and status.submission == "not_attempted":
		return status.allocation
	if status.allocation == "created" and status.submission == "enqueue_failed":
		return status.submission
	return ""


static func _constant(type_name: String, constant_name: String) -> Variant:
	return ClassDB.class_get_integer_constant(type_name, constant_name) \
		if ClassDB.class_has_integer_constant(type_name, constant_name) else null

