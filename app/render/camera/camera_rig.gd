# CAM-02: the flight's camera rig (docs/plans/camera-views.md §4). One Camera3D, one active view:
#   pilot    the RC pilot's eyes at the field's station (render/pilot_camera.gd), auto-zoom (Z) and manual zoom;
#   chase    horizon-locked follow behind the flight path (chase_view.gd);
#   orbit    a sphere around the airplane, right mouse drag and wheel (orbit_view.gd);
#   closeup  the rigid inspection offset (Spec.INSPECT_OFFSET);
#   fpv      the active optical mount on the drawn vehicle datum, when the route supplies one.
# Presentation only: it reads the interpolated render pose main.gd draws the airplane with and never writes the
# session. Pilot and close-up delegate to PilotCamera, so their pictures are unchanged when no zoom is applied.
extends RefCounted

signal fpv_look_active_changed(active: bool)
signal listener_relocated

const Spec := preload("res://spec.gd")
const PilotCamera := preload("res://render/pilot_camera.gd")
const CameraMath := preload("res://render/camera/camera_math.gd")
const CameraSettings := preload("res://render/camera/camera_settings.gd")
const FpvOptics := preload("res://render/camera/fpv_optics.gd")
const FpvNativeOptics := preload("res://render/camera/fpv_native_optics.gd")
const FpvGimbal := preload("res://render/camera/fpv_gimbal.gd")
const ChaseView := preload("res://render/camera/chase_view.gd")
const OrbitView := preload("res://render/camera/orbit_view.gd")
const FlybyView := preload("res://render/camera/flyby_view.gd")
const Reconstruction := preload("res://render/reconstruction.gd")

## Common view IDs keep their order for existing selectors. An installed FPV mount adds one final choice.
const VIEWS := ["pilot", "chase", "flyby", "orbit", "closeup"]
## Names the input panel, captures and evidence show (the historical "pilot" and "close-up" are kept).
const NAMES := { pilot = "pilot", chase = "chase", flyby = "fly-by", orbit = "orbit", closeup = "close-up", fpv = "FPV" }
## One +/− step or wheel notch: a quarter of a doubling.
const ZOOM_STEP := 1.189207115002721 # 2^(1/4)
## Pilot manual zoom limits (multiplies tan(fov/2): < 1 narrows) and chase boom limits.
const PILOT_ZOOM_MIN := 0.125
const PILOT_ZOOM_MAX := 2.0
const CHASE_ZOOM_MIN := 0.4
const CHASE_ZOOM_MAX := 4.0
## A changed zoom law or factor reaches its new FOV smoothly (half-life, s); a moving airplane is tracked without lag.
const FOV_JUMP_HALF_LIFE := 0.15
const PILOT_FOV_MIN := 1.0
const PILOT_FOV_MAX := 120.0
## CAM-02b: near plane per view (m). Compatibility's 24-bit depth step grows as z²/near (0.6 m at 1 km with 0.1 m),
## so each view takes the largest near plane its closest geometry allows. Pilot: the nearest surface is the station
## barrier, 1.11 m from the eye (CAM-02b probe), still 0.52 m deep at the widest manual zoom. Chase and close-up stay
## ≥ 1 m from the airframe. The orbit can come within centimetres of a wing tip, so its near plane shrinks with distance.
const NEAR_M := { pilot = 0.5, chase = 0.25, flyby = 0.5, closeup = 0.25 }
const ORBIT_NEAR_MIN := 0.05
const ORBIT_NEAR_MAX := 0.25
## CAM-06b: the horizon tilt keeps the aircraft within this share of the half-frame from the centre and lifts the
## horizon this share of the half-frame above the bottom edge; it eases in or out with this half-life (s).
const HORIZON_KEEP := 0.75
const HORIZON_MARGIN := 0.3
const HORIZON_EASE_HALF_LIFE := 0.25
## CAM-28: the most the picture may turn about the view axis (°/s); an exact pass beside the zenith turned 2388°/s.
const OVERHEAD_ROLL_RATE := 180.0
## CAM-27: the close-up's view of a wreck (the crash director's former fixed framing, now kept on the wreck itself).
const WRECK_CLOSEUP_OFFSET := Vector3(5.0, 3.2, 6.0)
const WRECK_CLOSEUP_FOV := 58.0
const WRECK_CLEARANCE_M := 0.6
## The held chase narrows its FOV so a wreck that slid away still spans this share of the frame height, like an
## operator zooming in; never narrower than WRECK_CHASE_MIN_FOV, never wider than the chase's own FOV.
const WRECK_FRAME_SHARE := 0.25
const WRECK_CHASE_MIN_FOV := 12.0

