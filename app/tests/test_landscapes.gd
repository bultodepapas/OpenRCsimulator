# L24: real Home selection, bundled flight worlds and default preservation.
extends SceneTree

const Landscapes = preload("res://landscapes/catalog.gd")
const FieldLoader = preload("res://data/field_loader.gd")
const FieldBuilder = preload("res://render/field.gd")
const Preferences = preload("res://app_state/preferences.gd")
const Conditions = preload("res://render/world/conditions.gd")
const World = preload("res://render/world/world.gd")
const LightingConfig = preload("res://environment/time_of_day_config.gd")
const Lighting = preload("res://render/time_of_day_lighting.gd")
const UiDriver = preload("res://tests/ui_driver.gd")
const SceneLoad = preload("res://ui/flight_scene_load.gd")
var prefs_path := "user://test_landscapes-%d.cfg" % OS.get_process_id()
const GREEN := "green_paradise"
const KYOTO := "kyoto_pontocho"
const GroundStart := preload("res://physics/ground_start.gd")
const GroundSurfaces := preload("res://physics/ground_surfaces.gd")
const GroundContact := preload("res://physics/ground_contact.gd")
const CollisionWorld := preload("res://scenery/collision_world.gd")
const LakeSurface := preload("res://physics/lake_surface.gd")
const TakeoffPilot := preload("res://scenery/takeoff_pilot.gd")
var failures := 0
var checks := 0
var ui: RefCounted
var captures := ""


class _LayerGate extends RefCounted:
	var entered := Semaphore.new()
	var release := Semaphore.new()

	func load_layer(_path: String, _type_hint: String) -> Resource:
		entered.post()
		release.wait()
		return PackedScene.new()


class _DepartingOwner extends Node:
	signal hold
	var job: SceneLoad
	var waiting := false

	func checkpoint(_label: String) -> bool:
		if is_instance_valid(job):
			waiting = true
			await hold
		return true


class _FieldConsumer extends "res://main.gd":
	func _ready() -> void:
		pass # Exercise Main's field builder without launching a full flight.


func _check_worker_departure(field: Dictionary, remove_consumer: bool) -> void:
	var owner := _DepartingOwner.new()
	root.add_child(owner)
	var consumer: _FieldConsumer
	if remove_consumer:
		consumer = _FieldConsumer.new()
		consumer.process_mode = Node.PROCESS_MODE_DISABLED
		consumer.landscape_id = KYOTO
		consumer.field = field
		consumer.startup_checkpoint = owner.checkpoint
		root.add_child(consumer)
	var gate := _LayerGate.new()
	var partial_nodes := Node.get_orphan_node_ids()
	var result := {}
	var intercept := func(node: Node) -> void:
		if node is SceneLoad:
			owner.job = node
			owner.job.load_resource = gate.load_layer
	node_added.connect(intercept)
	_observe_departing_build(field, owner, consumer, result)
	var started := false
	for frame in 2400:
		started = started or gate.entered.try_wait()
		if (started and owner.waiting) or result.has("field"):
			break
		await process_frame
	node_added.disconnect(intercept)
	var job: WeakRef = weakref(owner.job) if is_instance_valid(owner.job) else null
	var partial: WeakRef
	for id in Node.get_orphan_node_ids():
		if not partial_nodes.has(id):
			var node := instance_from_id(id) as Node
			if is_instance_valid(node) and node.name == &"Field" and node.get_parent() == null:
				partial = weakref(node)
				break
	var departure := "Main" if remove_consumer else "Checkpoint owner"
	check(departure + " has a suspended Kyoto worker and a detached field",
		started and owner.waiting and job != null and partial != null)
	if remove_consumer:
		consumer.free()
		owner.hold.emit() # The loading screen can finish its pending draw after Main has left.
	else:
		owner.free()
	await process_frame
	await process_frame
	check(departure + " departure cancels the partial field while its layer worker is still busy",
		result.has("field") and result.field == null and partial != null and partial.get_ref() == null
		and job != null and job.get_ref() != null and not job.get_ref().complete)
	gate.release.post()
	for frame in 2400:
		if job == null or job.get_ref() == null:
			break
		await process_frame
	check(departure + " departure releases the abandoned worker and its result",
		job != null and job.get_ref() == null)
	if is_instance_valid(owner):
		owner.free()
	if is_instance_valid(result.get("field")):
		result.field.free()


func _observe_departing_build(field: Dictionary, owner: Node, consumer: _FieldConsumer, result: Dictionary) -> void:
	if consumer == null:
		result.field = await Landscapes.build_staged(KYOTO, field, {}, owner.checkpoint)
	else:
		var built := await consumer._build_field_staged()
		if built.get("cancelled", false):
			result.field = null


