## VQ-RT-X1: local diagnostics for a menu flight in the experimental Windows package.
## Only at transitions. The engine status read can stall rendering, so never use this for timing.
extends RefCounted

const BuildInfo := preload("res://app_state/build_info.gd")
const NativePackage := preload("res://app_state/native_package.gd")
const RendererGuard := preload("res://app_state/renderer_guard.gd")
const RendererPreference := preload("res://app_state/renderer_preference.gd")
const HighGraphics := preload("res://render/high_graphics_profile.gd")
const LateScripts := preload("res://app_state/late_scripts.gd")
const World := preload("res://render/world/world.gd")
const PATH := "user://rt-smoke.jsonl"
## Only the experimental package records anything, so only it loads the tracer before a flight.
static var Session: GDScript:
	get: return LateScripts.fetch("res://render/ray_tracing/flight_session.gd")


static func enabled() -> bool:
	return OS.has_feature(BuildInfo.RT_VARIANT) and OS.has_feature("template_release") \
		and OS.get_environment("OPENRC_RT_SMOKE") == "1"


static func record(event: String, guard_path: String, flight: Node = null) -> void:
	if not enabled():
		return
	var draw := _flight_draw(flight)
	if draw.is_empty():
		return
	var package := NativePackage.identity()
	var window := DisplayServer.window_get_size()
	var row := {event = event, pid = OS.get_process_id(), time = Time.get_unix_time_from_system(),
		build = RendererGuard.build_identity(), variant = BuildInfo.current().get("variant", ""),
		feature = BuildInfo.RT_VARIANT, executable_sha256 = package.executable_sha256, package_error = package.reason,
		graphics_mode = RendererPreference.load_state().mode, high = HighGraphics.active(),
		renderer = RenderingServer.get_current_rendering_method(), driver = RenderingServer.get_current_rendering_driver_name(),
		gpu = RenderingServer.get_video_adapter_name(), window = [window.x, window.y],
		guard_failed = RendererGuard.load_state(guard_path).get("failed", {}),
		request = Session.Admission.preference(), latch_open = Session.Admission.latch_open(),
		user_args = not OS.get_cmdline_user_args().is_empty(), rt_args = not Session.environment_args().is_empty()}
	row.merge(draw)
	if not _append(PATH, row):
		push_warning("Could not write experimental RT smoke evidence to " + PATH)


## Fixed wing exposes its controller as _ray_tracing. On the helicopter that name holds the session.
static func _flight_draw(flight: Node) -> Dictionary:
	if flight == null:
		return _draw(null)
	if not &"aircraft_id" in flight:
		return {}
	var rt := _session(flight.get("_ray_tracing_session"))
	if rt == null:
		rt = _session(flight.get("_ray_tracing"))
	if rt == null:
		return {}
	var draw := _draw(rt)
	draw.aircraft = flight.get("aircraft_id")
	var physics: Node = flight.get("session")
	draw.physics = physics.stage_backend_status()
	draw.tick = physics.sim.tick
	draw.landscape = flight.get("landscape_id")
	draw.livery = flight.get("livery")
	draw.home_preset = World.Conditions.session_preset
	draw.sun_elevation_deg = World.aircraft_sun_elevation()
	if &"creator_visual" in flight:
		draw.stock_visual = flight.get("creator_visual").is_empty()
	return draw


## Keep admission and the observed draw together. An Off flight has no controller or admission.
## Read the engine independently in that case and on Home to catch a scene left behind.
static func _session(value: Variant) -> RefCounted:
	return value if is_instance_of(value, Session) else null


static func _draw(rt: RefCounted) -> Dictionary:
	var status: Dictionary = rt.status() if rt != null else {}
	var result := {}
	if rt != null:
		result.route = rt.route
		result.controller = rt.active()
		result.latched = rt.latched
		# Field lights alone can keep the engine's aggregate match count positive.
		var roles: Dictionary = status.get("lights", {}).get("roles", {})
		for role: String in ["landing", "nav"]:
			if roles.has(role):
				result[role + "_selected"] = roles[role].chosen
		for key: String in ["admission", "state", "reason", "seam", "caster_scene", "scene_live", "scene_confirmed",
				"owns_aircraft", "engine_owns_casters", "lamps_confirmed", "frames_submitted", "applied_frames", "effect_error"]:
			if status.has(key):
				result[key] = status[key]
	var engine: Dictionary = status.get("engine_status", {})
	if engine.is_empty() and RenderingServer.has_method(&"openrc_rt_get_status"):
		engine = RenderingServer.call(&"openrc_rt_get_status")
	result.engine = {}
	for key: String in ["enabled", "active", "engine_scene", "engine_shadow_ownership", "tlas_instances",
			"traced_instances", "samples", "ambient_samples", "specular_samples",
			"light_count", "lights_matched", "light_samples", "debug_flags", "engine_error"]:
		if engine.has(key):
			result.engine[key] = engine[key]
	return result


static func _append(path: String, row: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if file == null:
		return false
	file.seek_end()
	file.store_line(JSON.stringify(row))
	file.flush()
	return file.get_error() == OK