var camera: Camera3D
var view := "pilot"
var fixed_pilot_eye := false:
	set(value):
		fixed_pilot_eye = value
		if value and view != "pilot":
			set_view("pilot")
var _fpv_mount := Transform3D.IDENTITY
var _fpv_authored_hfov := 0.0
var _fpv_preferred_hfov := 0
var _fpv_hfov_deg := 0.0 # Zero until a mount is admitted.
var _fpv_near_m := 0.0
var _fpv_gimbal: FpvGimbal
var _fpv_control_mode := "manual"
var _fpv_axis_mode := "angle"
var _fpv_axis_gain := Vector2.ONE
var _fpv_controls_configured := false
var use_engine_transform := true
var _native_optics_requested := false
var _allow_macos_optics := false
var _native_optics: FpvNativeOptics
var _fpv_backend := "pending"
var _fpv_look_active := false
var auto_zoom := true
## Pilot view: multiplies tan(fov/2) on top of the auto-zoom law (1 = the law's own FOV).
var pilot_zoom := 1.0
## CAM-26: the vehicle's own pilot zoom, which Backspace restores (the helicopter needs more screen than an airplane).
var default_pilot_zoom := 1.0
## CAM-17: the pilot view's widest vertical FOV (deg), the player's setting; the auto-zoom narrows from it.
var base_fov := float(Spec.CAMERA.fov_deg)
## CAM-06/06b/28 pilot aids, all off by default until the pilot picks them (CAM-22): the auto-zoom law
## (PilotCamera.ZOOM_LAWS), a tilt toward the horizon that keeps the aircraft in frame, and a cap on how fast the
## picture may roll when the aircraft passes overhead.
var zoom_law := "constant"
var horizon_bias := false
var overhead_smoothing := false
## CAM-18: magnifier inset mode ("off", "auto", "on"); the route's Magnifier node draws it.
var magnifier := "off"
var _bias_amount := 0.0 # 0 → 1 as the horizon tilt eases in or out
var _screen_up := Vector3.ZERO # the overhead-smoothed screen up (ZERO: follow the exact one)
## Landscape review (L0): (azimuth, elevation) in degrees from the pilot's eye; NAN follows the airplane.
var look := Vector2(NAN, NAN):
	set(value):
		look = value
		_sync_fpv_look()
var look_height := 1.7
var chase := ChaseView.new()
var orbit := OrbitView.new()
var flyby := FlybyView.new()
## Direction toward the sun (render), set by the route each frame; the fly-by stands with the sun behind it.
var light_direction := Vector3.ZERO
var _span := 1.5
var _fov_offset := 0.0 # ln(tan) difference still being blended out after a zoom change
var _absorb_from := NAN # the FOV on screen just before a zoom change
var _orbit_primed := false
## The eye the orbit started from this frame (INF otherwise): focus() re-anchors that start on the wreck (CAM-27).
var _orbit_entry_eye := Vector3.INF
var _placed := false # the camera has been placed by a view at least once (orbit can start from it)
var _history_chase_zoom := NAN
var pending_history_reset := ""
var _pending_listener_cut := false


func _init(rig_camera: Camera3D, span: float) -> void:
	camera = rig_camera
	set_span(span)


func set_span(span: float) -> void:
	_span = span
	chase.configure(span)
	orbit.configure(span)
	flyby.configure(span)


static func is_view(id: String) -> bool:
	return id in VIEWS or id == "fpv"


## View IDs available to this activity, in the same order used by cycle().
func available_views() -> Array:
	if fixed_pilot_eye:
		return ["pilot"]
	return VIEWS + ["fpv"] if _fpv_hfov_deg > 0.0 else VIEWS


