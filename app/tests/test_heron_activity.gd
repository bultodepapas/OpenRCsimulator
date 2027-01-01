## FLP-05. Hangar to a populated Club lake and back, using the real activity owner.
extends SceneTree

const AppRoot := preload("res://app_root.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const Heron := preload("res://vehicles/floatplane/heron.gd")
const ID := "heron-110-e6s"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var app := AppRoot.new()
	app.user_args = PackedStringArray()
	app.preferences_path = "user://test_heron_activity.cfg"
	app.update_check_url = "http://127.0.0.1:1/unavailable"
	root.add_child(app)
	await process_frame
	await process_frame
	var ok := await _launch(app)
	await UiDriver.new(self).close_app(app)
	print("Heron Hangar round trip ", "passed" if ok else "FAILED")
	var direct := await _direct_route()
	print("Heron direct route ", "passed" if direct else "FAILED")
	quit(0 if ok and direct else 1)


## The command-line route is for automation: English on every system, like the car and boat routes.
func _direct_route() -> bool:
	TranslationServer.set_locale("es")
	var app := AppRoot.new()
	app.user_args = PackedStringArray(["--vehicle=" + ID, "--physics-backend=gdscript_reference"])
	app.preferences_path = "user://test_heron_activity.cfg"
	root.add_child(app)
	for i in 30:
		await process_frame
		if app.ground_vehicle != null: break
	var ok := app.ground_vehicle is Heron and TranslationServer.get_locale() == "en"
	app.queue_free()
	await process_frame
	return ok


func _launch(app: AppRoot) -> bool:
	if app.home == null: return false
	var index: int = app.home._catalog_ids.find(ID)
	if index < 0: return false
	app.home._catalog_buttons[index].pressed.emit()
	await process_frame
	if app.home.activity_id != ID or app.home.fly_button.disabled: return false
	if not app.home.has_multiple_liveries(): return false
	app.home.livery_button.pressed.emit()
	var gallery := app.screens.get_screen("liveries")
	if gallery == null: return false
	for skin: String in ["kingfisher_27", "scarlet_skipper", "", "silver_wake_51"]:
		var index_in_picker: int = gallery.buttons.find_custom(func(button: Button) -> bool:
			return button.get_meta("livery_id") == skin)
		if index_in_picker < 0: return false
		gallery.buttons[index_in_picker].pressed.emit()
		if app.home.livery_id != skin: return false
	app.close_livery_picker()
	if app.home.livery_id != "silver_wake_51" or app.preferences.vehicle_skins.get(ID) != "silver_wake_51": return false
	app.controllers.enumerate_devices = func() -> Array: return [
		{id = 13, name = "Unconfigured USB", guid = "heron-raw", known = false},
		{id = 17, name = "Selected pad", guid = "heron-pad", known = true}]
	app.controllers.refresh()
	if not app.controllers.select_devices(17, -1): return false
	AppRoot.SceneDetail.set_preference("low")
	app.home.fly_button.pressed.emit()
	for i in 12:
		await process_frame
		if app.ground_vehicle != null: break
	var scene := app.ground_vehicle as Heron
	if scene == null or app.flight != null or app.home != null: return false
	if app.controllers.session != scene.session or scene.session.radio.device_id != 17: return false
	if not scene.startup_error.is_empty() or scene.variant != "e6s" or not scene.session.sim.paused: return false
	if scene._obstacles.get("proxies", []).is_empty() or scene._field_node.get_meta("lake_identity") != scene.session.lake_context().identity:
		return false
	# Presentation can project an observed taxi speed without changing the session.
	var model: Node3D = scene.visual.root
	if model.get_meta("vehicle_paint", "") != "silver_wake_51": return false
	var original := model.transform
	scene._update_wakes(0.1, Vector3.RIGHT * 2.0)
	if scene._wakes.size() != 2 or scene._blur == null: return false
	for trail in scene._wakes:
		if trail._trail == null or trail._trail.multimesh.visible_instance_count != 1: return false
	model.position.y += 5.0
	scene._update_wakes(2.1, Vector3.RIGHT * 20.0)
	for trail in scene._wakes:
		if trail._trail.visible: return false
	model.transform = original
	if scene.session.sim.tick != 0: return false
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	scene._unhandled_input(escape)
	for i in 12:
		await process_frame
		if app.home != null: break
	return app.ground_vehicle == null and app.home != null and app.home.activity_id == ID \
			and app.home.livery_id == "silver_wake_51" \
			and app.controllers.session == null and app.controllers.registry.selected_device_id("flight") == 17
