# UI-25-R3: orbit a stationary preview with the same world and model builders as flight.
# The shell supplies presentation time and visible controls. The world clock stays fixed.
extends Node3D

const UiTheme := preload("res://ui/ui_theme.gd")
const Spec := preload("res://spec.gd")
const Frames := preload("res://render/frames.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const LightingConfig = preload("res://environment/time_of_day_config.gd")
const TimeOfDayLighting = preload("res://render/time_of_day_lighting.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Shadow := preload("res://render/shadow.gd")
const ProjectedShadow := preload("res://render/projected_shadow.gd")
const FieldLoader = preload("res://data/field_loader.gd")
const RcTrackOption := preload("res://scenery/rc_track_option.gd")
const Landscapes = preload("res://landscapes/catalog.gd")
const World := preload("res://render/world/world.gd")
const HeliNightLights = preload("res://render/rotor/heli_night_lights.gd")
const LightingVfx := preload("res://render/lighting/lighting_vfx.gd")
const LampWash := preload("res://render/lighting/lamp_wash.gd")
const FieldError = preload("res://ui/field_error.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Preferences := preload("res://app_state/preferences.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Descriptor := preload("res://ui/home_preview_descriptor.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const AircraftDetail := preload("res://render/aircraft_detail.gd")
const Magnifier := preload("res://render/camera/magnifier.gd")
const Showcase := preload("res://ui/home_showcase.gd")
const Workbench := preload("res://ui/home_workbench.gd")
const BenchSignals := preload("res://ui/home_bench_signals.gd")
const LateScripts := preload("res://app_state/late_scripts.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const SunGlare := preload("res://render/landscape_upgrade/sun_glare.gd")
const Presentation := preload("res://ui/home_presentation.gd")
const PreviewGeometry := preload("res://ui/home_preview_geometry.gd")
const NativeTextureScene := preload("res://ui/home_native_texture_scene.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const VehiclePreview := preload("res://ui/home_vehicle_preview.gd") # UI-39: dedicated activities
const Conditions := preload("res://render/world/conditions.gd")
const HomeRenderBudget := preload("res://render/home_render_budget.gd") # VQ-07h I2
const Capacity := preload("res://ui/home_preview_capacity.gd") # UI-39-S2
const BuildCosts := preload("res://ui/home_preview_build_costs.gd") # UI-39-S3
const PreviewResources := preload("res://ui/home_preview_resources.gd")
const CustomSkin := preload("res://aircraft/custom_skin.gd")
const GeometryCache := preload("res://ui/home_preview_geometry_cache.gd") # UI-39-S6
const GEOMETRY_CACHE_META := &"_home_geometry_cache_key"

## Render-only parked presentation. Contact points come from the visual wheels/skids;
## the simulator's start state and aircraft configuration remain independent.
const PARKED_YAW_DEG := 80.0
const PROP_ANGLE := 0.6 # rad: a blade off the vertical reads better than a single line
## Fixed clock (s) for clouds and any time-based shader: a still picture.
const CLOCK := 37.0

var field: Dictionary = {}
var lighting_config: Dictionary = {}
var night_options: Dictionary = Preferences.NIGHT_DEFAULTS.duplicate(true)
var sky_config: Dictionary = SkyConfig.defaults()
var _lighting: Dictionary = {}
var field_errors: PackedStringArray = PackedStringArray()

# Bound retained geometry to the current Home. Every device keeps at least this many models, one of them
# visible; UI-39-S2 keeps more where memory allows (Capacity.limit()) and returns here under pressure.
const PREVIEW_MODEL_LIMIT := Capacity.BASE
const POSE_BUDGET_USEC := 2000
## UI-39-S4: allow about half a 60 Hz frame for a synchronous prediction.
## Unknown builds first get measured under the startup cover or on demand.
const QUICK_BUILD_USEC := 8_000
const IDLE_QUICK_MSEC := 250
const IDLE_BUILD_LIMIT_USEC := 3_000_000
var _preview_models: Dictionary = {}
var _preview_geometry: Dictionary = {}
var _preview_order: Array[String] = []
## UI-T2 (2026-11-28): the model on show outlives this scene. When the scene is freed (a flight, a rebuild) it parks
## that model, without its night kit, on a hidden, disabled shelf under the tree root, and the next Home adopts it for
## the same aircraft and livery instead of building it again. Returning Home spent 0.58–0.64 s of one frame on an M1
## in the builder and mesh analysis. Models and paints are res:// and custom skins are content-addressed, so they
## do not change while the app runs. One model is parked at most; any other is released. The parked model and its
## GPU meshes stay in memory through the flight that replaced Home.
const PREVIEW_SHELF := &"HomePreviewShelf"
## Tests of cold, per-instance caches turn parking off.
static var parking_enabled := true
static var _parked: Dictionary = {} # {key, model, geometry}, or empty
## UI-39-S5: where memory allows, more recently shown models also survive the flight, so returning Home does
## not build them again (Ugly Stik 0.5–0.6 s and P-51 0.4–0.5 s per build on a 5900X). Most recent last, up to
## Capacity.park_limit() models together with _parked. The shelf releases them under memory pressure.
static var _parked_extra: Dictionary = {} # key -> {model, geometry}
static var _parked_extra_order: Array[String] = []
const SHELF_CHECK_SEC := 1.0
static var _live_homes := 0 # scenes alive; a rebuild builds its successor first and must not park a duplicate
var _shown_key := ""
var _shown_quality := ""
var _requested_quality := ""
var _navigation: LightingVfx
var _navigation_kit: Node3D
var _bench_signals: BenchSignals
var _navigation_fade := -1.0
var showcase: Showcase
var _scene_mask := 0
var _inspection_model := 0
var _inspection_aircraft := ""
var _bench: Workbench
var _workbench_rt: RefCounted # render/ray_tracing/flight_session.gd, loaded for the first traced bench
var _workbench_quality := ""
var _traced_aircraft := false
var _showcase_area := Rect2(0.36, 0.15, 0.58, 0.70)
var _render_budget: HomeRenderBudget

signal preview_state_changed(id: String, state: String)
## Optional loading probe. Each event marks the start of a selection stage on the main thread.
signal preview_stage(generation: int, stage: String)
# Await a Home-owned signal so removing or freeing this scene cannot leave a
# coroutine connected to the longer-lived SceneTree.
signal _preview_frame
## UI-39-S7: emitted after a frame is drawn, and at each process step for windows that draw nothing.
signal _preview_drawn
var _drawn_serial := 0
var _exiting := false # _exit_tree still reports is_inside_tree()
var preview_resources: Node
var preview_geometry: Node
var idle_cap_eligible := Callable()
var presentation_pending := false
var _presentation_generation := 0
var _preview_failed := false
var _pending_presentation: Dictionary = {}
var _source_field_path := ""
var _source_field_hash := ""
var _source_landscape := ""
var _world: Dictionary = {}
var _preview_candidate: Node3D
signal presentation_refresh_failed
var preview_pending := false
var requested_aircraft := ""
## F4U-16: the requested preview's paint scheme; "" is the default paint (AirplaneBuilder.resolve_livery).
var requested_livery := ""
var _preview_generation := 0
## A suspended or detached Home retains its pending selection but has no active delivery.
var _active_preview_generation := -1

var airplane: Dictionary
var camera: Camera3D
var _shadow: MeshInstance3D
var _environment: Environment
var _presentation: Dictionary = {}
## UI-28-R5: construction inputs retained between a staged _init and build_world_staged/finish_construction.
var _staged_build: Dictionary = {}


## `aircraft`: the catalog ID to show (app_state/aircraft_catalog.gd); show_aircraft() swaps it in place.
## `staged` (UI-28-R5) validates only; the owner then awaits build_world_staged() and calls finish_construction().
func _init(aircraft := AirplaneBuilder.STIK_ID, field_path: String = FieldLoader.DEFAULT_PATH, selected_lighting: Dictionary = {}, selected_night_options: Dictionary = {}, selected_sky: Dictionary = {}, landscape_id: String = Landscapes.DEFAULT_ID, livery := "", staged := false) -> void:
	name = "HomeScene"
	add_to_group(SkinQuality.PREVIEWS)
	_live_homes += 1
	_source_field_path = field_path
	_source_landscape = landscape_id
	if not Landscapes.has(landscape_id):
		field_errors = PackedStringArray(["Unknown landscape: " + landscape_id])
		return
	var checked_light: Dictionary = LightingConfig.validate(LightingConfig.defaults() if selected_lighting.is_empty() else selected_lighting)
	if not checked_light.ok:
		field_errors = PackedStringArray(checked_light.errors)
		return
	lighting_config = checked_light.config.duplicate(true)
	var checked_night: Dictionary = Preferences.validate_night_options(
		Preferences.NIGHT_DEFAULTS if selected_night_options.is_empty() else selected_night_options
	)
	if not checked_night.get("ok", false):
		field_errors = PackedStringArray(checked_night.errors)
		return
	night_options = checked_night.options.duplicate(true)
	_lighting = TimeOfDayLighting.snapshot(lighting_config)
	var loaded_field: Dictionary = FieldLoader.load_from(field_path)
	field_errors = loaded_field.errors
	if not loaded_field.ok:
		return
	field = loaded_field.field
	_source_field_hash = FileAccess.get_sha256(field_path)
	var checked_sky: Dictionary = SkyConfig.validate(SkyConfig.defaults() if selected_sky.is_empty() else selected_sky)
	if not checked_sky.ok:
		field_errors = PackedStringArray(checked_sky.errors)
		return
	sky_config = checked_sky.config
	Atmosphere.configure_appearance(sky_config)
	var snapshot: Dictionary = _lighting if lighting_config.get("mode", "legacy") != "legacy" else {}
	var circuit := RcTrackOption.resolve(field, true) if landscape_id == Landscapes.DEFAULT_ID else {}
	_staged_build = {aircraft = aircraft, livery = livery, landscape = landscape_id, snapshot = snapshot, circuit = circuit}
	if staged:
		return
	var build_field := func() -> void: add_child(Landscapes.build(landscape_id, field, snapshot, circuit, true, true))
	_world = World.build(self, field, build_field, {}, snapshot, night_options)
	finish_construction()


## UI-28-R5: the same world in the flight's checkpointed stages, so a loading owner keeps drawing.
## `checkpoint(stage: String)` may await; returning anything but true cancels. The detached partial
## scene then stays unusable: the owner frees it. Call finish_construction() after success.
func build_world_staged(checkpoint: Callable) -> bool:
	if not field_errors.is_empty() or _staged_build.is_empty() or not _world.is_empty():
		return false
	var landscape_id: String = _staged_build.landscape
	var snapshot: Dictionary = _staged_build.snapshot
	Atmosphere.configure_appearance(sky_config) # nothing may have reconfigured the shared sky since _init
	var build_field := func() -> Dictionary:
		var node: Node3D = await Landscapes.build_staged(landscape_id, field, snapshot, checkpoint,
			_staged_build.circuit, true, true)
		if node == null:
			return {cancelled = true}
		add_child(node)
		return {cancelled = false, field_build_ms = float(node.get_meta("field_build_ms", 0.0))}
	var built: Dictionary = await World.build_staged(self, field, build_field, {}, snapshot, night_options, checkpoint)
	if built.get("cancelled", false):
		return false
	built.erase("cancelled") # the same shape as World.build()
	_world = built
	return true


## A returning daytime aircraft may need its first night kit in the parked pose.
## Keep drawing the loading surface during the fit. Never reuse the flight pose.
func finish_staged_construction(worker: Node, checkpoint: Callable) -> bool:
	finish_construction(true)
	if airplane.is_empty():
		return false
	var geometry: Dictionary = _preview_geometry[_shown_key]
	if not geometry.has("prepared_light_layout") and not geometry.has("light_layout") \
			and not airplane.has("vehicle") and not Catalog.is_rotorcraft(requested_aircraft) \
			and _needs_night_layout(lighting_config, Conditions.resolve()):
		var receipt: Dictionary = await worker.fit_staged(airplane.root, checkpoint)
		if receipt.get("cancelled", false):
			return false
		if not receipt.get("layout", {}).is_empty():
			geometry.light_layout = receipt.layout
	_refresh_shown_presentation()
	return true


## Shadow, aircraft and camera after the world exists.
func finish_construction(defer_presentation := false) -> void:
	if _staged_build.is_empty() or _world.is_empty():
		return
	var aircraft: String = _staged_build.aircraft
	var livery: String = _staged_build.livery
	_staged_build = {}
	_world.field = get_node_or_null("Field")
	_environment = _world.environment

	_shadow = Shadow.create(self, "auto", true) # The selected model can use the same depth pass as flight.
	requested_aircraft = aircraft
	requested_livery = livery
	_requested_quality = SkinQuality.signature()
	show_aircraft(aircraft, livery, defer_presentation)
	camera = Camera3D.new()
	_scene_mask = camera.cull_mask
	camera.set_meta(SunGlare.OPTICS_META, "lens")
	camera.near = Spec.CAMERA.near
	camera.far = Spec.CAMERA.far
	add_child(camera)
	camera.current = true


func _parking_position(lift: float) -> Vector3:
	for surface: Dictionary in field.surfaces:
		if surface.id == field.runway:
			# Ordinary fields consolidate the runway into ground. Other accepted
			# layouts retain a raised render plane; support the model on that plane.
			var rendered_surface := get_node_or_null(NodePath("Field/" + str(surface.id))) as Node3D
			var ground_height := rendered_surface.position.y if rendered_surface != null else 0.0
			return Vector3(float(surface.center_east) + minf(7.0, float(surface.length_east_west) * 0.07), lift + ground_height, -float(surface.center_north))
	return Vector3(float(field.pilot.east) + 7.0, lift, -float(field.pilot.north) - 15.0)


func _frame_aircraft() -> void:
	if not is_inside_tree() or camera == null or _presentation.is_empty(): return
	var landscape := get_node_or_null("Field")
	var azimuth := float(landscape.get_meta("home_view_azimuth_deg", 32.0)) if landscape != null else 32.0
	var minimum := 0.6 if airplane.has("vehicle") else 1.5
	var viewport := get_viewport().get_visible_rect().size
	if showcase == null:
		Presentation.fit(camera, airplane.root, _presentation.bounds, viewport, azimuth, 40.0, minimum)
	else:
		camera.fov = Showcase.FOV
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		if _bench != null and _bench.visible:
			# The orbit keeps the eye two near-plane distances above the deck, even for a 5 cm quad.
			# A quarter of the height puts that limit at the middle of a low model, which every shot looks down on.
			camera.near = clampf(_presentation.bounds.size.y * 0.25, 0.03, Spec.CAMERA.near)
			if _source_landscape == "club_field":
				azimuth = 101.0 # Look down the shelter row with the flight line beyond the wing.
			showcase.set_pit(Workbench.camera_area(_source_landscape), _bench.position.y + Workbench.HEIGHT)
		else:
			camera.near = Spec.CAMERA.near
			for surface: Dictionary in field.surfaces:
				if surface.id == field.runway:
					showcase.set_runway(surface, _parking_position(0.0).y)
					break
		showcase.bind(airplane.root.transform, _presentation.bounds, _source_landscape, azimuth, minimum)
		if not _pose_showcase(viewport):
			Presentation.fit(camera, airplane.root, _presentation.bounds, viewport, azimuth, Showcase.FOV, minimum)
		if _render_budget != null:
			_render_budget.view_changed()
	World.update(_environment, CLOCK, Vector3.ZERO, airplane.root.position, camera)
	refresh_aircraft_lighting()


func _ready() -> void:
	_ensure_shelf()
	if not field_errors.is_empty():
		FieldError.report(self, field_errors)
		return
	get_viewport().size_changed.connect(_frame_aircraft)
	_bind_club_shadows()
	if showcase != null and not _presentation.is_empty():
		_seat_preview()
		_refresh_shown_presentation()
	else:
		_frame_aircraft()
	# Lowers Home's 3D resolution only while Home misses the refresh; restores it when Home is covered or left.
	_render_budget = HomeRenderBudget.new()
	_render_budget.name = "HomeRenderBudget"
	_render_budget.idle_cap_eligible = idle_cap_eligible
	add_child(_render_budget)


func _bind_club_shadows() -> void:
	if not is_inside_tree() or _source_landscape != "club_field" or not is_instance_valid(_shadow):
		return
	var landscape := get_node_or_null("Field")
	if landscape != null and landscape.has_meta("shadow_field_policy"):
		landscape.get_meta("shadow_field_policy").bind_club_aircraft(_shadow)


func inspect_pointer(event: InputEvent) -> void:
	if camera == null or _render_budget == null or preview_pending or presentation_pending or _presentation.is_empty():
		showcase.cancel_drag()
		return
	showcase.pointer(camera, event)


func _pose_showcase(viewport: Vector2) -> bool:
	var was_isolated := showcase.isolated
	if not showcase.pose(camera, viewport, _showcase_area):
		if was_isolated and not showcase.isolated:
			# A reset can reject the cinematic pose on a very narrow layout.
			camera.cull_mask = _scene_mask
			Presentation.fit(camera, airplane.root, _presentation.bounds, viewport, showcase._opening, Showcase.FOV, showcase._floor)
			return true
		return false
	# A below-deck shot would otherwise show the underside of the table or terrain.
	# Reuse the aircraft-only layer on this Home model without another viewport.
	if showcase.isolated:
		var model: Node3D = airplane.root
		if _inspection_model != model.get_instance_id():
			Magnifier.tag(model)
			_inspection_model = model.get_instance_id()
		if not was_isolated:
			camera.cull_mask = Magnifier.LAYER
	elif was_isolated:
		camera.cull_mask = _scene_mask
	return true


func update_showcase(delta: float, travel: bool, area: Rect2) -> void:
	if camera == null or _render_budget == null or _presentation.is_empty():
		return
	if area.has_area() and area != _showcase_area:
		_showcase_area = area
		_render_budget.view_changed()
	var motion: RefCounted = airplane.get("paint_motion")
	if motion != null and not UiTheme.reduced_motion:
		motion.preview(delta)
	showcase.advance(delta, travel and not preview_pending and not presentation_pending and not _render_budget.hold_camera)
	if showcase.manual and showcase.moving:
		_render_budget.view_changed()
	_render_budget.camera_moving = showcase.moving
	if _pose_showcase(get_viewport().get_visible_rect().size):
		World.update_cloud_eye(camera)
		if is_instance_valid(_navigation_kit):
			_update_navigation(_navigation_kit)


func preview_cached(id: String, paint: String) -> bool:
	var key := _preview_key(id, paint)
	return _preview_models.has(key) or _parked_extra.has(key) or _parked.get("key", "") == key


## Procedural stock models have no scene for ResourceLoader to warm. Use vacant
## slots under the startup cover. Keeping these roots detached until selection
## also keeps their scripts, render callbacks and first draw out of startup.
func stage_startup_preview(id: String, paint: String, deadline_usec: int) -> bool:
	var cost := Descriptor.startup_cost_usec(id, paint)
	if cost <= 0:
		cost = BuildCosts.usec(id, paint) # UI-39-S3: measured on this device in an earlier session
	if cost <= 0 or deadline_usec - Time.get_ticks_usec() < 2 * cost + 250000:
		return false
	var memory := OS.get_memory_info()
	var available := int(memory.get("available", -1))
	if available < 0: available = int(memory.get("free", -1))
	# Two vacant cache slots each reserve at most MAX_STARTUP_BYTES. Keep
	# headroom beyond the charge, including the separate resource queue.
	if available < 1024 * 1024 * 1024 + Descriptor.MAX_STARTUP_BYTES:
		return false
	return _stage_detached(id, paint, deadline_usec)


func _stage_detached(id: String, paint: String, deadline_usec: int) -> bool:
	var key := _preview_key(id, paint)
	if _preview_models.size() >= Capacity.limit() or _preview_models.has(key) or preview_pending or presentation_pending:
		return false
	var before := OS.get_static_memory_usage()
	var started := Time.get_ticks_usec()
	var built := _build_model(id, paint)
	if built.is_empty(): return false
	var share := _shares_meshes(built)
	var source := _parked_inputs(id, built, paint, share, true)
	if Time.get_ticks_usec() >= deadline_usec or (_needs_night_layout(lighting_config, Conditions.resolve()) and not source.has("prepared_light_layout")):
		# Even a discarded build can disprove a cheap estimate.
		var elapsed := Time.get_ticks_usec() - started
		if elapsed > QUICK_BUILD_USEC:
			BuildCosts.record(id, paint, elapsed)
		built.root.free()
		return false
	var pose := _parked_pose(id, built, source)
	# The same parked shadow route as an interactive build of this appearance.
	var geometry := _parked_geometry(built, pose, source, share)
	BuildCosts.record(id, paint, Time.get_ticks_usec() - started)
	if OS.get_static_memory_usage() - before > 64 * 1024 * 1024 or Time.get_ticks_usec() >= deadline_usec:
		built.root.free()
		return false
	_preview_models[key] = built
	_preview_geometry[key] = geometry
	_preview_order.push_front(key)
	return true


## UI-39-S4: build a predicted stock appearance while Home is idle, so selecting it is a retained hit.
## Returns "built", "wait" (not idle long enough yet) or "skip". It never loads a file on this thread,
## never evicts a model to make room for a guess and stops under memory pressure. The build itself is
## one synchronous call, so waiting longer cannot make a slow build safe.
func stage_idle_preview(id: String, paint: String, idle_msec: int) -> String:
	var key := _preview_key(id, paint)
	if not is_inside_tree() or preview_cached(id, paint) or CustomSkin.is_custom_id(paint) \
			or _preview_models.size() >= Capacity.limit() or Capacity.pressure():
		return "skip"
	if preview_pending or presentation_pending:
		return "wait"
	var cost := BuildCosts.usec(id, paint)
	if cost <= 0 or cost > QUICK_BUILD_USEC:
		return "skip"
	if idle_msec < IDLE_QUICK_MSEC:
		return "wait"
	if not inputs_resident(id, paint):
		return "skip"
	return "built" if _stage_detached(id, paint, Time.get_ticks_usec() + IDLE_BUILD_LIMIT_USEC) else "skip"


## UI-39-S8: Godot compiles a 3D object's surface pipelines on the first frame it is in the scene tree,
## even when it is invisible (docs/tutorials/performance/pipeline_compilations, 4.8). A predicted model
## joins the tree hidden and disabled while Home is idle, so that work happens before it is selected.
## Startup-staged models stay detached under the cover and are warmed the same way afterwards.
## Returns whether a model was attached; one per call.
func warm_detached_preview() -> bool:
	if not is_inside_tree() or preview_pending or presentation_pending:
		return false
	for key: String in _preview_order:
		var root: Variant = (_preview_models[key] as Dictionary).get("root")
		if is_instance_valid(root) and (root as Node).get_parent() == null:
			if _drop_cold_prediction(key): return false
			var model := root as Node3D
			model.hide()
			model.process_mode = Node.PROCESS_MODE_DISABLED
			add_child(model)
			return true
	return false


## UI-39-S6: write one queued geometry record while Home is idle.
func flush_geometry_cache() -> bool:
	return is_inside_tree() and not preview_pending and GeometryCache.flush_one()


## Whether building this appearance would read no file: its scene and stock paint maps are loaded.
static func inputs_resident(id: String, paint: String) -> bool:
	var scene := PreviewResources.home_path_for(id, paint)
	if not scene.is_empty() and not ResourceLoader.has_cached(scene):
		return false
	for path in VehiclePreview.extra_scene_paths(id, paint):
		if not ResourceLoader.has_cached(path):
			return false
	for path: String in VehiclePaint.resource_paths(PreviewResources._paint_family(id), paint):
		if not ResourceLoader.has_cached(path):
			return false
	return true


func _drop_cold_prediction(key: String) -> bool:
	var model: Node3D = _preview_models[key].root
	if model.get_parent() != null or AircraftDetail.can_resume_cached(model): return false
	model.free()
	_preview_models.erase(key)
	_preview_geometry.erase(key)
	_preview_order.erase(key)
	return true


func _release_detached_previews() -> void:
	for key: String in _preview_models.keys():
		var model: Node = _preview_models[key].root
		if is_instance_valid(model) and model.get_parent() == null:
			model.free()
			_preview_models.erase(key)
			_preview_geometry.erase(key)
			_preview_order.erase(key)


## Shows `id` in the fixed pose, retaining recent models within the device budget.
## Flight still builds and validates independently.
## A non-default `livery` (F4U-16) is its own cached model.
func show_aircraft(id: String, livery := "", defer_presentation := false) -> bool:
	var key := _preview_key(id, livery)
	var retained := _has_preview(key)
	var started := Time.get_ticks_usec()
	var built: Dictionary = _preview_models[key] if retained else _build_model(id, livery)
	if built.is_empty():
		return false
	_stop_workbench_rt()
	if not airplane.is_empty():
		if showcase != null and showcase.manual and _inspection_aircraft != id:
			showcase.reset_view()
		if airplane.root != built.root:
			_release_navigation()
		airplane.root.hide()
		airplane.root.process_mode = Node.PROCESS_MODE_DISABLED
	airplane = built
	_inspection_aircraft = id
	var quality := SkinQuality.signature()
	var replacing_finish := not _shown_quality.is_empty() and _shown_quality != quality
	_shown_quality = quality
	_shown_key = key
	if not retained:
		_preview_models[key] = built
	if airplane.root.get_parent() == null:
		add_child(airplane.root)
	airplane.root.show()
	airplane.root.process_mode = Node.PROCESS_MODE_INHERIT
	_preview_order.erase(key)
	_preview_order.append(key)
	var rotorcraft: bool = Catalog.is_rotorcraft(id)
	if retained:
		_presentation = _preview_geometry[key].presentation
		_place_parked(id, built, _presentation)
	else:
		# Use the same collector and disk cache key on first Home and later visits.
		var share := _shares_meshes(built)
		var source := _parked_inputs(id, built, livery, share)
		_presentation = _parked_pose(id, built, source)
		_preview_geometry[key] = _parked_geometry(built, _presentation, source, share)
		BuildCosts.record(id, livery, Time.get_ticks_usec() - started)
	if is_inside_tree():
		_seat_preview()
	if airplane.root.has_signal("covering_changed"):
		var refresh := _refresh_covering_shadow.bind(airplane.root)
		if not airplane.root.is_connected("covering_changed", refresh):
			airplane.root.connect("covering_changed", refresh)
	_bind_preview_shadow()
	# Release the old shadow's shared mesh references before its source model.
	_evict_previews(1 if replacing_finish else -1)
	if not retained:
		if rotorcraft:
			HeliNightLights.attach(airplane)
	if not defer_presentation:
		_refresh_shown_presentation()
	return true


func _refresh_covering_shadow(model: Node3D) -> void:
	if airplane.get("root") == model and _preview_geometry.has(_shown_key):
		_stop_workbench_rt()
		_inspection_model = 0
		_bind_preview_shadow()
		_refresh_shown_presentation()


func _bind_preview_shadow() -> void:
	var model: Node3D = airplane.root
	var geometry: Dictionary = _preview_geometry[_shown_key]
	if model.has_meta("covering_shadow_dirty"):
		geometry.shape = PreviewGeometry.parked_shadow(model) if _shares_meshes(airplane) else ProjectedShadow.collect(model)
		model.remove_meta("covering_shadow_dirty")
	Shadow.bind_model(_shadow, model, geometry.shape)


## Least recently shown first, down to the device limit, or to the base limit under memory pressure.
## The model on show is always the most recent entry and is never evicted.
func _evict_previews(limit := -1) -> void:
	if limit < 0:
		limit = Capacity.retention_limit() if _preview_order.size() > PREVIEW_MODEL_LIMIT else Capacity.limit()
	while _preview_order.size() > maxi(1, limit):
		var evicted: String = _preview_order.pop_front()
		if evicted == _shown_key:
			_preview_order.append(evicted)
			continue
		var obsolete: Node3D = _preview_models[evicted].root
		_preview_models.erase(evicted)
		_preview_geometry.erase(evicted)
		if obsolete.get_parent() == self:
			remove_child(obsolete)
		obsolete.queue_free()


## Only models with worktop contacts move from the runway to the pit table.
func _seat_preview() -> void:
	if showcase == null or not _presentation.grounded or _presentation.contacts.is_empty() \
			or not Workbench.PITS.has(_source_landscape) or _source_field_path != Landscapes.entry(_source_landscape).field_path:
		if _bench != null:
			_bench.hide()
		return
	if _bench == null:
		_bench = Workbench.new(_source_landscape)
		add_child(_bench)
	var yaw := Frames.attitude_to_render(deg_to_rad(PARKED_YAW_DEG), 0.0, 0.0)
	var pit: Vector2 = Workbench.PITS[_source_landscape]
	_bench.place(airplane.root, _presentation, yaw, Vector3(pit.x, 0, pit.y))
	_light_table()


func _light_table() -> void:
	if _bench != null and _bench.visible:
		_bench.light_table(night_options, World.aircraft_sun_elevation(_lighting if lighting_config.get("mode", "legacy") != "legacy" else {}))


## One renderer owner for the displayed model, never the hidden preview cache.
## A denied attempt stays dormant until the model, screen or quality changes.
func sync_workbench_rt(quality: String, delta: float) -> void:
	var family: String = airplane.get("vehicle", "")
	if quality.is_empty() or _bench == null or not _bench.is_visible_in_tree() \
			or family not in ["", VehiclePreview.Roster.GLIDER, VehiclePreview.Roster.FLOATPLANE] \
			or showcase == null or showcase.isolated or not camera.is_current() or get_viewport() != get_tree().root \
			or get_viewport().use_xr or not ShadowSettings.native_enabled():
		_stop_workbench_rt()
		return
	if _workbench_quality != quality:
		_stop_workbench_rt()
		_workbench_rt = LateScripts.fetch("res://render/ray_tracing/flight_session.gd").new()
		_workbench_quality = quality
		_workbench_rt.start({"host": self, "vehicle": airplane, "camera": camera, "sun": _world.sun,
			"environment": _environment, "world_root": get_node_or_null("Field"), "workbench": _bench,
			"label": "Home " + _shown_key})
		if is_instance_valid(_workbench_rt.controller):
			var owner_environment: World.OwnedWorldEnvironment = _world.world_environment
			if owner_environment.stored_light.attach_workbench(owner_environment):
				_workbench_rt.controller.retiring.connect(owner_environment.stored_light.detach, CONNECT_ONE_SHOT)
			var sky := _lighting if lighting_config.get("mode", "legacy") != "legacy" else {}
			_bench.prepare_tracing(night_options, World.aircraft_sun_elevation(sky))
	var tracer: Node = _workbench_rt.poll_workbench()
	var traced: bool = is_instance_valid(tracer) and tracer.traces_workbench()
	_bench.set_traced(traced)
	_sync_bench_signals(traced, delta)
	var owned: bool = is_instance_valid(tracer) and tracer.owns_aircraft()
	if _traced_aircraft != owned:
		_traced_aircraft = owned
		_refresh_preview_shadow()


func _sync_bench_signals(traced: bool, delta: float) -> void:
	var live := traced and is_instance_valid(_navigation_kit) and _navigation_kit.is_visible_in_tree() \
		and BenchSignals.Policy.quality != "low"
	if _bench_signals != null and (not live or _bench_signals.kit != _navigation_kit):
		_bench_signals.restore()
		_bench_signals = null
		if is_instance_valid(_navigation_kit) and not _exiting:
			_update_navigation(_navigation_kit, true)
	if not live:
		return
	var newly_bound := _bench_signals == null
	if newly_bound:
		_bench_signals = BenchSignals.new(_navigation_kit)
	if _bench_signals.advance(delta) or newly_bound:
		_update_navigation(_navigation_kit, true)


func _stop_workbench_rt() -> void:
	if _workbench_rt == null:
		return
	_workbench_rt.retire()
	if is_instance_valid(_workbench_rt.controller):
		_workbench_rt.controller.queue_free()
	_workbench_rt = null
	_workbench_quality = ""
	_sync_bench_signals(false, 0.0)
	_bench.set_traced(false)
	if _traced_aircraft:
		_traced_aircraft = false
		if not _exiting:
			_refresh_preview_shadow()


func _refresh_preview_shadow() -> void:
	var model: Node3D = airplane.root
	var extent: Vector2 = _preview_geometry[_shown_key].extent
	var snapshot_lighting: bool = lighting_config.get("mode", "legacy") != "legacy"
	var celestial: float = Atmosphere.shadow_strength(_lighting) if snapshot_lighting else Atmosphere.shadow_strength() # FW-MOON-03
	var strength := Shadow.cue_strength("auto", celestial) # SA-09: the saved Vertical aid matches flight
	if _traced_aircraft and ShadowSettings.aircraft_cue() != "vertical":
		strength = 0.0
	_shadow.visible = strength > 0.0
	# SA-06: the same bounded planar direction as flight and the field cues, in fixed and flowing time.
	var direction: Vector3 = Atmosphere.shadow_direction(_lighting) if snapshot_lighting else Atmosphere.shadow_direction()
	Shadow.update(_shadow, model.basis, model.position, extent.x, extent.y, direction, strength * 0.65,
		"auto", NAN, _lighting if snapshot_lighting else {})
	if _bench != null:
		_bench.light(_shadow, direction, celestial)


## Time and sky changes affect the parked model and its bound shadow, even while a new paint is loading.
func _refresh_shown_presentation() -> void:
	_refresh_preview_shadow()
	if is_inside_tree() and camera != null:
		# On re-entry the model can refresh its covering before the camera
		# joins the tree. _enter_tree already schedules the final camera fit.
		if camera.is_inside_tree(): _frame_aircraft()
	else:
		refresh_aircraft_lighting()


## Aircraft come from their builder; UI-39 RC vehicles from their activity's visual (VehiclePreview).
static func _build_model(id: String, livery: String) -> Dictionary:
	return VehiclePreview.build(id, livery) if VehiclePreview.handles(id) else AirplaneBuilder.build(id, NAN, {}, livery, NativeTextureScene.build)


## Lower the live gear first. The cook and the runtime compare the same local pose.
## UI-39-S6: without a cooked record, a geometry stored by an earlier session for the same appearance and
## collector (`share`) is reused; otherwise the live result is queued for storage.
func _parked_inputs(id: String, built: Dictionary, paint := "", share := false, speculative := false) -> Dictionary:
	if not built.has("vehicle"):
		Presentation.extend_gear(built)
	var rotor := Catalog.is_rotorcraft(id)
	var source := Descriptor.lookup(id, paint, built, rotor)
	# Never hash checkout assets on an idle prediction. A package already
	# has its build receipt and needs no source reads.
	if source.is_empty() and (not speculative or GeometryCache.packaged()):
		var key := GeometryCache.key_for(id, paint, built, rotor, share)
		source = GeometryCache.lookup(key, built)
		if source.is_empty() and not key.is_empty():
			(built.root as Node).set_meta(GEOMETRY_CACHE_META, key)
	return source


func _parked_pose(id: String, built: Dictionary, source: Dictionary) -> Dictionary:
	var pose: Dictionary
	if source.has("presentation"):
		pose = source.presentation.duplicate()
	elif built.has("vehicle"):
		pose = VehiclePreview.prepare(built, Presentation.mesh_bounds(built.root, built.root))
	else:
		pose = Presentation.prepare(built, true)
	_place_parked(id, built, pose)
	return pose


func _place_parked(id: String, built: Dictionary, pose: Dictionary) -> void:
	var basis := Frames.attitude_to_render(deg_to_rad(PARKED_YAW_DEG), 0.0, 0.0) * (pose.alignment as Basis)
	built.root.transform = Transform3D(basis, _parking_position(pose.lift))
	if built.has("vehicle"):
		return
	if Catalog.is_rotorcraft(id):
		var pivot: Node3D = built.get("main_rotor_pivot")
		if pivot != null: pivot.rotation.z = PROP_ANGLE
	else:
		built.propeller.rotation.z = float(pose.get("propeller_angle", PROP_ANGLE))


func _parked_geometry(built: Dictionary, pose: Dictionary, source: Dictionary, share_meshes := false) -> Dictionary:
	if not source.is_empty():
		# Home may update its local lighting layout. Keep the cooked meshes immutable.
		var saved := source.duplicate()
		saved.presentation = pose
		return saved
	pose.bounds = Presentation.mesh_bounds(built.root, built.root)
	var root := built.root as Node
	var keep := root.has_meta(GEOMETRY_CACHE_META)
	var shape := PreviewGeometry.parked_shadow(built.root, keep) if share_meshes else ProjectedShadow.collect(built.root, -INF, Callable(), keep)
	var geometry := {presentation = pose, extent = Shadow.model_extent(built.root), shape = shape}
	if keep:
		GeometryCache.remember(str(root.get_meta(GEOMETRY_CACHE_META)), geometry)
		root.remove_meta(GEOMETRY_CACHE_META)
	return geometry


func refresh_aircraft_lighting() -> void:
	_light_table()
	if airplane.is_empty() or airplane.has("vehicle"): return # UI-39: aircraft navigation kits only
	var kit: Node3D = airplane.root.get_node_or_null("HelicopterNightKit")
	if kit != null:
		kit.update_visual(HeliNightLights.sun_elevation(_lighting, Atmosphere.state), World.Exposure.last)
	else:
		var geometry: Dictionary = _preview_geometry[_shown_key]
		var layout: Dictionary = geometry.get("light_layout", geometry.get("prepared_light_layout", {}))
		var layout_key := ""
		if geometry.has("prepared_light_layout") and not geometry.has("light_layout"):
			# Distinct geometry records may compute the exact same compact mounting
			# layout. Reuse its object across active paints after comparing all values.
			for cached: Dictionary in _preview_geometry.values():
				var assigned: Dictionary = cached.get("light_layout", {})
				if not assigned.is_empty() and assigned == layout:
					layout = assigned
					break
		if layout.is_empty() and airplane.root.get_node_or_null("NightKit") == null:
			layout_key = _light_layout_key(airplane)
			if not layout_key.is_empty():
				for cached: Dictionary in _preview_geometry.values():
					if cached.get("light_layout_key", "") == layout_key:
						layout = cached.get("light_layout", {})
						break
		kit = World.dress_aircraft(airplane.root, _lighting, layout)
		# A parked airplane keeps its landing beam off: a few centimetres away it burns a white patch on the table.
		if kit != null:
			for label: String in ["landing_light", "landing_light_right"]:
				var beam := kit.get_node_or_null(label) as SpotLight3D
				if beam != null: beam.visible = false
		if kit != null and kit != _navigation_kit and _inspection_model == airplane.root.get_instance_id():
			Magnifier.tag(kit)
		_navigation_kit = kit
		if is_inside_tree() and is_instance_valid(camera):
			_update_navigation(kit, true)
		if kit != null:
			geometry.light_layout = kit.get_meta("geometry_layout")
		if kit != null and not layout_key.is_empty():
			# Share only compact measurements, bounded by the existing three previews.
			geometry.light_layout_key = layout_key
			geometry.light_layout = kit.get_meta("geometry_layout")


## Imported liveries are validated against one generated airframe. Include the
## full manifest identity and every local pose (including propeller scale), so
## different aircraft revisions, equipment or articulation cannot share a layout.
## The world pose is irrelevant. Flight and unregistered models never use this cache.
static func _light_layout_key(model: Dictionary) -> String:
	var manifest: Dictionary = model.get("model_manifest", {})
	var identity: String = model.get("model_manifest_sha256", "")
	if identity.is_empty() or manifest.get("builder", {}).get("adapter", "") != "imported_glb" or manifest.get("liveries", []).size() < 2:
		return ""
	var model_root: Node3D = model.root
	var poses: Array = []
	for node: Node in model_root.find_children("*", "Node3D", true, false):
		if str(node.name) == "NightKit" or model_root.get_node_or_null("NightKit") != null and model_root.get_node("NightKit").is_ancestor_of(node):
			continue
		poses.append([str(model_root.get_path_to(node)), (node as Node3D).transform])
	# The presence of an authored landing seat determines whether a fallback is traced.
	poses.append((model_root.get_meta("light_anchors", {}) as Dictionary).has("landing"))
	return identity + ":" + var_to_bytes(poses).hex_encode().sha256_text()


func refresh_skin_quality() -> void:
	if camera == null or _requested_quality == SkinQuality.signature():
		return
	# Hold just the last working model until its replacement can be published.
	_evict_previews(1)
	if is_instance_valid(preview_geometry): preview_geometry.cancel_for(self)
	if is_instance_valid(preview_resources): preview_resources.cancel_for(self)
	request_aircraft(requested_aircraft, requested_livery)


## The card updates immediately. Cache misses allow a frame to present before
## starting resource preparation; only the most recent intent may build a model.
func request_aircraft(id: String, livery := "") -> void:
	var quality := SkinQuality.signature()
	if preview_pending and _active_preview_generation == _preview_generation and id == requested_aircraft \
			and livery == requested_livery and _requested_quality == quality:
		return
	_requested_quality = quality
	_preview_generation += 1
	requested_aircraft = id
	requested_livery = livery
	_preview_failed = false
	_discard_preview_candidate()
	if is_instance_valid(preview_resources): preview_resources.cancel_for(self, false)
	var key := _preview_key(id, livery)
	if _has_preview(key):
		_trace_preview_stage(_preview_generation, "retained_commit")
		preview_pending = false
		# A repeat or a reversal can already be on screen. Keep its bound shadow and camera.
		var model: Node3D = _preview_models[key].root
		if _shown_key != key or airplane.get("root") != model or model.get_parent() != self or not model.visible:
			_preview_failed = not show_aircraft(id, livery)
		_publish_preview_state()
		return
	preview_pending = true
	var generation := _preview_generation
	if is_inside_tree():
		_active_preview_generation = generation
	_trace_preview_stage(generation, "feedback_wait")
	preview_state_changed.emit(id, "loading")
	_prepare_preview(id, livery, generation)


func _trace_preview_stage(generation: int, stage: String) -> void:
	if preview_stage.has_connections():
		preview_stage.emit(generation, stage)


static func _preview_key(id: String, livery: String) -> String:
	var appearance := id if livery.is_empty() else id + "#" + livery
	var quality := SkinQuality.signature()
	# Keep the original key for the default builder profile.
	return appearance if quality == "scene/high" else quality + "/" + appearance


## Whether this scene holds a model for `key`, after adopting the one a freed Home parked for it.
func _has_preview(key: String) -> bool:
	if not _preview_models.has(key) and not _parked.is_empty():
		var parked := _parked
		_parked = {}
		var raw: Variant = parked.model.get("root")
		if is_instance_valid(raw) and parked.key == key:
			var root := raw as Node
			if root.get_parent() != null:
				root.get_parent().remove_child(root)
			_preview_models[key] = parked.model
			_preview_geometry[key] = parked.geometry
		elif is_instance_valid(raw):
			_parked = parked # a different selection: keep it for a later return to that aircraft
	if not _preview_models.has(key) and _parked_extra.has(key):
		var entry: Dictionary = _parked_extra[key]
		_parked_extra.erase(key)
		_parked_extra_order.erase(key)
		var raw: Variant = (entry.model as Dictionary).get("root")
		if is_instance_valid(raw):
			var root := raw as Node
			if root.get_parent() != null:
				root.get_parent().remove_child(root)
			_preview_models[key] = entry.model
			_preview_geometry[key] = entry.geometry
	return _preview_models.has(key) and not _drop_cold_prediction(key)


## The shelf exists before any Home is freed: adding a child to the root is not possible while the app tears the
## tree down. It releases the parked references when it leaves the tree, so no mesh outlives the renderer.
func _ensure_shelf() -> void:
	var loop := Engine.get_main_loop() as SceneTree
	if not parking_enabled or loop == null or loop.root == null or loop.root.has_node(NodePath(String(PREVIEW_SHELF))):
		return
	var shelf := Node3D.new()
	shelf.name = PREVIEW_SHELF
	shelf.visible = false
	shelf.process_mode = Node.PROCESS_MODE_DISABLED
	shelf.tree_exiting.connect(_release_parked)
	# UI-39-S5: also during a flight, memory pressure releases the extra parked models.
	var check := Timer.new()
	check.name = "PressureCheck"
	check.wait_time = SHELF_CHECK_SEC
	check.autostart = true
	check.process_mode = Node.PROCESS_MODE_ALWAYS
	check.timeout.connect(_release_extras_under_pressure)
	shelf.add_child(check)
	loop.root.add_child.call_deferred(shelf)


static func _release_parked() -> void:
	_parked = {}
	_parked_extra = {}
	_parked_extra_order = []


static func _release_extras_under_pressure() -> void:
	if not _parked_extra.is_empty() and Capacity.pressure():
		_trim_parked_extras(0)


## Oldest first. Freed at the end of the frame, like an evicted Home model.
static func _trim_parked_extras(limit: int) -> void:
	while _parked_extra_order.size() > maxi(0, limit):
		var key: String = _parked_extra_order.pop_front()
		var entry: Dictionary = _parked_extra.get(key, {})
		_parked_extra.erase(key)
		var raw: Variant = (entry.get("model", {}) as Dictionary).get("root")
		if is_instance_valid(raw):
			(raw as Node).queue_free()


## Parks the model on show for the next Home (see PREVIEW_SHELF), only into a shelf that is in the tree, and never
## while another Home is alive (a rebuild built its successor first).
func _park_shown_preview() -> void:
	var loop := Engine.get_main_loop() as SceneTree
	if not parking_enabled or _live_homes > 0 or _shown_key.is_empty() or not _preview_models.has(_shown_key) \
			or not _preview_geometry.has(_shown_key) or loop == null or loop.root == null:
		return
	var shelf := loop.root.get_node_or_null(NodePath(String(PREVIEW_SHELF))) as Node3D
	var raw: Variant = (_preview_models[_shown_key] as Dictionary).get("root")
	if shelf == null or not shelf.is_inside_tree() or shelf.is_queued_for_deletion() or not is_instance_valid(raw):
		return
	var model: Dictionary = _preview_models[_shown_key]
	if model.get("home_native_texture_scene", false): return
	var root := raw as Node3D
	# A fresh build carries no fixed-wing night kit; the next Home dresses the model for its own hour. The kit's
	# compact light layout stays with the geometry: it is model-local and equals a fresh trace, which costs about
	# 450 ms on an M1 when the next Home's hour needs the kit.
	var kit := root.get_node_or_null("NightKit")
	if kit != null:
		root.remove_child(kit)
		kit.free()
	var geometry: Dictionary = (_preview_geometry[_shown_key] as Dictionary).duplicate()
	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	shelf.add_child(root)
	_preview_models.erase(_shown_key)
	_preview_geometry.erase(_shown_key)
	var previous := _parked
	_parked = {key = _shown_key, model = model, geometry = geometry}
	if not previous.is_empty():
		var old: Variant = previous.model.get("root")
		if is_instance_valid(old) and Capacity.park_limit() > 1 and not _parked_extra.has(previous.key):
			_parked_extra[previous.key] = {model = previous.model, geometry = previous.geometry}
			_parked_extra_order.push_front(previous.key) # older than everything this Home parks
		elif is_instance_valid(old): (old as Node).queue_free()


## UI-39-S5: the other models this Home showed most recently follow the model on show onto the shelf.
func _park_recent_previews() -> void:
	var limit := Capacity.park_limit() - 1
	var loop := Engine.get_main_loop() as SceneTree
	if not parking_enabled or _live_homes > 0 or limit <= 0 or loop == null or loop.root == null:
		return
	var shelf := loop.root.get_node_or_null(NodePath(String(PREVIEW_SHELF))) as Node3D
	if shelf == null or not shelf.is_inside_tree() or shelf.is_queued_for_deletion() or Capacity.pressure():
		return
	var recent: Array[String] = []
	for index in range(_preview_order.size() - 1, -1, -1):
		var key: String = _preview_order[index]
		if recent.size() >= limit:
			break
		if key == _shown_key or not _preview_models.has(key) or not _preview_geometry.has(key) or _parked_extra.has(key):
			continue
		var model: Dictionary = _preview_models[key]
		var raw: Variant = model.get("root")
		if model.get("home_native_texture_scene", false) or not is_instance_valid(raw):
			continue
		var root := raw as Node3D
		var kit := root.get_node_or_null("NightKit")
		if kit != null:
			root.remove_child(kit)
			kit.free()
		if root.get_parent() != null:
			root.get_parent().remove_child(root)
		root.hide()
		root.process_mode = Node.PROCESS_MODE_INHERIT # the shelf itself is disabled
		shelf.add_child(root)
		_parked_extra[key] = {model = model, geometry = (_preview_geometry[key] as Dictionary).duplicate()}
		_preview_models.erase(key)
		_preview_geometry.erase(key)
		recent.push_front(key)
	_parked_extra_order.append_array(recent) # oldest of this Home first
	_trim_parked_extras(limit)


## Releases a parked preview (tests, and anything that needs every Home model freed now).
static func discard_parked_preview() -> void:
	for key: String in _parked_extra_order:
		var raw: Variant = (_parked_extra[key].model as Dictionary).get("root")
		if is_instance_valid(raw): (raw as Node).free()
	_parked_extra = {}
	_parked_extra_order = []
	var parked := _parked
	_parked = {}
	if not parked.is_empty():
		var raw: Variant = parked.model.get("root")
		if is_instance_valid(raw): (raw as Node).free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _preview_order.size() > PREVIEW_MODEL_LIMIT and Capacity.pressure():
		_evict_previews(PREVIEW_MODEL_LIMIT) # UI-39-S2: release extra models when memory is short
	if what == NOTIFICATION_PREDELETE:
		_live_homes -= 1
		_release_detached_previews()
		_park_shown_preview()
		_park_recent_previews()


func _prepare_preview(id: String, livery: String, generation: int) -> void:
	if not is_inside_tree(): return
	# Coalesce this frame's inputs, then let the resource loader work during the feedback draw.
	await _preview_frame
	if not _current_preview(id, livery, generation): return
	if is_instance_valid(preview_resources) and preview_resources.has_method("request_repaint"):
		var family := _repaint_family(id, livery)
		if not family.is_empty() and VehiclePaint.can_repaint(airplane.root, family, livery):
			_trace_preview_stage(generation, "resource_lookup")
			_trace_preview_stage(generation, "resource_wait")
			if _current_preview(id, livery, generation):
				preview_resources.request_repaint(id, livery, _repaint_ready.bind(id, livery, generation))
			return
	_request_model(id, livery, generation)


## Only a stock finish on the currently displayed base can inherit its parked geometry.
func _repaint_family(id: String, livery: String) -> String:
	if presentation_pending or airplane.get("aircraft_id", "") != id or Descriptor.built_is_custom(airplane):
		return ""
	if airplane.has("vehicle") and airplane.vehicle != VehiclePreview.Roster.GROUND:
		return ""
	var model: Node3D = airplane.root
	if _shown_key != _preview_key(id, str(model.get_meta("vehicle_paint", ""))) or not _preview_geometry.has(_shown_key):
		return ""
	if model.has_node("NightKit") or model.has_node("HelicopterNightKit") or _preview_models.has(_preview_key(id, livery)):
		return ""
	return id if airplane.has("vehicle") else Catalog.visual_family(id)


func _repaint_ready(ok: bool, id: String, livery: String, generation: int) -> void:
	if not _current_preview(id, livery, generation): return
	_trace_preview_stage(generation, "resource_ready")
	_trace_preview_stage(generation, "repaint")
	if not _current_preview(id, livery, generation): return
	var family := _repaint_family(id, livery)
	if not ok or family.is_empty() or not VehiclePaint.repaint_parked(airplane.root, family, livery):
		_request_model(id, livery, generation)
		return
	# Transfer the single owner. A return to the previous colour must never find a stale hit.
	_stop_workbench_rt()
	var key := _preview_key(id, livery)
	_preview_geometry[key] = _preview_geometry[_shown_key]
	_preview_geometry.erase(_shown_key)
	_preview_models.erase(_shown_key)
	_preview_models[key] = airplane
	_preview_order.erase(_shown_key)
	_preview_order.append(key)
	_shown_key = key
	if airplane.has("vehicle"): airplane.livery = livery
	_trace_preview_stage(generation, "repaint_commit")
	if _current_preview(id, livery, generation): _finish_preview(true)


func _request_model(id: String, livery: String, generation: int) -> void:
	if not _current_preview(id, livery, generation): return
	# Drop excess visits before loading another scene if headroom has shrunk.
	if _preview_order.size() > Capacity.MEDIUM:
		_evict_previews()
	if is_instance_valid(preview_resources):
		_trace_preview_stage(generation, "resource_lookup")
		var delivery := _admit_ready_preview.bind(id, livery, generation, Engine.get_process_frames())
		_trace_preview_stage(generation, "resource_wait")
		preview_resources.request_vehicle(id, livery, delivery)
	else:
		_admit_ready_preview(true, id, livery, generation, Engine.get_process_frames())


func _admit_ready_preview(ok: bool, id: String, livery: String, generation: int, admission_frame: int) -> void:
	if not _current_preview(id, livery, generation): return
	# Empty paths and retained resources complete inline. Only defer their expensive consumer, and only
	# until the selection's feedback frame has been drawn (UI-39-S7), not to the next process step.
	if ok and Engine.get_process_frames() == admission_frame:
		await _after_draw()
	_preview_resource_ready(ok, id, livery, generation)


func _current_preview(id: String, livery: String, generation: int) -> bool:
	return preview_pending and is_inside_tree() and not is_queued_for_deletion() and generation == _preview_generation \
		and id == requested_aircraft and livery == requested_livery and _requested_quality == SkinQuality.signature()


func _preview_resource_ready(ok: bool, id: String, livery: String, generation: int) -> void:
	if not _current_preview(id, livery, generation): return
	_trace_preview_stage(generation, "resource_ready")
	if not _current_preview(id, livery, generation): return
	if not ok:
		_finish_preview(false)
	elif not is_instance_valid(preview_geometry):
		_finish_preview(show_aircraft(id, livery))
	else:
		_build_requested_preview(id, livery, generation)


var retain_resources_on_exit := false


## Loading owns the next scene. Invalidate callbacks before they can block its first feedback frame.
func suspend_preview() -> void:
	_stop_workbench_rt()
	_release_detached_previews()
	_preview_generation += 1
	_presentation_generation += 1
	_discard_preview_candidate()
	if is_instance_valid(preview_geometry): preview_geometry.cancel_for(self)
	if is_instance_valid(preview_resources): preview_resources.cancel_for(self, false)


func resume_preview() -> void:
	refresh_skin_quality()
	if preview_pending: _resume_pending_preview.call_deferred(_preview_generation)
	if presentation_pending and not _pending_presentation.is_empty():
		_presentation_generation += 1
		_apply_pending_presentation.call_deferred(_presentation_generation)


func _resume_pending_preview(generation: int) -> void:
	if is_inside_tree() and preview_pending and generation == _preview_generation:
		request_aircraft(requested_aircraft, requested_livery)


func _update_navigation(kit: Node3D, force := false) -> void:
	var distance := camera.global_position.distance_to(airplane.root.global_position)
	var fade := LampWash.distance_fade(distance)
	if not force and is_equal_approx(fade, _navigation_fade):
		return
	_navigation_fade = fade
	var preview := _bench_signals != null and is_instance_valid(kit) and kit == _bench_signals.kit and kit.visible
	var slots := BenchSignals.Navigation.tape_slots() if preview else 0
	var current := _navigation as BenchSignals.Navigation
	if _navigation != null and slots != (current.slots if current != null else 0):
		_navigation.dispose()
		_navigation = null
	if _navigation == null and is_instance_valid(kit) and kit.visible and fade > 0.0:
		_navigation = BenchSignals.Navigation.new() if slots > 0 else LightingVfx.new()
	if _navigation != null:
		_navigation.drive_stock(airplane.root, kit, CLOCK, World.Exposure.last, distance, 1.0, 0)


func _release_navigation(deferred := false) -> void:
	_navigation_kit = null
	if _navigation != null:
		_navigation.dispose(deferred)
		_navigation = null


func _exit_tree() -> void:
	if showcase != null:
		showcase.cancel_drag()
	_exiting = true
	_stop_workbench_rt()
	# A detached field has already returned the screen and contact meshes.
	# Retained Home must acquire a fresh map on re-entry, just like its bench.
	var manager := get_node_or_null("Field/ProjectedFieldShadows")
	if manager != null and manager.club_aircraft == _shadow:
		manager.clear_club_map()
		manager.club_aircraft = null
	BuildCosts.save()
	_release_navigation(true)
	_preview_generation += 1
	_presentation_generation += 1
	# Wake nested waits while this script still exists. Their generation checks
	# reject the old work before the relay is disconnected, even when processing
	# is disabled or the scene is freed immediately after detachment.
	_preview_frame.emit()
	_preview_drawn.emit()
	if RenderingServer.frame_post_draw.is_connected(_relay_drawn):
		RenderingServer.frame_post_draw.disconnect(_relay_drawn)
	if get_tree().process_frame.is_connected(_relay_preview_frame):
		get_tree().process_frame.disconnect(_relay_preview_frame)
	_discard_preview_candidate()
	if is_instance_valid(preview_geometry): preview_geometry.cancel_for(self)
	if is_instance_valid(preview_resources): preview_resources.cancel_for(self, not retain_resources_on_exit)


func _enter_tree() -> void:
	_exiting = false
	get_tree().process_frame.connect(_relay_preview_frame)
	if is_node_ready():
		_bind_club_shadows.call_deferred()
		if not airplane.is_empty():
			_refresh_shown_presentation.call_deferred()
	# Ground-vehicle/failed-flight routes may temporarily detach the same Home.
	resume_preview()


func _relay_preview_frame() -> void:
	_preview_frame.emit()
	_preview_drawn.emit() # windows that draw nothing (headless, minimized) resume at the next step


## UI-39-S7: resume once the current frame has been drawn. A miss whose inputs are already loaded
## builds right after its feedback draw instead of at the next process step, one frame earlier.
## When nothing draws, the next process step resumes the wait instead.
func _after_draw() -> void:
	var serial := _drawn_serial
	var frame := Engine.get_process_frames()
	while is_inside_tree() and not _exiting and _drawn_serial == serial and Engine.get_process_frames() == frame:
		if not RenderingServer.frame_post_draw.is_connected(_relay_drawn):
			RenderingServer.frame_post_draw.connect(_relay_drawn, CONNECT_ONE_SHOT)
		await _preview_drawn


func _relay_drawn() -> void:
	_drawn_serial += 1
	_preview_drawn.emit()


func preview_state() -> String:
	return "loading" if preview_pending or presentation_pending else ("failed" if _preview_failed else "ready")


func _publish_preview_state() -> void:
	var id: String = requested_aircraft if not requested_aircraft.is_empty() else str(airplane.get("aircraft_id", ""))
	preview_state_changed.emit(id, preview_state())


func _finish_preview(shown: bool) -> void:
	preview_pending = false
	_preview_failed = not shown
	_publish_preview_state()


func _release_candidate(candidate: Variant) -> void:
	if not is_instance_valid(candidate): return
	if _preview_candidate == candidate: _preview_candidate = null
	(candidate as Node).queue_free()


func _discard_preview_candidate() -> void:
	_release_candidate(_preview_candidate)
	_preview_candidate = null


## Build an accepted model on main; yield between preparation phases. Only
## immutable numeric fitting runs on the root-owned worker.
func _build_requested_preview(id: String, livery: String, generation: int) -> void:
	if preview_geometry.busy():
		_trace_preview_stage(generation, "worker_wait")
	while preview_geometry.busy():
		await _preview_frame
		if not _current_preview(id, livery, generation): return
	_trace_preview_stage(generation, "build")
	var cost_profile := BuildCosts.profile() if BuildCosts.enabled else ""
	var build_started := Time.get_ticks_usec()
	var built: Dictionary = _build_model(id, livery)
	var blocked_usec := Time.get_ticks_usec() - build_started
	if built.is_empty():
		_finish_preview(false)
		return
	var vehicle: bool = built.has("vehicle")
	_preview_candidate = built.root
	var current := func() -> bool: return _current_preview(id, livery, generation) and is_instance_valid(built.get("root"))
	_trace_preview_stage(generation, "after_build_wait")
	await _preview_frame
	if not current.call():
		_release_candidate(built.get("root"))
		return
	_trace_preview_stage(generation, "pose")
	var pose_started := Time.get_ticks_usec()
	var share := _shares_meshes(built)
	var source := _parked_inputs(id, built, livery, share)
	var presentation := _parked_pose(id, built, source)
	blocked_usec += Time.get_ticks_usec() - pose_started
	if Time.get_ticks_usec() - pose_started >= POSE_BUDGET_USEC:
		_trace_preview_stage(generation, "after_pose_wait")
		await _preview_frame
		if not current.call():
			_release_candidate(built.get("root"))
			return
	_trace_preview_stage(generation, "geometry")
	var geometry_started := Time.get_ticks_usec()
	var geometry := _parked_geometry(built, presentation, source, share)
	# A detached build can span a change to Aircraft detail.
	if not cost_profile.is_empty() and cost_profile == BuildCosts.profile():
		BuildCosts.record(id, livery, blocked_usec + Time.get_ticks_usec() - geometry_started)
	if Catalog.is_rotorcraft(id): HeliNightLights.attach(built)
	if not geometry.has("prepared_light_layout") and not geometry.has("light_layout") and not vehicle and not Catalog.is_rotorcraft(id) and _needs_night_layout(lighting_config, Conditions.resolve()):
		_trace_preview_stage(generation, "night_fit")
		var layout: Dictionary = await _prepare_light_layout(built.root, current)
		if not current.call():
			_release_candidate(built.get("root"))
			return
		if layout.is_empty():
			_release_candidate(built.get("root"))
			_finish_preview(false)
			return
		geometry.light_layout = layout
	if not current.call():
		_release_candidate(built.get("root"))
		return
	_trace_preview_stage(generation, "commit")
	if not current.call():
		_release_candidate(built.get("root"))
		return
	if not AircraftDetail.can_resume_cached(built.root):
		_release_candidate(built.root)
		_request_model(id, livery, generation)
		return
	var key := _preview_key(id, livery)
	_preview_models[key] = built
	_preview_geometry[key] = geometry
	_preview_candidate = null
	_finish_preview(show_aircraft(id, livery))


func _shares_meshes(built: Dictionary) -> bool:
	return not Descriptor.built_is_custom(built) and OS.get_environment("OPENRC_HOME_MERGED_SHADOW") != "1"


func _prepare_light_layout(model: Node3D, current: Callable) -> Dictionary:
	while preview_geometry.busy():
		await _preview_frame
		if not current.call() or not is_instance_valid(model): return {}
	var snapshot := PreviewGeometry.Snapshot.new(model)
	while not snapshot.advance():
		await _preview_frame
		if not current.call() or not is_instance_valid(model): return {}
	if snapshot.failed or not current.call(): return {}
	while preview_geometry.busy():
		await _preview_frame
		if not current.call(): return {}
	var completion := {done = false, layout = {}}
	var receive := func(layout: Dictionary) -> void:
		# Bind the callback to Home so cancel_for(self) can suppress it while the
		# broker still drains its worker, and reject a superseded result.
		if not is_inside_tree() or not current.call(): return
		completion.layout = layout
		completion.done = true
	if not preview_geometry.request(snapshot.data, receive): return {}
	while not completion.done:
		await _preview_frame
		if not current.call(): return {}
	return completion.layout


## Evaluate the target policy without publishing any global atmosphere/flow.
func _needs_night_layout(config: Dictionary, conditions: Dictionary) -> bool:
	var elevation := 45.0
	if config.get("mode", "legacy") != "legacy":
		elevation = float(TimeOfDayLighting.snapshot(config).solar.elevation_deg)
	elif bool(conditions.get("time_of_day", false)):
		var when: Dictionary = World.MoonConfig.apply_phase(conditions.when, World.MoonConfig.resolve())
		when.hour = float(when.hour) + CLOCK * float(conditions.get("time_scale", 0.0)) / 3600.0
		elevation = float(World.Ephemeris.sky(when).sun.elevation_deg)
	return World.Dusk.share("vehicle", elevation) > 0.0


func can_refresh_presentation(field_path: String, landscape_id: String) -> bool:
	return field_path == _source_field_path and landscape_id == _source_landscape \
		and FileAccess.file_exists(field_path) and FileAccess.get_sha256(field_path) == _source_field_hash


## Keep independent preview and world intents. A reversal invalidates fitting,
## not another aircraft's resource request or pending/error indication.
func refresh_presentation(selected_lighting: Dictionary, selected_night: Dictionary, selected_sky: Dictionary) -> bool:
	var light: Dictionary = LightingConfig.validate(selected_lighting)
	var night: Dictionary = Preferences.validate_night_options(selected_night)
	var sky: Dictionary = SkyConfig.validate(selected_sky)
	if not light.ok or not night.ok or not sky.ok: return false
	_presentation_generation += 1
	_pending_presentation = {config = light.config, night = night.options, sky = sky.config, conditions = Conditions.resolve()}
	if not is_instance_valid(preview_geometry) or not _presentation_needs_layout():
		return _commit_presentation(_presentation_generation)
	presentation_pending = true
	_publish_preview_state()
	_apply_pending_presentation(_presentation_generation)
	return true


func _presentation_needs_layout() -> bool:
	if airplane.is_empty() or airplane.has("vehicle") or Catalog.is_rotorcraft(str(airplane.get("aircraft_id", ""))): return false
	if airplane.root.get_node_or_null("NightKit") != null: return false
	var geometry: Dictionary = _preview_geometry[_shown_key]
	if geometry.has("prepared_light_layout") or geometry.has("light_layout"): return false
	# The chosen card decides, not the one still in the sky: a storm by day lights the aircraft too.
	return World.Atmosphere.under_card(_pending_presentation.sky,
		_needs_night_layout.bind(_pending_presentation.config, _pending_presentation.conditions))


func _apply_pending_presentation(generation: int) -> void:
	var current := func() -> bool:
		return is_inside_tree() and not is_queued_for_deletion() and generation == _presentation_generation
	while current.call() and _presentation_needs_layout():
		var key := _shown_key
		var model: Node3D = airplane.root
		var layout: Dictionary = await _prepare_light_layout(model, current)
		if not current.call(): return
		if not is_instance_valid(model) or key != _shown_key or airplane.root != model:
			continue
		if layout.is_empty():
			presentation_pending = false
			_pending_presentation.clear()
			_publish_preview_state()
			presentation_refresh_failed.emit()
			return
		_preview_geometry[key].light_layout = layout
	if current.call() and not _commit_presentation(generation):
		presentation_refresh_failed.emit()


func _commit_presentation(generation: int) -> bool:
	if generation != _presentation_generation or _pending_presentation.is_empty(): return false
	var request: Dictionary = _pending_presentation
	var snapshot: Dictionary = TimeOfDayLighting.snapshot(request.config) if request.config.get("mode", "legacy") != "legacy" else {}
	var result: Dictionary = World.refresh_presentation(self, get_node_or_null("Field"), _world,
		request.conditions, snapshot, request.night, request.sky)
	presentation_pending = false
	_pending_presentation = {}
	if not result.get("ok", false):
		_publish_preview_state()
		return false
	_stop_workbench_rt()
	_world = result
	_environment = result.environment
	lighting_config = request.config
	night_options = request.night
	sky_config = request.sky
	_lighting = TimeOfDayLighting.snapshot(lighting_config)
	if not airplane.is_empty():
		_refresh_shown_presentation()
	_publish_preview_state()
	return true
