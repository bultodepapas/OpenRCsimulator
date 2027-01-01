extends SceneTree
## VQ-RT-F4: the ray-tracing start routine every vehicle family shares (render/ray_tracing/flight_session.gd):
## argument routes, the Off path that touches nothing, activity admission, the crash latch rule, the status record,
## the magnifier hold and a second start. Headless, no GPU: the device is synthetic, the engine's scene queries are
## the test seam, and every file lives in a unique temporary user:// directory removed at the end.

const Session := preload("res://render/ray_tracing/flight_session.gd")
const Admission := preload("res://render/ray_tracing/admission.gd")
const Settings := preload("res://render/ray_tracing/settings.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const Smoke := preload("res://app_state/rt_smoke.gd")


class FakeLayers extends RefCounted:
	var releases := 0

	func release() -> void:
		releases += 1


## Stands in for a controller: counts the calls the session makes.
class FakeController extends Node:
	var retired := 0
	var yields := 0
	var resumes := 0
	var observed := {}

	func retire() -> void:
		retired += 1

	func yield_ownership() -> void:
		yields += 1

	func resume() -> void:
		resumes += 1

	func describe() -> Dictionary:
		return {"state": "ACTIVE", "reason": "", "owns_aircraft": true, "samples": 16, "seam": "integrated"}.merged(observed, true)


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
	_test_live_layers()
	_test_off_paths()
	_test_activities()
	await _test_routes()
	_test_environment_arguments()
	_test_state()
	_test_runtime_outcomes()
	_test_smoke()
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


func _test_live_layers() -> void:
	check("only a saved research Maximum request selects live paint",
		Session._paint_source(false, true, {}) == "live"
		and Session._paint_source(false, false, {"rt_baked": "bc7"}).is_empty()
		and Session._paint_source(true, true, {}).is_empty())
	check("the developer array remains a separate control, including invalid packs",
		Session._paint_source(true, false, {"rt_baked": "bc7"}) == "pack"
		and Session._paint_source(true, true, {"rt_baked": "bad"}) == "pack")
	var layers := preload("res://render/ray_tracing/hero_layers.gd")
	var paint := preload("res://render/vehicle_paint.gd")
	var quality := preload("res://render/skin_quality.gd")
	var saved: String = quality.mode
	var aircraft: Node3D = preload("res://aircraft/ugly_stik_model.gd").build().root
	var binder := layers.new()
	var stock := layers.Finish.atlas()
	var film := layers.Finish.covering()
	var normal := film.normal_texture
	check("live factory film and markings", binder.bind_live(aircraft)
		and binder._bindings.has(film) and binder._bindings.has(layers.Finish.hinge_gap())
		and binder._sources == [stock] and binder._atlas.get_layers() == 2)
	var source := stock.get_image()
	var layer := layers._live_layer(stock)
	check("512 to 1 sRGB mips kept verbatim", layer != null and layer.get_size() == Vector2i(512, 512)
		and layer.get_mipmap_count() == 9 and layer.get_data() == source.get_data().slice(source.get_mipmap_offset(2)))
	var unmipped := ImageTexture.create_from_image(Image.create(512, 512, false, Image.FORMAT_RGBA8))
	check("reject incomplete mip chain", layers._live_layer(unmipped) == null)
	var silver := load("res://assets/vehicle-paints/ugly-stik/silver_ace_albedo.png") as Texture2D
	for tier: String in ["high", "low"]:
		quality.mode = tier
		var result: Dictionary = paint.apply(aircraft, "jensen-das-ugly-stik-60", "silver_ace")
		var bound := binder.bind_live(aircraft)
		if silver.get_image().get_format() in [Image.FORMAT_RGBA8, Image.FORMAT_BPTC_RGBA]:
			check("live " + tier + " paint replaces factory registration", result.ok and bound
				and binder._sources == [silver] and not binder._bindings.has(film)
				and not stock.changed.is_connected(binder.release))
		else:
			check("other import formats retain ordinary residency", result.ok and not bound and binder._atlas == null)
	quality.mode = saved
	check("factory survives repaint", paint.apply(aircraft, "jensen-das-ugly-stik-60").ok
		and binder.bind_live(aircraft) and binder._bindings.has(film)
		and film.normal_texture == normal and film.albedo_texture == stock)
	stock.emit_changed()
	check("in-place update withdraws the copy", binder._atlas == null and binder._bindings.is_empty()
		and not stock.changed.is_connected(binder.release))
	aircraft.free()
	var model := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	model.add_child(mesh)
	var copy := film.duplicate() as StandardMaterial3D
	mesh.material_override = copy
	check("recognizes an active override", binder.bind_live(model))
	copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	check("transparent replacement withdraws old paint", not binder.bind_live(model) and binder._atlas == null)
	copy.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	copy.albedo_texture = null
	check("unbound maps stay on fallback", not binder.bind_live(model))
	copy.albedo_texture = normal
	check("data texture cannot become a paint layer", not binder.bind_live(model))
	copy.albedo_texture = silver
	var other := MeshInstance3D.new()
	other.mesh = mesh.mesh
	other.material_override = film
	model.add_child(other)
	check("mixed paint cannot alias one layer", not binder.bind_live(model) and binder._bindings.is_empty())
	binder.release()
	model.free()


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
	Admission.device_override.renderer = "forward_plus"
	for route: Dictionary in [{"interactive": true}, {"interactive": true, "activity": "helicopter"},
			{"args": {"rt": "settings"}, "display_path": path}]:
		var session := Session.new()
		var before := host.get_child_count()
		session.start(request(host, route))
		check(session.route + " refuses before configuration when marker storage fails",
			session.status().reason == "latch_write_failed" and not session.admission.may_start
			and session.admission.effective_mode == "off" and not session.admission.self_test.ran
			and session.admission.requested.ray_tracing == "aircraft_shadows")
		if session.route == "menu":
			check("marker failure reaches Settings", Session.menu_result().reason == "latch_write_failed")
			session.retire()
			check("Home retains the failure", Session.menu_result().reason == "latch_write_failed"
				and not Session.menu_result().get("current", false))
		check(session.route + " allocates no controller and leaves no marker", host.get_child_count() == before
			and not session.latched and not session.active() and not Admission.latch_open())
	Admission.set_preference({})
	Settings.test_delivered_modes = null
	DirAccess.remove_absolute(temporary)
	Admission.device_override.erase("renderer")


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
	var bench := Session.new()
	var failed := Session.Controller.new()
	bench.controller = failed
	failed.state = Session.Controller.State.BINDING
	check("a binding preview keeps its marker", bench._claim_latch("Home", 4) == OK
		and bench.poll_workbench() == failed and Admission.latch_open())
	failed.state = Session.Controller.State.FAILED
	check("a late preview failure releases its marker once and stays dormant",
		bench.poll_workbench() == null and not Admission.latch_open() and not bench.latched
		and failed.is_queued_for_deletion() and bench.poll_workbench() == null)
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


func _test_runtime_outcomes() -> void:
	var session := Session.new()
	var request_full := Settings.normalize({"ray_tracing": "full", "ray_tracing_quality": "maximum"})
	session.note_admission(request_full, [], true, 16, true, "full")
	var tracer := Session.Controller.new()
	session.controller = tracer
	tracer.state = Session.Controller.State.BINDING
	check("admission alone cannot claim Full", session.status().admission.planned_mode == "full"
		and session.status().admission.effective_mode == "off" and session.status().admission.runtime_reason == "starting")
	check("the package log keeps a binding controller distinct from active Full",
		Smoke._draw(session).admission.effective_mode == "off")
	tracer._bind_error = "registry setup failed"
	tracer.bind_finished.connect(session.record_self_test)
	tracer._pre_draw()
	var failed := session.status()
	check("bind error is observed without certifying or rewriting the request", failed.state == "FAILED"
		and failed.admission.effective_mode == "off" and failed.admission.runtime_reason == "bind_failed"
		and failed.admission.requested == request_full and not failed.admission.tested_hardware
		and failed.admission.self_test.bind_error == tracer._bind_error)
	tracer.free()
	var limited := session._outcome({"state": "ACTIVE", "seam": "integrated", "owns_aircraft": true,
		"caster_scene": {"effective": "script"}})
	check("a script fallback cannot claim Full or Maximum", limited == {"mode": "aircraft_shadows",
		"quality": "high", "reason": "aircraft_only"})
	var night := {"state": "SUSPENDED", "seam": "integrated", "caster_scene": {"effective": "engine"},
		"engine_owns_casters": true, "scene_live": true}
	check("a night start cannot claim Full on submission alone", session._outcome(night).mode == "off"
		and session._outcome(night).reason == "unconfirmed")
	var lit := night.merged({"engine_owns_casters": false, "lamps_confirmed": true}, true)
	check("a fresh night flight can confirm Full independently of sun ownership",
		session._outcome(lit).mode == "full" and session._outcome(lit).reason == "shadow_suspended")
	check("stale lamp evidence cannot promote a stopped or fallback scene",
		session._outcome(lit.merged({"scene_live": false}, true)).mode == "off"
		and session._outcome(lit.merged({"caster_scene": {"effective": "script"}}, true)).mode == "off")
	night.scene_confirmed = true
	check("a suspended sun can coexist with traced lamps", session._outcome(night).mode == "full"
		and session._outcome(night).reason == "shadow_suspended")
	night.scene_live = false
	check("a complete yield reports Off", session._outcome(night).mode == "off")
	Admission.device_override.renderer = "gl_compatibility"
	Admission.set_preference(request_full)
	var host := Node.new()
	session.start(request(host, {"interactive": true}))
	check("unsupported renderer has a player-facing reason", Session.menu_result().reason == "renderer_unsupported"
		and not Admission.latch_open() and host.get_child_count() == 0)
	Admission.device_override.renderer = "forward_plus"
	Session.ShadowSettings.apply({"shadow_technique": "projected"})
	session.start(request(host, {"interactive": true}))
	check("projected shadows block tracing before configuration", Session.menu_result().reason == "native_shadows_inactive"
		and not Admission.latch_open() and host.get_child_count() == 0)
	Session.ShadowSettings.apply(Session.ShadowSettings.DEFAULTS)
	for activity: String in ["fixed_wing", "helicopter"]:
		session.start(request(host, {"interactive": true, "activity": activity}))
		check(activity + " configuration failure leaves raster and releases the lease", session.controller == null
			and not Admission.latch_open() and session.status().admission.effective_mode == "off"
			and session.status().admission.runtime_reason == "bind_failed" and Session.menu_result().reason == "bind_failed")
	session.retire()
	var last := Session.menu_result()
	var preview := Session.new()
	var bench := MeshInstance3D.new()
	preview.start(request(host, {"workbench": bench, "args": {"rt": "aircraft_shadows"}}))
	preview.retire()
	check("a refused workbench request ignores flight overrides and preserves the last flight",
		preview.controller == null and preview.admission.requested.ray_tracing == "full"
		and not Admission.latch_open() and Session.menu_result() == last and not last.is_empty())
	bench.free()
	Admission.set_preference({"ray_tracing": "off"})
	session.start(request(host, {"interactive": true}))
	check("an Off flight clears stale feedback", Session.menu_result().is_empty() and host.get_child_count() == 0)
	Admission.device_override.erase("renderer")
	host.free()


func _test_smoke() -> void:
	check("ordinary builds cannot enable package logging", not Smoke.enabled())
	var heli := preload("res://helicopter_main.gd").new()
	heli.session = heli.Session.new()
	heli._ray_tracing.route = "menu"
	var parked := Smoke._flight_draw(heli)
	check("the helicopter records its real menu session and backend even while Off",
		parked.aircraft == "xcell-60-research" and parked.stock_visual and parked.route == "menu"
		and not parked.controller and parked.physics == heli.session.stage_backend_status() and parked.tick == 0
		and parked.landscape == heli.landscape_id and parked.livery == heli.livery)
	heli.creator_visual = {"name": "donor"}
	check("a donor is not the stock HX-700", not Smoke._flight_draw(heli).stock_visual)
	heli.session.free()
	heli.free()
	var unrelated := Node.new()
	check("only aircraft produce flight rows", Smoke._flight_draw(unrelated).is_empty()
		and not Smoke._flight_draw(null).has("aircraft"))
	unrelated.free()
	var session := Session.new()
	session.route = "menu"
	var preference := Settings.normalize({"ray_tracing": "full"})
	session.note_admission(preference, [], true, 16, false, "full")
	var fake := FakeController.new()
	fake.observed = {"engine_owns_casters": true, "caster_scene": {"effective": "engine"},
		"scene_live": true, "scene_confirmed": true, "engine_status": {"enabled": true, "active": true,
		"engine_scene": true, "samples": 16, "ambient_samples": 4, "specular_samples": 1}}
	session.controller = fake
	var full := Smoke._draw(session)
	check("the smoke receipt includes actual engine rays and aircraft ownership", full.route == "menu"
		and full.controller and full.admission.effective_mode == "full" and full.owns_aircraft
		and full.engine_owns_casters and full.scene_confirmed and full.engine == fake.observed.engine_status)
	fake.observed.engine_status.merge({"light_count": 3, "lights_matched": 2, "light_samples": 4})
	fake.observed.lights = {"roles": {"landing": {"chosen": 1}, "nav": {"chosen": 2}}}
	fake.observed.merge({"state": "SUSPENDED", "scene_confirmed": false, "lamps_confirmed": true,
		"engine_owns_casters": false, "owns_aircraft": false}, true)
	var lamps := Smoke._draw(session)
	check("the smoke receipt distinguishes requested lights, matches and samples",
		lamps.engine.light_count == 3 and lamps.engine.lights_matched == 2 and lamps.engine.light_samples == 4
		and lamps.landing_selected == 1 and lamps.nav_selected == 2
		and lamps.lamps_confirmed and not lamps.scene_confirmed and not lamps.engine_owns_casters
		and lamps.admission.effective_mode == "full" and lamps.admission.runtime_reason == "shadow_suspended")
	fake.free()
	session.note_admission(preference, ["crash_latch_open"], false, 0)
	var blocked := Smoke._draw(session)
	check("an interrupted start is recorded with a refusal", not blocked.controller
		and blocked.admission.effective_mode == "off" and blocked.admission.runtime_reason == "crash_latch_open")
	session.admission.clear()
	var off := Smoke._draw(session)
	check("Off and Home carry no previous flight result", off.route == "menu" and not off.controller and not off.latched
		and not off.has("admission") and off.state == "NOT_STARTED" and not Smoke._draw(null).has("state"))
	var path := dir.path_join("smoke.jsonl")
	check("receipts survive the next transition", Smoke._append(path, full) and Smoke._append(path, off))
	var lines := FileAccess.get_file_as_string(path).split("\n", false)
	check("two JSON records round trip", lines.size() == 2 and JSON.parse_string(lines[0]).engine.active
		and not JSON.parse_string(lines[1]).controller)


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
