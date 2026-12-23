extends Control

signal lighting_capability_changed(report: Dictionary)
signal toy_inspection_closed

const Wheel := preload("res://input/wheel.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const HighGraphics := preload("res://render/high_graphics_profile.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const AircraftLights := preload("res://render/world/aircraft_lights.gd")
const Customization := preload("res://render/aircraft_customization.gd")
const ProfileSmoke := preload("res://render/smoke/profile_smoke.gd")
const LightingRig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const LightingProfile := preload("res://render/lighting/lighting_profile.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const Parameters := preload("res://workshop/parameters.gd")

const BACKGROUND := Color("#263a40")
const AMBIENT := Color("#c5d3cb")
const NIGHT_BACKGROUND := Color("#080f1b")
const NIGHT_AMBIENT := Color("#526274")
const GRID_COLOR := Color(0.54, 0.67, 0.68, 0.52)
const GRID_SPACING := 0.5
const MIN_MODEL_SCALE := Parameters.MIN_SCALE
const MAX_MODEL_SCALE := Parameters.MAX_SCALE
const MIN_ZOOM := 0.5
const MAX_ZOOM := 4.0
const DEFAULT_YAW_DEG := 165.0
const DEFAULT_PITCH_DEG := 15.0
const PITCH_LIMIT_DEG := 88.0
const FIT_FILL := 0.89
const SAFE_FILL := 0.93
const PASS_TICKS := 1440 # Six seconds on the isolated 240 Hz preview clock.
const PASS_SPANS := 4.0

enum CameraMenuAction { FRONT, SIDE, TOP, ORBIT_LEFT, ORBIT_RIGHT, ORBIT_UP, ORBIT_DOWN, ZOOM_OUT, ZOOM_IN, RESET }

var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _stage: Node3D
var _rig: Node3D
var _lighting_rig: Node3D
var _camera: Camera3D
var _preview_environment: Environment
var _preview_day_sky: Sky
var _preview_key_light: DirectionalLight3D
var _preview_fill_light: DirectionalLight3D
var _preview_ground: MeshInstance3D
var _grid: MeshInstance3D
var _grid_fit_scale := -1.0
var _airplane_root: Node3D
var _model_bounds := AABB()
var _airplane: Dictionary = {}
var _toy_view: RefCounted
var _toy_specs: Array[Dictionary] = []
var _toy_lights := "auto"
var _sample: RefCounted
var _sample_slot := -1
var _sample_seconds := 0.0
var _toy_recipe := ""
var _toy_open := false
var _toy_inspect := false
var _profile: Dictionary = {}
var _lighting_profile: Dictionary = {}
var _preview_night := false
var _daynight_button: Button
var _power_selector: OptionButton
var _lighting_is_original_view := false
var _lighting_capability: Dictionary = {"state": "unavailable", "zones": [], "effects": [], "warnings": []}
var _smoke: Node3D
var _playing := false
var _playhead_tick := 0
var _playhead_seconds := 0.0
var _play_button: Button
var _restart_button: Button
var _stop_emission_button: Button
var _fit_plume_button: Button
var _time_label: Label
var _rate_feedback: Label
var _source_preview_label: Label
var _has_source_preview := false
var _playback_controls: Array[Control] = []
var _smoke_only_controls: Array[Control] = []
var _preview_wind := Vector3(0.0, 0.0, 1.5)
var _motion_mode := "stationary"
var _emission_stopped := false
var _emission_stop_tick := -1
var _fit_plume := false
var _motion_selector: OptionButton
var _skin_signature := ""
var _requested_id := ""
var _requested_scale := 1.0

var _view_mode := "inspect"
var _comparison_original := false
var _yaw_deg := DEFAULT_YAW_DEG
var _pitch_deg := DEFAULT_PITCH_DEG
var _zoom := 1.0
var _standard_view := "default"
var _dragging := false
var _last_pointer_position := Vector2.ZERO

var _scale_badge: Label
var _badge_panel: PanelContainer
var _inspect_button: Button
var _compare_button: Button
var _original_button: Button
var _draft_button: Button
var _comparison_side_button: Button
var _reset_button: Button
var _toolbar_panel: PanelContainer
var _mode_row: HFlowContainer
var _camera_panel: PanelContainer
var _camera_row: HBoxContainer
var _inline_camera_buttons: Array[Button] = []
var _camera_menu_button: Button
var _camera_menu: PopupMenu
var _compact_notice: PanelContainer
var _compact_notice_label: Label
var _compact_layout := true
var _short_layout := false
var _popup_camera := false
var _compact_controls := false
var _layout_initialized := false
var _layout_width := -1.0


func _init() -> void:
	add_to_group(SkinQuality.PREVIEWS)
	_lighting_profile = LightingProfile.defaults()
	name = "WorkshopPreview"
	custom_minimum_size = Vector2(380, 250)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL

	_viewport_container = SubViewportContainer.new()
	_viewport_container.name = "PreviewImage"
	_viewport_container.anchor_right = 1.0
	_viewport_container.anchor_bottom = 1.0
	_viewport_container.offset_top = 82.0
	_viewport_container.offset_bottom = -42.0
	_viewport_container.stretch = true
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.name = "StillPreviewViewport"
	_viewport.size = Vector2i(720, 420)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport_container.add_child(_viewport)

	_build_world()
	_build_toolbar()
	_build_playback()
	_build_badge()
	_apply_preview_layout()
	resized.connect(_on_resized)
	_viewport_container.resized.connect(_on_resized)
	# The container selects UPDATE_ALWAYS on reveal or tree entry. Its coalesced
	# canvas draw runs after that change, just before the viewport is displayed.
	_viewport_container.draw.connect(_request_redraw)


func _ready() -> void:
	set_process(false)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree() and _playing: toggle_playback())
	theme_changed.connect(_on_theme_changed)
	_apply_preview_fonts()
	if _requested_id != "":
		set_aircraft(_requested_id, _requested_scale)
	else:
		_refresh_camera()


func _enter_tree() -> void:
	if is_node_ready():
		refresh_skin_quality.call_deferred()


func refresh_skin_quality() -> void:
	if is_inside_tree() and not _requested_id.is_empty() and _skin_signature != SkinQuality.signature():
		set_aircraft(_requested_id, _requested_scale)


## The preview owns an isolated World3D and an optional visual smoke clock; it has no flight state.
## `scale` is the draft display scale; the original comparison member is the same model at 1.0.
func set_aircraft(id: String, scale: float = 1.0) -> void:
	var previous_scale := _requested_scale
	_requested_id = id
	_requested_scale = clampf(scale, MIN_MODEL_SCALE, MAX_MODEL_SCALE) if is_finite(scale) else 1.0
	if not is_instance_valid(_rig):
		return
	var same_model := id == _base_aircraft_id() and is_instance_valid(_airplane_root)
	var quality := SkinQuality.signature()
	if same_model and quality == _skin_signature:
		if not is_equal_approx(previous_scale, _requested_scale):
			# Scale invalidates the aircraft demonstration only. A canopy is always in real metres.
			_reset_aircraft_playback()
		_refresh_model_presentation(false)
		return
	var built: Dictionary = AirplaneBuilder.build(id)
	if same_model and not is_instance_valid(built.get("root")):
		return
	# The pod hangs from the old model. The same airplane at another skin quality keeps an open canopy sample.
	_clear_toy_preview(same_model)
	_dispose_smoke()
	_reset_aircraft_playback()
	_dispose_lighting_rig()
	if is_instance_valid(_airplane_root):
		_rig.remove_child(_airplane_root)
		_airplane_root.queue_free()
		_airplane_root = null
	_airplane = {}
	if built.is_empty():
		_model_bounds = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
		_rebuild_grid()
		_sync_playback_controls()
		_refresh_model_presentation()
		return
	_airplane = built
	_airplane_root = built.get("root") as Node3D
	if not is_instance_valid(_airplane_root):
		_airplane = {}
		_airplane_root = null
		_model_bounds = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
		_rebuild_grid()
		_sync_playback_controls()
		_refresh_model_presentation()
		return
	_rig.add_child(_airplane_root)
	_skin_signature = quality
	_airplane_root.set_meta("workshop_aircraft_id", id)
	_model_bounds = _measure_model_bounds(_airplane_root)
	if _model_bounds.size.length_squared() <= 0.0001:
		_model_bounds = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	_rebuild_grid()
	_configure_smoke()
	_refresh_model_presentation()


## The aircraft preview owns the shell, shutters and rolls. The canopy sample
## uses its own playhead and never creates a flight session.
func set_toy_parachutes(config: Dictionary, hatch_open: bool = false) -> void:
	var specs: Array[Dictionary] = []
	if not config.is_empty():
		var loadout: Script = load("res://accessories/parachute/toy_parachute_loadout.gd")
		specs = loadout.recipes(config)
	_toy_lights = config.get("lights", "auto") if not specs.is_empty() else "auto"
	if specs != _toy_specs:
		if _sample_slot >= 0 and (_sample_slot >= specs.size() or specs[_sample_slot] != _toy_specs[_sample_slot]):
			set_toy_canopy(-1)
		_clear_toy_preview(true)
		_toy_specs = specs
	if hatch_open != _toy_open or specs.is_empty():
		_toy_open = hatch_open and not specs.is_empty()
		_toy_inspect = _toy_open
	if _toy_open and _view_mode == "compare" and _comparison_original:
		set_comparison_original(false)
	if _toy_open and _sample != null:
		set_toy_canopy(-1)
	_sync_toy_preview()
	_refresh_camera()


## The specimen has a separate, bounded playhead. Selecting it pauses the
## smoke/light demonstration without resetting its pose, clock or history.
func set_toy_canopy(index: int) -> void:
	if index >= 0 and _view_mode == "compare" and _comparison_original:
		set_comparison_original(false)
	if _toy_view == null or _toy_open or index < 0 or index >= _toy_specs.size():
		index = -1
	if index == _sample_slot:
		return
	if _playing:
		toggle_playback()
	if _sample != null:
		_sample.dispose()
		_sample = null
	if index >= 0:
		_sample = load("res://render/toy_parachute_view.gd").new()
		if not _sample.setup_sample(_stage, _toy_specs[index]).is_empty():
			_sample = null
			index = -1
	_sample_slot = index
	if index >= 0:
		_sample_seconds = 0.0
		_playing = true
		set_process(true)
	else:
		_time_label.text = "%.1f s" % (float(_playhead_tick) / 240.0)
	_sync_playback_controls()
	_refresh_camera()


func _show_canopy() -> void:
	var power := float(_preview_night) if _toy_lights == "auto" else float(_toy_lights == "on")
	_sample.present_sample(roundi(_sample_seconds * 240.0), power, _preview_environment.tonemap_exposure)
	_time_label.text = "%.1f s" % _sample_seconds
	_request_redraw()


func _clear_toy_preview(keep_sample := false) -> void:
	if not keep_sample and _sample != null:
		set_toy_canopy(-1)
	if _toy_view != null:
		_toy_view.dispose()
		_toy_view = null
	_toy_recipe = ""


func _sync_toy_preview() -> void:
	if _toy_specs.is_empty() or not is_instance_valid(_airplane_root):
		return
	if _view_mode == "compare" and _comparison_original:
		if _sample != null or _toy_open:
			toy_inspection_closed.emit()
		_clear_toy_preview()
		return
	var mounts: Script = load("res://accessories/parachute/toy_parachute_mount.gd")
	var fit: Dictionary = mounts.resolve(_base_aircraft_id(), _requested_scale)
	if fit.is_empty():
		_clear_toy_preview()
		return
	if _toy_recipe != fit.recipe:
		_clear_toy_preview(true)
		var view: RefCounted = load("res://render/toy_parachute_view.gd").new()
		if not view.setup_preview(_airplane_root, Vector3(0, fit.mount_up, fit.mount_aft) / _requested_scale,
				_toy_specs, fit.pod_scale / _requested_scale, fit.filler / _requested_scale).is_empty():
			return # its models are missing: no pod to show
		_toy_view = view
		_toy_recipe = fit.recipe
	_toy_view.preview_opening(float(_toy_open))


## Change only the presentation mode. This never writes to the Workshop recipe or its history.
func set_view_mode(mode: String) -> void:
	if mode != "inspect" and mode != "compare":
		return
	if _view_mode == mode:
		return
	_toy_inspect = false
	_view_mode = mode
	_refresh_model_presentation()


## In Compare mode, show the unmodified 100% aircraft or the requested draft scale.
func set_comparison_original(show_original: bool) -> void:
	if _comparison_original == show_original:
		return
	_comparison_original = show_original
	_refresh_model_presentation()


## Restore the default inspection angle and fit while keeping the selected mode and comparison side.
func reset_view() -> void:
	_toy_inspect = false
	_yaw_deg = DEFAULT_YAW_DEG
	_pitch_deg = DEFAULT_PITCH_DEG
	_zoom = 1.0
	_standard_view = "default"
	_refresh_camera()


## Standard views are camera-only: front, side, and top.
func set_standard_view(view: String) -> void:
	match view.to_lower():
		"front":
			_yaw_deg = 180.0
			_pitch_deg = 0.0
		"side":
			_yaw_deg = 90.0
			_pitch_deg = 0.0
		"top":
			_yaw_deg = 0.0
			_pitch_deg = PITCH_LIMIT_DEG
		_:
			return
	_zoom = 1.0
	_toy_inspect = false
	_standard_view = view.to_lower()
	_refresh_camera()


## Zoom is clamped to a useful range and the camera stays far enough away to retain every model tip.
func zoom_by(factor: float) -> void:
	if not is_finite(factor) or factor <= 0.0:
		return
	_zoom = clampf(_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	_refresh_camera()


## Orbit in degrees. Positive yaw moves toward the model's right side; positive pitch raises the camera.
func orbit_by(yaw_delta: float, pitch_delta: float) -> void:
	if not is_finite(yaw_delta) or not is_finite(pitch_delta):
		return
	_toy_inspect = false
	_yaw_deg = fposmod(_yaw_deg + yaw_delta, 360.0)
	_pitch_deg = clampf(_pitch_deg + pitch_delta, -PITCH_LIMIT_DEG, PITCH_LIMIT_DEG)
	_standard_view = "custom"
	_refresh_camera()


func get_view_state() -> Dictionary:
	return {
		"mode": _view_mode,
		"comparison_original": _comparison_original,
		"yaw_deg": _yaw_deg,
		"pitch_deg": _pitch_deg,
		"zoom": _zoom,
		"standard_view": _standard_view,
	}


func restore_view_state(state: Dictionary) -> void:
	var mode := str(state.get("mode", "inspect"))
	if mode == "inspect" or mode == "compare":
		_view_mode = mode
	_comparison_original = bool(state.get("comparison_original", false))
	_yaw_deg = fposmod(_finite_number(state.get("yaw_deg", DEFAULT_YAW_DEG), DEFAULT_YAW_DEG), 360.0)
	_pitch_deg = clampf(_finite_number(state.get("pitch_deg", DEFAULT_PITCH_DEG), DEFAULT_PITCH_DEG), -PITCH_LIMIT_DEG, PITCH_LIMIT_DEG)
	_zoom = clampf(_finite_number(state.get("zoom", 1.0), 1.0), MIN_ZOOM, MAX_ZOOM)
	var view_name := str(state.get("standard_view", "custom"))
	_standard_view = view_name if ["default", "front", "side", "top", "custom"].has(view_name) else "custom"
	_refresh_model_presentation()


func _finite_number(value: Variant, fallback: float) -> float:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return fallback
	var number := float(value)
	return number if is_finite(number) else fallback


func _base_aircraft_id() -> String:
	if not is_instance_valid(_airplane_root):
		return ""
	return str(_airplane_root.get_meta("workshop_aircraft_id", ""))


func _visible_model_scale() -> float:
	return 1.0 if _view_mode == "compare" and _comparison_original else _requested_scale


func _fit_model_scale() -> float:
	if _view_mode == "compare":
		return maxf(1.0, _requested_scale)
	return _visible_model_scale()


func _refresh_model_presentation(apply_customization: bool = true) -> void:
	if _view_mode == "compare" and _comparison_original and _playing:
		toggle_playback()
	_apply_preview_pose()
	if is_instance_valid(_grid) and not is_equal_approx(_grid_fit_scale, _fit_model_scale()):
		_rebuild_grid()
	var refit_lamps := false
	if is_instance_valid(_airplane_root):
		var model_scale := _visible_model_scale()
		refit_lamps = _lighting_profile.get("installation", "") == "fitted" and not is_equal_approx(_airplane_root.scale.x, model_scale)
		_airplane_root.scale = Vector3.ONE * model_scale
		_airplane_root.position = -_model_bounds.get_center() * model_scale
		if apply_customization:
			Customization.apply(_airplane, {} if _view_mode == "compare" and _comparison_original else _profile)
	if is_instance_valid(_grid):
		_grid.position.y = -_model_bounds.get_center().y * _fit_model_scale() - _model_bounds.size.y * 0.5 * _fit_model_scale() - 0.06
		_grid.position.x = 0.0
		_grid.position.z = 0.0
	if is_instance_valid(_preview_ground) and is_instance_valid(_grid):
		_preview_ground.position.y = _grid.position.y - 0.012
	if is_instance_valid(_smoke): _smoke.visible = not (_view_mode == "compare" and _comparison_original)
	_sync_toy_preview()
	var original_lighting_view := _view_mode == "compare" and _comparison_original
	if refit_lamps or not is_instance_valid(_lighting_rig) or _lighting_is_original_view != original_lighting_view:
		_lighting_is_original_view = original_lighting_view
		_configure_lighting()
	_update_scale_badge()
	_sync_toolbar()
	if is_instance_valid(_play_button):
		_play_button.disabled = not is_instance_valid(_airplane_root) or (_view_mode == "compare" and _comparison_original)
	if is_instance_valid(_restart_button):
		_restart_button.disabled = not is_instance_valid(_airplane_root) or (_view_mode == "compare" and _comparison_original)
	_refresh_camera()


func _configure_lighting() -> void:
	var explicit_kit := not _lighting_is_original_view and _lighting_profile.has("installation")
	if is_instance_valid(_power_selector):
		_power_selector.visible = explicit_kit and is_instance_valid(_airplane_root)
	if not is_instance_valid(_airplane_root) or not is_instance_valid(_stage):
		_publish_lighting_capability({"state": "unavailable", "zones": [], "effects": [], "warnings": []})
		return
	if not is_instance_valid(_lighting_rig):
		_lighting_rig = LightingRig.new()
		_lighting_rig.name = "PreviewAircraftLighting"
		_stage.add_child(_lighting_rig)
	var selected: Dictionary = LightingProfile.defaults() if _lighting_is_original_view else _lighting_profile.duplicate(true)
	# A model with a fully authored kit publishes a fit-free attach (BL-19g: the blimp); call it only when a kit is due.
	var selection := str(selected.get("selection", "inherit"))
	if not explicit_kit and ((_preview_night and selection == "inherit") or selection not in ["inherit", "disabled"]) \
			and _airplane_root.has_meta("prepare_light_kit"):
		var prepare: Variant = _airplane_root.get_meta("prepare_light_kit")
		if prepare is Callable and (prepare as Callable).is_valid():
			(prepare as Callable).call()
	if not explicit_kit and _preview_night and selection == "inherit":
		# Sample the original fitted kit rather than substituting a different preset.
		# Its local shader adapter keeps the preview independent of the flight clock/exposure.
		_lighting_rig.dispose()
		selected = _inherited_preview_lighting()
	var configured: Dictionary = _lighting_rig.configure(_airplane_root, selected)
	var suppress_inherited_day := not explicit_kit and str(selected.get("selection", "inherit")) == "inherit"
	if suppress_inherited_day:
		var original_kit := _airplane_root.get_node_or_null("NightKit") as Node3D
		if is_instance_valid(original_kit):
			AircraftLights.set_mode(original_kit, "off")
		AircraftLights.set_emission_mode(AircraftLights.prepare_emission(_airplane_root), "off", 0.0)
	elif not bool(configured.get("ok", false)):
		_lighting_rig.set_mode("off", 0.0)
	elif explicit_kit:
		_apply_preview_power()
	elif str(selected.get("selection", "inherit")) != "disabled":
		_lighting_rig.set_mode("all", 1.0)
	_advance_lighting()
	var report: Dictionary = _lighting_rig.capability_report()
	if not bool(configured.get("ok", false)):
		report = {"state": "unavailable", "zones": [], "effects": [], "warnings": []}
	elif _lighting_is_original_view:
		report = {"state": "original", "zones": [], "effects": [], "warnings": []}
	elif not explicit_kit and str(_lighting_profile.get("selection", "inherit")) == "inherit":
		# The night adapter materializes a preview profile, not a player override.
		report = {"state": "inherit", "zones": [], "effects": [], "warnings": []}
	_publish_lighting_capability(report)


func get_lighting_capability_report() -> Dictionary:
	return _lighting_capability.duplicate(true)


func _publish_lighting_capability(report: Dictionary) -> void:
	if _lighting_capability == report:
		return
	_lighting_capability = report.duplicate(true)
	lighting_capability_changed.emit(_lighting_capability.duplicate(true))


func _inherited_preview_lighting() -> Dictionary:
	var source_kit := AircraftLights.attach(_airplane_root)
	var selected := LightingProfile.preset("custom")
	selected.brightness = 1.0
	for zone: Dictionary in selected.zones:
		var source_node := source_kit.get_node_or_null(str(zone.id)) as MeshInstance3D
		zone.enabled = source_node != null
		if source_node == null:
			continue
		var material := source_node.get_active_material(0) as ShaderMaterial
		var color: Color = material.get_shader_parameter("light_color") if material != null else Color.WHITE
		zone.brightness = 1.0
		zone.reactive = {"source": "none", "gain": 0.0}
		zone.pattern.id = "steady"
		zone.pattern.palette = ["#" + color.to_html(false).to_upper()]
	return selected


func _advance_lighting(effects_allowed: bool = false) -> void:
	if not is_instance_valid(_lighting_rig) or not is_instance_valid(_preview_environment):
		return
	_lighting_rig.advance(float(_playhead_tick) / 240.0, {
		"exposure": _preview_environment.tonemap_exposure,
		"effects_allowed": effects_allowed,
	})


func _dispose_lighting_rig() -> void:
	if is_instance_valid(_power_selector):
		_power_selector.visible = false
	_publish_lighting_capability({"state": "unavailable", "zones": [], "effects": [], "warnings": []})
	if not is_instance_valid(_lighting_rig):
		return
	_lighting_rig.dispose()
	_lighting_rig.queue_free()
	_lighting_rig = null


func _refresh_camera() -> void:
	if not is_instance_valid(_camera):
		return
	var size := _viewport_container.size
	if size.x <= 1.0 or size.y <= 1.0:
		size = Vector2(720.0, 420.0)
	var aspect := maxf(size.x / size.y, 0.1)
	var vertical_tangent := tan(deg_to_rad(_camera.fov * 0.5))
	var horizontal_tangent := vertical_tangent * aspect
	# Briefly frame the open hatch from below, without rewriting the saved orbit.
	# Closing it or choosing another camera returns to normal whole-model framing.
	var close_up := _toy_inspect and _toy_view != null and not _playing and not _pass_visible() \
		and is_instance_valid(_airplane_root) and _airplane_root.is_inside_tree()
	if is_instance_valid(_grid):
		_grid.visible = not _preview_night and not close_up and _sample == null
	_preview_ground.visible = not close_up and _sample == null
	_rig.visible = _sample == null
	if is_instance_valid(_smoke):
		_smoke.visible = _sample == null and not (_view_mode == "compare" and _comparison_original)
	if is_instance_valid(_lighting_rig):
		_lighting_rig.visible = _sample == null
	if close_up:
		var pod: Node3D = _airplane_root.get_node("ToyPod")
		var target := pod.global_position
		var radius := 0.17 * pod.global_basis.x.length()
		var pod_distance := radius / minf(horizontal_tangent, vertical_tangent) * clampf(1.0 / _zoom, 0.7, 1.5)
		_camera.position = target + Vector3(0.52, -1.0, 0.36).normalized() * pod_distance
		_camera.basis = Basis.looking_at(target - _camera.position, Vector3.UP)
		_request_redraw()
		return
	var yaw := deg_to_rad(_yaw_deg)
	var pitch := deg_to_rad(_pitch_deg)
	var direction := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)).normalized()
	if _sample != null:
		# Frame the full streamer, inflated rim and boots independent of aircraft scale.
		var d: float = _toy_specs[_sample_slot].diameter
		var center := Vector3.UP * (0.48 * d)
		var radius := 0.72 * d + 0.04
		var half_fov := atan(minf(horizontal_tangent, vertical_tangent))
		_camera.position = center + direction * (radius / sin(half_fov) / clampf(_zoom, 0.7, 1.8))
		_camera.basis = Basis.looking_at(-direction, Vector3.UP)
		_show_canopy()
		return
	var forward := -direction
	var right := forward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.5:
		right = Vector3.RIGHT
	var up := right.cross(forward).normalized()
	var fit_distance := _distance_for_fill(_fit_model_scale(), direction, right, up, horizontal_tangent, vertical_tangent, FIT_FILL, _fit_plume)
	var safe_distance := _distance_for_fill(_visible_model_scale(), direction, right, up, horizontal_tangent, vertical_tangent, SAFE_FILL)
	var distance := maxf(safe_distance, fit_distance / _zoom)
	_camera.position = direction * distance
	_camera.basis = Basis.looking_at(-_camera.position, Vector3.UP)
	var plume_bounds := _plume_bounds() if _fit_plume else AABB()
	_camera.far = maxf(100.0, distance + maxf(_model_bounds.size.length() * MAX_MODEL_SCALE * 4.0, plume_bounds.size.length() * 2.0))
	_request_redraw()