## Lens relative to the visual model datum. Its basis must be a proper rotation.
## A refused replacement preserves the admitted lens, optics and current view.
func set_fpv_mount(mount: Transform3D, hfov_deg: float, near_m: float, look_limits_deg := Vector2.ZERO,
		negative_travel_deg: Variant = null, slew_deg_s := FpvGimbal.DEFAULT_SLEW) -> bool:
	if negative_travel_deg != null and not negative_travel_deg is Vector2:
		return false
	var negative: Vector2 = look_limits_deg if negative_travel_deg == null else negative_travel_deg
	if not FpvGimbal.valid_servos(look_limits_deg, negative, slew_deg_s):
		return false
	if not FpvOptics.is_valid_frame(mount) or not (mount.basis.transposed() * mount.basis).is_equal_approx(Basis.IDENTITY):
		return false
	var projection_hfov := PilotCamera.projection_value(hfov_deg)
	var projection_near := PilotCamera.projection_value(near_m)
	if not is_finite(projection_hfov) or projection_hfov <= 0.0 or projection_hfov >= 180.0 \
			or not is_instance_valid(camera) or not is_finite(projection_near) or projection_near <= 0.0 or projection_near >= camera.far:
		return false
	var movable := look_limits_deg != Vector2.ZERO or negative != Vector2.ZERO
	var new_mount := mount != _fpv_mount or movable != (_fpv_gimbal != null)
	if movable and _fpv_gimbal != null:
		new_mount = new_mount or look_limits_deg != _fpv_gimbal.limits_deg \
			or negative != _fpv_gimbal.negative_travel_deg or slew_deg_s != _fpv_gimbal.slew_deg_s
	var effective_hfov := CameraSettings.onboard_hfov(_fpv_preferred_hfov, hfov_deg)
	if view == "fpv" and (new_mount or effective_hfov != _fpv_hfov_deg or near_m != _fpv_near_m):
		queue_history_reset("camera_fpv_mount_changed", _fpv_mount.origin != mount.origin)
	if new_mount:
		_fpv_gimbal = FpvGimbal.new(look_limits_deg, negative, slew_deg_s) if movable else null
	_fpv_mount = mount
	_fpv_authored_hfov = hfov_deg
	_fpv_hfov_deg = effective_hfov
	_fpv_near_m = near_m
	_sync_fpv_look()
	return true


func set_fpv_hfov_preference(value: int) -> void:
	_fpv_preferred_hfov = value
	if _fpv_authored_hfov <= 0.0:
		return
	var effective := CameraSettings.onboard_hfov(value, _fpv_authored_hfov)
	if view == "fpv" and effective != _fpv_hfov_deg:
		queue_history_reset("camera_fpv_fov_changed")
	_fpv_hfov_deg = effective


## Backend selection is independent of the aircraft physics session. A native request loads
## the receipt-checked extension on the first active FPV composition or manual joint step.
func set_fpv_optics_backend(id: String, experimental_macos := false) -> bool:
	if id not in ["godot_transform_ops", "gdscript_reference", "native_gdextension"]:
		return false
	var wants_native := id == "native_gdextension"
	if wants_native != _native_optics_requested or experimental_macos != _allow_macos_optics:
		_native_optics = null
	_native_optics_requested = wants_native
	_allow_macos_optics = experimental_macos
	use_engine_transform = id == "godot_transform_ops"
	_fpv_backend = "pending"
	return true


func clear_fpv_mount() -> void:
	_fpv_gimbal = null
	_fpv_authored_hfov = 0.0
	_fpv_hfov_deg = 0.0
	if view == "fpv":
		set_view("pilot")


func view_name() -> String:
	return "chase 3D" if view == "chase" and chase.style == "follow3d" else str(NAMES.get(view, view))


## Selects a view. Chase restarts settled behind the airplane; orbit starts from the camera's current position.
func set_view(id: String) -> bool:
	if not is_view(id) or (id == "fpv" and _fpv_hfov_deg == 0.0) or (fixed_pilot_eye and id != "pilot"):
		return false
	if id == view:
		return true
	if _fpv_gimbal != null and (id == "fpv" or view == "fpv"):
		_fpv_gimbal.reset()
	view = id
	_fpv_backend = "pending"
	_sync_fpv_look()
	_history_chase_zoom = NAN
	queue_history_reset("camera_view_changed", true)
	_screen_up = Vector3.ZERO
	if id == "chase":
		chase.reset()
	elif id == "flyby":
		flyby.reset()
	elif id == "orbit":
		_orbit_primed = false
	_fov_offset = 0.0
	_absorb_from = NAN
	return true


