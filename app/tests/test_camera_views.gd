# CAM-02/05/08/10: the camera rig and its views on synthetic trajectories (docs/plans/camera-views.md).
#   - pilot, close-up and landscape views are exactly what render/pilot_camera.gd produces (no picture change);
#   - a Z toggle or manual zoom never jumps the FOV and settles on the law; Backspace returns to it;
#   - chase: settled pose, frame-rate independence, circle/vertical/tail-slide/terrain/teleport cases;
#   - CAM-24: chase frame-rate independence in a bank and a loop (sub-steps), no slide after entry (state velocity);
#   - CAM-02b: each view's near plane (pilot 0.5 m, chase and close-up 0.25 m, orbit shrinking near the airframe);
#   - CAM-06/06b/28 pilot aids: the zoom-law family, the horizon tilt and overhead smoothing; all off by default;
#   - CAM-09 3D follow: chase key again toggles it; a loop turns the camera far less than horizon lock; rolls lean
#     the picture only partly; vertical lines stay defined; 30 vs 144 fps agree;
#   - CAM-14 fly-by: placed ahead (FlightGear law), re-placed after the pass, sun side, low side, framing, determinism;
#   - CAM-27: after a crash the orbit, chase and close-up look at the wreck; the orbit still turns; pilot untouched;
#   - orbit: starts where the previous view was, clamps, keeps clear of the ground.
# Run: godot --headless --path . --script res://tests/test_camera_views.gd
extends SceneTree

const Spec := preload("res://spec.gd")
const PilotCamera := preload("res://render/pilot_camera.gd")
const CameraMath := preload("res://render/camera/camera_math.gd")
const CameraRig := preload("res://render/camera/camera_rig.gd")
const ChaseView := preload("res://render/camera/chase_view.gd")
const OrbitView := preload("res://render/camera/orbit_view.gd")
const FlybyView := preload("res://render/camera/flyby_view.gd")

const SPAN := 1.524

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _camera() -> Camera3D:
	var pilot := { north = 0.0, east = 0.0, down = 0.0, eye_height = 1.7 }
	return PilotCamera.create(root, pilot)


static func _flat(_x: float, _z: float) -> float:
	return 0.0


## A level airplane flying along a render heading: its basis has the nose (−z) on that heading.
static func _level(heading: float) -> Basis:
	return Basis(Vector3.UP, -heading)


## Chase camera relative to the airplane after `duration` s of straight flight north at 20 m/s, sampled at fps.
func _straight(fps: float, duration: float) -> Vector3:
	var chase := ChaseView.new()
	chase.configure(SPAN)
	var dt := 1.0 / fps
	var target := Vector3(0, 30, 0)
	var placed := {}
	for i in roundi(duration * fps) + 1:
		target = Vector3(0, 30, -20.0 * i * dt)
		placed = chase.update(target, _level(0.0), dt, false, _flat)
	return (placed.position as Vector3) - target


func _initialize() -> void:
	_run.call_deferred() # cameras must be inside the tree for look_at


func _run() -> void:
	_pilot_parity()
	_pilot_singularities()
	_pilot_fov_reference()
	_pilot_zoom()
	_projection_precision()
	_zoom_laws()
	_horizon_tilt()
	_overhead_smoothing()
	_cycle()
	_fixed_fpv()
	_near_planes()
	_chase()
	_chase_smoothness()
	_follow3d()
	_orbit()
	_flyby()
	_wreck_focus()
	print("all %d camera view checks passed" % _count if _failures == 0 else "%d of %d failed" % [_failures, _count])
	quit(1 if _failures > 0 else 0)


func _pilot_parity() -> void:
	var cam := _camera()
	var ref := _camera()
	var rig := CameraRig.new(cam, SPAN)
	var airplane := Transform3D(Basis(Vector3.UP, 0.4), Vector3(40, 25, -90))
	for auto_zoom: bool in [true, false]:
		rig.auto_zoom = auto_zoom
		rig.update(airplane.origin, airplane, airplane.basis, 1.0 / 60.0, false, _flat)
		PilotCamera.aim(ref, airplane.origin, airplane, false, SPAN if auto_zoom else 0.0)
		_check("pilot view (auto-zoom %s) is exactly PilotCamera.aim" % auto_zoom, cam.transform == ref.transform and cam.fov == ref.fov, "%f vs %f" % [cam.fov, ref.fov])
	rig.set_view("closeup")
	rig.update(airplane.origin, airplane, airplane.basis, 1.0 / 60.0, false, _flat)
	PilotCamera.aim(ref, airplane.origin, airplane, true)
	_check("close-up view is exactly PilotCamera.aim(inspect)", cam.transform == ref.transform and cam.fov == ref.fov)
	rig.look = Vector2(90.0, 10.0)
	rig.look_height = 30.0
	rig.update(airplane.origin, airplane, airplane.basis, 1.0 / 60.0, false, _flat)
	PilotCamera.look(ref, 90.0, 10.0, 30.0)
	_check("landscape look view is exactly PilotCamera.look", cam.transform == ref.transform and cam.fov == ref.fov)
	cam.queue_free()
	ref.queue_free()