func _distance_for_fill(scale: float, direction: Vector3, right: Vector3, up: Vector3,
		horizontal_tangent: float, vertical_tangent: float, fill: float, include_plume := false) -> float:
	var bounds_min := _model_bounds.position
	var center := _model_bounds.get_center()
	var distance := _model_bounds.size.length() * scale * 0.5 + _camera.near + 0.2
	for x_index: int in 2:
		for y_index: int in 2:
			for z_index: int in 2:
				var corner := bounds_min + Vector3(
					_model_bounds.size.x if x_index == 1 else 0.0,
					_model_bounds.size.y if y_index == 1 else 0.0,
					_model_bounds.size.z if z_index == 1 else 0.0
				)
				var point := (corner - center) * scale
				# Fit the entire pass, not just the current frame. The camera stays still.
				if _pass_visible():
					point.z += _pass_distance() * (0.5 if z_index == 1 else -0.5)
				var depth_offset := point.dot(direction)
				var horizontal_distance := absf(point.dot(right)) / maxf(horizontal_tangent * fill, 0.001)
				var vertical_distance := absf(point.dot(up)) / maxf(vertical_tangent * fill, 0.001)
				distance = maxf(distance, depth_offset + horizontal_distance)
				distance = maxf(distance, depth_offset + vertical_distance)
	if include_plume:
		var plume := _plume_bounds()
		if plume.size.length_squared() > 0.000001:
			for x_index: int in 2:
				for y_index: int in 2:
					for z_index: int in 2:
						var point := plume.position + Vector3(
							plume.size.x if x_index == 1 else 0.0,
							plume.size.y if y_index == 1 else 0.0,
							plume.size.z if z_index == 1 else 0.0
						)
						var depth_offset := point.dot(direction)
						var horizontal_distance := absf(point.dot(right)) / maxf(horizontal_tangent * fill, 0.001)
						var vertical_distance := absf(point.dot(up)) / maxf(vertical_tangent * fill, 0.001)
						distance = maxf(distance, depth_offset + horizontal_distance)
						distance = maxf(distance, depth_offset + vertical_distance)
	return distance


