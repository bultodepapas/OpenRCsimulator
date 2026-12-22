## VQ-04b-S09. Advance the pilot camera every eight native ticks. Each launch
## either captures images or measures viewport cost without reading any pixels.
extends "res://tests/capture_sunbreak_flight.gd"

const STEP := 8
const LEAD := 24
const START := {"pass": 2408, "landing": 2648}
const FRAMES := 90

var _profile := false
var _unshaded := false


func _sequence() -> void:
	_profile = "--profile" in OS.get_cmdline_user_args()
	_unshaded = "--unshaded" in OS.get_cmdline_user_args()
	if _unshaded and (_profile or OS.get_environment("OPENRC_STIK_CLOUD_FILM") != "1"):
		_report.errors.append("Unshaded control requires a film capture")
		return
	var rid := root.get_viewport_rid()
	if _profile:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	await super._sequence()
	if _profile:
		RenderingServer.viewport_set_measure_render_time(rid, false)
	_report.format = "VQ-04b-S09-motion"
	_report.profile = _profile
	_report.unshaded = _unshaded
	var parent := "res://tests/capture_sunbreak_flight.gd"
	_report.sources[parent] = FileAccess.get_sha256(parent)
	if _report.frames.size() != 2 * FRAMES:
		_report.errors.append("Incomplete pilot sequences")


func _sample(track: String, tick: int, _touchdown: int) -> void:
	if tick % STEP != 0:
		return
	var elapsed := tick - int(START[track])
	if elapsed >= FRAMES * STEP:
		return
	_flight._camera_dt = 0.0 if tick == 0 else STEP * _flight.session.sim.dt()
	if elapsed < -LEAD * STEP:
		# Carry the pilot zoom and horizon history through the approach without
		# spending GPU frames on the part of the route outside the clip.
		_flight._render_pose(_flight._pose_of(_flight.session.sim.state), _flight.session.surfaces(), _phase)
		_pilot_fov = _flight._camera.fov
		return
	_present("pilot")
	_gear.present_at(1.0)
	_flight._airplane.propeller.rotation.z = _phase * float(_flight._airplane.get("propeller_spin_sign", 1.0))
	if not _bound() or _flight._rig.view != "pilot" or _flight._sun.light_angular_distance != 0.0:
		_report.errors.append("Unexpected wing, view or light at tick %d" % tick)
		return
	var film: ShaderMaterial = _flight._stik_cloud_film.material if _candidate else null
	var strength := 0.0
	if film != null:
		strength = film.get_shader_parameter("cloud_shadow_strength")
		if strength <= 0.0:
			_report.errors.append("Missing shade at tick %d" % tick)
			return
		if _unshaded:
			film.set_shader_parameter("cloud_shadow_strength", 0.0)
	var label := "%s_%04d" % [track, tick]
	if elapsed < 0 or _profile:
		await RenderingServer.frame_post_draw
	else:
		# Keep full frames for scale in both clips, with no extra draw.
		await _frame(label, 1, Rect2i() if tick in [2840, 3120] else CROP)
	var applied := 0.0
	if film != null:
		applied = film.get_shader_parameter("cloud_shadow_strength")
		if _unshaded:
			film.set_shader_parameter("cloud_shadow_strength", strength)
		if applied != (0.0 if _unshaded else strength):
			_report.errors.append("Unexpected shade strength at " + label)
			return
	if _flight.session.sim.tick != tick or not _bound():
		_report.errors.append("Flight advanced during draw at " + label)
		return
	if elapsed < 0:
		return
	var f: Dictionary
	if _profile:
		var rid := root.get_viewport_rid()
		f = {"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(rid),
			"video_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
			"tick": tick, "camera": Evidence.transform(_flight._camera.global_transform),
			"fov": _flight._camera.fov, "light": Evidence.vector(_flight._sun.global_basis.z),
			"exposure": _flight._env.tonemap_exposure, "sun_energy": _flight._sun.light_energy}
		_report.frames[label] = f
	elif _report.frames.has(label):
		f = _report.frames[label]
	else:
		_report.errors.append("Missing capture at " + label)
		return
	f.strength = applied
	f.bank_deg = _bank()
	f.prop_phase = _phase
	f.model = Evidence.transform(_flight._airplane.root.global_transform)
	f.gear = Array(_flight.session.gear_compressions(_flight.session.sim.state))
	f.analytic_at_vertex = Atmosphere.cloud_sunlight(_panel.to_global(_vertex))
