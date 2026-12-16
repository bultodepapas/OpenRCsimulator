extends SceneTree
## VQ-RT-F4: the ray-tracing start routine every vehicle family shares (render/ray_tracing/flight_session.gd):
## argument routes, the Off path that touches nothing, activity admission, the crash latch rule, the status record,
## the magnifier hold and a second start. Headless, no GPU: the device is synthetic, the engine's scene queries are
## the test seam, and every file lives in a unique temporary user:// directory removed at the end.

const Session := preload("res://render/ray_tracing/flight_session.gd")
const Admission := preload("res://render/ray_tracing/admission.gd")
const Settings := preload("res://render/ray_tracing/settings.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")


class FakeLayers extends RefCounted:
	var releases := 0

	func release() -> void:
		releases += 1


## Stands in for a controller: counts the calls the session makes.
class FakeController extends Node:
	var retired := 0
	var yields := 0
	var resumes := 0

	func retire() -> void:
		retired += 1

	func yield_ownership() -> void:
		yields += 1

	func resume() -> void:
		resumes += 1

	func describe() -> Dictionary:
		return {"state": "ACTIVE", "reason": "", "owns_aircraft": true, "samples": 16, "seam": "integrated"}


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


func device() -> Dictionary:
	return {"supports_ray_query": true, "supports_raytracing_pipeline": true, "needs_pipeline_workaround": true,
		"adapter_name": "NVIDIA GeForce RTX 3060 Ti", "adapter_vendor": "NVIDIA", "adapter_type": "discrete",
		"driver_name": "NVIDIA", "driver_version": "620.70.10", "vram_mib": 8192, "required_mib": 32}