func _check_staged_cancellation(field: Dictionary) -> void:
	await _check_worker_departure(field, false)
	await _check_worker_departure(field, true)
	var seen_layers := PackedStringArray()
	var cancel_city := func(label: String) -> bool:
		if not seen_layers.has(label):
			seen_layers.append(label)
		return label != "Preparing Kyoto City"
	var cancelled := await Landscapes.build_staged(KYOTO, field, {}, cancel_city)
	check("Cancelling after the basin discards the partial Kyoto field",
		cancelled == null and seen_layers.has("Preparing Kyoto Basin") and seen_layers.has("Preparing Kyoto City")
		and not seen_layers.has("Preparing river and runway"))
	if cancelled != null:
		cancelled.free()


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-landscapes="):
			captures = arg.trim_prefix("--capture-landscapes=")
	ui = UiDriver.new(self)
	_run.call_deferred()


func check(label: String, passed: bool) -> void:
	checks += 1
	print(("ok   " if passed else "FAIL ") + label)
	if not passed:
		failures += 1


func _run() -> void:
	TranslationServer.set_locale("en")
	DirAccess.remove_absolute(prefs_path)
	check("Kyoto is third and Club remains first and default", Landscapes.DEFAULT_ID == "club_field" and Landscapes.ids() == ["club_field", GREEN, KYOTO])
	check("unknown IDs do not resolve", not Landscapes.has("missing") and Landscapes.entry("missing").is_empty())
	check("missing preferences retain Club field", Preferences.load_from(prefs_path).landscape == Landscapes.DEFAULT_ID)
	for invalid: Variant in ["missing", 7, true]:
		var cfg := ConfigFile.new()
		cfg.set_value("meta", "schema", 1)
		cfg.set_value("flight", "landscape", invalid)
		cfg.save(prefs_path)
		check("invalid preference falls back: " + str(invalid), Preferences.load_from(prefs_path).landscape == Landscapes.DEFAULT_ID)

	var loaded: Dictionary = FieldLoader.load_from(Landscapes.entry(GREEN).field_path)
	check("Green field validates", loaded.ok and loaded.field.id == GREEN)
	var first: Node3D = Landscapes.build(GREEN, loaded.field)
	var second: Node3D = Landscapes.build(GREEN, loaded.field)
	check("Green contains one flat grass plane", first.name == "Field" and first.get_child_count() == 1 and first.get_child(0) is MeshInstance3D and first.get_child(0).mesh is PlaneMesh and first.get_child(0).position.y == 0.0)
	check("Green has independent nodes and materials", first != second and first.get_child(0).material_override != second.get_child(0).material_override)
	check("Green has no lake or obstacle inventory", not first.has_meta("lake_context") and Landscapes.collision_world(GREEN, loaded.field).world.is_empty())
	var config: Dictionary = LightingConfig.defaults()
	config.mode = "astronomical"
	check("Green supports shared lighting updates", FieldBuilder.prepare_lighting(first, Lighting.snapshot(config)).ok and FieldBuilder.update_lighting(first, Lighting.snapshot(config)))
	first.free()
	second.free()
	var night_world := Node3D.new()
	var build_green := func() -> void: night_world.add_child(Landscapes.build(GREEN, loaded.field))
	World.build(night_world, loaded.field, build_green, Conditions.resolve(PackedStringArray(["--time_of_day=night"])))
	check("Green night has no club fixtures", night_world.get_node_or_null("FieldLights") == null and night_world.get_node_or_null("Campfire") == null and night_world.get_node_or_null("AirfieldLighting") == null)
	night_world.free()
	var kyoto_field: Dictionary = FieldLoader.load_from(Landscapes.entry(KYOTO).field_path)
	await _check_staged_cancellation(kyoto_field.field)

	var prefs: Dictionary = Preferences.DEFAULTS.duplicate(true)
	prefs.first_flight_hint_seen = true
	prefs.check_updates = false
	prefs.time_of_day = "day"
	prefs.weather_config = load("res://physics/wind_config.gd").defaults()
	Preferences.save_to(prefs_path, prefs)
	var app: Node = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = prefs_path
	root.add_child(app)
	await _wait_home(app)
	check("fresh Home preserves Club runway launch", app.landscape_id == Landscapes.DEFAULT_ID and app.home.start_choice == "runway" and app.home_scene.field.id == "default")
	var old_home_world: WeakRef = weakref(app.home_scene)
	app.home.start_button.grab_focus()
	await ui.tap(KEY_RIGHT)
	check("landscape selector is reachable by keyboard", ui.focus_name() == "Landscape")
	await ui.tap(KEY_ENTER)
	await _wait_home(app)
	check("keyboard switches Home to Green", app.landscape_id == GREEN and app.home_scene.field.id == GREEN and app.home.start_choice == "airborne")
	check("selection is saved", Preferences.load_from(prefs_path).landscape == GREEN)
	check("Green explains the unavailable Natural Random activity", app.home.natural_random_button.disabled and app.home.natural_random_button.tooltip_text == "Natural Random requires Club field.")
	app.open_natural_random()
	check("Green cannot enter a default-field scenario", app.screens.is_top("home"))
	await ui.settle()
	check("previous Home world is released", old_home_world.get_ref() == null)
	await _capture("green-home.png")
	await _fly_and_return(app, GREEN)

	app.home.landscape_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await _wait_home(app)
	check("keyboard selects the Kyoto runway", app.landscape_id == KYOTO and app.home_scene.field.id == KYOTO and app.home.start_choice == "runway")
	check("Kyoto selection is remembered", Preferences.load_from(prefs_path).landscape == KYOTO)
	check("Kyoto Home frames the aircraft against the opposite bank", app.home_scene.camera.global_basis.z.z > 0.75)
	app.open_natural_random()
	check("Kyoto's runway keeps the Club activity gated", app.home.natural_random_button.disabled and app.screens.is_top("home"))
	await _capture("kyoto-home.png")
	await _fly_and_return(app, KYOTO)
	app.home.landscape_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await _wait_home(app)
	check("keyboard switches back to Club", app.landscape_id == Landscapes.DEFAULT_ID and app.home_scene.field.id == "default")
	check("Club restores Natural Random availability", not app.home.natural_random_button.disabled)
	await _capture("club-home.png")
	await _fly_and_return(app, Landscapes.DEFAULT_ID)

	app.set_landscape(GREEN)
	await _wait_home(app)
	app.set_aircraft("xcell-60-research")
	await _wait_home(app)
	check("Green helicopter offers hover without a pad", app.home.start_choice == "airborne" and app.home.start_button.disabled)
	await _fly_and_return(app, GREEN, true)
	check("Home retains Green after helicopter flight", app.home.landscape_id == GREEN)
	TranslationServer.set_locale("es")
	await ui.settle()
	check("landscape selector translates its label", app.home.landscape_button.text == "Paisaje: Paraíso verde")
	TranslationServer.set_locale("en")
	app.set_landscape(KYOTO)
	await _wait_home(app)
	check("Kyoto helicopter offers hover", app.home.start_choice == "airborne" and app.home.start_button.disabled)
	await _fly_and_return(app, KYOTO, true)
	app.set_landscape(GREEN)
	await _wait_home(app)
	await ui.close_app(app)

	# Reopen the real shell from saved settings, without the previous in-memory world.
	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = prefs_path
	root.add_child(app)
	await _wait_home(app)
	check("relaunch restores Green field and selection", app.landscape_id == GREEN and app.home_scene.field.id == GREEN and app.home.landscape_id == GREEN)
	var before_id: String = app.landscape_id
	app.set_landscape("missing")
	check("unknown selection preserves Home", app.landscape_id == before_id and app.home_scene.field.id == GREEN)
	await ui.close_app(app)
	DirAccess.remove_absolute(prefs_path)
	Conditions.session_preset = ""
	print("%d landscape checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _wait_home(app: Node) -> void:
	await ui.settle()
	check("Home finished loading", await ui.wait_until(func() -> bool:
		return app.home != null and app.home_scene != null and not app.home_build_pending and app.screens.is_top("home") \
			and app.home_scene._source_landscape == app.landscape_id and not app.home_scene.preview_pending \
			and not app.home_scene.presentation_pending, 90000))


func _fly_and_return(app: Node, id: String, helicopter := false) -> void:
	app.home.fly_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.wait_until(func() -> bool: return app.flight != null and not app._loading_active, 90000)
	var flight: Node = app.flight
	check(id + " flight loads", flight != null and flight.startup_error.is_empty() and flight.session.is_flyable())
	if flight == null:
		return
	var field_id: String = "default" if id == Landscapes.DEFAULT_ID else id
	check(id + " flight shares the selected field", flight.landscape_id == id and flight.field.id == field_id)
	var green: bool = id == GREEN
	var rendered: Node = flight.get_node("Field")
	if id == KYOTO:
		_check_kyoto(flight, rendered, helicopter)
	else:
		check(id + " visual and physical worlds agree", (rendered.get_child_count() == 1 and flight.session._collision_world.is_empty()) if green else rendered.get_node_or_null("Scenery") != null and not flight.session._collision_world.is_empty())
	app.set_landscape(Landscapes.DEFAULT_ID if green else GREEN)
	check("active flight cannot change landscape", flight.landscape_id == id and app.landscape_id == id)
	if app.screens.is_top("pause"):
		app.continue_flight()
	else:
		flight.session.resume()
	check(id + " simulation advances", await ui.wait_until(func() -> bool: return flight.session.sim.tick > 0))
	if green:
		_check_green_strip(flight, rendered, helicopter)
		check("Green has no club lights or campfire", flight.get_node_or_null("FieldLights") == null and flight.get_node_or_null("AirfieldLighting") == null and flight.get_node_or_null("Campfire") == null)
	if not captures.is_empty() and DisplayServer.get_name() != "headless":
		flight.set_overlays_visible(false)
		var report: Variant = flight.get("_accident_report") if not helicopter else null
		if is_instance_valid(report):
			report.visible = false
		if id == KYOTO and not helicopter:
			await _capture("kyoto-pilot.png")
		var overview := Camera3D.new()
		flight.add_child(overview)
		overview.position = Vector3(0.0, 85.0, 120.0)
		overview.look_at(Vector3(0.0, 0.0, -90.0))
		if id == KYOTO:
			overview.position = Vector3(-109.0, 34.0, -9.0)
			overview.look_at(Vector3(70.0, 8.0, -78.0))
		overview.far = 20000.0
		overview.make_current()
		await _capture((id + "-helicopter" if helicopter else id + "-flight") + ".png")
		if id == KYOTO and not helicopter:
			overview.position = Vector3(-194.0, 42.0, -39.0)
			overview.look_at(Vector3(60.0, 1.0, -43.0))
			await _capture("kyoto-shijo.png")
			overview.position = Vector3(76.0, 86.0, 139.0)
			overview.look_at(Vector3(-49.0, 5.0, -106.0))
			await _capture("kyoto-basin.png")
		overview.queue_free()
	if id == KYOTO and not helicopter:
		var sim: Node = flight.session.sim
		sim.set_paused(true)
		flight.session.input_enabled = false
		var airborne_east := INF
		var runway_heading := GroundStart.threshold(flight.field).heading as float
		for tick in 2160: # Nine seconds at the production 240 Hz.
			flight.session.commands = TakeoffPilot.step(sim.time(), sim.state, runway_heading).commands
			sim.inputs = flight.session._inputs()
			sim.step()
			if airborne_east == INF and sim.state[2] < -1.0:
				airborne_east = sim.state[1]
		check("Kyoto Stik clears the turf before the far end and climbs", airborne_east > -82.0
			and airborne_east < 58.0 and sim.state[2] < -3.0)
		print("Kyoto takeoff: first metre at east %.2f m, final height %.2f m" % [airborne_east, -sim.state[2]])
	app.open_pause()
	app.restart_flight()
	check(id + " restart retains landscape", app.flight.landscape_id == id and app.flight.session.is_flyable())
	app.open_pause()
	app.end_flight()
	await _wait_home(app)
	check(id + " returns to matching Home", app.flight == null and app.home.landscape_id == id and app.home_scene.field.id == field_id)


func _check_green_strip(flight: Node, rendered: Node, helicopter: bool) -> void:
	check("Green keeps its airborne start", flight.session.start_choice == "airborne")
	var grass: ShaderMaterial = rendered.get_node("rough").material_override
	var configured: bool = grass.get_shader_parameter("surface_count") == 1 \
		and grass.get_shader_parameter("terrain_surface_count") == 1
	check("Green grass colour and microrelief use the contact strip", configured)
	if not configured:
		return
	var rect: Vector4 = grass.get_shader_parameter("surface_rects")[0]
	check("Green runway uses the same bounds for mowing and normals",
		rect == Vector4(0, -15, 50, 6) and grass.get_shader_parameter("surface_kinds")[0] == 2
		and grass.get_shader_parameter("terrain_surface_rects")[0] == rect)
	if helicopter:
		return
	var table: PackedFloat64Array = flight.session.ground_surfaces
	for axis: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		for offset: float in [-0.01, 0.0, 0.01]:
			var east := float(rect.x) + axis.x * (float(rect.z) + offset)
			var north := -float(rect.y) - axis.y * (float(rect.w) + offset)
			var row := GroundContact.surface_at(table, north, east)
			check("Green wheel contact at %.2f N, %.2f E" % [north, east],
				table[row + 4] == (0.8 if offset <= 0.0 else 0.7)
				and table[row + 5] == (2.5 if offset <= 0.0 else 7.5))


func _check_kyoto(flight: Node, rendered: Node, helicopter: bool) -> void:
	var field: Dictionary = flight.field
	var west := GroundStart.threshold(field)
	var east := GroundStart.threshold(field, false)
	var sim: Node = flight.session.sim
	if helicopter:
		check("Kyoto helicopter starts in hover", flight.session.start_choice == "airborne" and sim.state[2] < -1.0)
	else:
		check("Kyoto starts on wheels at its painted west threshold", flight.start_choice == "runway"
			and absf(sim.state[0] - 13.0) < 0.02 and absf(sim.state[1] + 79.0) < 0.02 and absf(sim.state[2]) < 1.0)
	var paint := rendered.get_node_or_null("RunwayMarkings") as MultiMeshInstance3D
	check("Kyoto turf and both marked ends share the physical runway", paint != null and paint.position == Vector3(-12, 0.012, -13)
		and paint.multimesh.instance_count == 30 and west.east == -79.0 and east.east == 55.0)
	var rects: PackedFloat64Array = GroundSurfaces.build(GroundSurfaces.load_table().table, field).rects
	for pos: Array in [[13, -81.9], [13, 57.9], [6.1, 0], [19.9, 0], [13, 58.1], [20.1, 0]]:
		var index := GroundContact.surface_at(rects, pos[0], pos[1])
		var on_strip: bool = absf(pos[1] + 12.0) < 70.0 and absf(pos[0] - 13.0) < 7.0
		check("Kyoto wheel contact at " + str(pos), rects[index + 5] == (2.5 if on_strip else 7.5))
	var world: Dictionary = flight.session._collision_world
	check("Kyoto loads the textured district and building obstacles", rendered.has_node("Pontocho")
		and rendered.get_node("Pontocho").find_children("*", "MeshInstance3D", true, false).size() > 0 and not world.is_empty())
	if world.is_empty():
		return
	check("Kyoto renders both banks in the basin and cuts the turf at its edge",
		rendered.has_node("KyotoBasin") and rendered.has_node("KyotoCity") and rendered.has_node("KamoRiver/Water")
		and rendered.has_node("TurfStrip") and not rendered.has_node("rough"))
	var lake: Dictionary = rendered.get_meta("lake_context")
	var sock: Dictionary = field.flight_cues.filter(func(cue: Dictionary) -> bool: return cue.type == "windsock")[0]
	var sock_distance := Vector2(sock.east - field.pilot.east, sock.north - field.pilot.north).length()
	check("Kyoto wind cue stays on dry ground in sight of the pilot and clear of the runway",
		sock_distance < 30.0 and sock.north - sock.length > 20.0
		and LakeSurface.shore_distance_validated(lake, sock.north, sock.east) < 0.0)
	check("the Kamo is physically wet and the runway is on its dry terrace",
		lake.id == "kamo" and LakeSurface.shore_distance_validated(lake, 46.0, 0.0) > 0.0
		and LakeSurface.shore_distance_validated(lake, 20.0, -82.0) < 0.0
		and LakeSurface.shore_distance_validated(lake, 20.0, 58.0) < 0.0)
	check("the selected flight has urban contact on both banks, bridges and Kawabata-dori",
		world.proxies.size() > 11000 and rendered.has_node("KawabataDori")
		and world.proxies.any(func(p: Dictionary) -> bool: return p.kind == "bridge")
		and world.proxies.any(func(p: Dictionary) -> bool: return p.kind == "street"))
	check("only permanent bank silhouettes have tree contacts",
		world.proxies.any(func(p: Dictionary) -> bool: return str(p.id).begins_with("tree:river_tree:"))
		and not world.proxies.any(func(p: Dictionary) -> bool: return str(p.id).begins_with("tree:street_trees:")))
	check("both threshold corridors clear physical obstacles",
		CollisionWorld.nearby(world, 13.0, -82.0, -0.5, 4.0).is_empty()
		and CollisionWorld.nearby(world, 13.0, 58.0, -0.5, 4.0).is_empty())
	check("Pontocho riverside building has a physical facade", not CollisionWorld.nearby(world, 91.956, -8.647, -3.0, 0.1).is_empty())


func _capture(filename: String) -> void:
	if captures.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(captures)
	await process_frame
	await RenderingServer.frame_post_draw
	check("save capture " + filename, root.get_texture().get_image().save_png(captures.path_join(filename)) == OK)