func _pilot_singularities() -> void:
	var cam := _camera()
	var rig := CameraRig.new(cam, SPAN)
	rig.auto_zoom = false
	var eye := Vector3(0, 1.7, 0)
	cam.position = eye
	cam.look_at(eye + Vector3(20, 10, 0), Vector3.UP)
	for offset: Vector3 in [Vector3(0, 30, 0), Vector3(0, -30, 0), Vector3(0.000001, 30, 0), Vector3(0.00024, 30, 0.00024)]:
		var previous_right := cam.basis.x
		var target := eye + offset
		var pose := Transform3D(Basis.IDENTITY, target)
		rig.update(target, pose, pose.basis, 1.0 / 60.0, false, _flat)
		_check("pilot vertical target remains aimed " + str(offset), (-cam.basis.z).dot(offset.normalized()) > 0.99999)
		_check("pilot vertical basis stays orthonormal", cam.basis.is_finite() and cam.basis.is_equal_approx(cam.basis.orthonormalized()) and absf(cam.basis.determinant() - 1.0) < 0.00001)
		_check("pilot pole keeps the preceding screen-right direction", cam.basis.x.dot(previous_right) > 0.99999)
	# A preceding rolled view can put its right axis on the new viewing direction.
	var pole := eye + Vector3(0, 30, 0)
	for preceding: Basis in [Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)), Basis(Vector3.FORWARD, -PI / 2.0 + 1e-7)]:
		cam.basis = preceding
		rig.update(pole, Transform3D(Basis.IDENTITY, pole), Basis.IDENTITY, 1.0 / 60.0, false, _flat)
		_check("parallel or nearly parallel preceding right axis falls back to finite aimed basis", cam.basis.is_finite() and (-cam.basis.z).dot(Vector3.UP) > 0.99999)
		_check("parallel or nearly parallel preceding right axis falls back to north-up", cam.basis.y.dot(Vector3.FORWARD) > 0.99999)
	var previous := cam.basis
	rig.update(eye, Transform3D(Basis.IDENTITY, eye), Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	_check("coincident pilot target preserves last orientation", cam.basis == previous)
	var ordinary := eye + Vector3(20, 10, -40)
	rig.update(ordinary, Transform3D(Basis.IDENTITY, ordinary), Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	var reference := _camera()
	reference.position = eye
	reference.look_at(ordinary, Vector3.UP)
	_check("ordinary pilot target retains exact look_at basis", cam.basis == reference.basis)
	cam.free()
	reference.free()


## CAM-23: the pilot view's FOV comes from the 1080 px reference, whatever viewport the camera renders into (the
## headless test viewport is 64 px tall; the former law read that height and gave its 6° floor here). Camera3D.fov is
## 32-bit, hence the tolerance.
func _pilot_fov_reference() -> void:
	var cam := _camera()
	var target := Vector3(0, 40, -250)
	PilotCamera.aim(cam, target, Transform3D(Basis.IDENTITY, target), false, SPAN)
	var expected := PilotCamera.auto_fov(SPAN, cam.position.distance_to(target))
	_check("CAM-23 pilot view: FOV from the reference height, not the viewport (%d px tall)" % int(cam.get_viewport().get_visible_rect().size.y), absf(cam.fov - expected) < 1e-4, "%.4f vs %.4f" % [cam.fov, expected])
	cam.free()


func _zoom_laws() -> void:
	var span := SPAN
	var start := span * float(Spec.AUTO_ZOOM.reference_height_px) / (2.0 * float(Spec.AUTO_ZOOM.target_px) * tan(deg_to_rad(Spec.CAMERA.fov_deg) * 0.5))
	var exact := true
	for d in range(5, 2001, 9):
		exact = exact and PilotCamera.law_fov("constant", span, d) == PilotCamera.auto_fov(span, d)
	_check("CAM-06 constant law is today's auto-zoom, bit for bit", exact)
	# The large target is a share of the viewport height. Preserve the pilot's
	# wide near view and the original 6 degree floor, even with custom base FOVs.
	for base in [30.0, 50.0, 70.0]:
		var fov := PilotCamera.law_fov("large", span, 200.0, base)
		var scaled := true
		for height in [720.0, 1080.0, 2160.0]:
			scaled = scaled and absf(PilotCamera.projected_px(span, 200.0, fov, height) - height / 24.0) < 0.001
		_check("CAM-06 large target at %d degrees" % base, scaled
			and PilotCamera.law_fov("large", span, 10.0, base) == base
			and PilotCamera.law_fov("large", span, 350.0, base) == Spec.AUTO_ZOOM.min_fov_deg
			and PilotCamera.law_fov("constant", span, 350.0, base) > Spec.AUTO_ZOOM.min_fov_deg)
	# Partial: beyond where the constant law starts, on-screen size falls as d^-0.5 (looming kept), within 5 %.
	var worst := 0.0
	var at_start := PilotCamera.projected_px(span, start, PilotCamera.law_fov("partial", span, start), 1080.0)
	for d in range(int(start) + 1, 301, 7):
		var px := PilotCamera.projected_px(span, d, PilotCamera.law_fov("partial", span, d), 1080.0)
		worst = maxf(worst, absf(px / (at_start * pow(start / d, PilotCamera.PARTIAL_K)) - 1.0))
	_check("CAM-06 partial law: span ∝ d^-0.5 from %.0f to 300 m within 5 %%" % start, worst < 0.05, "%.3f" % worst)
	_check("CAM-06 partial law never zooms in more than the constant law", PilotCamera.law_fov("partial", span, 200.0) > PilotCamera.law_fov("constant", span, 200.0))
	# Gentle: CRRCSim's 35° → 26° → 20° at 21.5 / 200 / 400 m when the base is 35°.
	var g := [PilotCamera.law_fov("gentle", span, 21.5, 35.0), PilotCamera.law_fov("gentle", span, 200.0, 35.0), PilotCamera.law_fov("gentle", span, 400.0, 35.0)]
	_check("CAM-06 gentle law reproduces CRRCSim (35/26/20°)", absf(g[0] - 35.0) < 0.5 and absf(g[1] - 26.3) < 0.5 and absf(g[2] - 20.4) < 0.5, str(g))
	var cam := _camera()
	var rig := CameraRig.new(cam, span)
	var target := Vector3(0, 40, -250)
	rig.update(target, Transform3D(Basis.IDENTITY, target), Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	var before := cam.fov
	rig.set_zoom_law("large")
	rig.update(target, Transform3D(Basis.IDENTITY, target), Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	_check("CAM-06 live switch to large keeps the first projection", is_equal_approx(cam.fov, before))
	for i in 240:
		rig.update(target, Transform3D(Basis.IDENTITY, target), Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	_check("CAM-06 large settles on the larger span", absf(PilotCamera.projected_px(span,
		cam.position.distance_to(target), cam.fov, 1080.0) - 45.0) < 0.001)
	rig.set_zoom_law("partial")
	for i in 240:
		rig.update(target, Transform3D(Basis.IDENTITY, target), Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	_check("CAM-06 the rig shows the chosen law", absf(cam.fov - PilotCamera.law_fov("partial", span, cam.position.distance_to(target))) < 1e-3, "%.3f" % cam.fov)
	cam.free()


func _horizon_tilt() -> void:
	var cam := _camera()
	var rig := CameraRig.new(cam, SPAN)
	rig.auto_zoom = false
	var high := Vector3(0, 30, -40) # about 35° above the eye, beyond what a 50° view shows with the horizon
	var airplane := Transform3D(Basis.IDENTITY, high)
	rig.update(high, airplane, Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	var centred := (-cam.basis.z).dot((high - cam.position).normalized()) > 0.99999
	rig.horizon_bias = true
	rig.update(high, airplane, Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	var first := rad_to_deg((-cam.basis.z).angle_to((high - cam.position).normalized()))
	for i in 240:
		rig.update(high, airplane, Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	var half := cam.fov * 0.5
	var forward := -cam.basis.z
	var aim_el := rad_to_deg(asin(forward.y))
	var off := rad_to_deg(forward.angle_to((high - cam.position).normalized()))
	_check("CAM-06b off by default: the aircraft is centred", centred)
	_check("CAM-06b tilt eases in (first frame turns a fraction)", first > 0.0 and first < 0.25 * CameraRig.HORIZON_KEEP * half, "%.2f°" % first)
	_check("CAM-06b the horizon shows: the frame's lower edge is below eye level by the margin", aim_el - half <= -CameraRig.HORIZON_MARGIN * half + 1e-3, "aim %.1f°, half %.1f°" % [aim_el, half])
	_check("CAM-06b keeps the aircraft in the upper frame, level horizon", off <= CameraRig.HORIZON_KEEP * half + 1e-3 and absf(cam.basis.x.y) < 1e-5, "off %.2f°" % off)
	var low := Vector3(0, 3, -120) # 0.6° up: already with its horizon
	rig.update(low, Transform3D(Basis.IDENTITY, low), Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	_check("CAM-06b a low aircraft is looked at directly", (-cam.basis.z).dot((low - cam.position).normalized()) > 0.99999)
	cam.free()


func _overhead_smoothing() -> void:
	var cam := _camera()
	var rig := CameraRig.new(cam, SPAN)
	rig.auto_zoom = false
	var worst := {}
	for smoothing: bool in [false, true]:
		rig.overhead_smoothing = smoothing
		rig.reset()
		var previous := Vector3.ZERO
		var rate := 0.0
		var aim := 1.0
		for i in 360:
			var t := -3.0 + i / 60.0
			var target := Vector3(0.5, 20.0, -25.0 * t)
			rig.update(target, Transform3D(Basis.IDENTITY, target), Basis.IDENTITY, 1.0 / 60.0, false, _flat)
			if previous != Vector3.ZERO:
				rate = maxf(rate, rad_to_deg(previous.angle_to(cam.basis.x)) * 60.0)
			previous = cam.basis.x
			aim = minf(aim, (-cam.basis.z).dot((target - cam.position).normalized()))
		worst[smoothing] = [rate, aim]
	_check("CAM-28 off: the exact pass beside the zenith flips the picture (> 1000°/s)", worst[false][0] > 1000.0, "%.0f°/s" % worst[false][0])
	_check("CAM-28 on: the picture turns at most ~180°/s and the aircraft stays exactly centred", worst[true][0] < 200.0 and worst[true][1] > 0.99999, "%.0f°/s, aim %.6f" % worst[true])
	cam.free()


func _pilot_zoom() -> void:
	var cam := _camera()
	var rig := CameraRig.new(cam, SPAN)
	var airplane := Transform3D(Basis.IDENTITY, Vector3(0, 40, -200))
	var dt := 1.0 / 60.0
	rig.update(airplane.origin, airplane, airplane.basis, dt, false, _flat)
	var law_on := cam.fov
	_check("far airplane: the auto-zoom law is narrower than the base FOV", law_on < Spec.CAMERA.fov_deg - 1.0, "%.2f" % law_on)
	rig.toggle_auto_zoom()
	rig.update(airplane.origin, airplane, airplane.basis, dt, false, _flat)
	_check("Z: the first frame after the toggle keeps the FOV (no jump)", absf(cam.fov - law_on) < 1e-6, "%.4f → %.4f" % [law_on, cam.fov])
	var largest_step := 0.0
	var last := cam.fov
	for i in 120:
		rig.update(airplane.origin, airplane, airplane.basis, dt, false, _flat)
		largest_step = maxf(largest_step, absf(cam.fov - last))
		last = cam.fov
	_check("Z: settles on the base FOV within 2 s", absf(cam.fov - Spec.CAMERA.fov_deg) < 0.01, "%.4f" % cam.fov)
	_check("Z: no frame changes the FOV by more than 3°", largest_step < 3.0, "%.3f" % largest_step)
	rig.toggle_auto_zoom()
	for i in 180:
		rig.update(airplane.origin, airplane, airplane.basis, dt, false, _flat)
	_check("Z back on: the law's exact FOV again after 3 s", cam.fov == law_on, "%.6f vs %.6f" % [cam.fov, law_on])
	rig.zoom(2.0)
	for i in 120:
		rig.update(airplane.origin, airplane, airplane.basis, dt, false, _flat)
	var expected := CameraMath.zoomed_fov(law_on, pow(CameraRig.ZOOM_STEP, -2.0))
	_check("two zoom-in steps narrow tan(fov/2) by √2", absf(cam.fov - expected) < 0.01, "%.4f vs %.4f" % [cam.fov, expected])
	for i in 40:
		rig.zoom(1.0)
	_check("pilot zoom stops at its limit", rig.pilot_zoom == CameraRig.PILOT_ZOOM_MIN)
	rig.reset_view()
	for i in 180:
		rig.update(airplane.origin, airplane, airplane.basis, dt, false, _flat)
	_check("Backspace: back to the law's exact FOV", cam.fov == law_on and rig.pilot_zoom == 1.0, "%.6f" % cam.fov)
	cam.queue_free()


## Native Camera3D stores the law at real_t precision before manual zoom. The rig must retain that rounding and
## restore its projection after another consumer changes the camera, including non-integer FOVs and orbit near planes.
func _projection_precision() -> void:
	var cam := _camera()
	var reference := _camera()
	var rig := CameraRig.new(cam, SPAN)
	var airplane := Transform3D(Basis.IDENTITY, Vector3(19, 31, -113))
	var distance := cam.position.distance_to(airplane.origin)
	for law: String in PilotCamera.ZOOM_LAWS:
		for enabled: bool in [false, true]:
			for factor: float in [0.33, 1.0, 1.8]:
				rig.reset()
				rig.zoom_law = law
				rig.auto_zoom = enabled
				rig.pilot_zoom = factor
				rig.base_fov = 43.3
				reference.fov = PilotCamera.law_fov(law, SPAN, distance, rig.base_fov) if enabled else rig.base_fov
				var stored_law := reference.fov
				var wanted := stored_law if factor == 1.0 else CameraMath.zoomed_fov(stored_law, factor)
				if wanted != stored_law:
					reference.fov = clampf(wanted, CameraRig.PILOT_FOV_MIN, CameraRig.PILOT_FOV_MAX)
				rig.update(airplane.origin, airplane, airplane.basis, 1.0 / 60.0, false, _flat)
				_check("projection precision %s auto=%s factor=%s" % [law, enabled, factor], cam.fov == reference.fov,
					"%.9f vs %.9f" % [cam.fov, reference.fov])
				# A separate consumer may have changed the camera since the rig last ran.
				cam.fov = 77.125
				cam.near = 0.8125
				rig.update(airplane.origin, airplane, airplane.basis, 1.0 / 60.0, true, _flat)
				_check("projection restores external FOV and near changes", cam.fov == reference.fov and cam.near == 0.5)
	rig.set_view("orbit")
	rig.update(airplane.origin, airplane, airplane.basis, 1.0 / 60.0, false, _flat)
	rig.orbit.distance = 0.9 * SPAN # interior to near-plane bounds, not just 0.05 or 0.25
	reference.near = rig.near_plane()
	rig.update(airplane.origin, airplane, airplane.basis, 0.0, true, _flat)
	_check("orbit preserves fractional near-plane precision", cam.near == reference.near)
	cam.near = 0.7
	rig.update(airplane.origin, airplane, airplane.basis, 0.0, true, _flat)
	_check("orbit restores an externally changed near plane", cam.near == reference.near)
	cam.free()
	reference.free()


func _cycle() -> void:
	var cam := _camera()
	var rig := CameraRig.new(cam, SPAN)
	var seen := []
	for i in CameraRig.VIEWS.size():
		seen.append(rig.view)
		rig.cycle(1)
	_check("C cycles pilot → chase → fly-by → orbit → close-up → pilot", seen == ["pilot", "chase", "flyby", "orbit", "closeup"] and rig.view == "pilot", str(seen))
	rig.cycle(-1)
	_check("Shift+C goes back", rig.view == "closeup")
	_check("unknown view refused", not rig.set_view("cockpit") and rig.view == "closeup")
	_check("names keep the historical panel text", rig.view_name() == "close-up" and CameraRig.NAMES.pilot == "pilot")
	cam.queue_free()


func _fixed_fpv() -> void:
	var screen := SubViewport.new()
	screen.size = Vector2i(800, 600)
	root.add_child(screen)
	var cam := PilotCamera.create(screen)
	var rig := CameraRig.new(cam, SPAN)
	_check("an activity without an FPV mount keeps its camera choices", CameraRig.is_view("fpv")
		and not rig.set_view("fpv") and rig.available_views() == CameraRig.VIEWS)
	var nose := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -2.0))
	_check("admitting the nose adds exactly one view", rig.set_fpv_mount(nose, 90.0, 0.025)
		and rig.view == "pilot" and rig.available_views() == CameraRig.VIEWS + ["fpv"])
	rig.cycle(-1)
	_check("reverse cycle enters the admitted nose", rig.view == "fpv")
	# The visual has already interpolated half of a 90-degree right turn. The CG and the
	# separate body argument intentionally differ from the drawn datum.
	var half_turn := Basis.IDENTITY.slerp(_level(PI / 2.0), 0.5)
	var datum := Transform3D(half_turn, Vector3(8.0, 6.0, 4.0))
	var lens := Vector3(8.0 + sqrt(2.0), 6.0, 4.0 - sqrt(2.0))
	rig.update(Vector3(80.0, 6.0, 4.0), datum, Basis.IDENTITY, 0.0, true, _flat)
	_check("first FPV frame follows the drawn structural datum, including the halfway heading",
		cam.position.distance_to(lens) < 1e-5 and (-cam.basis.z).dot(Vector3(1, 0, -1).normalized()) > 0.99999)
	_check("4:3 rectilinear picture retains 90-degree HFOV and mount near plane",
		absf(cam.fov - rad_to_deg(2.0 * atan(0.75))) < 1e-4 and is_equal_approx(cam.near, 0.025))
	var mirrored := Transform3D(Basis.FLIP_X, Vector3.ZERO)
	var scaled := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 2.0), Vector3.ZERO)
	_check("invalid optic replacements preserve the live nose", not rig.set_fpv_mount(mirrored, 90.0, 0.025)
		and not rig.set_fpv_mount(scaled, 90.0, 0.025) and not rig.set_fpv_mount(nose, NAN, 0.025)
		and not rig.set_fpv_mount(nose, 180.0, 0.025) and not rig.set_fpv_mount(nose, 90.0, cam.far))
	screen.size = Vector2i(1200, 600)
	rig.update(Vector3.ZERO, datum, Basis.IDENTITY, 0.01, false, _flat)
	_check("resizing a live FPV view restores its horizontal framing", rig.view == "fpv"
		and cam.position.distance_to(lens) < 1e-5 and absf(cam.fov - rad_to_deg(2.0 * atan(0.5))) < 1e-4)
	rig.fixed_pilot_eye = true
	rig.cycle(1)
	_check("calibration enforces its fixed eye even with an admitted mount", rig.view == "pilot"
		and rig.available_views() == ["pilot"] and not rig.select_view("fpv"))
	rig.fixed_pilot_eye = false
	rig.set_view("fpv")
	rig.clear_fpv_mount()
	_check("removing the live mount restores the pilot view and original choices", rig.view == "pilot"
		and not rig.set_view("fpv") and rig.available_views() == CameraRig.VIEWS)
	screen.free()


func _near_planes() -> void:
	var cam := _camera()
	var rig := CameraRig.new(cam, SPAN)
	var target := Vector3(0, 30, -80)
	var airplane := Transform3D(_level(0.0), target)
	var seen := {}
	for view: String in ["pilot", "chase", "closeup", "orbit"]:
		rig.set_view(view)
		rig.update(target, airplane, _level(0.0), 1.0 / 60.0, false, _flat)
		seen[view] = cam.near
	_check("CAM-02b near planes: pilot 0.5, chase 0.25, close-up 0.25, orbit 0.25 at its default distance",
		is_equal_approx(seen.pilot, 0.5) and is_equal_approx(seen.chase, 0.25) and is_equal_approx(seen.closeup, 0.25)
		and is_equal_approx(seen.orbit, 0.25), str(seen))
	rig.orbit.distance = OrbitView.MIN_SPANS * SPAN
	rig.update(target, airplane, _level(0.0), 1.0 / 60.0, false, _flat)
	_check("CAM-02b orbit at its closest: 5 cm near plane (a wing tip can be ~0.2 m away)", is_equal_approx(cam.near, CameraRig.ORBIT_NEAR_MIN), "%.3f" % cam.near)
	rig.look = Vector2(90.0, 10.0)
	rig.update(target, airplane, _level(0.0), 1.0 / 60.0, false, _flat)
	_check("CAM-02b landscape look views use the pilot's near plane", is_equal_approx(cam.near, 0.5))
	cam.free()


func _chase() -> void:
	var chase := ChaseView.new()
	chase.configure(SPAN)
	var target := Vector3(10, 30, -50)
	var placed := chase.update(target, _level(0.0), 0.0, false, _flat)
	var expected := target + Vector3(0, chase.height, chase.distance)
	_check("chase: first frame is settled behind and above (south of a northbound airplane)", (placed.position as Vector3).distance_to(expected) < 1e-4, "%s vs %s" % [placed.position, expected])
	_check("chase: looks at the airplane", (-(placed.basis as Basis).z).dot((target - placed.position).normalized()) > 0.999)
	_check("chase: no roll (world up stays up)", absf((placed.basis as Basis).x.y) < 1e-6)
	var r30 := _straight(30.0, 3.0)
	var r60 := _straight(60.0, 3.0)
	var r144 := _straight(144.0, 3.0)
	_check("chase: straight flight, same camera offset at 30/60/144 fps (≤ 1 cm)", r30.distance_to(r60) < 0.01 and r60.distance_to(r144) < 0.01, "%s %s %s" % [r30, r60, r144])
	_check("chase: straight flight, exactly one boom behind and above (no speed lag)", r60.distance_to(Vector3(0, chase.height, chase.distance)) < 1e-4, str(r60))
	# A 60 m circle at 20 m/s for 12 s at 60 fps: never NaN, never too close or lost, always aimed at the airplane.
	chase.reset()
	var ok := true
	var worst_aim := 1.0
	var radius := 60.0
	var omega := 20.0 / radius
	for i in 721:
		var t := i / 60.0
		var p := Vector3(radius * sin(omega * t), 30.0, -radius * cos(omega * t) + radius)
		var heading := omega * t + PI / 2.0 # tangent: east at t = 0, then turning right
		placed = chase.update(p, _level(heading), 1.0 / 60.0, false, _flat)
		var cam_pos: Vector3 = placed.position
		var d := cam_pos.distance_to(p)
		ok = ok and cam_pos.is_finite() and d > 0.5 * chase.distance and d < 2.5 * chase.distance
		worst_aim = minf(worst_aim, (-(placed.basis as Basis).z).dot((p - cam_pos).normalized()))
	_check("chase: 12 s circle stays finite and within 0.5–2.5 booms", ok)
	_check("chase: circle keeps the airplane near the centre (look-ahead ≤ 10°)", worst_aim > cos(deg_to_rad(10.0)), "%.4f" % worst_aim)
	# Vertical line: the nose points up and the track has no horizontal part; the heading is held.
	chase.reset()
	chase.update(Vector3(0, 30, 0), _level(0.7), 0.0, false, _flat)
	var up_nose := _level(0.7) * Basis(Vector3.RIGHT, PI / 2.0) # pitched up about its own right axis
	var finite := true
	for i in 120:
		placed = chase.update(Vector3(0, 30 + 15.0 * (i + 1) / 60.0, 0), up_nose, 1.0 / 60.0, false, _flat)
		finite = finite and (placed.position as Vector3).is_finite() and (placed.basis as Basis).is_finite()
	var behind := CameraMath.horizontal_dir(Vector3(0, 30, 0) - (placed.position as Vector3))
	_check("chase: vertical climb holds the last heading, no NaN", finite and absf(angle_difference(CameraMath.heading_of(behind), 0.7)) < deg_to_rad(5.0), "%s" % placed.position)
	# Tail slide: moving backwards, the boom stays behind the nose.
	_check("chase: sliding backwards follows the nose", absf(angle_difference(ChaseView.alignment_heading(Vector3(0, -3, 8), _level(0.0), 1.0), 0.0)) < 1e-9)
	_check("chase: slow (taxi) follows the nose", absf(angle_difference(ChaseView.alignment_heading(Vector3(1.0, 0, -0.5), _level(0.0), 0.3), 0.0)) < 1e-9)
	_check("chase: fast track wins over the nose (crab)", absf(angle_difference(ChaseView.alignment_heading(Vector3(5, 0, -20), _level(0.0), 0.0), atan2(5.0, 20.0))) < 1e-9)
	# Terrain: a 10 m hill everywhere keeps the camera 0.6 m above it even for a low airplane.
	chase.reset()
	var hill := func(_x: float, _z: float) -> float: return 10.0
	placed = chase.update(Vector3(0, 10.2, 0), _level(0.0), 0.0, false, hill)
	_check("chase: clearance above terrain", (placed.position as Vector3).y >= 10.6 - 1e-9, str(placed.position))
	var nan_ground := func(_x: float, _z: float) -> float: return NAN
	placed = chase.update(Vector3(0, 10.2, -0.3), _level(0.0), 1.0 / 60.0, false, nan_ground)
	_check("chase: unknown terrain reads as flat, never NaN", (placed.position as Vector3).is_finite())
	# Teleport (restart): no chase across the field.
	chase.reset()
	chase.update(Vector3(0, 30, 0), _level(0.0), 0.0, false, _flat)
	placed = chase.update(Vector3(800, 5, 0), _level(0.0), 1.0 / 60.0, false, _flat)
	_check("chase: a teleport snaps behind the new position", (placed.position as Vector3).distance_to(Vector3(800, 5, 0)) < 1.2 * Vector3(chase.distance, chase.height, 0).length())
	# Paused: nothing moves.
	var before: Vector3 = placed.position
	for i in 30:
		placed = chase.update(Vector3(800, 5, 0), _level(1.0), 1.0 / 60.0, true, _flat)
	_check("chase: frozen while paused", (placed.position as Vector3) == before)


## A 60° bank turn at 20 m/s (radius 23.5 m), level, starting north: { pos, basis, vel } at time t.
static func _bank(t: float) -> Dictionary:
	var v := 20.0
	var r := v * v / (9.81 * tan(deg_to_rad(60.0)))
	var th := v / r * t
	var center := Vector3(r, 30.0, 0.0)
	var pos := center + r * Vector3(-cos(th), 0.0, -sin(th))
	var forward := Vector3(sin(th), 0.0, -cos(th))
	var up := (Vector3.UP * cos(deg_to_rad(60.0)) + (center - pos).normalized() * sin(deg_to_rad(60.0))).normalized()
	return { pos = pos, basis = Basis.looking_at(forward, up), vel = forward * v }


## Straight north for 2 s, then a 15 m loop at 20 m/s, then straight again.
static func _loop(t: float) -> Dictionary:
	var v := 20.0
	var r := 15.0
	if t < 2.0:
		return { pos = Vector3(0, 30, -v * t), basis = Basis.IDENTITY, vel = Vector3(0, 0, -v) }
	var th := minf(v * (t - 2.0) / r, TAU)
	var center := Vector3(0, 30 + r, -2.0 * v)
	var pos := center + r * Vector3(0, -cos(th), -sin(th))
	var forward := Vector3(0, sin(th), -cos(th))
	if th >= TAU:
		pos += Vector3(0, 0, -v * (t - 2.0 - TAU * r / v))
	return { pos = pos, basis = Basis.looking_at(forward, (center - pos).normalized() if th < TAU else Vector3.UP), vel = forward * v }


## The chase camera's position at time `until` for a trajectory sampled at fps; measured velocity or estimated.
func _chase_at(trajectory: Callable, fps: float, until: float, measured: bool) -> Vector3:
	var chase := ChaseView.new()
	chase.configure(SPAN)
	var dt := 1.0 / fps
	var placed := {}
	for i in roundi(until * fps) + 1:
		var s: Dictionary = trajectory.call(i * dt)
		placed = chase.update(s.pos, s.basis, dt if i > 0 else 0.0, false, _flat, s.vel if measured else Vector3.INF)
	return placed.position


func _chase_smoothness() -> void:
	for measured: bool in [true, false]:
		var label := "state velocity" if measured else "estimated velocity"
		var bank := _chase_at(_bank, 30.0, 6.0, measured).distance_to(_chase_at(_bank, 144.0, 6.0, measured))
		_check("CAM-24 chase (%s): 60° bank, camera at 30 and 144 fps within 1 cm" % label, bank < 0.01, "%.4f m" % bank)
		var loop := _chase_at(_loop, 30.0, 7.0, measured).distance_to(_chase_at(_loop, 144.0, 7.0, measured))
		_check("CAM-24 chase (%s): loop, camera at 30 and 144 fps within 2 cm" % label, loop < 0.02, "%.4f m" % loop)
	# Entry: with the state velocity the look-ahead is settled on the first frame, so the airplane does not slide.
	var chase := ChaseView.new()
	chase.configure(SPAN)
	var first := NAN
	var worst := 0.0
	var outside := 0
	for i in 60:
		var s := _loop(i / 60.0)
		var placed := chase.update(s.pos, s.basis, 1.0 / 60.0 if i > 0 else 0.0, false, _flat, s.vel)
		var b: Basis = placed.basis
		var angle := rad_to_deg((-b.z).angle_to((s.pos as Vector3) - (placed.position as Vector3)))
		if is_nan(first):
			first = angle
		worst = maxf(worst, absf(angle - first))
	_check("CAM-24 chase: no slide after entry with the state velocity (≤ 0.01°)", worst < 0.01, "%.4f°" % worst)
	chase.reset()
	for i in 600:
		var s := _loop(i / 60.0)
		var placed := chase.update(s.pos, s.basis, 1.0 / 60.0 if i > 0 else 0.0, false, _flat, s.vel)
		var local: Vector3 = (placed.basis as Basis).inverse() * ((s.pos as Vector3) - (placed.position as Vector3))
		if absf(rad_to_deg(atan2(local.y, -local.z))) > ChaseView.FOV_DEG * 0.5 or local.z > 0.0:
			outside += 1
	_check("CAM-24 chase: the airplane stays in frame through a loop", outside == 0, "%d frames outside" % outside)
	# A hard touchdown: 15 → 5 m/s within two ticks. The state velocity is damped like the estimate, so the aim moves
	# 0.33° per 60 fps frame at most (0.96° with the estimate); an unfiltered velocity gave 1.8° (CAM-24 review).
	chase.reset()
	var worst_turn := 0.0
	var previous_forward := Vector3.ZERO
	var x := 0.0
	for i in 120:
		var t := i / 60.0
		var speed := 15.0 if t < 1.0 else (5.0 if t > 1.0 + 2.0 / 240.0 else 10.0)
		x += speed / 60.0
		var placed := chase.update(Vector3(0, 0.3, -x), _level(0.0), 1.0 / 60.0 if i > 0 else 0.0, false, _flat, Vector3(0, 0, -speed))
		var forward := -(placed.basis as Basis).z
		if previous_forward != Vector3.ZERO:
			worst_turn = maxf(worst_turn, rad_to_deg(previous_forward.angle_to(forward)))
		previous_forward = forward
	_check("CAM-24 chase: a hard touchdown turns the aim ≤ 0.6° per 60 fps frame", worst_turn <= 0.6, "%.2f°" % worst_turn)
	# A hovering pirouette (no track, nose turning 180°/s): the nose is interpolated inside each frame, so 30 and 144 fps
	# agree; stepping every sub-step with the frame-end attitude would not.
	var at := {}
	for fps: float in [30.0, 144.0]:
		var spin := ChaseView.new()
		spin.configure(SPAN)
		var placed := {}
		for i in roundi(2.0 * fps) + 1:
			placed = spin.update(Vector3(0, 3, 0), _level(PI * i / fps), 1.0 / fps if i > 0 else 0.0, false, _flat, Vector3.ZERO)
		at[fps] = placed.position
	var spin_gap: float = (at[30.0] as Vector3).distance_to(at[144.0])
	_check("CAM-24 chase: hovering pirouette, 30 and 144 fps within 1 cm", spin_gap < 0.01, "%.4f m" % spin_gap)


## The chase camera over a trajectory at fps: worst camera turn rate (°/s), frames with the aircraft off screen,
## worst screen roll (°), whether every basis stayed finite, and the final camera offset from the aircraft.
func _chase_run(style: String, trajectory: Callable, seconds: float, fps := 60.0) -> Dictionary:
	var chase := ChaseView.new()
	chase.configure(SPAN)
	chase.style = style
	var dt := 1.0 / fps
	var previous := Vector3.ZERO
	var turn := 0.0
	var outside := 0
	var roll := 0.0
	var finite := true
	var last := Vector3.ZERO
	for i in roundi(seconds * fps) + 1: # the last frame lands exactly on `seconds`
		var s: Dictionary = trajectory.call(i * dt)
		var placed := chase.update(s.pos, s.basis, dt if i > 0 else 0.0, false, _flat, s.vel)
		var b: Basis = placed.basis
		finite = finite and b.is_finite() and (placed.position as Vector3).is_finite()
		var forward := -b.z
		if previous != Vector3.ZERO:
			turn = maxf(turn, rad_to_deg(previous.angle_to(forward)) * fps)
		previous = forward
		var local: Vector3 = b.inverse() * ((s.pos as Vector3) - (placed.position as Vector3))
		if local.z >= 0.0 or absf(rad_to_deg(atan2(local.y, -local.z))) > ChaseView.FOV_DEG * 0.5:
			outside += 1
		roll = maxf(roll, rad_to_deg(asin(clampf(absf(b.x.y), 0.0, 1.0))))
		last = (placed.position as Vector3) - (s.pos as Vector3)
	return { turn = turn, outside = outside, roll = roll, finite = finite, last = last }


## Straight north at 20 m/s rolling about the nose at 360°/s (an axial roll).
static func _roll(t: float) -> Dictionary:
	return { pos = Vector3(0, 30, -20.0 * t), basis = Basis(Vector3(0, 0, -1), TAU * t), vel = Vector3(0, 0, -20) }


## Straight north, then straight up at 20 m/s (a vertical line).
static func _vertical(t: float) -> Dictionary:
	if t < 1.0:
		return { pos = Vector3(0, 30, -20.0 * t), basis = Basis.IDENTITY, vel = Vector3(0, 0, -20) }
	return { pos = Vector3(0, 30 + 20.0 * (t - 1.0), -20.0), basis = Basis(Vector3.RIGHT, PI / 2.0), vel = Vector3(0, 20, 0) }


func _follow3d() -> void:
	var cam := _camera()
	var rig := CameraRig.new(cam, SPAN)
	rig.select_view("chase")
	_check("CAM-09 the chase key selects the horizon-locked chase first", rig.view == "chase" and rig.chase.style == "horizon")
	rig.select_view("chase")
	_check("CAM-09 pressed again it switches to 3D follow, named so", rig.chase.style == "follow3d" and rig.view_name() == "chase 3D")
	rig.set_view("chase")
	_check("CAM-09 set_view (settings, command line) never toggles", rig.chase.style == "follow3d")
	rig.select_view("chase")
	_check("CAM-09 and once more back to horizon lock", rig.chase.style == "horizon" and rig.view_name() == "chase")
	cam.free()
	var horizon := _chase_run("horizon", _loop, 9.0)
	var follow := _chase_run("follow3d", _loop, 9.0)
	_check("CAM-09 3D follow: a loop turns the camera far less than horizon lock (no whip over the top)", follow.turn < 0.6 * horizon.turn, "%.0f vs %.0f °/s" % [follow.turn, horizon.turn])
	_check("CAM-09 3D follow: the aircraft stays in frame through the loop", follow.outside == 0 and follow.finite, "%d frames" % follow.outside)
	var rolled := _chase_run("follow3d", _roll, 2.0)
	_check("CAM-09 3D follow: an axial roll leans the picture only partly, aircraft in frame", rolled.roll > 5.0 and rolled.roll < 60.0 and rolled.outside == 0, "%.1f°" % rolled.roll)
	var level := _chase_run("horizon", _roll, 2.0)
	_check("CAM-09 horizon lock: the same roll keeps the horizon level", level.roll < 1e-3)
	var up := _chase_run("follow3d", _vertical, 3.0)
	_check("CAM-09 3D follow: a vertical line stays defined (no NaN)", up.finite and up.outside == 0)
	var at30: Vector3 = _chase_run("follow3d", _loop, 7.0, 30.0).last
	var at144: Vector3 = _chase_run("follow3d", _loop, 7.0, 144.0).last
	_check("CAM-09 3D follow: loop at 30 and 144 fps within 2 cm", at30.distance_to(at144) < 0.02, "%.4f m" % at30.distance_to(at144))


func _orbit() -> void:
	var orbit := OrbitView.new()
	orbit.configure(SPAN)
	var target := Vector3(5, 20, -30)
	var eye := target + Vector3(3, 2, -4)
	orbit.start_from(eye, target)
	var placed := orbit.update(target, _flat)
	_check("orbit: starts exactly where the previous view was", (placed.position as Vector3).distance_to(eye) < 1e-4, "%s vs %s" % [placed.position, eye])
	orbit.rotate(Vector2(0, 10000))
	_check("orbit: elevation clamps below the zenith", orbit.elevation_deg == OrbitView.MAX_ELEVATION_DEG)
	placed = orbit.update(target, _flat)
	_check("orbit: near the zenith the basis stays finite and aimed", (placed.basis as Basis).is_finite() and (-(placed.basis as Basis).z).dot((target - placed.position).normalized()) > 0.999)
	orbit.dolly(1000.0)
	_check("orbit: distance limit", is_equal_approx(orbit.distance, OrbitView.MAX_SPANS * SPAN))
	orbit.reset()
	orbit.rotate(Vector2(0, -10000))
	placed = orbit.update(Vector3(0, 0.2, 0), _flat)
	_check("orbit: low airplane, camera kept above the ground", (placed.position as Vector3).y >= OrbitView.CLEARANCE_M - 1e-9, str(placed.position))
	# Rig: entering orbit from the pilot view keeps the camera where it was.
	var cam := _camera()
	var rig := CameraRig.new(cam, SPAN)
	var airplane := Transform3D(Basis.IDENTITY, Vector3(0, 5, -20)) # seen 9° below the airplane: inside the orbit limits
	rig.update(airplane.origin, airplane, airplane.basis, 1.0 / 60.0, false, _flat)
	var pilot_eye := cam.position
	rig.set_view("orbit")
	rig.update(airplane.origin, airplane, airplane.basis, 1.0 / 60.0, false, _flat)
	_check("rig: pilot → orbit keeps the eye when within reach", cam.position.distance_to(pilot_eye) < 1e-3, "%s vs %s" % [cam.position, pilot_eye])
	var far := Transform3D(Basis.IDENTITY, Vector3(0, 40, -200))
	rig.set_view("pilot")
	rig.update(far.origin, far, far.basis, 1.0 / 60.0, false, _flat)
	pilot_eye = cam.position
	rig.set_view("orbit")
	rig.update(far.origin, far, far.basis, 1.0 / 60.0, false, _flat)
	_check("rig: pilot → orbit from far keeps the direction at the default distance", is_equal_approx(cam.position.distance_to(far.origin), OrbitView.DEFAULT_SPANS * SPAN)
		and (cam.position - far.origin).normalized().dot((pilot_eye - far.origin).normalized()) > 0.999)
	var fresh := CameraRig.new(cam, SPAN)
	fresh.set_view("orbit")
	fresh.update(airplane.origin, airplane, Basis.IDENTITY, 1.0 / 60.0, false, _flat)
	var from_target := cam.position - airplane.origin
	_check("rig: a flight that starts in orbit sees it from behind-left, above", from_target.z > 0.0 and from_target.x < 0.0 and from_target.y > 0.0, str(from_target))
	cam.queue_free()


static func _aims_at(cam: Camera3D, point: Vector3) -> bool:
	return (-cam.basis.z).dot((point - cam.position).normalized()) > 0.9999


func _wreck_focus() -> void:
	var cam := _camera()
	var rig := CameraRig.new(cam, SPAN)
	var impact := Vector3(40, 0.3, -50)
	var wreck := Vector3(28, 0.4, -43) # the core slid 14 m from the impact
	var airplane := Transform3D(_level(0.0), impact)
	var hill := func(_x: float, _z: float) -> float: return 2.0
	rig.set_view("orbit")
	rig.update(impact, airplane, _level(0.0), 1.0 / 60.0, true, _flat)
	rig.focus(wreck, _flat)
	_check("CAM-27 orbit: looks at the wreck, not the impact", _aims_at(cam, wreck))
	_check("CAM-27 orbit: at the orbit distance from the wreck", absf(cam.position.distance_to(wreck) - rig.orbit.distance) < 1e-3, "%.3f vs %.3f" % [cam.position.distance_to(wreck), rig.orbit.distance])
	var before := cam.position
	rig.drag(Vector2(400, 0))
	rig.update(impact, airplane, _level(0.0), 1.0 / 60.0, true, _flat)
	rig.focus(wreck, _flat)
	_check("CAM-27 orbit: a drag still turns the camera around the wreck", cam.position.distance_to(before) > 0.5 and _aims_at(cam, wreck))
	rig.set_view("chase")
	rig.update(impact, airplane, _level(0.0), 1.0 / 60.0, true, _flat)
	var held := cam.position
	rig.focus(wreck, _flat)
	_check("CAM-27 chase: holds its position and turns to the wreck", cam.position == held and _aims_at(cam, wreck))
	var share := PilotCamera.projected_px(SPAN, cam.position.distance_to(wreck), cam.fov, 1.0)
	_check("CAM-27 chase: narrows so the slid wreck spans a quarter of the frame height", cam.fov < ChaseView.FOV_DEG and absf(share - CameraRig.WRECK_FRAME_SHARE) < 0.01, "fov %.1f°, share %.3f" % [cam.fov, share])
	rig.focus(impact, _flat)
	_check("CAM-27 chase: a wreck still near the impact keeps the chase FOV (no jump on entry)", cam.fov == ChaseView.FOV_DEG, "%.2f" % cam.fov)
	rig.focus(wreck, _flat)
	rig.set_view("orbit")
	rig.update(impact, airplane, _level(0.0), 1.0 / 60.0, true, _flat)
	rig.focus(wreck, _flat)
	_check("CAM-27 orbit entered after the slide starts where the chase was (no jump)", cam.position.distance_to(held) < 1e-3 and _aims_at(cam, wreck), "%.3f m" % cam.position.distance_to(held))
	rig.set_view("closeup")
	rig.update(impact, airplane, _level(0.0), 1.0 / 60.0, true, hill)
	rig.focus(wreck, hill)
	_check("CAM-27 close-up: keeps its offset from the wreck, above the terrain", cam.position.distance_to(wreck + CameraRig.WRECK_CLOSEUP_OFFSET) < 1e-4 and cam.position.y >= 2.6 and _aims_at(cam, wreck) and cam.fov == CameraRig.WRECK_CLOSEUP_FOV)
	var high_hill := func(_x: float, _z: float) -> float: return 10.0
	rig.focus(wreck, high_hill)
	_check("CAM-27 close-up: lifted clear of terrain higher than its offset", cam.position.y >= 10.6 - 1e-6 and _aims_at(cam, wreck))
	rig.set_view("pilot")
	rig.update(impact, airplane, _level(0.0), 1.0 / 60.0, true, _flat)
	var pilot := cam.transform
	rig.focus(wreck, _flat)
	_check("CAM-27 pilot: focus leaves the pilot view to the crash director", cam.transform == pilot)
	cam.free()


## CAM-14: a straight run north at 20 m/s, `height` m up, sampled at 60 fps for `seconds`; returns the placements.
func _flyby_run(height: float, seconds: float, light := Vector3.ZERO, ground := Callable()) -> Array:
	var view := FlybyView.new()
	view.configure(SPAN)
	var placements: Array = []
	var last := Vector3.INF
	for i in roundi(seconds * 60.0):
		var target := Vector3(0, height, -20.0 * i / 60.0)
		var placed := view.update(target, _level(0.0), Vector3(0, 0, -20), 1.0 / 60.0 if i > 0 else 0.0, false,
			ground if ground.is_valid() else Callable(_flat), light)
		var eye: Vector3 = placed.position
		if eye != last:
			placements.append({eye = eye, target = target, basis = placed.basis, fov = placed.fov})
			last = eye
	return placements


func _flyby() -> void:
	var runs := _flyby_run(60.0, 20.0)
	var first: Dictionary = runs[0]
	var ahead: float = (first.target as Vector3).z - (first.eye as Vector3).z
	var expected_lead := FlybyView.LEAD_SHARE * FlybyView.LEAD_S * 20.0
	_check("CAM-14 fly-by: first placement waits exactly 0.8 × 3.5 s × speed ahead (the deviation is across the course)", absf(ahead - expected_lead) < 1e-3, "%.3f m ahead" % ahead)
	var radius := ((first.eye as Vector3) - ((first.target as Vector3) + Vector3(0, 0, -expected_lead))).length()
	_check("CAM-14 fly-by: deviated 0.7–1.2 × D from the course", radius >= FlybyView.RADIUS_MIN * FlybyView.DISTANCE_M - 1e-3 and radius <= FlybyView.RADIUS_MAX * FlybyView.DISTANCE_M + 1e-3, "%.1f m" % radius)
	_check("CAM-14 fly-by: re-placed after each pass (20 s at 20 m/s → several shots)", runs.size() >= 3, "%d placements" % runs.size())
	var replaced_late := true
	for k in range(1, runs.size()):
		var prev_eye: Vector3 = runs[k - 1].eye
		var at: Vector3 = runs[k].target
		replaced_late = replaced_late and (prev_eye.z - at.z) > FlybyView.REPLACE_PAST * FlybyView.DISTANCE_M - 1.0
	_check("CAM-14 fly-by: a new spot only once the aircraft is 1.7 × D past the old one", replaced_late)
	var again := _flyby_run(60.0, 20.0)
	_check("CAM-14 fly-by: placements repeat exactly (own fixed seed, presentation only)", again.size() == runs.size() and (again[1].eye as Vector3) == (runs[1].eye as Vector3))
	var share := PilotCamera.projected_px(SPAN, (first.eye as Vector3).distance_to(first.target), first.fov, 1.0)
	_check("CAM-14 fly-by: framed like a photographer (span ≈ 12 % of the frame height)", absf(share - FlybyView.FRAME_SHARE) < 0.005 or first.fov == FlybyView.MAX_FOV_DEG, "%.3f" % share)
	var low := _flyby_run(5.0, 4.0, Vector3(1, 0.5, 0).normalized())
	var offset: Vector3 = (low[0].eye as Vector3) - (low[0].target as Vector3)
	_check("CAM-14 fly-by: a low aircraft is watched from the side", absf(offset.x) > 2.0 * absf(offset.y) and absf(offset.x) > 0.6 * FlybyView.DISTANCE_M * FlybyView.RADIUS_MIN, str(offset))
	_check("CAM-14 fly-by: the sun (east) stays behind the camera", offset.x > 0.0, str(offset))
	var west := _flyby_run(5.0, 4.0, Vector3(-1, 0.5, 0).normalized())
	_check("CAM-14 fly-by: sun in the west, camera on the west side", ((west[0].eye as Vector3) - (west[0].target as Vector3)).x < 0.0)
	var hill := func(_x: float, _z: float) -> float: return 50.0
	var on_hill := _flyby_run(51.0, 3.0, Vector3.ZERO, hill)
	_check("CAM-14 fly-by: never below the terrain + 2 m", (on_hill[0].eye as Vector3).y >= 52.0 - 1e-6, str(on_hill[0].eye))
	# Paused: no re-placement; slow: no course, the camera stands to the side and stays; teleport: placed again.
	var view := FlybyView.new()
	view.configure(SPAN)
	var placed := view.update(Vector3(0, 30, 0), _level(0.0), Vector3(0, 0, -20), 0.0, false, _flat)
	var spot: Vector3 = placed.position
	placed = view.update(Vector3(0, 30, -500), _level(0.0), Vector3(0, 0, -20), 1.0 / 60.0, true, _flat)
	_check("CAM-14 fly-by: holds its spot while paused", (placed.position as Vector3) == spot)
	placed = view.update(Vector3(0, 30, -505), _level(0.0), Vector3(0, 0, -20), 1.0 / 60.0, false, _flat)
	_check("CAM-14 fly-by: a teleport is placed again ahead", (placed.position as Vector3).z < -505.0, str(placed.position))
	view.reset()
	placed = view.update(Vector3(0, 3, 0), _level(0.0), Vector3.ZERO, 0.0, false, _flat)
	var hover: Vector3 = placed.position
	for i in 120:
		placed = view.update(Vector3(0, 3, 0), _level(0.0), Vector3.ZERO, 1.0 / 60.0, false, _flat)
	_check("CAM-14 fly-by: a hovering aircraft keeps one spot about D away", (placed.position as Vector3) == hover and hover.distance_to(Vector3(0, 3, 0)) > 0.6 * FlybyView.DISTANCE_M)
