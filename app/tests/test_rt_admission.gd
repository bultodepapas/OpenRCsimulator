extends SceneTree
## VQ-RT-F3/F4: runtime admission shared by Settings and the flight (render/ray_tracing/admission.gd): the
## may_start rule, the crash latch, the self-test record and the flight's Off path. Headless, no GPU: devices are
## synthetic and every file lives in a unique temporary user:// directory removed at the end.

const Admission := preload("res://render/ray_tracing/admission.gd")
const Capabilities := preload("res://render/ray_tracing/capabilities.gd")
const Settings := preload("res://render/ray_tracing/settings.gd")
const REQUEST := {"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "medium"}
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const FlightShell := preload("res://render/aircraft_flight_shell.gd")

class TestFlight extends "res://main.gd":
	var test_args := {}
	var test_display_path := ""

	func _user_args() -> Dictionary:
		return test_args

	func _saved_display_path() -> String:
		return test_display_path

var checks := 0
var failures := 0
var dir := ""


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func device(adapter := "NVIDIA GeForce RTX 3060 Ti", driver := "620.70.10") -> Dictionary:
	return {"supports_ray_query": true, "supports_raytracing_pipeline": true, "needs_pipeline_workaround": true,
		"os": "linux", "adapter_name": adapter, "adapter_vendor": "NVIDIA", "adapter_type": "discrete",
		"driver_name": "NVIDIA", "driver_version": driver, "vram_mib": 8192, "required_mib": 32}


## Facts a Forward+ fixed-wing flight would give, around this process's capability.
func flight_facts() -> Dictionary:
	return {"renderer": "forward_plus", "activity": "fixed_wing", "main_viewport": true,
		"native_sun_shadow_effective": true, "capability": Admission.capability()}


func run() -> void:
	dir = "user://test_rt_admission_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	Admission.state_dir_override = dir
	_test_may_start()
	_test_preference()
	_test_state()
	_test_scoped_facts()
	_test_resolve()
	_test_flight()
	_test_settings_route()
	_test_full_mode()
	_test_engine_defaults()
	_test_package_engines()
	Admission.state_dir_override = ""
	Admission.device_override = {}
	Settings.test_delivered_modes = null
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
	check("temporary directory removed", not DirAccess.dir_exists_absolute(dir))
	print("RT admission: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func _test_package_engines() -> void:
	var package := preload("res://app_state/native_package.gd")
	var manifest := {"engine_version": "4.8-beta2 (official)"}
	var official := {"string": manifest.engine_version}
	var custom := {"string": "4.8-beta (custom_build)", "hash": package.RT_PIN}
	check("ordinary engine accepts qualified inputs", package.engine_matches(manifest, "windows", false, official))
	check("custom engine needs an explicit pair", not package.engine_matches(manifest, "windows", true, custom))
	manifest.rt_engine = {"godot_commit": package.RT_PIN, "variant": "openrc_rt_experimental",
		"runtime_version": custom.string, "editor_sha256": "a".repeat(64), "template_sha256": "b".repeat(64),
		"pair_sha256": "c".repeat(64)}
	check("paired Windows experimental engine", package.engine_matches(manifest, "windows", true, custom))
	check("ordinary preset refuses RT pair", not package.engine_matches(manifest, "windows", false, official))
	check("other OS refuses RT pair", not package.engine_matches(manifest, "linux", true, custom))
	check("official template refuses RT pair", not package.engine_matches(manifest, "windows", true, official))
	custom.hash = "a".repeat(40)
	check("custom revision must match", not package.engine_matches(manifest, "windows", true, custom))
	custom.hash = package.RT_PIN
	manifest.rt_engine.template_sha256 = manifest.rt_engine.editor_sha256
	check("editor cannot double as template", not package.engine_matches(manifest, "windows", true, custom))


func _test_may_start() -> void:
	var on := Settings.normalize(REQUEST)
	check("an admitted request may start", Admission.may_start({"requested": on, "reasons": []}))
	check("a pending self-test alone may start: the controller runs it",
		Admission.may_start({"requested": on, "reasons": ["self_test_pending"]}))
	var typed: Array[String] = ["self_test_pending"]
	check("typed reason arrays are read the same way", Admission.may_start({"requested": on, "reasons": typed}))
	for blocking: Array in [["self_test_failed"], ["crash_latch_open"], ["self_test_pending", "crash_latch_open"],
			["effect_unavailable"], ["renderer_unsupported", "self_test_pending"], ["capability_unknown"],
			["native_shadows_inactive"], ["ray_query_unsupported", "self_test_pending"]]:
		check("blocked by " + str(blocking), not Admission.may_start({"requested": on, "reasons": blocking}))
	check("Off never starts", not Admission.may_start({"requested": Settings.DEFAULTS.duplicate(), "reasons": []}))
	check("malformed receipts never start", not Admission.may_start({}) and not Admission.may_start({"requested": on})
		and not Admission.may_start({"requested": "aircraft_shadows", "reasons": []})
		and not Admission.may_start({"requested": on, "reasons": "self_test_pending"}))
	check("samples follow the quality", Admission.samples({"requested": {"ray_tracing_quality": "low"}}) == 4
		and Admission.samples({"requested": {"ray_tracing_quality": "medium"}}) == 8
		and Admission.samples({"requested": {"ray_tracing_quality": "high"}}) == 16)
	check("unknown quality takes the default sample count", Admission.samples({}) == 16
		and Admission.samples({"requested": {"ray_tracing_quality": "ultra"}}) == 16)


func _test_preference() -> void:
	check("the applied preference starts Off", Admission.preference() == Settings.DEFAULTS)
	Admission.set_preference({"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "low", "shadow_quality": "high"})
	check("the preference is normalized", Admission.preference() == {"ray_tracing": "aircraft_shadows",
		"ray_tracing_quality": "low"})
	var copy := Admission.preference()
	copy.ray_tracing = "off"
	check("callers get a copy", Admission.preference().ray_tracing == "aircraft_shadows")
	Admission.set_preference({"ray_tracing": 7})
	check("an invalid preference falls back to Off", Admission.preference() == Settings.DEFAULTS)
	check("the shipped policy is cached and valid", not Admission.policy().is_empty()
		and Capabilities.validate_policy(Admission.policy()).is_empty() and Admission.policy() == Admission.policy())


func _test_state() -> void:
	check("state directory is overridable", Admission.state_dir() == dir)
	Admission.device_override = device()
	var key := Admission.self_test_key()
	check("self-test key is stable", not key.is_empty() and key == Admission.self_test_key())
	check("a fresh GPU waits for its self-test", Admission.capability().reasons == ["self_test_pending"])
	check("record a passed self-test", Admission.record_self_test(true) == OK)
	check("the record round-trips under this device's key", Capabilities.load_self_test(dir).key == key
		and Capabilities.load_self_test(dir).passed == true)
	var admitted := Admission.capability()
	check("a passed self-test admits the device", admitted.admitted and admitted.reasons.is_empty())
	check("the extension probe cannot certify a render path", not admitted.tested_hardware)
	var marked := Capabilities.load_self_test(dir)
	marked["marker"] = 1
	Capabilities.save_self_test(dir, marked)
	check("an unchanged verdict is not rewritten", Admission.record_self_test(true) == OK
		and Capabilities.load_self_test(dir).get("marker") == 1)
	check("record a failed self-test", Admission.record_self_test(false) == OK
		and Capabilities.load_self_test(dir).passed == false and not Capabilities.load_self_test(dir).has("marker"))
	check("a failed self-test refuses the device", Admission.capability().reasons == ["self_test_failed"])
	Admission.device_override = device("NVIDIA GeForce RTX 3060 Ti", "625.10.1")
	check("a driver change makes the self-test pending again", Admission.self_test_key() != key
		and Admission.capability().reasons == ["self_test_pending"])
	Admission.device_override = device()
	check("no latch initially", not Admission.latch_open())
	check("open the latch", Admission.open_latch({"aircraft": "test"}) == OK and Admission.latch_open())
	check("an open latch refuses with crash_latch_open", Admission.capability().reasons == ["self_test_failed",
		"crash_latch_open"])
	check("close the latch", Admission.close_latch() == OK and not Admission.latch_open())
	check("closing twice is harmless", Admission.close_latch() == OK)
	Admission.record_self_test(true)
	var untested := device("NVIDIA GeForce RTX 4070", "620.70.10")
	Admission.device_override = untested
	Admission.record_self_test(true)
	var other := Admission.capability()
	check("an untested card that passed is admitted but not labelled tested", other.admitted and not other.tested_hardware)
	Admission.device_override = device()


func _test_scoped_facts() -> void:
	var saved := Admission.policy()
	var full := {"ray_tracing": "full", "ray_tracing_quality": "maximum"}
	Admission.device_override = device()
	Admission._policy = saved.merged({"tested": [{"match": device().adapter_name, "os": "linux",
		"scope": Capabilities.SCOPE_ENGINE_FULL, "driver": device().driver_version}]}, true)
	Settings.test_scene_queries = true
	Settings.test_maximum = true
	check("only the recorded render scope gets the label", Admission.resolve(full, "fixed_wing", true).tested_hardware
		and not Admission.resolve(REQUEST, "fixed_wing", true).tested_hardware)
	check("reserve tracks the actual profile", Admission.reserve_mib(Capabilities.SCOPE_ENGINE_FULL, "maximum") == 512
		and Admission.reserve_mib(Capabilities.SCOPE_INTEGRATED_SHADOWS, "high") == 32)
	Settings.test_maximum = false
	check("unavailable Maximum reserves High", Admission.reserve_mib(Capabilities.SCOPE_ENGINE_FULL, "maximum") == 256)
	Admission.device_override.local_allocations_mib = 603
	check("Full reports the measured baseline separately from its allowance",
		Admission.resolve(full, "fixed_wing", true).memory == {"status": "within_budget", "vram_mib": 8192,
			"local_allocations_mib": 603, "reserve_mib": 256, "required_mib": 859})
	Settings.test_scene_queries = false
	var fallback := Admission.resolve(full, "fixed_wing", true)
	check("a downgraded Full request cannot borrow the label", not fallback.tested_hardware
		and fallback.memory == {"status": "within_budget", "vram_mib": 8192,
			"local_allocations_mib": 603, "reserve_mib": 32, "required_mib": 635})
	Admission.device_override = device()
	Admission.device_override.required_mib = 0
	var unknown: Dictionary = Admission.resolve(full, "fixed_wing", true).memory
	check("the reserve alone cannot establish headroom", unknown.status == "unknown"
		and unknown.local_allocations_mib == 0 and unknown.reserve_mib == 32 and unknown.required_mib == 0)
	Admission.device_override = device()
	Admission._policy = saved
	Settings.test_maximum = null
	Settings.test_scene_queries = null


func _test_resolve() -> void:
	var off := Admission.resolve({}, "fixed_wing", true)
	check("Off resolves to off_requested alone", off.reasons == ["off_requested"] and off.effective.mode == "off"
		and not Admission.may_start(off))
	# VQ-RT-S3: the only assertion here about this build's list. Delivering a mode changes DELIVERED_MODES and this line.
	check("this build delivers exactly these modes", Settings.DELIVERED_MODES == ["aircraft_shadows", "full"])
	Settings.test_delivered_modes = []
	var hidden := Admission.resolve(REQUEST, "fixed_wing", true)
	check("an undelivered mode: effect_unavailable first and never started",
		hidden.reasons[0] == "effect_unavailable" and not Admission.may_start(hidden) and hidden.requested == REQUEST)
	Settings.test_delivered_modes = ["aircraft_shadows"]
	var delivered := Admission.resolve(REQUEST, "fixed_wing", true)
	check("an injected delivered mode drops effect_unavailable", not delivered.reasons.has("effect_unavailable"))
	check("the renderer fact comes from this session", Admission.facts("fixed_wing", true).renderer
		== RenderingServer.get_current_rendering_method() and Admission.facts("fixed_wing", true).main_viewport == true)
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		check("a headless or Compatibility session is refused with renderer_unsupported first",
			delivered.reasons[0] == "renderer_unsupported" and not Admission.may_start(delivered))
	check("native shadows off is refused", Admission.resolve(REQUEST, "fixed_wing", false).reasons
		.has("native_shadows_inactive"))
	check("an unknown activity is refused", Admission.resolve(REQUEST, "workshop_preview", true).reasons
		.has("activity_unsupported"))
	for activity: String in Settings.ACTIVITIES:
		check(activity + " is an admitted activity", not Admission.resolve(REQUEST, activity, true).reasons
			.has("activity_unsupported"))
	# Forward+ flight facts around this process's state: the composition the flight uses.
	Admission.record_self_test(true)
	var ready := Settings.resolve(REQUEST, flight_facts(), Settings.delivered_modes())
	check("admitted end to end with the quality's samples", ready.reasons.is_empty()
		and ready.effective == {"mode": "aircraft_shadows", "samples": 8} and Admission.may_start(ready) and not ready.tested_hardware)
	Admission.device_override = device("NVIDIA GeForce RTX 3060 Ti", "630.1.1")
	var pending := Settings.resolve(REQUEST, flight_facts(), Settings.delivered_modes())
	check("pending self-test: not effective yet, but the flight may start the controller",
		pending.reasons == ["self_test_pending"] and pending.effective.mode == "off" and Admission.may_start(pending)
		and Admission.samples(pending) == 8)
	Admission.open_latch()
	var latched := Settings.resolve(REQUEST, flight_facts(), Settings.delivered_modes())
	check("a crash latch blocks the start even with the self-test pending", not Admission.may_start(latched)
		and latched.reasons.has("crash_latch_open"))
	Admission.close_latch()
	Admission.device_override = device()
	var software := device("llvmpipe (LLVM 17.0.6, 256 bits)", "24.0.5")
	software.driver_name = "llvmpipe"
	Admission.device_override = software
	check("a software device is blocked", not Admission.may_start(Settings.resolve(REQUEST, flight_facts(),
		Settings.delivered_modes())))
	Admission.device_override = device()
	Settings.test_delivered_modes = null


## The flight's own entry points, without building a world: Off creates nothing, a clean retirement closes the latch,
## and the controller's bind verdict is recorded.
func _test_flight() -> void:
	var flight := TestFlight.new()
	flight.interactive_start = true
	Admission.set_preference({})
	flight._start_ray_tracing()
	check("Off: a menu flight creates no controller", flight._ray_tracing == null and flight.get_child_count() == 0
		and not Admission.latch_open())
	Admission.set_preference(REQUEST)
	flight.interactive_start = false
	flight._start_ray_tracing()
	check("direct routes ignore the saved request", flight._ray_tracing == null and flight.get_child_count() == 0
		and not Admission.latch_open())
	Admission.set_preference({})
	check("flight claims its own latch", flight._ray_tracing_session._claim_latch("test", 4) == OK)
	flight._retire_ray_tracing()
	check("a clean retirement closes the latch it opened", not Admission.latch_open() and not flight._ray_tracing_latched)
	Admission.open_latch({"aircraft": "other"})
	flight._retire_ray_tracing()
	check("a flight that never opened the latch leaves it alone", Admission.latch_open())
	Admission.close_latch()
	Admission.device_override = device("NVIDIA GeForce RTX 3060 Ti", "640.0.0")
	flight._record_ray_tracing_self_test("registry setup failed")
	check("other bind failures record nothing", Capabilities.load_self_test(dir).key != Admission.self_test_key())
	flight._record_ray_tracing_self_test("self_test_failed")
	check("a failed self-test is recorded", Admission.capability().reasons == ["self_test_failed"])
	flight._record_ray_tracing_self_test("")
	check("a ready controller records a pass", Admission.capability().reasons.is_empty())
	Admission.device_override = device()
	flight.free()


## "full" through admission: the scene-queries fact, the mode a flight plans and starts with, and its profile.
func _test_full_mode() -> void:
	Admission.device_override = device()
	Admission.record_self_test(true)
	Settings.test_delivered_modes = ["aircraft_shadows", "full"]
	var full := {"ray_tracing": "full", "ray_tracing_quality": "low"}
	Settings.test_scene_queries = true
	check("the facts carry the engine's scene queries", Admission.facts("fixed_wing", true).scene_queries == true)
	var lane_facts := flight_facts()
	lane_facts.scene_queries = true
	var lane := Settings.resolve(full, lane_facts, Settings.delivered_modes())
	check("lane: full is admitted and starts as full", Admission.may_start(lane) and Admission.planned_mode(lane) == "full"
		and Admission.start_mode(lane) == "full" and Admission.profile(lane) == Settings.profile("full", "low")
		and Admission.samples(lane) == 4)
	Admission.device_override = device("NVIDIA GeForce RTX 3060 Ti", "631.0.0")
	var pending_facts := flight_facts() # the capability of the changed driver
	pending_facts.scene_queries = true
	var pending := Settings.resolve(full, pending_facts, Settings.delivered_modes())
	check("lane: a pending self-test still starts as full", pending.reasons == ["self_test_pending"]
		and pending.effective.mode == "off" and Admission.start_mode(pending) == "full"
		and Admission.profile(pending).caster_scene == "engine")
	Admission.device_override = device()
	Settings.test_scene_queries = false
	check("the facts say when the engine has no scene queries", Admission.facts("fixed_wing", true).scene_queries == false)
	var official := Settings.resolve(full, flight_facts(), Settings.delivered_modes())
	check("official engine: full starts as the aircraft shadow with its note", Admission.may_start(official)
		and Admission.planned_mode(official) == "aircraft_shadows" and Admission.start_mode(official) == "aircraft_shadows"
		and Admission.profile(official) == Settings.profile("aircraft_shadows", "low")
		and official.notes == ["scene_queries_unavailable"])
	var blocked := flight_facts()
	blocked.native_sun_shadow_effective = false
	var refused := Settings.resolve(full, blocked, Settings.delivered_modes())
	check("a refused request plans its mode but starts nothing", not Admission.may_start(refused)
		and Admission.start_mode(refused) == "off" and Admission.planned_mode(refused) == "aircraft_shadows")
	check("Off plans and starts nothing", Admission.planned_mode(Admission.resolve({"ray_tracing": "off"}, "fixed_wing", true)) == "off"
		and Admission.start_mode({}) == "off" and Admission.planned_mode({}) == "off")
	# The flight's routes, headless: nothing can bind, so every start ends without a controller.
	var flight := TestFlight.new()
	var model := Node3D.new()
	flight._airplane = {"root": model}
	flight._camera = Camera3D.new()
	flight._sun = DirectionalLight3D.new()
	Settings.test_scene_queries = true
	flight.test_args = {"rt": "off"}
	var off := _settings_start(flight)
	check("--rt=off starts nothing on the lane and notes nothing", flight._ray_tracing == null
		and not off.has("admission") and flight.get_child_count() == 0)
	flight.test_args = {}
	var by_default := _settings_start(flight)
	check("lane: a direct route without --rt requests full through admission", flight._ray_tracing == null
		and by_default.has("admission") and by_default.admission.route == "default"
		and by_default.admission.requested == {"ray_tracing": "full", "ray_tracing_quality": "high"}
		and by_default.admission.notes == [] and not Admission.latch_open())
	if by_default.admission.may_start:
		var applied: Dictionary = by_default.admission.profile.duplicate()
		applied.erase("trace_whole_field") # present only when the controller offers it
		check("lane: an admitted Full profile remains Off after configure failure",
			by_default.admission.planned_mode == "full" and by_default.admission.effective_mode == "off"
			and applied == {"samples": 16, "ambient_samples": 4, "specular_samples": 1,
			"world_casters": true, "trace_lights": true, "caster_scene": "engine", "vegetation_reach_m": 300.0,
			"ambient_range_m": 5.0})
	else:
		check("lane: a refused default start is Off with the session's reasons", by_default.admission.effective_mode == "off"
			and not (by_default.admission.reasons as Array).is_empty() and not by_default.admission.has("profile"))
	var shell := Node.new()
	shell.name = FlightShell.NODE_NAME
	model.add_child(shell)
	var shelled := _settings_start(flight)
	check("lane: the engine scene admits a flight-shell aircraft past the shell refusal", shelled.reason != "flight_shell")
	flight.test_args = {"rt_scene": "script"}
	check("lane: with the script scene the flight shell is refused", _settings_start(flight).reason == "flight_shell")
	Settings.test_scene_queries = false
	flight.test_args = {"rt": "settings"}
	var path := dir.path_join("settings.cfg.display")
	flight.test_display_path = path
	check("saved Full fixture writes", _save_request(path, "full", "medium"))
	var saved := _settings_start(flight)
	check("official engine: a saved Full plans the aircraft shadow, so the flight shell is refused",
		saved.reason == "flight_shell" and saved.admission.requested == {"ray_tracing": "full", "ray_tracing_quality": "medium"}
		and saved.admission.notes == ["scene_queries_unavailable"] and saved.admission.route == "settings")
	model.remove_child(shell)
	shell.free()
	var degraded := _settings_start(flight)
	check("official engine: a saved Full is noted as degraded and never as full", flight._ray_tracing == null
		and degraded.admission.notes == ["scene_queries_unavailable"] and degraded.admission.effective_mode != "full")
	flight.test_args = {}
	var plain := _settings_start(flight)
	check("official engine: a direct route without --rt stays Off and notes nothing", flight._ray_tracing == null
		and not plain.has("admission") and flight.get_child_count() == 0)
	for developer_mode: String in ["full", "aircraft_shadows"]:
		flight.test_args = {"rt": developer_mode, "rt_quality": "low"}
		var developer := _settings_start(flight)
		check("--rt=%s is a developer request: no admission record, no latch" % developer_mode,
			not developer.has("admission") and not Admission.latch_open() and flight._ray_tracing == null)
	Settings.test_scene_queries = null
	Settings.test_delivered_modes = null
	for node: Node in [flight._camera, flight._sun, model]:
		node.free()
	flight.free()


## The defaults follow the engine: a fresh profile, a file without the keys and Restore defaults give Full on the
## ray-tracing lane and Off on the official engine; a saved choice is kept on both.
func _test_engine_defaults() -> void:
	var path := dir.path_join("engine_defaults.cfg.display")
	var keyless := dir.path_join("keyless.cfg.display")
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "schema", 1)
	check("keyless fixture writes", cfg.save(keyless) == OK)
	Settings.test_scene_queries = false
	Admission._preference = {}
	check("official engine: the applied preference starts Off", Admission.preference() == Settings.DEFAULTS)
	check("official engine: fresh profile, keyless file and Restore are Off",
		DisplayPreferences.load_from(path).ray_tracing == "off" and DisplayPreferences.load_from(keyless).ray_tracing == "off"
		and DisplayPreferences.recommended_defaults().ray_tracing == "off" and DisplayPreferences.defaults().ray_tracing == "off"
		and DisplayPreferences.defaults().ray_tracing_quality == "high")
	Settings.test_scene_queries = true
	Admission._preference = {}
	check("lane: the applied preference starts Full", Admission.preference() == {"ray_tracing": "full",
		"ray_tracing_quality": "high"})
	Admission.set_preference({"ray_tracing": 7})
	check("lane: an invalid preference falls back to Full", Admission.preference().ray_tracing == "full")
	check("lane: fresh profile, keyless file and Restore are Full",
		DisplayPreferences.load_from(path).ray_tracing == "full" and DisplayPreferences.load_from(keyless).ray_tracing == "full"
		and DisplayPreferences.recommended_defaults().ray_tracing == "full" and DisplayPreferences.defaults().ray_tracing == "full")
	check("lane: the constants keep the official engine's default", DisplayPreferences.DEFAULTS.ray_tracing == "off")
	var keyless_loaded: Dictionary = DisplayPreferences.load_from(keyless)
	check("lane: a keyless file loads without a note", str(keyless_loaded.note).is_empty())
	check("lane: a saved Off stays Off", _save_request(path, "off", "low")
		and DisplayPreferences.load_from(path).ray_tracing == "off" and DisplayPreferences.load_from(path).ray_tracing_quality == "low")
	cfg.set_value("graphics", "ray_tracing", "path_tracing")
	check("invalid fixture writes", cfg.save(keyless) == OK)
	check("lane: an invalid saved mode becomes Full", DisplayPreferences.load_from(keyless).ray_tracing == "full")
	var without: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	without.erase("ray_tracing")
	var validated: Dictionary = DisplayPreferences.validate(without)
	check("lane: validation fills a missing request with Full", validated.ok and validated.config.ray_tracing == "full")
	for mode: String in Settings.MODES:
		var candidate: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
		candidate.ray_tracing = mode
		check("every mode validates and saves: " + mode, DisplayPreferences.validate(candidate).ok
			and DisplayPreferences.save_to(path, candidate) == OK and DisplayPreferences.load_from(path).ray_tracing == mode)
	# VQ-RT-S7 review: the lane's default is not written, so the official build that reads the same profile stays Off.
	var shared := dir.path_join("shared.cfg.display")
	check("lane: a profile saved with the default Full writes no ray-tracing key", _save_request(shared, "full", "high")
		and not _file_has_key(shared, "ray_tracing") and not _file_has_key(shared, "ray_tracing_quality"))
	check("lane: a non-default choice is written", _save_request(path, "aircraft_shadows", "medium")
		and _file_has_key(path, "ray_tracing") and _file_has_key(path, "ray_tracing_quality"))
	Settings.test_scene_queries = false
	check("official engine: an invalid saved mode becomes Off", DisplayPreferences.load_from(keyless).ray_tracing == "off")
	check("official engine: the lane's default profile stays Off here", DisplayPreferences.load_from(shared).ray_tracing == "off")
	check("official engine: a choice saved on the lane is kept", DisplayPreferences.load_from(path).ray_tracing == "aircraft_shadows")
	check("official engine: a saved Off writes no key", _save_request(shared, "off", "high")
		and not _file_has_key(shared, "ray_tracing"))
	Settings.test_scene_queries = true
	check("lane: the official build's Off profile gives Full here", DisplayPreferences.load_from(shared).ray_tracing == "full")
	var private_path := dir.path_join("experimental.cfg.display")
	var original := DisplayPreferences._private_rt_profile
	DisplayPreferences._private_rt_profile = true
	check("private High starts Full and can Keep Off", DisplayPreferences.load_from(private_path).ray_tracing == "full"
		and _save_request(private_path, "off", "high"))
	Settings.test_scene_queries = false
	var standard := DisplayPreferences.new(private_path)
	var edit := standard.config.duplicate(true)
	edit.opaque_panels = not edit.opaque_panels
	check("an unrelated Standard save preserves explicit Off", standard.save(edit) == OK
		and _file_has_key(private_path, "ray_tracing"))
	Settings.test_scene_queries = true
	check("returning to High stays Off", DisplayPreferences.load_from(private_path).ray_tracing == "off")
	DisplayPreferences._private_rt_profile = original
	Settings.test_scene_queries = null
	Admission.set_preference({})


func _file_has_key(path: String, key: String) -> bool:
	var file := ConfigFile.new()
	return file.load(path) == OK and file.has_section_key("graphics", key)


func _save_request(path: String, mode: String, quality: String) -> bool:
	var config: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	config.merge({"ray_tracing": mode, "ray_tracing_quality": quality}, true)
	return DisplayPreferences.save_to(path, config) == OK


## One start of the capture's player route; returns its status line.
func _settings_start(flight: TestFlight) -> Dictionary:
	flight._start_ray_tracing()
	return flight._ray_tracing_status()


## VQ-RT-S3: `--rt=settings` makes a capture take the player route from the saved display file: the saved request,
## admission with the self-test record and crash latch, and the admitted samples. A refusal creates nothing, leaves
## the aircraft in the shadow maps and names the reason in the status line.
func _test_settings_route() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("settings.cfg.display")
	var flight := TestFlight.new()
	flight.test_display_path = path
	var model := Node3D.new()
	var mesh := MeshInstance3D.new()
	model.add_child(mesh)
	flight._airplane = {"root": model}
	flight._camera = Camera3D.new()
	flight._sun = DirectionalLight3D.new()
	Admission.device_override = device()
	Admission.record_self_test(true)
	Settings.test_delivered_modes = ["aircraft_shadows"]
	check("saved-request fixture writes", _save_request(path, "aircraft_shadows", "low"))
	Admission.set_preference(REQUEST)
	flight._start_ray_tracing()
	check("without --rt=settings a capture ignores both requests, as before", flight._ray_tracing == null
		and flight._ray_tracing_admission.is_empty() and flight.get_child_count() == 0)
	flight.test_args = {"rt": "settings"}
	check("saved Off fixture writes", _save_request(path, "off", "high"))
	var off := _settings_start(flight)
	check("saved Off: nothing is created and the status says off_requested", flight._ray_tracing == null
		and flight.get_child_count() == 0 and off.state == "NOT_STARTED" and off.reason == "off_requested"
		and off.admission.route == "settings" and not off.admission.may_start and not Admission.latch_open())
	Admission.set_preference({})
	_save_request(path, "aircraft_shadows", "low")
	Settings.test_delivered_modes = []
	var undelivered := _settings_start(flight)
	check("the saved file decides, not the applied preference", undelivered.admission.requested
		== {"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "low"})
	check("an undelivered mode is refused with effect_unavailable", flight._ray_tracing == null
		and undelivered.reason == "effect_unavailable" and undelivered.admission.reasons[0] == "effect_unavailable"
		and undelivered.admission.samples == 0 and not undelivered.admission.self_test.ran)
	Settings.test_delivered_modes = ["aircraft_shadows"]
	var delivered := _settings_start(flight)
	var reasons: Array = delivered.admission.reasons
	check("headless: refused or failed to configure, with a reason in the status line", flight._ray_tracing == null
		and delivered.state == "NOT_STARTED" and not str(delivered.reason).is_empty()
		and not reasons.has("effect_unavailable"))
	if delivered.admission.may_start:
		check("an admitted start uses the saved quality's samples and closes its latch on failure",
			delivered.admission.samples == 4 and delivered.admission.has("configure_error")
			and not Admission.latch_open() and not flight._ray_tracing_latched)
	else:
		check("a refused start names the session's reasons, not the self-test or the latch",
			not reasons.has("self_test_pending") and not reasons.has("crash_latch_open")
			and delivered.admission.samples == 0)
	check("a refusal leaves the aircraft in the shadow maps", mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	Admission.open_latch({"aircraft": "test"})
	var latched := _settings_start(flight)
	check("an open crash latch refuses the start and is reported", flight._ray_tracing == null
		and (latched.admission.reasons as Array).has("crash_latch_open") and not latched.admission.may_start)
	Admission.close_latch()
	Admission.record_self_test(false)
	var failed := _settings_start(flight)
	check("a failed self-test record refuses the start", (failed.admission.reasons as Array).has("self_test_failed")
		and flight._ray_tracing == null)
	Admission.record_self_test(true)
	flight._note_ray_tracing_admission(Settings.normalize(REQUEST), [], true, 8)
	flight._record_ray_tracing_self_test("self_test_failed")
	check("the status line reports a failed self-test", flight._ray_tracing_status().admission.self_test.ran
		and not flight._ray_tracing_status().admission.self_test.passed)
	flight._record_ray_tracing_self_test("")
	check("the status line reports a passed self-test", flight._ray_tracing_status().admission.self_test.passed)
	var shell := Node.new()
	shell.name = FlightShell.NODE_NAME
	model.add_child(shell)
	var shelled := _settings_start(flight)
	check("an aircraft drawn through the flight shell is not started, with a reason", flight._ray_tracing == null
		and shelled.reason == "flight_shell" and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	model.remove_child(shell)
	shell.free()
	flight.interactive_start = true
	Admission.set_preference({})
	var menu := _settings_start(flight)
	check("a menu flight keeps the applied preference, not the file", flight._ray_tracing == null
		and not menu.has("admission") and flight.get_child_count() == 0)
	Admission.record_self_test(true)
	Settings.test_delivered_modes = null
	Admission.device_override = device()
	for node: Node in [flight._camera, flight._sun, model]:
		node.free()
	flight.free()