func run() -> void:
	dir = "user://test_rt_flight_session_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(dir)
	Admission.state_dir_override = dir
	Admission.device_override = device()
	OS.set_environment(Session.ARGS_ENVIRONMENT, "")
	_test_arguments()
	_test_layer_inputs()
	_test_off_paths()
	_test_activities()
	await _test_routes()
	_test_environment_arguments()
	_test_state()
	await _test_second_start()
	OS.set_environment(Session.ARGS_ENVIRONMENT, "")
	Admission.state_dir_override = ""
	Admission.device_override = {}
	Admission.set_preference({})
	Settings.test_scene_queries = null
	Settings.test_delivered_modes = null
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
	check("temporary directory removed", not DirAccess.dir_exists_absolute(dir))
	print("RT flight session: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func request(host: Node, extra: Dictionary = {}) -> Dictionary:
	var result := {"host": host, "args": {}, "interactive": false, "activity": "fixed_wing", "vehicle": {},
		"label": "test"}
	result.merge(extra, true)
	return result


func _test_layer_inputs() -> void:
	var layers := preload("res://render/ray_tracing/hero_layers.gd")
	check("no array files", layers.images(dir, "bc7").is_empty())
	check("unsupported array format", layers.images(dir, "bc1").is_empty())
	check("no relative pack directory", layers.images("tmp", "rgba8").is_empty())
	var path := dir.path_join("stik_albedo.bc7")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_8(0)
	file.close()
	check("truncated array rejected", layers.images(dir, "bc7").is_empty())
	file = FileAccess.open(path, FileAccess.WRITE)
	var wrong := PackedByteArray()
	wrong.resize(349552)
	file.store_buffer(wrong)
	file.close()
	check("incorrect digest rejected before upload", layers.images(dir, "bc7").is_empty())
	var empty := Node3D.new()
	var binder := layers.new()
	check("no matching material", not binder.bind(empty, dir, "bc7"))
	binder.release()
	empty.free()
	for failure: bool in [false, true]:
		var tracer := Session.Controller.new()
		var fake := FakeLayers.new()
		tracer.hero_layers = fake
		if failure:
			tracer._fail("test")
			check("bind failure drops array before exit", fake.releases == 1 and tracer.hero_layers == null)
		tracer.retire()
		tracer.retire()
		check("retirement drops array once", fake.releases == 1 and tracer.hero_layers == null)
		tracer.free()


func _test_arguments() -> void:
	var trial := {"rt_realism": "combined"}
	var enabled := Session.comparison_args(trial, true)
	check("combined arm selects tested lighting, lake, field and sun", enabled.rt_debug_flags == 3389128
		and enabled.rt_field == "on" and enabled.rt_specular_range == 100.0 and enabled.rt_apertures == "on")
	check("immutable request and unsupported fallback", trial.size() == 1 and Session.comparison_args(trial, false) == trial)
	for key: String in ["lit", "diffuse", "lake"]:
		var expected := int({"lit": 200, "diffuse": 1736, "lake": 3190984}[key])
		check(key + " comparison matches numeric control",
			Session.comparison_args({"rt_realism": key}, true).rt_debug_flags == expected)
	var custom := {"rt_realism": "combined", "rt_field": "off", "rt_apertures": "off", "rt_specular_range": 8}
	check("explicit comparison overrides", Session.comparison_args(custom, true) == custom.merged({"rt_debug_flags": 3389128}))
	var reduced := Session.comparison_args({"rt_realism": "reduced"}, true)
	check("reduced keeps the combined hit path", reduced.rt_debug_flags == enabled.rt_debug_flags
		and reduced.rt_specular_range == 100.0 and reduced.rt_apertures == "on" and reduced.rt_field == "on")
	check("reduced ray counts", reduced.rt_samples == 4 and reduced.rt_ambient == 1 and reduced.rt_specular == 1)
	var balanced := Session.comparison_args({"rt_realism": "balanced"}, true)
	check("balanced changes only ambient rays from reduced", balanced == reduced.merged({
		"rt_realism": "balanced", "rt_ambient": 3}, true))
	var override := {"rt_realism": "balanced", "rt_samples": 12, "rt_ambient": 0, "rt_specular": 2,
		"rt_field": "off", "rt_apertures": "off", "rt_specular_range": 10.0}
	check("balanced respects individual switches", Session.comparison_args(override, true)
		== override.merged({"rt_debug_flags": 3389128}))
	check("balanced requires the research engine", Session.comparison_args(override, false) == override)
	var manual := Session.comparison_args({"rt_realism": "reduced", "rt_samples": 8, "rt_ambient": 0}, true)
	check("explicit sample counts survive", manual.rt_samples == 8 and manual.rt_ambient == 0)
	var numeric := {"rt_realism": "combined", "rt_debug_flags": 0}
	check("numeric control is independent", Session.comparison_args(numeric, true) == numeric)
	check("user arguments parse as main.gd reads them", Session.parse_args(PackedStringArray(["--rt=full",
		"--rt_ambient=2", "--capture", "--out=a=b.png"])) == {"rt": "full", "rt_ambient": "2", "capture": true,
		"out": "a=b.png"})
	check("an unset environment gives no arguments", Session.environment_args().is_empty())
	OS.set_environment(Session.ARGS_ENVIRONMENT, "  --rt=full   --rt_world=off --capture --view=chase ")
	check("the environment carries only rt arguments", Session.environment_args() == {"rt": "full", "rt_world": "off"})
	OS.set_environment(Session.ARGS_ENVIRONMENT, "")
	check("a test process is not a direct activity route", not Session.direct_route("--vehicle=")
		and not Session.direct_route("--airship="))
	check("the settings route reads the production display file", Session.saved_display_path().ends_with(".display"))


## Off never touches anything: no node, no admission record, no latch, whatever the engine offers.
func _test_off_paths() -> void:
	var host := Node.new()
	var session := Session.new()
	for lane: bool in [false, true]:
		Settings.test_scene_queries = lane
		session.route = "menu"
		session.note_admission(Settings.normalize({"ray_tracing": "full"}), ["flight_shell"], false, 0)
		check("--rt=off starts nothing (lane %s)" % lane, session.start(request(host, {"args": {"rt": "off"}})) == null
			and host.get_child_count() == 0 and session.admission.is_empty() and not Admission.latch_open()
			and not session.active() and session.route.is_empty() and session.status().reason.is_empty())
	Settings.test_scene_queries = false
	check("official engine: a direct launch without --rt stays Off and notes nothing", session.start(request(host)) == null
		and host.get_child_count() == 0 and session.admission.is_empty() and session.route == "default")
	Admission.set_preference({})
	session.note_admission(Settings.normalize({"ray_tracing": "full"}), ["flight_shell"], false, 0)
	check("a menu launch with Off applied starts nothing", session.start(request(host, {"interactive": true})) == null
		and host.get_child_count() == 0 and session.admission.is_empty() and session.route == "menu")
	check("the status of an activity that never asked", session.status() == {"state": "NOT_STARTED", "reason": "",
		"owns_aircraft": false, "samples": 0, "seam": ""})
	host.free()


## Every vehicle family takes the same player route; an unknown activity is refused by name.
func _test_activities() -> void:
	Settings.test_scene_queries = true
	var host := Node.new()
	for activity: String in Settings.ACTIVITIES:
		var session := Session.new()
		var started := session.start(request(host, {"activity": activity}))
		var admission: Dictionary = session.admission
		check(activity + ": the lane's default request goes through admission", admission.get("route") == "default"
			and admission.get("requested") == {"ray_tracing": "full", "ray_tracing_quality": "high"}
			and not (admission.get("reasons", []) as Array).has("activity_unsupported") and not Admission.latch_open())
		if started == null:
			check(activity + ": a refused start says why and creates nothing", session.status().state == "NOT_STARTED"
				and str(session.status().reason) != "" and not session.active())
		else:
			session.retire()
	var other := Session.new()
	check("an unknown activity is refused", other.start(request(host, {"activity": "home_preview"})) == null
		and (other.admission.reasons as Array).has("activity_unsupported") and other.admission.effective_mode == "off")
	var unnamed := Session.new()
	unnamed.start({"host": host, "vehicle": {}})
	check("an activity that names none is fixed-wing flight", not (unnamed.admission.reasons as Array)
		.has("activity_unsupported"))
	Settings.test_scene_queries = false
	host.free()


func _test_routes() -> void:
	var host := Node.new()
	var path := dir.path_join("settings.cfg.display")
	var config: Dictionary = DisplayPreferences.DEFAULTS.duplicate(true)
	config.merge({"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "low"}, true)
	check("saved request fixture writes", DisplayPreferences.save_to(path, config) == OK)
	_test_marker_write_failure(host, path)
	var saved := Session.new()
	saved.start(request(host, {"args": {"rt": "settings"}, "display_path": path, "activity": "helicopter"}))
	check("--rt=settings follows the saved request", saved.route == "settings" and saved.admission.route == "settings"
		and saved.admission.requested == {"ray_tracing": "aircraft_shadows", "ray_tracing_quality": "low"})
	check("headless: the settings route is refused or fails to configure, with a reason and no latch left",
		not saved.active() and str(saved.status().reason) != "" and not Admission.latch_open() and not saved.latched)
	Admission.set_preference({"ray_tracing": "aircraft_shadows"})
	var menu := Session.new()
	menu.start(request(host, {"interactive": true, "activity": "ground_vehicle"}))
	check("a menu launch follows the applied preference", menu.route == "menu" and menu.admission.route == "menu"
		and menu.admission.requested.ray_tracing == "aircraft_shadows" and not Admission.latch_open())
	var direct := Session.new()
	direct.start(request(host))
	check("a direct launch ignores the applied preference", direct.admission.is_empty() and direct.route == "default")
	Admission.set_preference({})
	for mode: String in ["full", "aircraft_shadows"]:
		var developer := Session.new()
		var started := developer.start(request(host, {"args": {"rt": mode, "rt_quality": "low"}, "activity": "multirotor"}))
		check("--rt=%s is a developer request: no admission record, no latch" % mode, developer.admission.is_empty()
			and not Admission.latch_open() and not developer.latched)
		if started == null:
			check("--rt=%s without a vehicle or device leaves no controller" % mode, not developer.active())
	await process_frame # the refused developer controllers are freed
	host.free()


func _test_marker_write_failure(host: Node, path: String) -> void:
	var temporary := Admission.Capabilities.latch_path(dir) + ".tmp"
	check("block marker publication", DirAccess.make_dir_absolute(temporary) == OK)
	Settings.test_delivered_modes = ["aircraft_shadows"]
	Admission.set_preference({"ray_tracing": "aircraft_shadows"})
	for route: Dictionary in [{"interactive": true}, {"args": {"rt": "settings"}, "display_path": path}]:
		var session := Session.new()
		var before := host.get_child_count()
		session.start(request(host, route))
		if RenderingServer.get_current_rendering_method() == "forward_plus":
			check(session.route + " refuses before configuration when marker storage fails",
				session.status().reason == "latch_write_failed" and not session.admission.may_start
				and session.admission.effective_mode == "off" and not session.admission.self_test.ran
				and session.admission.requested.ray_tracing == "aircraft_shadows")
		check(session.route + " allocates no controller and leaves no marker", host.get_child_count() == before
			and not session.latched and not session.active() and not Admission.latch_open())
	Admission.set_preference({})
	Settings.test_delivered_modes = null
	DirAccess.remove_absolute(temporary)


func _test_environment_arguments() -> void:
	Settings.test_scene_queries = true
	var host := Node.new()
	OS.set_environment(Session.ARGS_ENVIRONMENT, "--rt=off")
	var off := Session.new()
	check("OPENRC_RT_ARGS=--rt=off turns the lane's default off", off.start(request(host)) == null
		and off.admission.is_empty() and host.get_child_count() == 0)
	var explicit := Session.new()
	explicit.start(request(host, {"args": {"rt": "settings"}, "display_path": dir.path_join("missing.cfg.display")}))
	check("an explicit argument wins over the environment", explicit.route == "settings")
	OS.set_environment(Session.ARGS_ENVIRONMENT, "")
	Settings.test_scene_queries = false
	host.free()


func _test_state() -> void:
	var session := Session.new()
	check("a session claims its marker", session._claim_latch("test", 4) == OK and session.latched)
	check("a competing launch cannot overwrite the marker", Admission.open_latch({}) == ERR_ALREADY_IN_USE)
	check("an unrelated retirement cannot delete it", Admission.close_latch("other") == ERR_ALREADY_IN_USE
		and Admission.latch_open())
	session.retire()
	check("a clean retirement closes the latch it opened", not Admission.latch_open() and not session.latched)
	Admission.open_latch({"aircraft": "other"})
	session.retire()
	check("a session that never opened the latch leaves it alone", Admission.latch_open())
	Admission.close_latch()
	session.route = "menu"
	session.note_admission(Settings.normalize({"ray_tracing": "full"}), [], true, 16, true, "full", ["note"])
	check("the admission record", session.admission == {"route": "menu",
		"requested": {"ray_tracing": "full", "ray_tracing_quality": "high"}, "reasons": [], "reason": "",
		"may_start": true, "samples": 16, "tested_hardware": true, "effective_mode": "full", "notes": ["note"],
		"self_test": {"ran": false, "passed": false}})
	session.record_self_test("self_test_failed")
	check("a failed self-test is in the status and recorded", session.status().admission.self_test == {"ran": true,
		"passed": false, "bind_error": "self_test_failed"} and Admission.capability().reasons == ["self_test_failed"])
	session.record_self_test("")
	check("a pass is in the status and recorded", session.status().admission.self_test.passed
		and Admission.capability().reasons.is_empty())
	var host := Node.new()
	var fake := FakeController.new()
	host.add_child(fake)
	session.controller = fake
	check("the status carries the controller's receipt and the admission", session.status().state == "ACTIVE"
		and session.status().admission.route == "menu" and session.active())
	session.hold_for_magnifier(true)
	session.hold_for_magnifier(true)
	check("the magnifier inset yields once per opening", fake.yields == 1 and fake.resumes == 0)
	session.hold_for_magnifier(false)
	session.hold_for_magnifier(false)
	check("closing the inset resumes once", fake.yields == 1 and fake.resumes == 1)
	session.retire()
	session.retire()
	check("retire reaches the controller each time and keeps the node", fake.retired == 2 and session.active())
	host.free()
	check("a freed controller is not active", not session.active() and session.status().state == "NOT_STARTED")
	session.hold_for_magnifier(true)
	check("a freed controller is never held", fake == null or not is_instance_valid(fake))


## A second start (a replaced vehicle visual) retires and frees the first controller.
func _test_second_start() -> void:
	var host := Node.new()
	var session := Session.new()
	var fake := FakeController.new()
	host.add_child(fake)
	session.controller = fake
	check("a second start ends the first controller, even when the new request is Off",
		session.start(request(host, {"args": {"rt": "off"}})) == null and fake.retired == 1
		and fake.get_parent() == null and session.controller == null and host.get_child_count() == 0)
	await process_frame
	check("the first controller is freed", not is_instance_valid(fake))
	host.free()
