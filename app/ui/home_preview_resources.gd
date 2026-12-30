# UI-05: selected-resource loading. Owned by AppRoot, so departing Home cannot
# abandon an engine request. Nodes, validation and GPU presentation stay on main.
extends Node

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const A10Visual := preload("res://aircraft/a10_visual.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const HX700 := preload("res://aircraft/hx700_model.gd")
const VehiclePreview := preload("res://ui/home_vehicle_preview.gd")
const CustomSkin := preload("res://aircraft/custom_skin.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const ModelOverlay := preload("res://aircraft/model_overlay_registry.gd")
const NativeTextureScene := preload("res://ui/home_native_texture_scene.gd")
const Dependencies := preload("res://ui/home_preview_dependencies.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const RESOURCE_LIMIT := 2
const BURST_MSEC := 140
var _active_path := ""
var _active_callback := Callable()
var _queued_path := ""
var _queued_callback := Callable()
var _resources: Dictionary = {}
var _order: Array[String] = []
var _admissions_paused := false
var _demand_serial := 0
var _dependencies := Dependencies.new()
var _vehicle_callback := Callable()
var _last_miss := ""
var _last_miss_msec := -BURST_MSEC
var _build_due_msec := 0
var _build_waiting := false

func _init() -> void:
	set_process(false)

## Only a loading hint. The normal builder still checks all provenance and data.
## `livery` names a non-default paint scheme (F4U-16); its own GLB is preloaded instead of the default asset.
static func path_for(id: String, livery := "", common_only := false) -> String:
	if VehiclePreview.handles(id): # UI-39: RC cars, FPV quad and RC blimp (livery = the blimp skin)
		var scene := VehiclePreview.resource_path(id, livery)
		if common_only and Roster.family(id) == Roster.AIRSHIP:
			for choice: Dictionary in Roster.skin_choices(id):
				if VehiclePreview.resource_path(id, str(choice.id)) != scene:
					return ""
		return scene
	if Catalog.is_rotorcraft(id):
		return HX700.SCENE_PATH if id == "xcell-60-research" else ""
	var family := Catalog.visual_family(id)
	if family.is_empty(): return ""
	var manifest_path := (ModelOverlay.DIRECTORY + "/" if family in ModelOverlay.FAMILIES else "res://data/aircraft_models/") + family + ".json"
	if not FileAccess.file_exists(manifest_path): return ""
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(manifest_path)) != OK: return ""
	var parsed: Variant = parser.data
	if not parsed is Dictionary: return ""
	var asset: Variant = parsed.get("asset", {})
	if not asset is Dictionary or asset.get("kind") != "imported_glb": return ""
	var path: String = str(asset.get("path", ""))
	if common_only:
		for record: Variant in parsed.get("liveries", []):
			if record is Dictionary and record.get("path", "") != path:
				return ""
	# A livery GLB replaces the default asset; custom paint and stock paints (VehiclePaint) repaint it instead.
	if not livery.is_empty() and not CustomSkin.is_custom_id(livery) and not VehiclePaint.contains(family, livery):
		path = ""
		for record: Variant in parsed.get("liveries", []):
			if record is Dictionary and record.get("id") == livery: path = str(record.get("path", ""))
	return path if path == path.simplify_path() and path.begins_with("res://assets/aircraft/") and path.ends_with(".glb") else ""

static func home_path_for(id: String, paint := "", common_only := false) -> String:
	return NativeTextureScene.preferred(path_for(id, paint, common_only))


## The procedural Stik has no airframe scene, but its builder loads the same
## engine for the attachment points and the assembly. Keep it alive across both.
static func startup_path_for(id: String, source: String) -> String:
	if source.is_empty() and Catalog.visual_family(id) == Catalog.DEFAULT_ID:
		return preload("res://aircraft/ugly_stik_equipment.gd").ENGINE_SCENE_PATH
	return NativeTextureScene.preferred(source)


## Predict only immutable stock inputs. An unknown paint may use a GLB only when
## every appearance shares that asset. No custom inventory or selection history is read.
func warm_vehicle(id: String, paint: String, completed: Callable, paint_known := true, idle := false, part: StringName = &"all") -> bool:
	if not completed.is_valid() or not Roster.has(id) or _admissions_paused or not _active_path.is_empty() \
			or not _vehicle_callback.is_null() or not _queued_callback.is_null():
		return false
	var paths := PackedStringArray()
	if part != &"scene":
		paths = _paint_resources(id, paint, paint_known)
	var scene := "" if part == &"maps" else home_path_for(id, paint if paint_known else "", not paint_known)
	if not scene.is_empty():
		paths.append_array(VehiclePreview.extra_scene_paths(id, paint, not paint_known))
	if not scene.is_empty() and not _resources.has(scene):
		paths.insert(0, scene)
	if paths.is_empty() and scene.is_empty() and (idle or not paint_known):
		return false
	_dependencies.begin(paths, completed, false, idle)
	set_process(is_busy())
	return true


func trim_warm(suspended := false) -> void:
	if suspended:
		_dependencies.suspend()
	elif not _dependencies.busy() and _dependencies.stats().retained_items > 0:
		_dependencies.trim()


func warm_stats() -> Dictionary:
	return _dependencies.stats()


func cancel_warm(release := false) -> void:
	_dependencies.cancel_warm(release)
	if release:
		for path: String in _order.duplicate():
			if path.begins_with(NativeTextureScene.ROOT):
				_resources.erase(path)
				_order.erase(path)
	set_process(is_busy())


static func _paint_family(id: String) -> String:
	return Catalog.visual_family(id) if not VehiclePreview.handles(id) else id


static func _paint_resources(id: String, paint: String, paint_known: bool) -> PackedStringArray:
	var family := _paint_family(id)
	var paths := VehiclePaint.resource_paths(family, paint) if paint_known else VehiclePaint.common_resource_paths(family)
	if family == A10Visual.FAMILY:
		paths.append_array(A10Visual.resources(SkinQuality.level()))
	return paths


## Optional paint inputs may fall back to the normal builder. Its validation and
## the selected model scene alone decide whether a preview can be published.
func request_vehicle(id: String, paint: String, callback: Callable) -> void:
	_dependencies.clear()
	# A fast sequence of different uncached vehicles can spend hundreds of
	# milliseconds instantiating a model that never gets a draw. Start its I/O
	# immediately, but give the next arrow a chance to supersede the build.
	var now := Time.get_ticks_msec()
	var rapid := id != _last_miss and now - _last_miss_msec < BURST_MSEC
	_build_due_msec = now + BURST_MSEC if rapid else now
	_last_miss_msec = now
	_last_miss = id
	_build_waiting = false
	_vehicle_callback = callback
	var source := path_for(id, paint)
	var path := NativeTextureScene.preferred(source)
	_request_scene(path, _vehicle_scene_ready.bind(id, paint, source, path))


## A compatible model is already on show. Keep the normal admission gate and
## cancellation owner, but skip scene loading and the cold-build burst delay.
func request_repaint(id: String, paint: String, callback: Callable) -> void:
	_dependencies.clear()
	_build_due_msec = 0
	_build_waiting = false
	_vehicle_callback = callback
	_request_scene("", _vehicle_scene_ready.bind(id, paint, "", ""))


func _vehicle_scene_ready(ok: bool, id: String, paint: String, source: String, requested_path: String) -> void:
	if not ok and _vehicle_callback.is_valid() and requested_path != source:
		NativeTextureScene.discard(source)
		_request_scene(source, _vehicle_scene_ready.bind(id, paint, source, source))
		return
	if not _vehicle_callback.is_valid() or not ok:
		_finish_vehicle(ok)
		return
	var paths := _paint_resources(id, paint, true)
	if not source.is_empty():
		paths.append_array(VehiclePreview.extra_scene_paths(id, paint))
	_dependencies.begin(paths, _paint_ready, true)
	set_process(is_busy())


func _paint_ready(_all_retained: bool) -> void:
	if Time.get_ticks_msec() < _build_due_msec:
		_build_waiting = true
		return
	_finish_vehicle(true)


func _finish_vehicle(ok: bool) -> void:
	_build_waiting = false
	var callback := _vehicle_callback
	_vehicle_callback = Callable()
	if callback.is_valid():
		callback.call(ok)


func request(path: String, callback: Callable) -> void:
	_build_waiting = false
	_vehicle_callback = Callable()
	_dependencies.clear()
	_request_scene(path, callback)


func _request_scene(path: String, callback: Callable) -> void:
	_demand_serial += 1
	# Every new intent supersedes callbacks, including a cache hit or procedural model.
	_active_callback = Callable()
	_queued_callback = Callable()
	_queued_path = ""
	if _admissions_paused:
		_queued_path = path
		_queued_callback = callback
		return
	var predicted := _dependencies.take_scene(path)
	if predicted != null:
		retain_loaded(path, predicted)
	if path.is_empty() or _resources.has(path):
		if _resources.has(path):
			_order.erase(path)
			_order.append(path)
		if callback.is_valid(): callback.call(true)
	elif path == _active_path:
		_active_callback = callback
	elif not _active_path.is_empty():
		_queued_path = path
		_queued_callback = callback
	else:
		_start(path, callback)

## Reuse only this broker's bounded ownership; do not extend a separate scene cache.
func retained(path: String) -> PackedScene:
	if not _resources.has(path):
		return null
	_order.erase(path)
	_order.append(path)
	return _resources[path] as PackedScene

## Flight admission only waits for work issued by a foreground selection. Optional
## tokens keep their own poll/drain lifetime and cannot hold a real Fly request.
func foreground_busy() -> bool:
	return not _active_path.is_empty() or not _vehicle_callback.is_null() or not _queued_callback.is_null()


## Includes obsolete active work: a cached/procedural intent can complete before it drains.
func is_busy() -> bool:
	return _build_waiting or not _active_path.is_empty() or _dependencies.busy()

## Scene preparation starts only when idle. Gate even cache/procedural callbacks:
## those callbacks construct previews and may synchronously load shared resources.
func set_admissions_paused(paused: bool) -> void:
	_admissions_paused = paused
	if paused:
		cancel_warm()
		return
	var path := _queued_path
	var callback := _queued_callback
	discard_queued_request()
	if callback.is_valid():
		_request_scene(path, callback)

func discard_queued_request() -> void:
	_queued_path = ""
	_queued_callback = Callable()

func _start(path: String, callback: Callable) -> void:
	var error := OK if _dependencies.take_token(path) else ResourceLoader.load_threaded_request(path, "PackedScene", false)
	if error != OK:
		if callback.is_valid(): callback.call(false)
		return
	_active_path = path
	_active_callback = callback
	set_process(true)

## A main-thread scene load uses the same bounded ownership as background model loads.
func retain_loaded(path: String, resource: PackedScene) -> void:
	if resource == null: return
	_resources[path] = resource
	_order.erase(path)
	_order.append(path)
	while _order.size() > RESOURCE_LIMIT:
		_resources.erase(_order.pop_front())

func _process(_delta: float) -> void:
	_poll_scene()
	_dependencies.poll()
	if _build_waiting and not _admissions_paused and Time.get_ticks_msec() >= _build_due_msec:
		_finish_vehicle(true)
	set_process(is_busy())


func _poll_scene() -> void:
	if _active_path.is_empty():
		return
	var status := ResourceLoader.load_threaded_get_status(_active_path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
	var path := _active_path
	var callback := _active_callback
	_active_path = ""
	_active_callback = Callable()
	var resource: Resource
	if status == ResourceLoader.THREAD_LOAD_LOADED or status == ResourceLoader.THREAD_LOAD_FAILED:
		resource = ResourceLoader.load_threaded_get(path)
	var ok := resource is PackedScene
	# Obsolete completions are drained, not retained or applied.
	if ok and callback.is_valid():
		retain_loaded(path, resource)
	var delivered_serial := _demand_serial
	var next_path := _queued_path
	var next_callback := _queued_callback
	_queued_path = ""
	_queued_callback = Callable()
	if callback.is_valid(): callback.call(ok)
	if delivered_serial == _demand_serial and next_callback.is_valid():
		_request_scene(next_path, next_callback)

func cancel_for(owner: Object, release_resources := true) -> void:
	if _vehicle_callback.get_object_id() == owner.get_instance_id():
		_build_waiting = false
		_vehicle_callback = Callable()
		_dependencies.clear(release_resources)
		# The scene stage belongs to this broker on behalf of that same owner.
		if _active_callback.get_object_id() == get_instance_id(): _active_callback = Callable()
		if _queued_callback.get_object_id() == get_instance_id(): discard_queued_request()
	if _active_callback.get_object_id() == owner.get_instance_id(): _active_callback = Callable()
	if _queued_callback.get_object_id() == owner.get_instance_id():
		_queued_callback = Callable()
		_queued_path = ""
	if release_resources:
		cancel_warm(true)
		_resources.clear()
		_order.clear()

func _exit_tree() -> void:
	_build_waiting = false
	_vehicle_callback = Callable()
	_dependencies.drain_on_exit()
	_active_callback = Callable()
	_queued_callback = Callable()
	# App shutdown only: ResourceLoader has no cancellation API. Drain ownership
	# before releasing the broker; ordinary Home replacement never waits here.
	if not _active_path.is_empty():
		ResourceLoader.load_threaded_get(_active_path)
	_active_path = ""
	_queued_path = ""
	_resources.clear()
	_order.clear()
