## Manual Forward+ check for the Club grass option. Run in an isolated desktop profile.
## Set OPENRC_GRASS_CAPTURES to an empty directory for matched wheel and verge views.
extends SceneTree

const Driver := preload("res://tests/ui_driver.gd")
const Display := preload("res://app_state/display_preferences.gd")
const Detail := preload("res://render/field_detail_preferences.gd")
const Aircraft := preload("res://render/airplane.gd")

var ui := Driver.new(self)
var app: Node
var checks := 0
var failures := 0
var output := OS.get_environment("OPENRC_GRASS_CAPTURES")


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok


func _home_ready() -> bool:
	return app.flight == null and app.home != null and not app.home_build_pending and app.screens.is_top("home")


func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		printerr("Run with a display and --rendering-method forward_plus")
		quit(2)
		return
	print("Grass flight on ", RenderingServer.get_video_adapter_name(), " / ", DisplayServer.get_name())
	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = "user://grass-flight-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	if "--grass-no-keyboard" in OS.get_cmdline_user_args() and DisplayServer.get_name() == "Wayland":
		# Weston without a keyboard seat cannot report initial window focus.
		app.window_focus_probe = func() -> bool: return true
		print("window_focus_probe_override=true")
	root.add_child(app)
	await ui.settle()
	if _check("Home ready", await ui.wait_until(_home_ready, 60000)):
		await _enable()
		if not output.is_empty():
			# Match the clear benchmark sky across independent capture runs.
			app.preferences.sky_config = preload("res://environment/sky_appearance_config.gd").for_preset("clear")
		if failures == 0:
			await _flight(Aircraft.STIK_ID, "runway")
		if failures == 0:
			await _flight(Aircraft.EXTRA_ID, "runway")
		if failures == 0:
			await _flight(Aircraft.STIK_ID, "airborne")
	await ui.close_app(app)
	print("Runway grass flight: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _enable() -> void:
	if not _check("daylight", app.set_time_of_day("day")):
		return
	await ui.settle()
	app.open_settings()
	await ui.settle()
	var settings: Node = app.screens.get_screen("settings")
	settings._show_category(3)
	settings.find_child("ShadowGroupToggle", true, false).button_pressed = true
	await ui.settle()
	var ground: OptionButton = settings.find_child("GroundDetail", true, false)
	var picker: OptionButton = settings.find_child("InteractiveGrass", true, false)
	_check("grass control reflects the current profile", picker.is_visible_in_tree()
		and picker.get_selected_metadata() == app.display_preferences.config.interactive_grass)
	picker.select(0)
	picker.item_selected.emit(0)
	await ui.settle()
	_check("explicit opt-out works", not Detail.interactive_grass)
	var ultra := Display.GROUND_DETAILS.find("ultra")
	ground.select(ultra)
	ground.item_selected.emit(ultra)
	_check("Ultra alone leaves grass off", not Detail.interactive_grass)
	for i in range(1, 4):
		picker.select(i)
		picker.item_selected.emit(i)
		await ui.settle()
		_check("live grass level", Detail.grass_level == Display.GRASS_LEVELS[i])
	settings.keep_changes()
	var kept := Display.load_from(app.preferences_path + ".display")
	_check("kept both choices", kept.interactive_grass == "high" and kept.ground_detail == "ultra" and Detail.interactive_grass)
	settings.close()
	await ui.settle()


func _flight(id: String, start: String) -> void:
	if not _check("aircraft selection", app.set_aircraft(id)):
		return
	await ui.settle()
	if not _check("start selection", app.set_start_choice(start)):
		return
	app.start_flight()
	if not _check("flight ready", await ui.wait_until(func():
		return app.flight != null and app.flight.startup_complete and not app._loading_active, 90000)):
		return
	var flight: Node = app.flight
	if not _check("requested flight", flight.aircraft_id == id and flight.start_choice == start and flight.session != null):
		return
	var sim: Node = flight.session.sim
	var tick: int = sim.tick
	_check("simulation advances", await ui.wait_until(func(): return sim.tick >= tick + 50, 12000))
	print(id, " ", start, " ", flight.session.stage_backend_status())
	var grass := flight._field_node.get_node_or_null("InteractiveRunwayGrass") as Node
	if _check("option effective", grass != null and Detail.interactive_grass):
		if start == "airborne":
			for frame in 12:
				await RenderingServer.frame_post_draw
				var state: Dictionary = grass.snapshot()
				if not _check("dormant above strip", -sim.state[2] > 1.0 and not state.armed
						and state.height_weight == 0.0 and state.visible_batches == 0 and state.visible_tufts == 0):
					break
			print("Airborne at ", -sim.state[2], " m ", grass.snapshot())
		else:
			await _wheel_view(flight, grass)
	app.end_flight()
	await ui.settle()
	_check("return to Home", await ui.wait_until(_home_ready, 60000))


func _wheel_view(flight: Node, grass: Node) -> void:
	_check("armed on the strip", grass.snapshot().armed and grass.snapshot().height_weight > 0.99)
	# Preserve the accepted pose. Only move the inspection camera.
	var sim: Node = flight.session.sim
	sim.set_paused(true)
	flight.set_process(false)
	root.size = Vector2i(1920, 1080)
	await ui.settle()
	var camera: Camera3D = flight._camera
	var wheel: Node3D = flight._airplane.gear.left
	camera.near = 0.02
	camera.fov = 50.0
	camera.global_position = wheel.global_position + Vector3(-0.32, 0.055, 0.075)
	camera.look_at(wheel.global_position - Vector3(0, 0.025, 0))
	flight._airplane.root.get_node("GroundGearMotion").present_at(1.0)
	await _sample(flight.aircraft_id + "-on")
	print("Wheel ", grass.snapshot(), " ", root.size, " scale ", root.scaling_3d_scale)
	_check("wheel view submits grass", grass.snapshot().visible_tufts > 0)
	var wheel_view := camera.global_transform
	var inspect_verge: bool = flight.aircraft_id == Aircraft.STIK_ID
	if inspect_verge:
		# See a patch of low broad leaves on the pilot side of the runway.
		camera.global_position = Vector3(7.73, 0.17, -8.47)
		camera.look_at(Vector3(8.18, 0.012, -8.39))
		flight._airplane.root.get_node("GroundGearMotion").present_at(1.0)
		_check("verge keeps foreground without distant aircraft",
			grass.snapshot().visible_batches == 1 and grass._patches[1].visible)
		var meadow := flight._field_node.get_node_or_null("RunwayMeadow") as Node3D
		_check("foreground follows the installed meadow",
			grass._material.get_shader_parameter(&"meadow_accents") == (meadow != null and meadow.is_visible_in_tree()))
		await _sample("verge-on")
		# Inspect the crowns against the soil. Restore the original view for
		# the paired on/off capture and leave the simulation at the same tick.
		if not output.is_empty():
			var verge_view := camera.global_transform
			var ui_mask := root.canvas_cull_mask
			root.canvas_cull_mask = 0
			for site: Vector3 in [Vector3(8.03, 0, -8.18), Vector3(12.36, 0, -8.09), Vector3(5.4, 0, -22.0)]:
				camera.global_position = site + Vector3(-0.13, 0.32, 0.0)
				camera.look_at(site)
				flight._airplane.root.get_node("GroundGearMotion").present_at(1.0)
				await _sample("crowns-%d" % roundi(site.x * 10.0))
			camera.look_at_from_position(Vector3(7.82, 0.14, -8.25), Vector3(8.03, 0.046, -8.17))
			flight._airplane.root.get_node("GroundGearMotion").present_at(1.0)
			await _sample("verge-profile")
			root.canvas_cull_mask = ui_mask
			camera.global_transform = verge_view
			flight._airplane.root.get_node("GroundGearMotion").present_at(1.0)
	var state: PackedFloat64Array = sim.state.duplicate()
	var config: Dictionary = app.display_preferences.config.duplicate(true)
	config.interactive_grass = "off"
	Detail.apply(self, config)
	_check("off releases layer without changing physics", not is_instance_valid(grass) and sim.state == state)
	# Let the incremental skyline continue after the transient field layer is freed.
	if inspect_verge:
		await _sample("verge-off")
		camera.global_transform = wheel_view
	await _sample(flight.aircraft_id + "-off")
	Detail.apply(self, app.display_preferences.config)


func _sample(label: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not output.is_empty():
		var path := output.path_join(label + ".png")
		_check(label, not FileAccess.file_exists(path) and root.get_texture().get_image().save_png(path) == OK)