func _plume_bounds() -> AABB:
	if not is_instance_valid(_smoke) or not _smoke.has_method("get_plume_bounds"):
		return AABB()
	var bounds: Variant = _smoke.call("get_plume_bounds")
	return bounds if bounds is AABB else AABB()


func _measure_model_bounds(root: Node3D) -> AABB:
	var found := false
	var result := AABB()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if not is_instance_valid(mesh_instance) or mesh_instance.mesh == null:
			continue
		var transform_to_root := _transform_to_root(mesh_instance, root)
		var mesh_bounds: AABB = mesh_instance.get_aabb()
		for x_index: int in 2:
			for y_index: int in 2:
				for z_index: int in 2:
					var corner := mesh_bounds.position + Vector3(
						mesh_bounds.size.x if x_index == 1 else 0.0,
						mesh_bounds.size.y if y_index == 1 else 0.0,
						mesh_bounds.size.z if z_index == 1 else 0.0
					)
					var point: Vector3 = transform_to_root * corner
					var point_box := AABB(point, Vector3.ZERO)
					result = point_box if not found else result.merge(point_box)
					found = true
	return result if found else AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)


func _transform_to_root(node: Node3D, root: Node3D) -> Transform3D:
	var combined := Transform3D.IDENTITY
	var current: Node = node
	while current != root:
		if not current is Node3D:
			break
		combined = (current as Node3D).transform * combined
		current = current.get_parent()
	return combined