## A view key: selects the view, and pressed again in the chase view switches its style (CAM-09: horizon-locked ↔ 3D
## follow). Settings and command-line selection use set_view(), which never toggles.
func select_view(id: String) -> bool:
	if id == "chase" and view == "chase":
		chase.style = "follow3d" if chase.style == "horizon" else "horizon"
		chase.reset()
		_history_chase_zoom = NAN
		queue_history_reset("camera_chase_style_changed")
		return true
	return set_view(id)


func cycle(step: int) -> void:
	var views := available_views()
	set_view(views[posmod(views.find(view) + step, views.size())])


## CAM-06: another auto-zoom law, reached smoothly like a zoom change.
func set_zoom_law(law: String) -> void:
	if law == zoom_law or law not in PilotCamera.ZOOM_LAWS:
		return
	_mark_fov_jump()
	zoom_law = law


## CAM-17: a new widest pilot FOV, reached smoothly like a zoom change.
func set_base_fov(fov_deg: float) -> void:
	if is_equal_approx(fov_deg, base_fov):
		return
	_mark_fov_jump()
	base_fov = fov_deg


func toggle_auto_zoom() -> void:
	_mark_fov_jump()
	auto_zoom = not auto_zoom


## steps > 0 zooms in (pilot: narrower FOV; chase/orbit: closer), < 0 out.
func zoom(steps: float) -> void:
	var factor := pow(ZOOM_STEP, -steps)
	match view:
		"pilot":
			_mark_fov_jump()
			pilot_zoom = clampf(pilot_zoom * factor, PILOT_ZOOM_MIN, PILOT_ZOOM_MAX)
		"chase":
			chase.zoom = clampf(chase.zoom * factor, CHASE_ZOOM_MIN, CHASE_ZOOM_MAX)
		"orbit":
			orbit.dolly(factor)
		"flyby":
			var previous := flyby.zoom
			flyby.zoom = clampf(flyby.zoom / factor, 0.25, 4.0)
			if not is_equal_approx(previous, flyby.zoom):
				queue_history_reset("camera_flyby_zoom")


## Backspace: the current view's zoom and offsets back to their defaults.
func reset_view() -> void:
	match view:
		"fpv":
			if can_drag_fpv():
				_fpv_gimbal.recenter()
		"pilot":
			if pilot_zoom != default_pilot_zoom:
				_mark_fov_jump()
			pilot_zoom = default_pilot_zoom
		"chase":
			chase.zoom = 1.0
		"orbit":
			orbit.reset()
			queue_history_reset("camera_orbit_reset")
		"flyby":
			var changed := not is_equal_approx(flyby.zoom, 1.0)
			flyby.zoom = 1.0
			if changed:
				queue_history_reset("camera_flyby_zoom")


## CAM-29: while the right button turns the orbit the cursor is held (hidden, no window edge to run into); it is
## released with the button. Routes call release_cursor_if_up() every frame, because a menu may take the release event.
static func hold_cursor(held: bool) -> void:
	var mode := Input.MOUSE_MODE_CAPTURED if held else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


static func release_cursor_if_up() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func can_drag_fpv() -> bool:
	return view == "fpv" and _fpv_gimbal != null and _fpv_control_mode == "manual" and is_nan(look.x)


## The mount owner restores its chosen controls when admitting an installation.
## A rigid installation always remains fixed.
func set_fpv_gimbal_controls(mode: String, axis_mode: String, sensitivity := 1.0,
		invert_yaw := false, invert_pitch := false) -> bool:
	if mode not in ["fixed", "manual"] or axis_mode not in ["angle", "rate"] \
			or not is_finite(sensitivity) or sensitivity < 0.1 or sensitivity > 4.0:
		return false
	var gain := Vector2(-sensitivity if invert_yaw else sensitivity, -sensitivity if invert_pitch else sensitivity)
	if mode != _fpv_control_mode:
		if _fpv_gimbal != null:
			_fpv_gimbal.reset()
			if view == "fpv":
				queue_history_reset("camera_fpv_mode_changed")
	elif axis_mode != _fpv_axis_mode or gain != _fpv_axis_gain:
		hold_fpv_gimbal()
	_fpv_control_mode = mode
	_fpv_axis_mode = axis_mode
	_fpv_axis_gain = gain
	_fpv_controls_configured = true
	_sync_fpv_look()
	return true


