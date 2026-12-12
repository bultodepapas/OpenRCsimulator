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
		"adapter_name": adapter, "adapter_vendor": "NVIDIA", "adapter_type": "discrete",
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
	_test_resolve()
	_test_flight()
	_test_settings_route()
	Admission.state_dir_override = ""
	Admission.device_override = {}
	Settings.test_delivered_modes = null
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
	check("temporary directory removed", not DirAccess.dir_exists_absolute(dir))
	print("RT admission: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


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
	check("the RTX 3060 Ti policy entry labels it tested", admitted.tested_hardware)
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


func _test_resolve() -> void:
	var off := Admission.resolve({}, "fixed_wing", true)
	check("Off resolves to off_requested alone", off.reasons == ["off_requested"] and off.effective.mode == "off"
		and not Admission.may_start(off))
	# VQ-RT-S3: the only assertion here about this build's list. Delivering a mode changes DELIVERED_MODES and this line.
	check("this build delivers exactly these modes", Settings.DELIVERED_MODES == ["aircraft_shadows"])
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
	check("other activities are refused", Admission.resolve(REQUEST, "helicopter", true).reasons
		.has("activity_unsupported"))
	# Forward+ flight facts around this process's state: the composition the flight uses.
	Admission.record_self_test(true)
	var ready := Settings.resolve(REQUEST, flight_facts(), Settings.delivered_modes())
	check("admitted end to end with the quality's samples", ready.reasons.is_empty()
		and ready.effective == {"mode": "aircraft_shadows", "samples": 8} and Admission.may_start(ready) and ready.tested_hardware)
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
	Admission.open_latch({"aircraft": "test"})
	flight._ray_tracing_latched = true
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


func _save_request(path: String, mode: String, quality: String) -> bool:
	var config: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	config.merge({"ray_tracing": mode, "ray_tracing_quality": quality}, true)
	return DisplayPreferences.save_to(path, config) == OK


## One start of the capture's player route; returns its status line.
func _settings_start(flight: TestFlight) -> Dictionary:
	flight._ray_tracing_admission = {}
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