func _rebuild_grid() -> void:
	if not is_instance_valid(_stage):
		return
	if is_instance_valid(_grid):
		_grid.queue_free()
	_grid = MeshInstance3D.new()
	_grid.name = "PreviewWorldUnitGrid"
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = GRID_COLOR
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	var half_width := maxf(maxf(_model_bounds.size.x, _model_bounds.size.z) * _fit_model_scale() * 0.7, 1.0) + GRID_SPACING
	var line_count := mini(48, ceili(half_width / GRID_SPACING))
	for index: int in range(-line_count, line_count + 1):
		var offset := float(index) * GRID_SPACING
		mesh.surface_add_vertex(Vector3(offset, 0.0, -half_width))
		mesh.surface_add_vertex(Vector3(offset, 0.0, half_width))
		mesh.surface_add_vertex(Vector3(-half_width, 0.0, offset))
		mesh.surface_add_vertex(Vector3(half_width, 0.0, offset))
	mesh.surface_end()
	_grid.mesh = mesh
	_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grid.visible = not _preview_night
	_stage.add_child(_grid)
	_grid_fit_scale = _fit_model_scale()
	_grid.position.y = -_model_bounds.get_center().y * _fit_model_scale() - _model_bounds.size.y * 0.5 * _fit_model_scale() - 0.06


func _build_world() -> void:
	_stage = Node3D.new()
	_stage.name = "StillStage"
	_viewport.add_child(_stage)
	_preview_environment = Environment.new()
	_preview_environment.background_mode = Environment.BG_COLOR
	_preview_environment.background_color = BACKGROUND
	_preview_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_preview_environment.ambient_light_color = AMBIENT
	_preview_environment.ambient_light_energy = 0.62
	_preview_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_preview_environment.tonemap_exposure = 0.65
	_preview_day_sky = _create_day_reflection_sky()
	var world_environment := WorldEnvironment.new()
	world_environment.name = "PreviewEnvironment"
	world_environment.environment = _preview_environment
	_stage.add_child(world_environment)
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(30.0, 30.0)
	_preview_ground = MeshInstance3D.new()
	_preview_ground.name = "PreviewGroundReceiver"
	_preview_ground.mesh = ground_mesh
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.19, 0.22, 0.23)
	ground_material.roughness = 1.0
	_preview_ground.material_override = ground_material
	_preview_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview_ground.position.y = -1.0
	_stage.add_child(_preview_ground)

	_rig = Node3D.new()
	_rig.name = "AircraftDatumPivot"
	_stage.add_child(_rig)

	_preview_key_light = DirectionalLight3D.new()
	_preview_key_light.name = "PreviewKeyLight"
	_preview_key_light.rotation_degrees = Vector3(-36.0, -28.0, 0.0)
	_preview_key_light.light_energy = 1.25
	_preview_key_light.shadow_enabled = false
	_stage.add_child(_preview_key_light)

	_preview_fill_light = DirectionalLight3D.new()
	_preview_fill_light.name = "PreviewFillLight"
	_preview_fill_light.rotation_degrees = Vector3(18.0, 150.0, 0.0)
	_preview_fill_light.light_energy = 0.45
	_preview_fill_light.shadow_enabled = false
	_stage.add_child(_preview_fill_light)

	_camera = Camera3D.new()
	_camera.name = "PreviewCamera"
	_camera.fov = 38.0
	_camera.near = 0.1
	_camera.far = 100.0
	_camera.position = Vector3(0.0, 0.0, 6.0)
	_camera.current = true
	_stage.add_child(_camera)
	_apply_preview_environment()


## A neutral inspection reference, independent of flight weather and directional lights.
## The built-in panorama shader has no clock/light inputs; quality mode finishes its radiance in one update.
static func _create_day_reflection_sky() -> Sky:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([Color(0.55, 0.55, 0.55), Color(0.18, 0.18, 0.18), Color(0.035, 0.035, 0.035)])
	if HighGraphics.daylight != "off":
		# Broad overhead diffuser and a low white reflector separated by a
		# dark flag. Curved metal and film catch different bands as they turn.
		gradient.offsets = PackedFloat32Array([0.0, 0.24, 0.36, 0.43, 0.49, 0.55, 0.61, 0.72, 1.0])
		gradient.colors = PackedColorArray([
			Color(0.38, 0.43, 0.50), Color(1.45, 1.45, 1.45), Color(1.20, 1.20, 1.20),
			Color(0.12, 0.14, 0.17), Color(0.035, 0.035, 0.035), Color(0.72, 0.71, 0.68),
			Color(0.15, 0.15, 0.15), Color(0.07, 0.07, 0.07), Color(0.03, 0.03, 0.03)])
	var panorama := GradientTexture2D.new()
	panorama.width = 128
	panorama.height = 64
	panorama.fill_from = Vector2.ZERO
	panorama.fill_to = Vector2(0.0, 1.0)
	panorama.use_hdr = true
	panorama.gradient = gradient
	var material := PanoramaSkyMaterial.new()
	material.panorama = panorama
	var sky := Sky.new()
	sky.resource_name = "WorkshopNeutralReflection"
	sky.sky_material = material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	return sky


## Day/night is a local preview snapshot; it never writes process-wide shader globals or trial conditions.
func _apply_preview_power() -> void:
	if not is_instance_valid(_lighting_rig) or not is_instance_valid(_power_selector):
		return
	var mode := _preview_power_mode()
	_lighting_rig.set_mode(mode, 0.0 if mode == "off" else 1.0)


func _preview_power_mode() -> String:
	var mode: String = _power_selector.get_selected_metadata()
	if mode == "auto":
		return "all" if _preview_night else "off"
	return mode


func _on_preview_power_selected(_index: int) -> void:
	_apply_preview_power()
	_advance_lighting()
	_request_redraw()


func set_preview_night(enabled: bool) -> void:
	if _preview_night == enabled:
		return
	_preview_night = enabled
	_apply_preview_environment()
	if _sample != null: _show_canopy()
	if not _lighting_is_original_view and _lighting_profile.has("installation"):
		_apply_preview_power()
	elif _lighting_is_original_view or str(_lighting_profile.get("selection", "inherit")) == "inherit":
		_configure_lighting()
	_advance_lighting()
	_request_redraw()


func _apply_preview_environment() -> void:
	if not is_instance_valid(_preview_environment):
		return
	_preview_environment.background_color = NIGHT_BACKGROUND if _preview_night else BACKGROUND
	_preview_environment.ambient_light_color = NIGHT_AMBIENT if _preview_night else AMBIENT
	_preview_environment.ambient_light_energy = 0.025 if _preview_night else 0.62
	_preview_environment.tonemap_exposure = 8.0 if _preview_night else 0.65
	_preview_environment.sky = null if _preview_night else _preview_day_sky
	_preview_environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG if _preview_night else Environment.REFLECTION_SOURCE_SKY
	if is_instance_valid(_grid):
		_grid.visible = not _preview_night and _preview_ground.visible
	if is_instance_valid(_preview_key_light):
		_preview_key_light.light_energy = 0.025 if _preview_night else 1.25
	if is_instance_valid(_preview_fill_light):
		_preview_fill_light.light_energy = 0.015 if _preview_night else 0.45
	if HighGraphics.daylight != "off":
		_preview_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC if _preview_night else Environment.TONE_MAPPER_ACES
		_preview_environment.tonemap_white = 1.0 if _preview_night else 1.48
		if not _preview_night:
			_preview_environment.ambient_light_energy = 0.44
			_preview_key_light.light_energy = 1.60
			_preview_fill_light.light_energy = 0.32
	if is_instance_valid(_daynight_button):
		_daynight_button.set_pressed_no_signal(_preview_night)
		_daynight_button.text = tr("Night")
		_daynight_button.tooltip_text = tr("Show the local day preview.") if _preview_night else tr("Show the local night preview.")


