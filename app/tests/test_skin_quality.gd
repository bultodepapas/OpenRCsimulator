## VQ-02-SK2/SK4. Hold the same paint across delayed loads and a round trip through Drive.
extends SceneTree

const SkinQuality := preload("res://render/skin_quality.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const HomeScene := preload("res://ui/home_scene.gd")
const Workshop := preload("res://ui/workshop_preview.gd")
const TRUCK := "mt8-bisonte"
const PAINT := "azul_glaciar"

class DelayedResources:
	extends Node
	var callbacks: Array[Callable] = []
	func request_vehicle(_id: String, _paint: String, callback: Callable) -> void:
		callbacks.append(callback)
	func cancel_for(_owner: Object, _release := true) -> void:
		pass # A canceled completion can still arrive.

var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", label)


func _select(mode: String) -> void:
	SkinQuality.mode = mode
	SkinQuality.apply(self)


func _wait_request(resources: DelayedResources) -> Callable:
	for frame in 8:
		await process_frame
		if not resources.callbacks.is_empty():
			var completion: Callable = resources.callbacks.pop_front()
			await process_frame
			return completion
	_check("missing preview request", false)
	return func(_ok: bool) -> void: pass


func _run() -> void:
	for level: String in ["low", "medium", "high", "extreme"]:
		_check("scene mapping " + level, SkinQuality.resolve("scene", level) == ("high" if level == "extreme" else level))
		for choice: String in SkinQuality.TIERS:
			_check("manual override " + choice, SkinQuality.resolve(choice, level) == choice)
	var original := SceneDetail.level()
	_select("medium")
	var parking := HomeScene.parking_enabled
	HomeScene.parking_enabled = false
	var resources := DelayedResources.new()
	root.add_child(resources)
	var home := HomeScene.new(TRUCK, HomeScene.FieldLoader.DEFAULT_PATH, {}, {}, {}, HomeScene.Landscapes.DEFAULT_ID, PAINT)
	home.preview_resources = resources
	root.add_child(home)
	var previous: Node3D = home.airplane.root
	_select("high")
	var stale := await _wait_request(resources)
	_select("low")
	var low := await _wait_request(resources)
	_check("the visible model survives admission", home.airplane.root == previous and previous.visible and home.preview_pending)
	low.call(true)
	var installed: Node3D = home.airplane.root
	_check("Low replaces the same appearance", installed != previous and home._shown_quality == "low/low"
		and home._shown_key == HomeScene._preview_key(TRUCK, PAINT) and home._preview_models.size() == 1
		and installed.get_meta("vehicle_paint", "") == PAINT and home.preview_state() == "ready")
	stale.call(true)
	_check("late High cannot publish", home.airplane.root == installed and not home.preview_pending)
	_select("high")
	var missing := await _wait_request(resources)
	missing.call(false)
	_check("failure preserves the last complete paint", home.airplane.root == installed and installed.visible
		and home.preview_state() == "failed")
	_select("low")
	_check("revert recovers the retained model", home.airplane.root == installed and home.preview_state() == "ready")
	root.remove_child(home)
	_select("high")
	root.add_child(home)
	var restored := await _wait_request(resources)
	restored.call(true)
	_check("reattached Home updates the finish", home.airplane.root != installed and home._shown_quality == "high/high"
		and home.requested_aircraft == TRUCK and home.requested_livery == PAINT)
	# Home retires through the same end-of-frame queue as its shadow and model.
	home.queue_free()
	await process_frame
	_check("the old model and Home are released", not is_instance_valid(installed) and not is_instance_valid(home))
	resources.free()
	var preview := Workshop.new()
	root.add_child(preview)
	preview.set_aircraft("jensen-das-ugly-stik-60", 1.2)
	var stik := preview._airplane_root
	_select("low")
	_check("Workshop rebuild keeps the draft scale", preview._airplane_root != stik and preview._skin_signature == "low/low"
		and is_equal_approx(preview._airplane_root.scale.x, 1.2))
	stik = preview._airplane_root
	_select("low")
	_check("duplicate preview leaves the model alone", preview._airplane_root == stik)
	_check("manual changes leave scene preference alone", SceneDetail.level() == original)
	preview.free()
	_select(SkinQuality.FOLLOW)
	await process_frame
	await process_frame
	HomeScene.parking_enabled = parking
	await _drive_round_trip()
	print("skin quality: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)


func _tire(model: Node3D) -> StandardMaterial3D:
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null: continue
		for index in node.mesh.get_surface_count():
			var mat := node.get_active_material(index) as StandardMaterial3D
			if mat != null and mat.resource_name == "MT8_Tire_Rubber": return mat
	return null


func _drive_round_trip() -> void:
	var app := preload("res://app_root.gd").new()
	var ui := preload("res://tests/ui_driver.gd").new(self)
	app.preferences_path = "user://test_skin_drive.cfg"
	for suffix in ["", ".display", ".controllers", ".legacy_rc"]:
		var path := ProjectSettings.globalize_path(app.preferences_path + suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	app.user_args = PackedStringArray()
	app.update_check_url = "http://127.0.0.1:1/unavailable"
	app.flight_loading_enabled = false
	# Use the real rig and paint builder on the practice course.
	app.ground_vehicle_factory = func() -> Node3D:
		var truck := preload("res://vehicles/ground/ground_scene.gd").new()
		truck.use_practice_fixture = true
		truck.enable_course_visual = false
		truck.enable_audio = false
		return truck
	root.add_child(app)
	await ui.settle()
	var config: Dictionary = app.display_preferences.config.duplicate(true)
	config.skin_quality = "high"
	app._apply_presentation(config)
	_check("select MT8", app.set_vehicle(TRUCK))
	app.set_livery(PAINT)
	var until := Time.get_ticks_msec() + 15000
	while app.home_scene.preview_pending and Time.get_ticks_msec() < until:
		await process_frame
	var shown := _tire(app.home_scene.airplane.root)
	_check("Home has High sidewall detail", shown != null and shown.normal_enabled and shown.normal_texture != null
		and app.home_scene._shown_quality == "high/high" and app.home_scene.airplane.get("livery") == PAINT)
	app.home.fly_button.pressed.emit()
	await ui.settle()
	var drive := app.ground_vehicle
	_check("Drive uses the Home paint", drive != null and drive.visual.skin == PAINT)
	if drive != null:
		var tire := _tire(drive.visual.root)
		_check("the installed truck carries the same sidewall", shown != null and tire != null
			and tire.normal_texture == shown.normal_texture and tire.albedo_texture == shown.albedo_texture)
		config.skin_quality = "low"
		app._apply_presentation(config)
		_check("a tier change preserves installed detail", tire != null and _tire(drive.visual.root) == tire and tire.normal_enabled)
		drive.handle_action("home")
		await ui.settle()
		_check("return restores the same paint at Low", app.home != null and app.home.livery_id == PAINT
			and app.home_scene._shown_quality == "low/low" and app.home_scene.airplane.get("livery") == PAINT)
		if app.home != null:
			var low := _tire(app.home_scene.airplane.root)
			_check("Low keeps sidewall lettering and removes only relief", low != null and tire != null
				and low.albedo_texture == tire.albedo_texture and not low.normal_enabled and low.normal_texture == null)
	await ui.close_app(app)
