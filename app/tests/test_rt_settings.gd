extends SceneTree
## VQ-RT-F4: pure ray-tracing settings normalization, resolution reasons and receipts. Headless, no GPU.

const Settings := preload("res://render/ray_tracing/settings.gd")
const GOOD_CAPABILITY := {"admitted": true, "reasons": [], "tested_hardware": true, "self_test_required": false}
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func good_facts() -> Dictionary:
	return {"renderer": "forward_plus", "activity": "fixed_wing", "main_viewport": true,
		"native_sun_shadow_effective": true, "capability": GOOD_CAPABILITY.duplicate(true)}


func run() -> void:
	_test_normalize()
	_test_reasons()
	_test_delivered()
	_test_receipt()
	print("RT settings: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func _test_normalize() -> void:
	check("defaults are off and high", Settings.normalize({}) == {"ray_tracing": "off", "ray_tracing_quality": "high"})
	check("valid values survive", Settings.normalize({"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "low"})
		== {"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "low"})
	check("unknown values fall back independently", Settings.normalize({"ray_tracing": "path_tracing",
		"ray_tracing_quality": "medium"}) == {"ray_tracing": "off", "ray_tracing_quality": "medium"})
	check("wrong types fall back", Settings.normalize({"ray_tracing": 1, "ray_tracing_quality": null})
		== Settings.DEFAULTS)
	check("StringName is not accepted as a saved value", Settings.normalize({"ray_tracing": &"aircraft_shadows"}).ray_tracing == "off")
	check("unknown keys are dropped", Settings.normalize({"ray_tracing": "off", "shadow_quality": "high", "x": 3}).keys().size() == 2)
	check("choices cover every default key", Settings.CHOICES.keys() == Settings.DEFAULTS.keys())
	for quality: String in Settings.QUALITY:
		check(quality + " has a sample count", Settings.SAMPLES.has(quality))
	# VQ-RT-S3: the only assertion here about this build's list. Delivering a mode changes DELIVERED_MODES and this line.
	check("this build delivers exactly these modes", Settings.DELIVERED_MODES == ["aircraft_shadows"])
	# VQ-RT-F4: Settings offers the rows only while a mode is delivered; tests stand in for DELIVERED_MODES, so every
	# other check holds whichever modes the build delivers.
	check("no test stand-in by default", Settings.test_delivered_modes == null
		and Settings.delivered_modes() == Settings.DELIVERED_MODES
		and Settings.any_delivered() == not Settings.DELIVERED_MODES.is_empty())
	check("Off is never a delivered mode", not Settings.DELIVERED_MODES.has("off")
		and Settings.DELIVERED_MODES.all(func(mode: String) -> bool: return Settings.MODES.has(mode)))
	Settings.test_delivered_modes = ["aircraft_shadows"]
	check("a test stand-in delivers its modes", Settings.any_delivered() and Settings.delivered("aircraft_shadows")
		and not Settings.delivered("off") and Settings.delivered_modes() == ["aircraft_shadows"])
	Settings.test_delivered_modes = []
	check("an empty stand-in delivers nothing", not Settings.any_delivered() and not Settings.delivered("aircraft_shadows"))
	Settings.test_delivered_modes = null
	check("clearing the stand-in restores the build's list", Settings.delivered_modes() == Settings.DELIVERED_MODES)


func _test_reasons() -> void:
	var off := Settings.resolve({}, good_facts(), ["aircraft_shadows"])
	check("off request lists only off_requested", off.reasons == ["off_requested"] and off.effective == {"mode": "off", "samples": 0})
	var request := {"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "medium"}
	var default_build := Settings.resolve(request, good_facts(), [])
	check("an undelivered mode is ineffective with effect_unavailable", default_build.reasons == ["effect_unavailable"]
		and default_build.effective.mode == "off" and default_build.effective.samples == 0)
	check("an ineffective request is preserved", default_build.requested == request)
	var nothing := Settings.resolve(request, {}, [])
	check("missing facts are unknown and refused, all reasons in order", nothing.reasons == ["effect_unavailable",
		"renderer_unsupported", "activity_unsupported", "viewport_unsupported", "native_shadows_inactive",
		"capability_unknown"])
	check("missing facts preserve the request", nothing.requested == request and not nothing.tested_hardware)
	var singles := {
		"renderer_unsupported": {"renderer": "gl_compatibility"},
		"activity_unsupported": {"activity": "helicopter"},
		"viewport_unsupported": {"main_viewport": false},
		"native_shadows_inactive": {"native_sun_shadow_effective": false},
	}
	for code: String in singles:
		var facts := good_facts()
		facts.merge(singles[code], true)
		var result := Settings.resolve(request, facts, ["aircraft_shadows"])
		check(code + " alone", result.reasons == [code] and result.effective.mode == "off")
	var typed := good_facts()
	typed.main_viewport = 1
	typed.renderer = &"forward_plus"
	check("wrongly typed facts are not admitted", Settings.resolve(request, typed, ["aircraft_shadows"]).reasons
		== ["renderer_unsupported", "viewport_unsupported"])
	var refused := good_facts()
	refused.capability = {"admitted": false, "reasons": ["software_adapter", "driver_too_old"], "tested_hardware": false}
	var refused_result := Settings.resolve(request, refused, ["aircraft_shadows"])
	check("capability reasons follow settings reasons", refused_result.reasons == ["software_adapter", "driver_too_old"])
	refused.renderer = "mobile"
	check("settings reasons precede capability reasons", Settings.resolve(request, refused, ["aircraft_shadows"]).reasons
		== ["renderer_unsupported", "software_adapter", "driver_too_old"])
	var silent := good_facts()
	silent.capability = {"admitted": false, "reasons": []}
	check("a refusal without reasons is capability_unknown", Settings.resolve(request, silent, ["aircraft_shadows"]).reasons
		== ["capability_unknown"])
	var malformed := good_facts()
	malformed.capability = {"reasons": []}
	check("capability without admitted is unknown", Settings.resolve(request, malformed, ["aircraft_shadows"]).reasons
		== ["capability_unknown"])
	malformed.capability = "admitted"
	check("non-dictionary capability is unknown", Settings.resolve(request, malformed, ["aircraft_shadows"]).reasons
		== ["capability_unknown"])
	var all_bad := Settings.resolve(request, {"renderer": "gl_compatibility", "activity": "multirotor",
		"main_viewport": false, "native_sun_shadow_effective": false,
		"capability": {"admitted": false, "reasons": ["ray_query_unsupported"], "tested_hardware": false}}, [])
	check("every applicable reason is listed with the documented primary", all_bad.reasons == ["effect_unavailable",
		"renderer_unsupported", "activity_unsupported", "viewport_unsupported", "native_shadows_inactive",
		"ray_query_unsupported"] and all_bad.requested == request)


func _test_delivered() -> void:
	for quality: String in Settings.QUALITY:
		var result := Settings.resolve({"ray_tracing": "aircraft_shadows", "ray_tracing_quality": quality}, good_facts(),
			["aircraft_shadows"])
		check("delivered " + quality + " is effective", result.reasons.is_empty()
			and result.effective == {"mode": "aircraft_shadows", "samples": int(Settings.SAMPLES[quality])})
	check("sample counts are 16/8/4", Settings.SAMPLES == {"low": 4, "medium": 8, "high": 16})
	var untested := good_facts()
	untested.capability.tested_hardware = false
	var result := Settings.resolve({"ray_tracing": "aircraft_shadows"}, untested, ["aircraft_shadows"])
	check("untested hardware may be effective but is labelled", result.effective.mode == "aircraft_shadows"
		and not result.tested_hardware)
	check("tested hardware is labelled", Settings.resolve({"ray_tracing": "aircraft_shadows"}, good_facts(),
		["aircraft_shadows"]).tested_hardware)
	var facts := good_facts()
	var before := facts.duplicate(true)
	Settings.resolve({"ray_tracing": "aircraft_shadows"}, facts, ["aircraft_shadows"])
	check("resolve does not mutate its inputs", facts == before)


func _test_receipt() -> void:
	var effective := Settings.describe(Settings.resolve({"ray_tracing": "aircraft_shadows"}, good_facts(), ["aircraft_shadows"]))
	check("effective receipt", effective == {"requested_mode": "aircraft_shadows", "effective_mode": "aircraft_shadows",
		"reason": "", "tested_hardware": true})
	var refused := Settings.describe(Settings.resolve({"ray_tracing": "aircraft_shadows"}, {}, []))
	check("refused receipt keeps the request and names the primary reason", refused == {"requested_mode": "aircraft_shadows",
		"effective_mode": "off", "reason": "effect_unavailable", "tested_hardware": false})
	check("off receipt", Settings.describe(Settings.resolve({}, {})).reason == "off_requested")
	check("empty receipt is safe", Settings.describe({}) == {"requested_mode": "off", "effective_mode": "off",
		"reason": "", "tested_hardware": false})
	var texts := {}
	for code: String in Settings.SETTINGS_REASONS + Settings.CAPABILITY_REASONS:
		var text := Settings.reason_text(code)
		check(code + " has its own text", not text.is_empty() and text != Settings.reason_text("not_a_reason")
			and not texts.has(text))
		texts[text] = code
	check("unknown code has a generic text", not Settings.reason_text("not_a_reason").is_empty())