func _build_toolbar() -> void:
	_toolbar_panel = PanelContainer.new()
	_toolbar_panel.name = "PreviewControls"
	_toolbar_panel.anchor_right = 1.0
	_toolbar_panel.offset_left = 8.0
	_toolbar_panel.offset_top = 8.0
	_toolbar_panel.offset_right = -8.0
	_toolbar_panel.custom_minimum_size.y = 34.0
	_toolbar_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_toolbar_panel.add_theme_stylebox_override("panel", _overlay_style())
	add_child(_toolbar_panel)
	_mode_row = HFlowContainer.new()
	_mode_row.add_theme_constant_override("h_separation", 4)
	_mode_row.add_theme_constant_override("v_separation", 2)
	_toolbar_panel.add_child(_mode_row)
	_inspect_button = _make_button("Inspect", "View the draft at its fitted size.", "InspectMode")
	_inspect_button.toggle_mode = true
	_inspect_button.pressed.connect(set_view_mode.bind("inspect"))
	_mode_row.add_child(_inspect_button)
	_compare_button = _make_button("Compare size", "Compare original and draft at the same world scale.", "CompareMode")
	_compare_button.toggle_mode = true
	_compare_button.pressed.connect(set_view_mode.bind("compare"))
	_mode_row.add_child(_compare_button)
	_original_button = _make_button("Original", "Show the unmodified 100% aircraft in Compare mode.", "CompareOriginal")
	_original_button.toggle_mode = true
	_original_button.pressed.connect(set_comparison_original.bind(true))
	_mode_row.add_child(_original_button)
	_draft_button = _make_button("Draft", "Show the current draft in Compare mode.", "CompareDraft")
	_draft_button.toggle_mode = true
	_draft_button.pressed.connect(set_comparison_original.bind(false))
	_mode_row.add_child(_draft_button)
	_comparison_side_button = _make_button("Draft", "Compare original and draft at the same world scale.", "CompareSide")
	_comparison_side_button.toggle_mode = true
	_comparison_side_button.pressed.connect(_toggle_comparison_side)
	_comparison_side_button.visible = false
	_mode_row.add_child(_comparison_side_button)
	_reset_button = _make_button("Reset", "Reset the camera to its default fit.", "ResetView")
	_reset_button.pressed.connect(reset_view)
	_mode_row.add_child(_reset_button)
	_daynight_button = _make_button("Night", "Switch only this isolated preview between day and night.", "PreviewDayNight")
	_daynight_button.toggle_mode = true
	_daynight_button.toggled.connect(set_preview_night)
	_mode_row.add_child(_daynight_button)
	_power_selector = OptionButton.new()
	_power_selector.name = "PreviewLampPower"
	_power_selector.tooltip_text = tr("Light switch for this preview")
	_power_selector.add_item(tr("Auto lights"))
	_power_selector.add_item(tr("Lights off"))
	_power_selector.add_item(tr("Navigation lights"))
	_power_selector.add_item(tr("All lights"))
	for index in 4:
		_power_selector.set_item_metadata(index, ["auto", "off", "nav", "all"][index])
	_power_selector.item_selected.connect(_on_preview_power_selected)
	_power_selector.visible = false
	_mode_row.add_child(_power_selector)
	_apply_preview_environment()

	_camera_panel = PanelContainer.new()
	_camera_panel.name = "CameraControls"
	_camera_panel.anchor_right = 1.0
	_camera_panel.anchor_top = 1.0
	_camera_panel.anchor_bottom = 1.0
	_camera_panel.offset_left = 8.0
	_camera_panel.offset_top = -44.0
	_camera_panel.offset_right = -8.0
	_camera_panel.offset_bottom = -8.0
	_camera_panel.custom_minimum_size.y = 36.0
	_camera_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_camera_panel.add_theme_stylebox_override("panel", _overlay_style())
	add_child(_camera_panel)
	_camera_row = HBoxContainer.new()
	_camera_row.add_theme_constant_override("separation", 2)
	_camera_panel.add_child(_camera_row)
	for view_name: String in ["Front", "Side", "Top"]:
		var view_button := _make_button(view_name, tr("Show the %s standard view.") % tr(view_name), "View" + view_name)
		view_button.pressed.connect(set_standard_view.bind(view_name.to_lower()))
		_camera_row.add_child(view_button)
		_inline_camera_buttons.append(view_button)
	var orbit_left := _make_button("←", "Orbit left.", "OrbitLeft")
	orbit_left.pressed.connect(orbit_by.bind(-10.0, 0.0))
	_camera_row.add_child(orbit_left)
	_inline_camera_buttons.append(orbit_left)
	var orbit_up := _make_button("↑", "Raise the camera.", "OrbitUp")
	orbit_up.pressed.connect(orbit_by.bind(0.0, 10.0))
	_camera_row.add_child(orbit_up)
	_inline_camera_buttons.append(orbit_up)
	var orbit_down := _make_button("↓", "Lower the camera.", "OrbitDown")
	orbit_down.pressed.connect(orbit_by.bind(0.0, -10.0))
	_camera_row.add_child(orbit_down)
	_inline_camera_buttons.append(orbit_down)
	var orbit_right := _make_button("→", "Orbit right.", "OrbitRight")
	orbit_right.pressed.connect(orbit_by.bind(10.0, 0.0))
	_camera_row.add_child(orbit_right)
	_inline_camera_buttons.append(orbit_right)
	var zoom_out := _make_button("−", "Zoom out.", "ZoomOut")
	zoom_out.pressed.connect(zoom_by.bind(1.0 / 1.15))
	_camera_row.add_child(zoom_out)
	_inline_camera_buttons.append(zoom_out)
	var zoom_in := _make_button("+", "Zoom in.", "ZoomIn")
	zoom_in.pressed.connect(zoom_by.bind(1.15))
	_camera_row.add_child(zoom_in)
	_inline_camera_buttons.append(zoom_in)
	_camera_menu_button = _make_button("Camera", "Open camera controls.", "CameraMenuButton")
	_camera_menu_button.pressed.connect(_show_camera_menu)
	_camera_menu_button.visible = false
	_mode_row.add_child(_camera_menu_button)
	_mode_row.move_child(_camera_menu_button, 0)
	_camera_menu = PopupMenu.new()
	_camera_menu.name = "CameraControlsMenu"
	_camera_menu.add_item(tr("Front"), CameraMenuAction.FRONT)
	_camera_menu.add_item(tr("Side"), CameraMenuAction.SIDE)
	_camera_menu.add_item(tr("Top"), CameraMenuAction.TOP)
	_camera_menu.add_separator()
	_camera_menu.add_item(tr("Orbit left."), CameraMenuAction.ORBIT_LEFT)
	_camera_menu.add_item(tr("Orbit right."), CameraMenuAction.ORBIT_RIGHT)
	_camera_menu.add_item(tr("Raise the camera."), CameraMenuAction.ORBIT_UP)
	_camera_menu.add_item(tr("Lower the camera."), CameraMenuAction.ORBIT_DOWN)
	_camera_menu.add_separator()
	_camera_menu.add_item(tr("Zoom out."), CameraMenuAction.ZOOM_OUT)
	_camera_menu.add_item(tr("Zoom in."), CameraMenuAction.ZOOM_IN)
	_camera_menu.add_item(tr("Reset"), CameraMenuAction.RESET)
	_camera_menu.add_theme_font_size_override("font_size", UiTheme._font_size(14))
	_camera_menu.id_pressed.connect(_on_camera_menu_action)
	add_child(_camera_menu)
	_sync_toolbar()


func _build_badge() -> void:
	_badge_panel = PanelContainer.new()
	_badge_panel.name = "PreviewSizeBadge"
	_badge_panel.anchor_top = 1.0
	_badge_panel.anchor_bottom = 1.0
	_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_panel.add_theme_stylebox_override("panel", _overlay_style())
	add_child(_badge_panel)
	_scale_badge = Label.new()
	_scale_badge.name = "PreviewSizeLabel"
	_scale_badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scale_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_scale_badge.add_theme_font_size_override("font_size", UiTheme._font_size(15))
	_scale_badge.add_theme_color_override("font_color", Color("#F3F1EB"))
	_scale_badge.text = tr("%s  ·  %s%%  ·  span %.2f m") % [tr("Draft"), "100", 0.0]
	_scale_badge.tooltip_text = tr("Grid spacing: %.2f m between adjacent lines.") % GRID_SPACING
	_badge_panel.add_child(_scale_badge)
	_update_scale_badge()
	_build_compact_notice()


func _build_compact_notice() -> void:
	_compact_notice = PanelContainer.new()
	_compact_notice.name = "CompactPreviewNotice"
	_compact_notice.anchor_left = 0.5
	_compact_notice.anchor_top = 0.5
	_compact_notice.anchor_right = 0.5
	_compact_notice.anchor_bottom = 0.5
	_compact_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compact_notice.add_theme_stylebox_override("panel", _overlay_style())
	add_child(_compact_notice)
	_compact_notice_label = Label.new()
	_compact_notice_label.name = "CompactPreviewNoticeLabel"
	_compact_notice_label.text = tr("Expand the preview for comfortable inspection.")
	_compact_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compact_notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_compact_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_compact_notice_label.add_theme_font_size_override("font_size", UiTheme._font_size(14))
	_compact_notice_label.add_theme_color_override("font_color", Color("#F3F1EB"))
	_compact_notice.add_child(_compact_notice_label)