## A flight input owner supplies only explicitly bound camera controls, with
## positive axes pointing right and up. A device identity owns both axes.
func submit_fpv_axes(axes: Vector2, source: String, axis_mode_override := "", mask := Vector2i.ONE) -> bool:
	if not can_drag_fpv() or source.is_empty() or source in ["mouse", "recenter"] \
			or not axes.is_finite() or axes.abs().x > 1.0 or axes.abs().y > 1.0:
		return false
	var mode := _fpv_axis_mode if axis_mode_override.is_empty() else axis_mode_override
	if mode not in ["angle", "rate"]:
		return false
	return _fpv_gimbal.submit_axes((axes * _fpv_axis_gain).clamp(-Vector2.ONE, Vector2.ONE), source, mode == "rate", mask)


func release_fpv_axes(source: String) -> void:
	if _fpv_gimbal != null and not source.is_empty() and _fpv_gimbal.source == source:
		hold_fpv_gimbal()


func fpv_gimbal_status() -> Dictionary:
	var state := _fpv_gimbal.status() if _fpv_gimbal != null else {}
	state.mode = _fpv_control_mode if _fpv_gimbal != null else "fixed"
	state.axis_mode = _fpv_axis_mode
	return state


func _sync_fpv_look() -> void:
	var active := can_drag_fpv()
	if active != _fpv_look_active:
		_fpv_look_active = active
		if not active:
			hold_fpv_gimbal()
		fpv_look_active_changed.emit(active)


func seal_fpv_input_after(accepted_tick: int) -> void:
	if can_drag_fpv():
		_fpv_gimbal.seal_input_after(accepted_tick)


## Optical composition and joint integration share the same receipt-checked instance.
## Called only by a selected native FPV render or an active manual FPV tick.
func _native_fpv() -> FpvNativeOptics:
	if _native_optics == null:
		_native_optics = FpvNativeOptics.new()
		_native_optics.select_native(_allow_macos_optics)
	return _native_optics


func accept_fpv_tick(tick: int, time_s: float, step_s: float) -> void:
	if can_drag_fpv():
		_fpv_gimbal.accept(tick, time_s, step_s, _native_fpv() if _native_optics_requested else null)


func hold_fpv_gimbal() -> void:
	if _fpv_gimbal != null:
		_fpv_gimbal.hold()


## Right-button drag in pixels. An FPV mount with admitted travel accepts an
## angle request; the frame owner stamps its first eligible accepted tick.
func drag(relative: Vector2) -> void:
	if view == "orbit":
		orbit.rotate(relative)
	elif can_drag_fpv():
		var pixels := Vector2(relative.x, -relative.y)
		var gain := _fpv_axis_gain if _fpv_controls_configured else Vector2(
			orbit.sensitivity, -orbit.sensitivity if orbit.invert_y else orbit.sensitivity)
		_fpv_gimbal.aim_by(pixels * OrbitView.DEGREES_PER_PIXEL * gain)


## A restarted flight: views with memory start settled again.
func reset() -> void:
	if _fpv_gimbal != null:
		_fpv_gimbal.reset()
	queue_history_reset("camera_flight_reset")
	_history_chase_zoom = NAN
	chase.reset()
	flyby.reset()
	_screen_up = Vector3.ZERO
	_fov_offset = 0.0
	_absorb_from = NAN


