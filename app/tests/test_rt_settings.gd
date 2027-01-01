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
	_test_full()
	_test_default_request()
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
	check("this build delivers exactly these modes", Settings.DELIVERED_MODES == ["aircraft_shadows", "full"])
	check("the modes are Off, Aircraft shadows and Full", Settings.MODES == ["off", "aircraft_shadows", "full"])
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
		"activity_unsupported": {"activity": "workshop_preview"},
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
	var all_bad := Settings.resolve(request, {"renderer": "gl_compatibility", "activity": "home_preview",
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
	var bench := facts.merged({"activity": "home_workbench", "scene_queries": true}, true)
	check("Full can trace the visible workbench", Settings.resolve({"ray_tracing": "full"}, bench).effective.mode == "full")
	check("aircraft shadows stay flight-only", Settings.resolve({"ray_tracing": "aircraft_shadows"}, bench).reasons
		== ["activity_unsupported"])
	bench.scene_queries = false
	check("a Full downgrade stays raster on the workbench", Settings.resolve({"ray_tracing": "full"}, bench).effective.mode == "off")


func _test_receipt() -> void:
	var effective := Settings.describe(Settings.resolve({"ray_tracing": "aircraft_shadows"}, good_facts(), ["aircraft_shadows"]))
	check("effective receipt", effective == {"requested_mode": "aircraft_shadows", "effective_mode": "aircraft_shadows",
		"reason": "", "note": "", "tested_hardware": true})
	var refused := Settings.describe(Settings.resolve({"ray_tracing": "aircraft_shadows"}, {}, []))
	check("refused receipt keeps the request and names the primary reason", refused == {"requested_mode": "aircraft_shadows",
		"effective_mode": "off", "reason": "effect_unavailable", "note": "", "tested_hardware": false})
	for mode: String in ["aircraft_shadows", "full"]:
		var facts := good_facts()
		facts.capability = {"admitted": false, "reasons": ["self_test_pending"]}
		var delivered := ["aircraft_shadows", "full"]
		var request := {"ray_tracing": mode}
		check(mode + " pending alone announces the self-test",
			Settings.describe(Settings.resolve(request, facts, delivered)).reason == "self_test_pending")
		facts.capability.reasons.append("crash_latch_open")
		var blocked := Settings.resolve(request, facts, delivered)
		check(mode + " shows the blocking latch without losing diagnostics",
			Settings.describe(blocked).reason == "crash_latch_open"
			and blocked.reasons == ["self_test_pending", "crash_latch_open"])
		facts.renderer = "gl_compatibility"
		check(mode + " keeps an earlier renderer refusal",
			Settings.describe(Settings.resolve(request, facts, delivered)).reason == "renderer_unsupported")
	check("off receipt", Settings.describe(Settings.resolve({}, {})).reason == "off_requested")
	check("empty receipt is safe", Settings.describe({}) == {"requested_mode": "off", "effective_mode": "off",
		"reason": "", "note": "", "tested_hardware": false})
	var texts := {}
	for code: String in Settings.SETTINGS_REASONS + Settings.CAPABILITY_REASONS:
		var text := Settings.reason_text(code)
		check(code + " has its own text", not text.is_empty() and text != Settings.reason_text("not_a_reason")
			and not texts.has(text))
		texts[text] = code
	check("unknown code has a generic text", not Settings.reason_text("not_a_reason").is_empty())


## "full": every tier on an engine with the lane's scene queries; the composited aircraft shadow, with a note,
## on an engine without them.
func _test_full() -> void:
	var both := ["aircraft_shadows", "full"]
	var shell := good_facts()
	shell.flight_shell = true
	for queries: bool in [false, true]:
		shell.scene_queries = queries
		for requested: String in both:
			var plan := Settings.resolve({"ray_tracing": requested}, shell, both)
			var supported := requested == "full" and queries
			check("flight shell eligibility for %s with engine queries %s" % [requested, queries],
				plan.effective.mode == ("full" if supported else "off")
				and (plan.reasons.is_empty() if supported else plan.reasons == ["flight_shell"]))
	var lane := good_facts()
	lane.scene_queries = true
	for quality: String in Settings.QUALITY:
		var request := {"ray_tracing": "full", "ray_tracing_quality": quality}
		var on_lane := Settings.resolve(request, lane, both)
		check("full " + quality + " is effective on the lane", on_lane.reasons.is_empty() and on_lane.notes.is_empty()
			and on_lane.effective == {"mode": "full", "samples": int(Settings.FULL_PROFILE[quality].samples)})
		var official := Settings.resolve(request, good_facts(), both)
		check("full " + quality + " degrades to the aircraft shadow without scene queries", official.reasons.is_empty()
			and official.notes == ["scene_queries_unavailable"] and official.requested == request
			and official.effective == {"mode": "aircraft_shadows", "samples": int(Settings.SAMPLES[quality])})
	var typed := good_facts()
	typed.scene_queries = "true"
	check("a wrongly typed scene-queries fact is not offered", Settings.resolve({"ray_tracing": "full"}, typed, both)
		.effective.mode == "aircraft_shadows")
	var receipt := Settings.describe(Settings.resolve({"ray_tracing": "full"}, good_facts(), both))
	check("the degraded receipt carries the note", receipt == {"requested_mode": "full",
		"effective_mode": "aircraft_shadows", "reason": "", "note": "scene_queries_unavailable", "tested_hardware": true})
	check("the lane receipt has no note", Settings.describe(Settings.resolve({"ray_tracing": "full"}, lane, both)).note == "")
	check("every note has a text", Settings.NOTES.all(func(code: String) -> bool:
		return not Settings.note_text(code).is_empty()) and Settings.note_text("not_a_note").is_empty())
	check("full alone, without scene queries: the aircraft shadow is not delivered", Settings.resolve(
		{"ray_tracing": "full"}, good_facts(), ["full"]).reasons == ["effect_unavailable"])
	check("an undelivered full is refused on the lane too", Settings.resolve({"ray_tracing": "full"}, lane,
		["aircraft_shadows"]).reasons == ["effect_unavailable"])
	check("aircraft shadows carries no note on either engine", Settings.resolve({"ray_tracing": "aircraft_shadows"},
		good_facts(), both).notes.is_empty() and Settings.resolve({"ray_tracing": "aircraft_shadows"}, lane, both)
		.effective.mode == "aircraft_shadows")
	var blocked := good_facts()
	blocked.native_sun_shadow_effective = false
	var refused := Settings.resolve({"ray_tracing": "full"}, blocked, both)
	check("a refused full keeps its note and is Off", refused.reasons == ["native_shadows_inactive"]
		and refused.notes == ["scene_queries_unavailable"] and refused.effective == {"mode": "off", "samples": 0})
	check("Off carries no note", Settings.resolve({}, lane, both).notes.is_empty())
	# The profile table.
	check("the full profile table", Settings.FULL_PROFILE == {
		"low": {"samples": 4, "ambient": 2, "specular": 1, "vegetation_reach_m": 150.0, "ambient_range_m": 1.5},
		"medium": {"samples": 8, "ambient": 4, "specular": 1, "vegetation_reach_m": 300.0, "ambient_range_m": 3.0},
		"high": {"samples": 16, "ambient": 4, "specular": 1, "vegetation_reach_m": 300.0, "ambient_range_m": 5.0}})
	check("full high traces everything through the engine scene", Settings.profile("full", "high") == {"samples": 16,
		"ambient_samples": 4, "specular_samples": 1, "world_casters": true, "trace_lights": true,
		"caster_scene": "engine", "vegetation_reach_m": 300.0, "trace_whole_field": true, "ambient_range_m": 5.0})
	check("full low", Settings.profile("full", "low") == {"samples": 4, "ambient_samples": 2, "specular_samples": 1,
		"world_casters": true, "trace_lights": true, "caster_scene": "engine", "vegetation_reach_m": 150.0,
		"trace_whole_field": true, "ambient_range_m": 1.5})
	for quality: String in Settings.QUALITY:
		check("aircraft shadows " + quality + " keeps the script scene and its samples",
			Settings.profile("aircraft_shadows", quality) == {"samples": int(Settings.SAMPLES[quality]),
			"ambient_samples": 0, "specular_samples": 0, "world_casters": false, "trace_lights": true,
			"caster_scene": "script", "vegetation_reach_m": 300.0, "trace_whole_field": false, "ambient_range_m": 1.5})
	check("an unknown quality takes the default", Settings.profile("full", "ultra") == Settings.profile("full", "high")
		and Settings.profile("aircraft_shadows", "") == Settings.profile("aircraft_shadows", "high"))


## The request of a fresh profile follows the engine: Off on the official engine, Full on the ray-tracing lane.
func _test_default_request() -> void:
	check("this engine's answer is a bool and no stand-in is set", Settings.test_scene_queries == null
		and typeof(Settings.engine_offers_scene_queries()) == TYPE_BOOL)
	Settings.test_scene_queries = false
	Settings.test_maximum = true
	check("Maximum needs the engine scene", not Settings.offers_maximum())
	var saved := {"ray_tracing": "full", "ray_tracing_quality": "maximum"}
	check("unsupported builds preserve Maximum", Settings.normalize(saved) == saved)
	for mode in ["full", "aircraft_shadows"]:
		check("Maximum retains the High sample budget in " + mode, Settings.profile(mode, "maximum") == Settings.profile(mode, "high"))
	Settings.test_maximum = null
	check("official engine: the default request is Off", not Settings.engine_offers_scene_queries()
		and Settings.default_request() == {"ray_tracing": "off", "ray_tracing_quality": "high"}
		and Settings.default_request() == Settings.DEFAULTS)
	check("official engine: missing and invalid values fall back to Off", Settings.normalize({}).ray_tracing == "off"
		and Settings.normalize({"ray_tracing": "path_tracing"}).ray_tracing == "off")
	Settings.test_scene_queries = true
	check("lane engine: the default request is Full", Settings.engine_offers_scene_queries()
		and Settings.default_request() == {"ray_tracing": "full", "ray_tracing_quality": "high"})
	check("lane engine: missing and invalid values fall back to Full", Settings.normalize({}).ray_tracing == "full"
		and Settings.normalize({"ray_tracing": 3, "ray_tracing_quality": "low"})
		== {"ray_tracing": "full", "ray_tracing_quality": "low"})
	check("lane engine: a saved Off stays Off", Settings.normalize({"ray_tracing": "off"}).ray_tracing == "off"
		and Settings.normalize({"ray_tracing": "aircraft_shadows"}).ray_tracing == "aircraft_shadows")
	var copy := Settings.default_request()
	copy.ray_tracing = "off"
	check("callers get a copy and DEFAULTS stays the official default", Settings.default_request().ray_tracing == "full"
		and Settings.DEFAULTS.ray_tracing == "off")
	Settings.test_scene_queries = null
