## A temporary view of one detached toy. The display owns its motion and lifetime.
## Keep the boom clear of the plume and level even on a vertical drop or an inverted launch.
extends RefCounted

const CameraMath := preload("res://render/camera/camera_math.gd")
const PilotCamera := preload("res://render/pilot_camera.gd")
const BURST_HOLD_S := 0.45
const BURST_DISTANCE_M := 8.5
const NEAR_M := 0.05
const FOV_DEG := 46.0

var zoom := 1.0
var _show: Node3D
var _clock: Callable
var _ground: Callable
var _offset: Vector3
var _previous_pose: Transform3D
var _previous_fov: float
var _previous_near: float


func _init(camera: Camera3D, display: Node3D, clock: Callable, ground: Callable) -> void:
	_show = display
	_clock = clock
	_ground = ground
	_previous_pose = camera.transform
	_previous_fov = camera.fov
	_previous_near = camera.near
	var heading := CameraMath.horizontal_dir(display.velocity, 0.1)
	if heading == Vector3.ZERO:
		heading = CameraMath.horizontal_dir(-camera.global_basis.z)
	if heading == Vector3.ZERO:
		heading = Vector3.FORWARD
	_offset = (-heading * 0.85 + heading.cross(Vector3.UP) * 0.72 + Vector3.UP * 0.4) * float(display.size_factor)


## Use the accepted flight clock for the brief view of the burst. A reset, crash or
## timeout frees the display. Later shots never replace the pilot's chosen subject.
func place(camera: Camera3D, obstacles: Callable) -> bool:
	if not is_instance_valid(_show) or not _show.is_inside_tree() or not _clock.is_valid() or not _ground.is_valid():
		return false
	var clock_s: float = _clock.call()
	var target: Vector3 = _show.body.global_position
	var boom := _offset * zoom
	if not _show.body.visible:
		var age: float = clock_s - _show.launch_s - _show.burst_s
		if _show.confetti == null or age >= BURST_HOLD_S:
			return false
		# The foil spreads several metres in the first half-second, independent
		# of toy size. Match its expansion without changing the vehicle's zoom.
		var spread := 1.0 - exp(-3.8 * maxf(age, 0.0))
		target = target.lerp(_show.impact_position + Vector3.UP * 2.3, spread)
		boom = boom.lerp(boom.normalized() * maxf(boom.length(), BURST_DISTANCE_M), spread)
	var eye := target + boom
	var floor_y: float = _ground.call(eye.x, eye.z, clock_s)
	if is_finite(floor_y):
		eye.y = maxf(eye.y, floor_y + 0.18)
	if obstacles.is_valid():
		var clear_fraction: float = obstacles.call(target, eye)
		if clear_fraction < 1.0:
			eye = target.lerp(eye, clear_fraction)
			var shortened_floor: float = _ground.call(eye.x, eye.z, clock_s)
			if eye.distance_to(target) < 0.25 or (is_finite(shortened_floor) and eye.y < shortened_floor + NEAR_M):
				return false
	camera.global_transform = Transform3D(CameraMath.look_basis(eye, target), eye)
	camera.set_meta(&"openrc_optics", "lens")
	if camera.near != PilotCamera.projection_value(NEAR_M):
		camera.near = NEAR_M
	PilotCamera.set_fov_if_changed(camera, FOV_DEG)
	return true


## Restore the original eye before an orbit entry or zoom change can sample it.
func restore(camera: Camera3D) -> void:
	camera.transform = _previous_pose
	camera.near = _previous_near
	PilotCamera.set_fov_if_changed(camera, _previous_fov)