## Places the camera for this frame. target: the airplane's CG (render); airplane: its root transform (close-up
## offset); dt: frame time (s); paused: the simulation is frozen; ground_y: Callable(x, z) → terrain height;
## velocity: the CG velocity (render, m/s) from the simulation state, INF when unknown (views then estimate it);
## obstacles: Callable(from, to) → share of that boom clear of scenery, or empty (CAM-09: chase and orbit pull in,
## the fly-by avoids spots behind buildings and trees).
## Camera consumers (audio listener, lake reflection, sun glare) must run after this call, and after focus() during a
## crash aftermath, in the same frame.
func update(target: Vector3, airplane: Transform3D, body: Basis, dt: float, paused: bool, ground_y: Callable,
		velocity := Vector3.INF, obstacles := Callable(), defer_history_reset := false, fpv_fraction := 1.0) -> void:
	# SUN-04: the pilot's eyes see the sun as an eye (veil, afterimage); the other views are camera lenses (flares).
	camera.set_meta(&"openrc_optics", "eye" if view == "pilot" or not is_nan(look.x) else "lens")
	_orbit_entry_eye = Vector3.INF
	var near_value := PilotCamera.projection_value(near_plane())
	if camera.near != near_value:
		camera.near = near_value
	if not is_nan(look.x):
		PilotCamera.look(camera, look.x, look.y, look_height)
		if not defer_history_reset and not pending_history_reset.is_empty():
			commit_history_reset()
		return
	match view:
		"pilot":
			var law := PilotCamera.aim(camera, target, airplane, false,
				_span if auto_zoom and zoom_law == "constant" else 0.0, base_fov, false)
			if auto_zoom and zoom_law != "constant":
				law = PilotCamera.projection_value(PilotCamera.law_fov(zoom_law, _span, camera.position.distance_to(target), base_fov))
			PilotCamera.set_fov_if_changed(camera, _pilot_zoom_fov(law, dt))
			_bias_amount = CameraMath.damp(_bias_amount, 1.0 if horizon_bias else 0.0, dt, HORIZON_EASE_HALF_LIFE)
			if _bias_amount > 1e-4:
				_tilt_to_horizon(target)
			_smooth_overhead(dt)
		"fpv":
			if not FpvOptics.is_valid_frame(airplane):
				return
			var joints := _fpv_gimbal.orientation(1.0 if paused else fpv_fraction) if _fpv_look_active else Basis.IDENTITY
			var optical: Transform3D
			if _native_optics_requested:
				optical = _native_fpv().compose(airplane, _fpv_mount, joints)
				if not optical.is_finite():
					return
				_fpv_backend = _native_optics.actual_backend()
			else:
				optical = FpvOptics.compose(airplane, _fpv_mount) if use_engine_transform else FpvOptics.compose_reference(airplane, _fpv_mount)
				if _fpv_look_active:
					optical.basis *= joints
				_fpv_backend = "godot_transform_ops" if use_engine_transform else "gdscript_reference"
			camera.transform = optical
			var extent := camera.get_viewport().get_visible_rect().size
			if extent.x > 0.0 and extent.y > 0.0:
				var fov := _fpv_hfov_deg if camera.keep_aspect == Camera3D.KEEP_WIDTH else CameraMath.vertical_fov(_fpv_hfov_deg, extent.aspect())
				PilotCamera.set_fov_if_changed(camera, fov)
		"closeup":
			PilotCamera.aim(camera, target, airplane, true)
		"chase":
			# 3D follow changes its boom at once when zoom changes; horizon chase
			# eases its zoom through its spring.
			var primed: bool = chase._primed
			# ChaseView itself snaps at this boundary instead of following a teleport.
			var target_cut := primed and not paused and dt > 0.0 \
					and (target - chase._last_target).length() > ChaseView.TELEPORT_SPEED * dt
			if target_cut:
				queue_history_reset("camera_target_teleport")
			if primed and chase.style == "follow3d" and not paused and dt > 0.0 and not is_nan(_history_chase_zoom) \
					and not is_equal_approx(_history_chase_zoom, chase.zoom) and not target_cut:
				queue_history_reset("camera_chase_zoom")
			if not primed or (not paused and dt > 0.0):
				_history_chase_zoom = chase.zoom
			_apply(chase.update(target, body, dt, paused, ground_y, velocity, obstacles))
		"flyby":
			var had_placement: bool = flyby._placed
			var previous_position: Vector3 = flyby.position
			var placement := flyby.update(target, body, velocity, dt, paused, ground_y, light_direction, obstacles)
			if had_placement and flyby.position != previous_position:
				queue_history_reset("camera_flyby_reposition")
			_apply(placement)
		"orbit":
			if not _orbit_primed:
				if _placed:
					_orbit_entry_eye = camera.position
					orbit.start_from(camera.position, target)
				else:
					orbit.start_behind(body)
				_orbit_primed = true
			_apply(orbit.update(target, ground_y, dt, obstacles))
	_placed = true
	if not defer_history_reset and not pending_history_reset.is_empty():
		commit_history_reset()