func _make_button(label: String, hint: String, node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = tr(label)
	button.tooltip_text = tr(hint)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", UiTheme._font_size(14))
	return button


func _apply_preview_fonts() -> void:
	var button_font := UiTheme._font_size(14)
	if is_instance_valid(_time_label): _time_label.add_theme_font_size_override("font_size", button_font)
	if is_instance_valid(_source_preview_label): _source_preview_label.add_theme_font_size_override("font_size", button_font)
	for node: Node in find_children("*", "Button", true, false):
		var button := node as Button
		if is_instance_valid(button) and button.get_theme_font_size("font_size") != button_font:
			button.add_theme_font_size_override("font_size", button_font)
	if is_instance_valid(_scale_badge):
		var badge_font := UiTheme._font_size(15)
		if _scale_badge.get_theme_font_size("font_size") != badge_font:
			_scale_badge.add_theme_font_size_override("font_size", badge_font)
	if is_instance_valid(_camera_menu):
		if _camera_menu.get_theme_font_size("font_size") != button_font:
			_camera_menu.add_theme_font_size_override("font_size", button_font)
	if is_instance_valid(_compact_notice_label):
		var notice_font := UiTheme._font_size(14)
		if _compact_notice_label.get_theme_font_size("font_size") != notice_font:
			_compact_notice_label.add_theme_font_size_override("font_size", notice_font)
	_layout_scale_badge()
	_layout_compact_notice()


func _on_theme_changed() -> void:
	_apply_preview_fonts()
	_layout_initialized = false
	_apply_preview_layout()
	_refresh_camera()


func _overlay_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#111A20")
	style.bg_color.a = 0.92
	style.set_corner_radius_all(4)
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


func _sync_toolbar() -> void:
	if is_instance_valid(_inspect_button):
		_inspect_button.button_pressed = _view_mode == "inspect"
		_compare_button.button_pressed = _view_mode == "compare"
		_original_button.button_pressed = _comparison_original
		_draft_button.button_pressed = not _comparison_original
		_original_button.disabled = _view_mode != "compare"
		_draft_button.disabled = _view_mode != "compare"
		_comparison_side_button.text = tr("Original") if _comparison_original else tr("Draft")
		_comparison_side_button.button_pressed = _comparison_original
		_comparison_side_button.disabled = _view_mode != "compare"


func _apply_preview_layout() -> void:
	var compact := size.x < 600.0
	var short := size.y < 180.0 * minf(UiTheme.text_scale, 1.5)
	var popup_camera := short or UiTheme.text_scale >= 1.5
	var compact_controls := UiTheme.text_scale >= 1.5
	if _layout_initialized and compact == _compact_layout and short == _short_layout and popup_camera == _popup_camera and compact_controls == _compact_controls and is_equal_approx(size.x, _layout_width):
		return
	# Capture focus before hiding the outgoing controls; hiding them clears it.
	var focused: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var camera_focus_target: Control = null
	if popup_camera and focused is Button and _inline_camera_buttons.has(focused):
		camera_focus_target = _camera_menu_button
	elif not popup_camera and focused == _camera_menu_button:
		camera_focus_target = _inline_camera_buttons[0]
	_layout_initialized = true
	_compact_layout = compact
	_short_layout = short
	_popup_camera = popup_camera
	_compact_controls = compact_controls
	_layout_width = size.x
	for camera_button: Button in _inline_camera_buttons:
		camera_button.visible = not popup_camera
	_camera_menu_button.visible = popup_camera
	_camera_panel.visible = not popup_camera
	_original_button.visible = not compact_controls
	_draft_button.visible = not compact_controls
	_comparison_side_button.visible = compact_controls
	_reset_button.visible = not compact_controls
	_compact_notice.visible = short
	var toolbar_top := _toolbar_top_offset(compact)
	if short:
		_viewport_container.offset_top = toolbar_top
		_viewport_container.offset_bottom = 0.0
		_toolbar_panel.offset_left = 0.0 if compact else 8.0
		_toolbar_panel.offset_right = 0.0 if compact else -8.0
	elif compact:
		_toolbar_panel.offset_left = 0.0
		_toolbar_panel.offset_right = 0.0
		_camera_panel.offset_left = 0.0
		_camera_panel.offset_right = 0.0
		_toolbar_panel.offset_top = 8.0
		if popup_camera:
			_viewport_container.offset_top = toolbar_top
			_viewport_container.offset_bottom = -42.0
		else:
			_viewport_container.offset_top = 82.0
			_viewport_container.offset_bottom = -42.0
		_camera_panel.anchor_top = 0.0
		_camera_panel.anchor_bottom = 0.0
		_camera_panel.offset_top = toolbar_top
		_camera_panel.offset_bottom = toolbar_top + 36.0
	else:
		_toolbar_panel.offset_left = 8.0
		_toolbar_panel.offset_right = -8.0
		_viewport_container.offset_top = toolbar_top
		_viewport_container.offset_bottom = 0.0
		_camera_panel.anchor_top = 1.0
		_camera_panel.anchor_bottom = 1.0
		_camera_panel.offset_left = 8.0
		_camera_panel.offset_top = -44.0
		_camera_panel.offset_right = -8.0
		_camera_panel.offset_bottom = -8.0
	_layout_scale_badge()
	_layout_compact_notice()
	if is_instance_valid(_camera_menu):
		_camera_menu.hide()
	if is_instance_valid(camera_focus_target) and camera_focus_target.is_visible_in_tree():
		camera_focus_target.grab_focus()


func _toolbar_top_offset(compact: bool) -> float:
	var available_width := maxf(1.0, size.x - (10.0 if compact else 26.0))
	var row_width := 0.0
	var row_height := 0.0
	var row_count := 1
	for child: Node in _mode_row.get_children():
		var control := child as Control
		if not is_instance_valid(control) or not control.visible:
			continue
		var minimum := control.get_combined_minimum_size()
		if row_width > 0.0 and row_width + 4.0 + minimum.x > available_width:
			row_count += 1
			row_width = minimum.x
		else:
			row_width += (4.0 if row_width > 0.0 else 0.0) + minimum.x
		row_height = maxf(row_height, minimum.y)
	var scaled_height := 44.0 + maxf(0.0, UiTheme._font_size(14) - 14.0) * 1.25
	if row_count > 1:
		scaled_height += float(row_count - 1) * (row_height + 2.0)
	return maxf(44.0, scaled_height)


func _update_scale_badge() -> void:
	if not is_instance_valid(_scale_badge):
		return
	_badge_panel.visible = is_instance_valid(_airplane_root)
	if not _badge_panel.visible:
		return
	var displayed_scale := _visible_model_scale()
	var displayed_span := _model_bounds.size.x * displayed_scale
	var shown_name := tr("Original") if _view_mode == "compare" and _comparison_original else tr("Draft")
	var percent := displayed_scale * 100.0
	var percent_text := str(int(roundf(percent))) if is_equal_approx(percent, roundf(percent)) else String.num(percent, 2)
	_scale_badge.text = tr("%s  ·  %s%%  ·  span %.2f m") % [shown_name, percent_text, displayed_span]
	_scale_badge.tooltip_text = tr("Grid spacing: %.2f m between adjacent lines. Span is the model's X-axis tip-to-tip extent.") % GRID_SPACING
	_layout_scale_badge()


func _layout_scale_badge() -> void:
	if not is_instance_valid(_badge_panel) or not is_instance_valid(_scale_badge):
		return
	var available_width := maxf(96.0, size.x - 16.0)
	var font: Font = _scale_badge.get_theme_font("font")
	var font_size := _scale_badge.get_theme_font_size("font_size")
	var natural_width := font.get_string_size(_scale_badge.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var badge_width := minf(available_width, maxf(96.0, natural_width + 18.0))
	var content_width := maxf(1.0, badge_width - 18.0)
	var line_count := maxi(1, ceili(natural_width / content_width))
	var font_height := font.get_height(font_size)
	var badge_height := maxf(26.0, float(line_count) * font_height + 10.0)
	_badge_panel.custom_minimum_size = Vector2(badge_width, badge_height)
	_badge_panel.anchor_top = 1.0
	_badge_panel.anchor_bottom = 1.0
	_badge_panel.offset_top = -badge_height - 6.0
	_badge_panel.offset_bottom = -6.0
	if _compact_layout:
		_badge_panel.anchor_left = 0.0
		_badge_panel.anchor_right = 0.0
		_badge_panel.offset_left = 8.0
		_badge_panel.offset_right = 8.0 + badge_width
	else:
		_badge_panel.anchor_left = 1.0
		_badge_panel.anchor_right = 1.0
		_badge_panel.offset_left = -8.0 - badge_width
		_badge_panel.offset_right = -8.0


func _layout_compact_notice() -> void:
	if not is_instance_valid(_compact_notice) or not is_instance_valid(_compact_notice_label):
		return
	var font: Font = _compact_notice_label.get_theme_font("font")
	var font_size := _compact_notice_label.get_theme_font_size("font_size")
	var natural_width := font.get_string_size(_compact_notice_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var notice_width := minf(maxf(96.0, size.x - 24.0), natural_width + 18.0)
	var content_width := maxf(1.0, notice_width - 18.0)
	var line_count := maxi(1, ceili(natural_width / content_width))
	var notice_height := maxf(26.0, float(line_count) * font.get_height(font_size) + 10.0)
	_compact_notice.custom_minimum_size = Vector2(notice_width, notice_height)
	_compact_notice.anchor_left = 0.5
	_compact_notice.anchor_top = 0.5
	_compact_notice.anchor_right = 0.5
	_compact_notice.anchor_bottom = 0.5
	_compact_notice.offset_left = -notice_width * 0.5
	_compact_notice.offset_top = -notice_height * 0.5
	_compact_notice.offset_right = notice_width * 0.5
	_compact_notice.offset_bottom = notice_height * 0.5


func _on_resized() -> void:
	_apply_preview_layout()
	_refresh_camera()


func _request_redraw() -> void:
	if is_instance_valid(_viewport) and _viewport_container.is_visible_in_tree():
		# Power Off clears lighting transients. Keep the clock running so a
		# later switch to All shows the current phase, including after orbit.
		var still_dark := _lighting_profile.has("installation") and not _lighting_is_original_view \
			and not is_instance_valid(_smoke) and not _pass_visible() and _preview_power_mode() == "off"
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _playing and not still_dark else SubViewport.UPDATE_ONCE


func _is_in_aircraft_viewport(global_point: Vector2) -> bool:
	if not is_instance_valid(_viewport_container) or not _viewport_container.get_global_rect().has_point(global_point):
		return false
	for node: Node in find_children("*", "Button", true, false):
		var button := node as Button
		if is_instance_valid(button) and button.get_global_rect().has_point(global_point):
			return false
	return true


func _input(event: InputEvent) -> void:
	if is_instance_valid(_camera_menu) and _camera_menu.visible:
		return
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if mouse_button.pressed and _is_in_aircraft_viewport(mouse_button.global_position):
				_dragging = true
				_last_pointer_position = mouse_button.global_position
				grab_focus()
				get_viewport().set_input_as_handled()
			elif not mouse_button.pressed and _dragging:
				_dragging = false
				get_viewport().set_input_as_handled()
		elif mouse_button.pressed and _is_in_aircraft_viewport(mouse_button.global_position):
			if mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
				zoom_by(pow(1.12, Wheel.notches(mouse_button)))
				get_viewport().set_input_as_handled()
			elif mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				zoom_by(pow(1.12, -Wheel.notches(mouse_button)))
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		if _is_in_aircraft_viewport(motion.global_position) and _is_in_aircraft_viewport(_last_pointer_position):
			var delta := motion.global_position - _last_pointer_position
			orbit_by(-delta.x * 0.35, -delta.y * 0.35)
		_last_pointer_position = motion.global_position
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if not has_focus() or event.is_echo():
		return
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed:
		return
	match key_event.keycode:
		KEY_LEFT:
			orbit_by(-10.0, 0.0)
		KEY_RIGHT:
			orbit_by(10.0, 0.0)
		KEY_UP:
			orbit_by(0.0, 10.0)
		KEY_DOWN:
			orbit_by(0.0, -10.0)
		KEY_PLUS, KEY_EQUAL:
			zoom_by(1.15)
		KEY_MINUS:
			zoom_by(1.0 / 1.15)
		KEY_1:
			set_standard_view("front")
		KEY_2:
			set_standard_view("side")
		KEY_3:
			set_standard_view("top")
		KEY_R:
			reset_view()
		_:
			return
	get_viewport().set_input_as_handled()


func _show_camera_menu() -> void:
	if not is_instance_valid(_camera_menu) or not is_instance_valid(_camera_menu_button):
		return
	var button_rect := _camera_menu_button.get_global_rect()
	var local_position: Vector2 = get_global_transform_with_canvas().affine_inverse() * button_rect.position
	var window_size: Vector2i = get_window().size
	_camera_menu.max_size = Vector2i(maxi(160, window_size.x - 16), maxi(120, window_size.y - 24))
	_camera_menu.popup_on_parent(Rect2(local_position, button_rect.size))


func _toggle_comparison_side() -> void:
	set_comparison_original(not _comparison_original)


func _on_camera_menu_action(action: int) -> void:
	match action:
		CameraMenuAction.FRONT:
			set_standard_view("front")
		CameraMenuAction.SIDE:
			set_standard_view("side")
		CameraMenuAction.TOP:
			set_standard_view("top")
		CameraMenuAction.ORBIT_LEFT:
			orbit_by(-10.0, 0.0)
		CameraMenuAction.ORBIT_RIGHT:
			orbit_by(10.0, 0.0)
		CameraMenuAction.ORBIT_UP:
			orbit_by(0.0, 10.0)
		CameraMenuAction.ORBIT_DOWN:
			orbit_by(0.0, -10.0)
		CameraMenuAction.ZOOM_OUT:
			zoom_by(1.0 / 1.15)
		CameraMenuAction.ZOOM_IN:
			zoom_by(1.15)
		CameraMenuAction.RESET:
			reset_view()


func set_presentation(profile: Dictionary) -> void:
	if _profile == profile: return
	var appearance_changed: bool = _profile.get("paint", []) != profile.get("paint", []) \
		or _profile.get("markings", []) != profile.get("markings", []) \
		or _profile.get("binding", {}) != profile.get("binding", {})
	# Lighting skins compose the painted finish, so paint changes also invalidate them.
	var lighting_changed: bool = appearance_changed or _profile.get("lighting", {}) != profile.get("lighting", {})
	var smoke_changed := false
	for key: String in ["smoke", "version", "binding", "visual_seed", "schedule_policy"]:
		if _profile.get(key) != profile.get(key):
			smoke_changed = true
			break
	_profile = profile.duplicate(true)
	var lighting_value: Variant = _profile.get("lighting", LightingProfile.defaults())
	_lighting_profile = lighting_value.duplicate(true) if lighting_value is Dictionary else LightingProfile.defaults()
	if smoke_changed:
		_configure_smoke()
	else:
		# Keep the existing edit-reset behavior without replacing unchanged configuration.
		reset_playback()
	if appearance_changed and not _airplane.is_empty():
		if is_instance_valid(_lighting_rig):
			_lighting_rig.dispose()
		Customization.apply(_airplane, {} if _view_mode == "compare" and _comparison_original else _profile)
	if lighting_changed:
		_configure_lighting()
	_refresh_model_presentation(false)
	_sync_playback_controls()
	_request_redraw()


func _build_playback() -> void:
	_play_button = _make_button("Play preview", "Play the isolated Workshop lighting and smoke preview.", "PreviewPlay")
	_play_button.pressed.connect(toggle_playback)
	_restart_button = _make_button("Restart preview", "Restart the isolated preview playhead.", "PreviewSmokeReset")
	_restart_button.pressed.connect(reset_playback)
	_stop_emission_button = _make_button("Stop emission", "Stop new smoke births. Existing puffs keep fading while the preview runs.", "PreviewStopEmission")
	_stop_emission_button.pressed.connect(stop_emission)
	_fit_plume_button = _make_button("Fit plume", "Fit the complete bounded smoke plume and aircraft in the preview.", "PreviewFitPlume")
	_fit_plume_button.toggle_mode = true
	_fit_plume_button.toggled.connect(set_fit_plume)
	_time_label = Label.new()
	_time_label.add_theme_font_size_override("font_size", UiTheme._font_size(14))
	_time_label.text = "0.0 s"
	var wind := OptionButton.new()
	wind.add_theme_font_size_override("font_size", UiTheme._font_size(14))
	wind.name = "PreviewWind"
	for title: String in ["Light wind", "Still air", "Crosswind"]: wind.add_item(tr(title))
	wind.item_selected.connect(func(index: int) -> void:
		_preview_wind = [Vector3(0, 0, 1.5), Vector3.ZERO, Vector3(2.0, 0, 0)][index]
		reset_playback())
	_motion_selector = OptionButton.new()
	_motion_selector.name = "PreviewMotion"
	_motion_selector.add_item(tr("Stationary"))
	_motion_selector.add_item(tr("Illustrative pass"))
	_motion_selector.tooltip_text = tr("Six-second visual pass; residual smoke fades before pause. No flight simulation. Changing motion clears the puffs.")
	_motion_selector.item_selected.connect(func(index: int) -> void:
		set_motion_mode("stationary" if index == 0 else "pass"))
	for control: Control in [_play_button, _restart_button, _time_label, _stop_emission_button, _fit_plume_button, wind, _motion_selector]:
		_playback_controls.append(control)
		_mode_row.add_child(control)
		control.visible = false
	for control: Control in [_stop_emission_button, _fit_plume_button, wind, _motion_selector]:
		_smoke_only_controls.append(control)
	_source_preview_label = Label.new()
	_source_preview_label.text = tr("Illustrative running engine")
	_source_preview_label.add_theme_font_size_override("font_size", UiTheme._font_size(14))
	_source_preview_label.visible = false
	_mode_row.add_child(_source_preview_label)
	_rate_feedback = Label.new()
	_rate_feedback.name = "SmokeResolvedRates"
	_rate_feedback.add_theme_font_size_override("font_size", UiTheme._font_size(12))
	# A wrapping Label otherwise reports almost no minimum width to HFlowContainer,
	# which can turn the toolbar into a column of single characters.
	_rate_feedback.custom_minimum_size.x = 280.0
	_rate_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rate_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rate_feedback.visible = false
	_playback_controls.append(_rate_feedback)
	_smoke_only_controls.append(_rate_feedback)
	_mode_row.add_child(_rate_feedback)


func _dispose_smoke() -> void:
	if is_instance_valid(_smoke):
		_stage.remove_child(_smoke)
		_smoke.queue_free()
		_smoke = null


func _configure_smoke() -> void:
	if not is_instance_valid(_stage) or _airplane.is_empty(): return
	# Dispose before reset: resetting a pool that is about to be discarded creates
	# an entire extra generation of GPU emitters for no visible result.
	_dispose_smoke()
	reset_playback()
	_stop_emission_button.disabled = _emission_stopped
	_fit_plume_button.button_pressed = _fit_plume
	_has_source_preview = false
	var source_slots: Array = _airplane.get("customization_bindings", {}).get("smoke_slots", []).filter(func(slot: Dictionary) -> bool: return slot.kind == "source")
	for entry: Dictionary in _profile.get("smoke", []):
		if entry.enabled and source_slots.any(func(slot: Dictionary) -> bool: return slot.id == entry.slot): _has_source_preview = true
	_source_preview_label.visible = _has_source_preview and _sample == null
	_layout_initialized = false
	_apply_preview_layout()
	if _profile.get("smoke", []).is_empty():
		_sync_playback_controls()
		_sync_rate_feedback()
		return
	var smoke_bindings: Dictionary = _airplane.get("customization_bindings", {})
	if smoke_bindings.is_empty():
		_sync_rate_feedback()
		return
	_smoke = ProfileSmoke.new()
	_stage.add_child(_smoke)
	if not _smoke.configure(_profile, smoke_bindings):
		_smoke.queue_free()
		_smoke = null
	_sync_playback_controls()
	_sync_rate_feedback()
	# Preview intentionally remains still until the user requests playback.


func _sync_playback_controls() -> void:
	var has_model := is_instance_valid(_airplane_root)
	var has_smoke: bool = has_model and not _profile.get("smoke", []).is_empty()
	var has_lighting: bool = has_model and str(_lighting_profile.get("selection", "inherit")) in ["preset", "custom"] \
		and (not _lighting_profile.get("zones", []).is_empty() or not _lighting_profile.get("effects", []).is_empty())
	if _sample != null:
		has_smoke = false
		has_lighting = true
	var show_playback: bool = has_smoke or has_lighting
	_play_button.visible = show_playback
	_restart_button.visible = show_playback
	_time_label.visible = show_playback
	for control: Control in _smoke_only_controls:
		control.visible = has_smoke
	var play_label := "Play preview" if has_lighting else "Play smoke"
	var pause_label := "Pause preview" if has_lighting else "Pause smoke"
	_play_button.text = tr(pause_label if _playing else play_label)
	_restart_button.text = tr("Restart preview" if has_lighting else "Restart smoke")
	_play_button.disabled = not has_model or (_view_mode == "compare" and _comparison_original)
	_restart_button.disabled = not has_model or (_view_mode == "compare" and _comparison_original)
	_source_preview_label.visible = has_smoke and _has_source_preview


func toggle_playback() -> void:
	if _sample != null:
		if not _playing and _sample_seconds >= _sample.SAMPLE_END / 240.0:
			_sample_seconds = 0.0
		_playing = not _playing
		set_process(_playing)
		_sync_playback_controls()
		_show_canopy()
		return
	if not is_instance_valid(_smoke) and not is_instance_valid(_lighting_rig): return
	if not _playing and _view_mode == "compare" and _comparison_original: return
	if not _playing and _pass_visible() and _playhead_tick >= _pass_tail_end_tick():
		reset_playback()
	_playing = not _playing
	if _toy_inspect:
		_refresh_camera()
	set_process(_playing)
	if _playing:
		if is_instance_valid(_smoke):
			_smoke.play()
			if _emission_stopped: _smoke.stop()
		if is_instance_valid(_smoke) and _playhead_tick == 0:
			_smoke.advance(0.0, _preview_pose(0), _preview_wind,
				1.0, _preview_source_sample())
		_advance_lighting(true)
		_sync_playback_controls()
		if is_instance_valid(_smoke): _sync_rate_feedback()
		_request_redraw()
	else:
		if is_instance_valid(_smoke): _smoke.pause()
		_advance_lighting(false)
		_sync_playback_controls()
		_request_redraw()


func reset_playback() -> void:
	_playing = false
	if _sample != null:
		set_process(false)
		_sample_seconds = 0.0
		_sync_playback_controls()
		_show_canopy()
		return
	_reset_aircraft_playback()


func _reset_aircraft_playback() -> void:
	if _sample == null:
		_playing = false
		set_process(false)
	if _toy_inspect:
		_refresh_camera()
	_emission_stopped = false
	_emission_stop_tick = -1
	_playhead_tick = 0
	_playhead_seconds = 0.0
	_apply_preview_pose()
	if is_instance_valid(_play_button): _play_button.text = tr("Play smoke")
	if is_instance_valid(_stop_emission_button):
		_stop_emission_button.disabled = false
		_stop_emission_button.text = tr("Stop emission")
	if is_instance_valid(_time_label) and _sample == null: _time_label.text = "0.0 s"
	if is_instance_valid(_smoke): _smoke.reset()
	if is_instance_valid(_lighting_rig): _lighting_rig.reset()
	_advance_lighting()
	_sync_playback_controls()
	_request_redraw()


func stop_emission() -> void:
	if not is_instance_valid(_smoke) or _emission_stopped: return
	_smoke.stop()
	_emission_stopped = true
	_emission_stop_tick = _playhead_tick
	_stop_emission_button.disabled = true
	_stop_emission_button.text = tr("Emission stopped")
	_request_redraw()
	_sync_rate_feedback()


func set_fit_plume(enabled: bool) -> void:
	if _fit_plume == enabled: return
	_fit_plume = enabled
	if enabled:
		_zoom = 1.0
	if is_instance_valid(_fit_plume_button): _fit_plume_button.button_pressed = enabled
	_refresh_camera()


func _exit_tree() -> void:
	if _playing: toggle_playback()
	if is_instance_valid(_lighting_rig):
		_lighting_rig.dispose()


func _process(delta: float) -> void:
	if not _playing or not is_visible_in_tree(): return
	if _view_mode == "compare" and _comparison_original: return
	if not is_finite(delta) or delta <= 0.0: return
	if _sample != null:
		var end: float = _sample.SAMPLE_END / 240.0
		_sample_seconds = minf(end, _sample_seconds + minf(delta, 0.1))
		if _sample_seconds >= end:
			toggle_playback()
		else:
			_show_canopy()
		return
	_playhead_seconds += minf(delta, 0.1)
	var next := int(floor(_playhead_seconds * 240.0 + 0.0000001))
	if _pass_visible() and _playhead_tick < PASS_TICKS:
		next = mini(next, PASS_TICKS)
	var dt := float(next - _playhead_tick) / 240.0
	_playhead_tick = next
	_apply_preview_pose()
	if is_instance_valid(_smoke):
		_smoke.advance(dt, _preview_pose(_playhead_tick),
			_preview_wind, 1.0, _preview_source_sample())
		_sync_rate_feedback()
	_advance_lighting(_playing)
	if _fit_plume and is_instance_valid(_smoke): _refresh_camera()
	_time_label.text = "%.1f s" % (float(_playhead_tick) / 240.0)
	if _pass_visible() and _playhead_tick >= PASS_TICKS:
		if not _emission_stopped:
			stop_emission()
		if _playhead_tick >= _pass_tail_end_tick():
			toggle_playback()


## Local preview choice only: never saved into the build or passed to a trial.
func set_motion_mode(mode: String) -> void:
	if mode not in ["stationary", "pass"] or mode == _motion_mode: return
	_motion_mode = mode
	_motion_selector.select(0 if mode == "stationary" else 1)
	reset_playback()
	if mode == "pass": set_standard_view("side")
	_refresh_model_presentation()


func _pass_visible() -> bool:
	return _motion_mode == "pass" and not _profile.get("smoke", []).is_empty() \
		and not (_view_mode == "compare" and _comparison_original)


func _pass_distance() -> float:
	return maxf(_model_bounds.size.x, 0.5) * _visible_model_scale() * PASS_SPANS


func _apply_preview_pose() -> void:
	if not is_instance_valid(_rig): return
	_rig.position = Vector3.ZERO
	if _pass_visible():
		var pass_fraction := clampf(float(_playhead_tick) / PASS_TICKS, 0.0, 1.0)
		_rig.position.z = (0.5 - pass_fraction) * _pass_distance()


func _pass_tail_end_tick() -> int:
	var stopped_at := _emission_stop_tick if _emission_stop_tick >= 0 else PASS_TICKS
	var maximum_lifetime := 0.0
	for entry: Dictionary in _profile.get("smoke", []):
		if bool(entry.get("enabled", false)):
			maximum_lifetime = maxf(maximum_lifetime, float(entry.get("lifetime_s", 0.0)))
	return stopped_at + int(ceil(maximum_lifetime * 240.0)) + 24


func _preview_pose(tick: int) -> Dictionary:
	var camera_distance := 0.0
	if is_instance_valid(_camera) and is_instance_valid(_rig):
		camera_distance = _camera.global_position.distance_to(_rig.global_position)
	return {
		"tick": tick,
		"slot_transforms": Customization.smoke_transforms(_airplane),
		"camera_distance_m": camera_distance,
	}


func _preview_source_sample() -> Dictionary:
	return {kind = str(_airplane.get("physical_propulsion_kind", "")), running = true, level = 1.0}


func _sync_rate_feedback() -> void:
	if not is_instance_valid(_rate_feedback):
		return
	if not is_instance_valid(_smoke):
		_rate_feedback.text = tr("Resolved preview rate is unavailable.")
		return
	var info: Dictionary = _smoke.budget_info()
	var rates: Dictionary = info.get("resolved_rates_hz", {})
	var parts: PackedStringArray = []
	for entry: Dictionary in _profile.get("smoke", []):
		if not bool(entry.get("enabled", false)):
			continue
		var slot_id := str(entry.get("slot", ""))
		var outlet_name := slot_id
		for slot: Dictionary in _airplane.get("customization_bindings", {}).get("smoke_slots", []):
			if str(slot.get("id", "")) == slot_id:
				outlet_name = str(slot.get("label", slot_id))
				break
		var rate_info: Variant = rates.get(slot_id, {})
		var rate_value: Variant = rate_info.get("resolved_hz", 0.0) if rate_info is Dictionary else 0.0
		var rate := float(rate_value) if typeof(rate_value) in [TYPE_INT, TYPE_FLOAT] else 0.0
		if not is_finite(rate):
			rate = 0.0
		parts.append(tr("%s: %.1f puffs/s") % [tr(outlet_name), rate])
	if parts.is_empty():
		_rate_feedback.text = tr("No enabled emitters.")
		return
	_rate_feedback.text = tr("Resolved preview rates: ") + ", ".join(parts)
	if bool(info.get("saturated", false)):
		_rate_feedback.text += " · " + tr("budget limited")
