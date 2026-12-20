## VQ-02-SK2. Hold the same paint across out-of-order resource completions.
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
	print("skin quality: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)