func queue_history_reset(reason: String, moves_listener := false) -> void:
	if is_instance_valid(camera) and camera.is_inside_tree():
		# The view or flight state changes here; the camera itself changes in
		# update(). A startup stage may draw between those two events.
		pending_history_reset = reason
		_pending_listener_cut = _pending_listener_cut or moves_listener


func commit_history_reset() -> void:
	if pending_history_reset.is_empty():
		return
	var reason := pending_history_reset
	var moves_listener := _pending_listener_cut
	pending_history_reset = ""
	_pending_listener_cut = false
	if is_instance_valid(camera) and camera.is_inside_tree() and not camera.is_queued_for_deletion():
		_submit_history_reset(camera.get_viewport(), reason)
		if moves_listener and camera.is_current() and camera.get_viewport().get_audio_listener_3d() == null:
			listener_relocated.emit()


func _submit_history_reset(viewport: Viewport, reason: String) -> void:
	Reconstruction.request_history_reset(viewport, reason, null, true)


## CAM-27: a crash aftermath, called after update() in the same frame. Non-pilot views look at `point` (the wreck's
## core from the crash director) instead of a fixed spot near the impact: the orbit turns around it and stays under
## the player's control, the chase holds its (paused) position and turns to it, and the close-up keeps its offset from
## it above the terrain. The held chase narrows its FOV as the wreck slides away. The pilot view keeps the director's
## rule (main.gd).
func focus(point: Vector3, ground_y: Callable, obstacles := Callable()) -> void:
	if not is_nan(look.x):
		return
	if view == "fpv":
		# The crashed airframe no longer owns a live mount. Place an exterior orbit
		# around the wreck immediately, before the route commits this frame's cut.
		set_view("orbit")
		orbit.reset()
		_orbit_primed = true
		camera.near = near_plane()
	match view:
		"orbit":
			if _orbit_entry_eye.is_finite():
				orbit.start_from(_orbit_entry_eye, point) # entered this frame: start where the last view was, around the wreck
			_apply(orbit.update(point, ground_y, 0.0, obstacles)) # eased once this frame already, in update()
		"chase", "flyby":
			camera.basis = CameraMath.look_basis(camera.position, point)
			var away := maxf(camera.position.distance_to(point), 0.1)
			PilotCamera.set_fov_if_changed(camera, clampf(rad_to_deg(2.0 * atan(_span / (2.0 * away * WRECK_FRAME_SHARE))),
				WRECK_CHASE_MIN_FOV, ChaseView.FOV_DEG))
		"closeup":
			var eye := point + WRECK_CLOSEUP_OFFSET
			if ground_y.is_valid():
				var y: float = ground_y.call(eye.x, eye.z)
				eye.y = maxf(eye.y, (y if is_finite(y) else 0.0) + WRECK_CLEARANCE_M)
			camera.transform = Transform3D(CameraMath.look_basis(eye, point), eye)
			PilotCamera.set_fov_if_changed(camera, WRECK_CLOSEUP_FOV)


## The current view's near plane (m); the landscape look views stand at the pilot's eye.
func near_plane() -> float:
	if view == "fpv" and is_nan(look.x):
		return _fpv_near_m
	if view == "orbit" and is_nan(look.x):
		# Half the gap between the camera and a sphere of 0.7 span around the CG: 0.25 m at the default two spans.
		var closest := minf(orbit.distance, orbit.shown_distance()) # easing in or out, the nearer of the two
		return clampf(0.5 * (closest - 0.7 * _span), ORBIT_NEAR_MIN, ORBIT_NEAR_MAX)
	return float(NEAR_M.get(view if is_nan(look.x) else "pilot", NEAR_M.pilot))


