## RCB: exercise the actual Hangar, Club field, water material and return path.
extends SceneTree

const Ui := preload("res://tests/ui_driver.gd")

# Like test_home_showcase, opt back into the normal interactive camera under --script.
class Shell extends "res://app_root.gd":
	func _connect_home_preview(scene: Node3D) -> void:
		super._connect_home_preview(scene)
		scene.showcase = HomeScene.Showcase.new()


const Bench := preload("res://ui/home_workbench.gd")

const PAINT := "laton_remachado"
const WOOD := "caoba_nautica"

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL " + description)


func _key(ride: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	ride._unhandled_input(event)


func _water(ride: Node, waves: bool) -> void:
	var lake: Dictionary = ride.session.lake
	_check(ride.waves == waves and lake.waves.is_empty() != waves, "requested lake condition")
	_check(ride._field_node.get_meta("lake_identity") == lake.identity, "Club lake identity")
	var materials: Array = ride._field_node.get_node("Lake/LakePlants").get_meta("floating_materials")
	_check(not materials.is_empty(), "floating plants present")
	for material: ShaderMaterial in materials:
		_check(material.get_shader_parameter("wave_count") == lake.waves.size(), "plants follow water")
	_check(ride._water.get_shader_parameter("wave_count") == lake.waves.size(), "visible waves match simulation")
	var gain := float(ride._water.get_shader_parameter("ripple_gain"))
	if ride.enable_effects and ride.visual.spray_enabled:
		_check(is_equal_approx(gain, 1.0 if waves else 0.28)
			and ride._water.get_shader_parameter("ripple_slopes") is Texture2D, "ripple band follows condition")
	else:
		_check(gain == 0.0, "no fine wave samples on Low or with effects off")


func _run() -> void:
	var app := Shell.new()
	app.user_args = PackedStringArray()
	app.update_check_url = "http://127.0.0.1:1/unavailable"
	app.preferences_path = "user://test_boat_home_%d.cfg" % OS.get_process_id()
	app.flight_loading_enabled = true
	if DisplayServer.get_name() == "headless":
		app.window_focus_probe = func() -> bool: return true
	root.add_child(app)
	for frame in 600:
		await process_frame
		if app.home != null and app.screens.is_top("home"):
			break
	var menu: Control = app.home
	menu._page_buttons[1].pressed.emit()
	await process_frame
	menu.set_hangar_filter("boat")
	var index: int = menu._catalog_ids.find(Shell.VehicleRoster.BOAT_ID)
	_check(index >= 0 and menu._catalog_buttons[index].is_visible_in_tree(), "boat in filtered catalog")
	menu._catalog_buttons[index].pressed.emit()
	await process_frame
	_check(not menu._detail_technical_heading.visible and not menu._detail_note_label.text.is_empty(),
		"single boat status note")
	_check(menu.livery_button.is_visible_in_tree(), "paint gallery offered for Sprint")
	menu.livery_button.pressed.emit()
	await process_frame
	var picker := app.screens.top()
	_check(app.screens.is_top("liveries"), "paint picker opens")
	if app.screens.is_top("liveries"):
		picker.buttons[0].pressed.emit()
		_check(menu.livery_id.is_empty(), "original paint still selectable")
		for wanted in ["marea_electrica", PAINT]:
			for button: Button in picker.buttons:
				if button.get_meta("livery_id") == wanted:
					button.pressed.emit()
			_check(menu.livery_id == wanted, "select " + wanted)
		picker.favorite_button.pressed.emit()
		_check(app.preferences.paint_favorites.get(Shell.VehicleRoster.BOAT_ID) == PAINT,
			"favorite stores the boat paint ID")
		picker.cancel_button.pressed.emit()
		await process_frame
	_check(menu.livery_id == PAINT, "chosen finish on Home")
	var scene: Node = app.home_scene
	for frame in 600:
		if scene.airplane.get("aircraft_id") == Shell.VehicleRoster.BOAT_ID \
				and scene.airplane.get("livery") == PAINT and not scene.presentation_pending:
			break
		await process_frame
	_check(scene.airplane.root.get_meta("vehicle_paint", "") == PAINT, "painted boat on the bench")
	var table := scene.get_node_or_null("PitTable") as Bench
	var feet := (scene.airplane.root as Node3D).find_children("foot_*", "Node3D", true, false)
	_check(table != null and table.visible and feet.size() == 4, "boat stands on the pit table")
	if table != null:
		for foot: Node3D in feet:
			var point := table.to_local(foot.global_position)
			_check(absf(point.y - Bench.HEIGHT) < 0.0001 and absf(point.x) < table.deck_size.x/2
				and absf(point.z) < table.deck_size.y/2, "cradle foot within the tabletop")
	menu._page_buttons[0].pressed.emit()
	var field: String = menu.landscape_id
	menu.start_button.pressed.emit()
	_check(menu.boat_waves and not menu.fly_button.disabled, "waves launch available")
	menu.fly_button.pressed.emit()
	for frame in 3600:
		await process_frame
		if app.ground_vehicle != null and not app._loading_active:
			break
	var ride: Node = app.ground_vehicle
	_check(ride != null and app.flight == null, "exclusive boat activity")
	if ride != null:
		_check(ride.visual.find_child("saddles", true, false) == null, "cradle stays ashore")
		_check(ride.visual.get_meta("vehicle_paint", "") == PAINT, "launch keeps selected paint")
		_check(ride.startup_error.is_empty() and not ride.session.armed, "disarmed on arrival")
		_water(ride, true)
		var draws: int = app.last_flight_loading.get("draw_warmup", {}).get("draws", 0)
		print("Boat covered draws ", draws)
		if DisplayServer.get_name() != "headless":
			_check(draws > 0 and ride.visual._blur != null, "covered propeller warmup")
		_check(ride.visual._trail == null or not ride.visual._trail.visible, "no startup wake")
		_key(ride, KEY_K)
		_water(ride, false)
		_key(ride, KEY_K)
		_water(ride, true)
		_key(ride, KEY_ESCAPE)
		for frame in 600:
			await process_frame
			if app.home != null and app.screens.is_top("home"):
				break
		_check(app.ground_vehicle == null and app.home != null and app.home.boat_waves and app.home.livery_id == PAINT
			and app.home.selected_id() == Shell.VehicleRoster.BOAT_ID and app.home.landscape_id == field,
			"return retains boat setup and aircraft field")
	for id: String in [Shell.VehicleRoster.Manta.ELECTRIC, Shell.VehicleRoster.Manta.NITRO]:
		menu = app.home
		menu._page_buttons[1].pressed.emit()
		await process_frame
		menu.set_hangar_filter("boat")
		index = menu._catalog_ids.find(id)
		menu._catalog_buttons[index].pressed.emit()
		await process_frame
		for frame in 600:
			if app.home_scene.airplane.get("aircraft_id") == id and not app.home_scene.presentation_pending:
				break
			await process_frame
		var electric := id == Shell.VehicleRoster.Manta.ELECTRIC
		_check(app.home_scene.airplane.get("aircraft_id") == id and menu.livery_button.visible == electric,
				id + " offers only its own finishes")
		if electric:
			menu.livery_button.pressed.emit()
			await process_frame
			if app.screens.is_top("liveries"):
				var gallery := app.screens.top()
				for button: Button in gallery.buttons:
					if button.get_meta("livery_id") == WOOD:
						button.pressed.emit()
				gallery.favorite_button.pressed.emit()
				gallery.cancel_button.pressed.emit()
				await process_frame
			_check(menu.livery_id == WOOD and app.preferences.paint_favorites.get(id) == WOOD
					and app.preferences.paint_favorites.get(Shell.VehicleRoster.BOAT_ID) == PAINT,
					"separate favorites for electric Manta and Sprint")
			for frame in 600:
				if app.home_scene.airplane.get("livery") == WOOD and not app.home_scene.presentation_pending:
					break
				await process_frame
			_check(app.home_scene.airplane.root.get_meta("vehicle_paint", "") == WOOD, "varnished Manta on the bench")
		menu._page_buttons[0].pressed.emit()
		_check(menu.boat_energy_button.is_visible_in_tree(), id + " energy choice")
		menu.boat_energy_button.pressed.emit()
		menu.fly_button.pressed.emit()
		for frame in 3600:
			await process_frame
			if app.ground_vehicle != null and not app._loading_active:
				break
		ride = app.ground_vehicle
		_check(ride != null and ride.vehicle_id == id and ride.session.spec.option == 1 \
				and ride.visual.vehicle_id == id and ride.session.sim.model.identity.vehicle == id,
				id + " launches selected propulsion and supply")
		if ride == null:
			break
		_check(ride.visual.get_meta("vehicle_paint", "") == (WOOD if electric else ""),
				id + " launches with the correct finish")
		_water(ride, true)
		_key(ride, KEY_E)
		_check(ride.session.course.lap_target == 30 and not ride.session.armed, "fresh endurance start")
		_key(ride, KEY_ESCAPE)
		for frame in 600:
			await process_frame
			if app.home != null and app.screens.is_top("home"):
				break
		_check(app.home.selected_id() == id and app.home.boat_energy_option() == 1, id + " keeps pit choice")
		if electric:
			_check(app.home.livery_id == WOOD, "return retains Manta paint")
	await Ui.new(self).close_app(app)
	print("Boat Home failures ", failures)
	quit(int(failures > 0))