func evidence() -> Dictionary:
	var state := { view = view, auto_zoom = auto_zoom, pilot_zoom = pilot_zoom, chase_zoom = chase.zoom,
		orbit = [orbit.azimuth_deg, orbit.elevation_deg, orbit.distance] }
	if view == "fpv" and is_nan(look.x):
		state.fpv_optics_backend = _fpv_backend
		if _fpv_gimbal != null:
			var count := _fpv_gimbal.reference_steps
			state.fpv_joints = _native_optics.joint_evidence() if _native_optics != null else {
				backend = "gdscript_reference" if count > 0 else "pending", native_calls = 0, reference_calls = count}
		if _native_optics != null:
			state.fpv_native = _native_optics.evidence()
	return state


func _apply(placed: Dictionary) -> void:
	camera.transform = Transform3D(placed.basis, placed.position)
	PilotCamera.set_fov_if_changed(camera, placed.fov)


## The law's FOV times the manual factor, with any recent jump blended out in ln(tan)
## space. With no factor and no pending jump the law's FOV is left exactly as PilotCamera computed it.
func _pilot_zoom_fov(law: float, dt: float) -> float:
	var wanted := law if pilot_zoom == 1.0 else CameraMath.zoomed_fov(law, pilot_zoom)
	if not is_nan(_absorb_from):
		_fov_offset = CameraMath.log_tan(_absorb_from) - CameraMath.log_tan(wanted)
		_absorb_from = NAN
	else:
		_fov_offset *= 1.0 - CameraMath.damp_factor(dt, FOV_JUMP_HALF_LIFE)
		if absf(_fov_offset) < 1e-4:
			_fov_offset = 0.0
	if _fov_offset != 0.0:
		wanted = CameraMath.from_log_tan(CameraMath.log_tan(wanted) + _fov_offset)
	return clampf(wanted, PILOT_FOV_MIN, PILOT_FOV_MAX) if wanted != law else law


## CAM-06b: tilt the pilot's look down toward the horizon as far as keeps the aircraft within HORIZON_KEEP of the
## half-frame, so the ground and horizon show under a high aircraft; an aircraft already low is looked at directly.
## Only the elevation changes: the azimuth, eye and FOV stay, and the tilt eases in and out (_bias_amount).
func _tilt_to_horizon(target: Vector3) -> void:
	var to_target := target - camera.global_position
	var flat := Vector2(to_target.x, to_target.z).length()
	if flat < 1e-3 or to_target.y <= 0.0:
		return # overhead or below the eye: nothing to gain
	var elevation := atan2(to_target.y, flat)
	var half := deg_to_rad(camera.fov) * 0.5
	var biased := minf(elevation, maxf(elevation - HORIZON_KEEP * half, (1.0 - HORIZON_MARGIN) * half))
	var aim := lerpf(elevation, biased, _bias_amount)
	var heading := atan2(to_target.x, -to_target.z)
	var forward := Vector3(sin(heading) * cos(aim), sin(aim), -cos(heading) * cos(aim))
	camera.basis = Basis.looking_at(forward, Vector3.UP)


## CAM-28: with overhead_smoothing the screen-up direction turns at most OVERHEAD_ROLL_RATE; the gaze stays exact,
## so the aircraft keeps its place while the horizon catches up. Otherwise the smoothed up just follows.
func _smooth_overhead(dt: float) -> void:
	var forward := -camera.basis.z
	var exact := camera.basis.y
	var up := _screen_up - forward * forward.dot(_screen_up)
	if not overhead_smoothing or _screen_up == Vector3.ZERO or up.length() < 1e-6:
		_screen_up = exact
		return
	up = up.normalized()
	var step := deg_to_rad(OVERHEAD_ROLL_RATE) * maxf(dt, 0.0)
	var angle := up.angle_to(exact)
	if angle > step:
		var axis := up.cross(exact)
		up = up.rotated(axis.normalized() if axis.length() > 1e-9 else forward, step)
	else:
		up = exact
	_screen_up = up
	camera.basis = Basis.looking_at(forward, up)


func _mark_fov_jump() -> void:
	if view == "pilot" and camera != null:
		_absorb_from = camera.fov
