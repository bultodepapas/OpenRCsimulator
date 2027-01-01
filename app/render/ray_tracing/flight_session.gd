## VQ-RT-F4/S3: one vehicle activity's optional ray tracing, from the request to the retirement
## (docs/plans/optional-ray-tracing.md §4.6). Every family starts it the same way: fixed-wing flight (main.gd), the
## helicopter (helicopter_main.gd), ground vehicles, the FPV quad and the blimp. The activity owns one instance, calls
## `start` once its vehicle visual, camera, sun and environment exist, and `retire` when the visual is torn down or
## the activity ends. Rendering only: no simulation access.
##
## What is traced comes from the mode's profile (render/ray_tracing/settings.gd `profile`): "aircraft_shadows" is the
## composited vehicle shadow, "full" every tier of the ray-tracing engine lane (engine caster scene, static world
## and vegetation, night lamps, ambient and specular rays), which on an engine without the lane's scene queries is
## the vehicle shadow.
## Routes, by `--rt`:
## - `--rt=off`: nothing starts.
## - `--rt=aircraft_shadows` or `--rt=full` [`--rt_quality=low|medium|high`, default high]: developer request for
##   captures; it bypasses admission, the crash latch and the self-test record.
## - `--rt=settings`: a direct launch takes the player route with the request saved in the production profile
##   (user://settings.cfg.display, [graphics] ray_tracing and ray_tracing_quality): admission with the self-test
##   record and crash latch. The status then carries the admission outcome.
## - no `--rt`: a menu launch uses the applied preference; a direct launch uses the engine's default request
##   (RayTracingSettings.default_request: Off on the official engine, "full" on the lane) through the same
##   admission as the player route, without the crash latch.
## Developer arguments override single profile values, only when present: `--rt_samples=<1..32>`,
## `--rt_lights=on|off` (VQ-RT-N1 night lamps, lane engine), `--rt_ambient=<0..16>` (VQ-RT-O1),
## `--rt_specular=<0..4>` (VQ-RT-R0), `--rt_world=on|off` (VQ-RT-S5 static field objects),
## `--rt_scene=script|engine` (VQ-RT-E4: the lane engine's own caster scene; the controller falls back to the script
## registry when the engine does not offer it), `--rt_vegetation=on|off|<metres>` (VQ-RT-M1b),
## `--rt_whole_field=on|off` (field buildings under every shadow technique, where the controller offers it),
## `--rt_realism=lit|diffuse|lake|combined|reduced|balanced` selects a research comparison with `--rt=full`.
## `--rt_strips=on` adds line visibility for straight emissive tapes on N3 builds.
## `--rt_apertures=on` tests per-source lamp radii on an N1 build.
## `--rt_field=on` adds the near field mesh to L1 reflections on a research build with debug flags 200.
## `--rt_specular_range=<m>` overrides reflection reach for matched captures (0.05 to 100 metres).
## `--rt_ambient_range=<m>` (reach of the ambient rays), `--rt_debug_flags=<n>` (lane engine debug bits for A/B captures: 1 bounds early-outs off, 2 quad-shared occlusion off).
## Activities whose command line takes no further options (`--vehicle=`, `--multirotor=`, `--airship=`) read the same
## arguments from the environment variable OPENRC_RT_ARGS, e.g. `OPENRC_RT_ARGS="--rt=full --rt_ambient=0"`.
## An aircraft drawn through the batched flight shell is admitted only with the engine caster scene; with the script
## registry it keeps the shadow maps.
extends RefCounted

const Controller := preload("res://render/ray_tracing/controller.gd")
const Admission := preload("res://render/ray_tracing/admission.gd")
const Settings := preload("res://render/ray_tracing/settings.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const Preferences := preload("res://app_state/preferences.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const FlightShell := preload("res://render/aircraft_flight_shell.gd")

## Developer arguments for activities that cannot take them on the command line.
const ARGS_ENVIRONMENT := "OPENRC_RT_ARGS"

# The research series on top of the lane. Keep diagnostic views, injected errors,
# and temporal history separate. Only the two budget trials supply default ray counts.
const LIT := 8 | 64 | 128
const FILTERED_DIFFUSE := 512 | 1024
const RESIDENT_ALBEDO := 1048576
const SURFACE_RESPONSE := 4096 | 8192 | RESIDENT_ALBEDO | 2097152
const WATER := 32768
const SOLAR_DISC := 65536 | 131072
const COMBINED := LIT | SURFACE_RESPONSE | WATER | FILTERED_DIFFUSE | SOLAR_DISC
const REALISM := {
	"lit": LIT,
	"diffuse": LIT | FILTERED_DIFFUSE,
	"lake": LIT | SURFACE_RESPONSE | WATER,
	"combined": COMBINED,
	"reduced": COMBINED,
	"balanced": COMBINED,
}

## Evidence captures of activities without a capture argument (ground vehicle, quad, airship): with
## OPENRC_RT_CAPTURE=<absolute .png> the first activity that starts saves its frame after OPENRC_RT_CAPTURE_DELAY
## seconds (default 4) and once ray tracing has settled, prints the status line and quits. Developer use only.
const CAPTURE_ENVIRONMENT := "OPENRC_RT_CAPTURE"
const CAPTURE_DELAY_ENVIRONMENT := "OPENRC_RT_CAPTURE_DELAY"
static var _capture_scheduled := false

## Settings can open during a flight or from Home. Only a player launch replaces this
## in-process result. Never keep the activity, vehicle or renderer alive for the menu.
static var _menu_session: WeakRef
static var _workbench_session: WeakRef
static var _last_flight := {}

## The activity's controller, or null. Untyped so a freed controller is tested, never a typed-assignment error.
var controller: Variant = null
## True while this activity holds the crash latch it opened.
var latched := false
var _latch_owner := ""
var _latch_lease: PacketPeerUDP
## What the player route decided, for the status line; empty on developer routes and while nothing was asked.
var admission: Dictionary = {}
## "menu", "settings" or "default": which request the last `start` followed.
var route := ""
## VQ-RT-S3: the controller the magnifier inset holds in yield (weak); null while the inset is closed.
var _magnifier_hold: WeakRef = null


## `--key=value` and bare `--key` user arguments as a Dictionary, as main.gd reads them.
static func parse_args(list: PackedStringArray) -> Dictionary:
	var args := {}
	for item: String in list:
		var parts := item.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else true
	return args


## Expand the comparison before reading individual controls. Numeric captures
## retain their exact setup, even when a named arm came from the environment.
static func comparison_args(args: Dictionary, full_engine: bool) -> Dictionary:
	var arm := str(args.get("rt_realism", ""))
	if not full_engine or not REALISM.has(arm) or args.has("rt_debug_flags"):
		return args
	var expanded := args.duplicate()
	expanded.merge({"rt_debug_flags": REALISM[arm], "rt_field": "on",
		"rt_specular_range": 100.0 if REALISM[arm] & WATER else 2.5})
	if arm in ["reduced", "balanced"]:
		expanded.merge({"rt_samples": 4, "rt_ambient": 3 if arm == "balanced" else 1, "rt_specular": 1})
	if REALISM[arm] == COMBINED and not expanded.has("rt_apertures"):
		expanded.rt_apertures = "on"
	return expanded


static func _offers_realism() -> bool:
	if not RenderingServer.has_method(&"openrc_rt_get_status") or not RenderingServer.has_method(&"openrc_rt_set_debug_flags"):
		return false
	var status: Variant = RenderingServer.call(&"openrc_rt_get_status")
	return status is Dictionary and status.get("surface_table_available", false) == true


## D.3. The optional baked descriptor is available only on the research engine.
## An explicit developer pack is a separate comparison and must fail closed.
static func _paint_source(developer: bool, maximum: bool, args: Dictionary) -> String:
	if developer:
		return "pack" if args.has("rt_baked") else ""
	return "live" if maximum else ""


## The `rt*` arguments of OPENRC_RT_ARGS; empty when the variable is unset.
static func environment_args() -> Dictionary:
	var text := OS.get_environment(ARGS_ENVIRONMENT).strip_edges()
	if text.is_empty():
		return {}
	var parsed := parse_args(text.split(" ", false))
	var args := {}
	for key: Variant in parsed:
		if str(key) == "rt" or str(key).begins_with("rt_"):
			args[key] = parsed[key]
	return args


## True when this process was started straight into an activity with a user argument beginning with `prefix`
## (`--vehicle=`, `--airship=`): such a launch is not a menu launch, whoever manages its departure.
static func direct_route(prefix: String) -> bool:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return true
	return false


## The production profile's display file, the one AppRoot applies to menu launches.
static func saved_display_path() -> String:
	return Preferences.DEFAULT_PATH + ".display"


## Starts ray tracing for one vehicle when the request and admission allow it. Returns the controller, or null.
## `request` keys: host (Node, the controller's parent), vehicle (Dictionary with `root`: the builder's airplane
## Dictionary or `{"root": visual.root}`), camera (Camera3D), sun (DirectionalLight3D), environment (Environment);
## optional: args (Dictionary of user arguments; explicit `rt*` keys win over OPENRC_RT_ARGS), interactive (bool,
## a menu launch), activity (String, default "fixed_wing"), world_root (Node3D field for the static world, or null),
## rotors (Array of pivots whose blur discs replace the blades while spinning), sky_ambient (Callable returning the
## linear sky light, for the composite seam), display_path (String, the saved display file of the settings route),
## label (String, the vehicle id recorded in the crash latch).
## Calling it again (a replaced vehicle visual) retires and frees the previous controller first.
## Off reads no file, queries no device and creates no node; it only asks the engine whether it has the lane's
## methods (Settings.default_request) on a direct launch without `--rt`. Only one activity traces at a time (the engine's scene is
## global): a second start while another controller is bound is refused by the controller.
func start(request: Dictionary) -> Node:
	var started := _start(request)
	if request.has("workbench"):
		# Settings reports the last flight even while the table owns the renderer.
		if latched:
			_workbench_session = weakref(self)
		return started
	# Failed configuration also retires a temporary controller. Publish the result only
	# after that teardown so the failed request still belongs to this flight.
	if request.get("interactive", false):
		_menu_session = weakref(self) if not admission.is_empty() else null
		_last_flight = {}
	return started


func _start(request: Dictionary) -> Node:
	_release() # a second start (replaced visual) ends the first: one controller per activity
	# Even an early Off return belongs to the new request.
	admission = {}
	route = ""
	var workbench := request.has("workbench")
	if not workbench:
		_schedule_environment_capture(request.get("host") as Node)
	var args: Dictionary = environment_args() if not workbench else {}
	var explicit: Variant = request.get("args", {})
	if not workbench and explicit is Dictionary:
		args.merge(explicit, true)
	var interactive := workbench or bool(request.get("interactive", false))
	var requested_arg := str(args.get("rt", ""))
	if requested_arg == "off":
		return null
	var developer := requested_arg in ["aircraft_shadows", "full"]
	var settings_route := requested_arg == "settings" and not interactive
	route = "menu" if interactive else "settings" if requested_arg == "settings" else "default"
	var preference := {}
	if developer:
		preference = Settings.normalize({"ray_tracing": requested_arg,
			"ray_tracing_quality": str(args.get("rt_quality", "high"))})
	elif settings_route:
		var path := str(request.get("display_path", ""))
		preference = Settings.normalize(DisplayPreferences.load_from(path if not path.is_empty() else saved_display_path()))
	elif interactive:
		preference = Admission.preference()
	else:
		preference = Settings.default_request()
	if str(preference.ray_tracing) == "off":
		if settings_route:
			note_admission(preference, ["off_requested"], false, 0)
		return null
	var resolved := {}
	var mode := requested_arg # the developer's mode is traced as asked, without admission
	if developer and mode == "full" and not Settings.engine_offers_scene_queries():
		mode = "aircraft_shadows" # the official engine has only the composite; same fallback as the player route
	var profile: Dictionary = Settings.profile(mode, str(preference.ray_tracing_quality))
	if not developer:
		var activity := "home_workbench" if workbench else str(request.get("activity", "fixed_wing"))
		resolved = Admission.resolve(preference, activity, ShadowSettings.native_enabled())
		mode = Admission.planned_mode(resolved)
		profile = Admission.profile(resolved)
	var caster_scene := str(args.get("rt_scene", profile.caster_scene)) # VQ-RT-E4
	var notes: Array = resolved.get("notes", [])
	var maximum: bool = mode == "full" and caster_scene == "engine" and preference.ray_tracing_quality == "maximum" \
		and not args.has("rt_realism") and not args.has("rt_debug_flags") and Settings.offers_maximum()
	if maximum:
		args = comparison_args(args.merged({"rt_realism": "combined"}), true)
	elif args.has("rt_realism") and developer and mode == "full" and caster_scene == "engine":
		args = comparison_args(args, _offers_realism())
	var samples := clampi(int(args.rt_samples), 1, 32) if args.has("rt_samples") else int(profile.samples)
	var vehicle: Dictionary = request.get("vehicle", {})
	var root := vehicle.get("root") as Node3D
	if FlightShell.of(root) != null and not Settings.supports_flight_shell(caster_scene, Settings.engine_offers_scene_queries()):
		# The script scene cannot trace the batched shell, which has no per-part meshes to take out of the shadow
		# maps. With the lane's engine scene the controller marks the shell's silhouettes, or refuses by itself.
		if not developer:
			print("Ray tracing not started: [\"flight_shell\"]")
			note_admission(preference, ["flight_shell"], false, 0, false, "off", notes)
			admission.memory = resolved.memory
		return null
	if not developer:
		var may_start := Admission.may_start(resolved)
		note_admission(preference, resolved.reasons, may_start, samples if may_start else 0,
			bool(resolved.tested_hardware), mode if may_start else "off", notes)
		admission.memory = resolved.memory
		if not may_start:
			print("Ray tracing not started: ", str(resolved.reasons))
			return null
	var host := request.get("host") as Node
	if host == null:
		if not developer:
			admission.configure_error = "missing host"
		push_warning("Ray tracing unavailable: no host node")
		return null
	# Menu and --rt=settings require a durable marker before allocating the tracer.
	# Developer overrides and default captures have no player recovery state.
	if not developer and (interactive or settings_route):
		var marker_error := _claim_latch(str(request.get("label", "")), samples)
		if marker_error != OK:
			var reason := "crash_latch_open" if marker_error == ERR_ALREADY_IN_USE else "latch_write_failed"
			note_admission(preference, [reason], false, 0, bool(resolved.tested_hardware), "off", notes)
			admission.memory = resolved.memory
			admission.marker_error = marker_error
			push_warning("Ray tracing not started: %s (%s)" % [reason, error_string(marker_error)])
			return null
	var tracer: Node = Controller.new()
	tracer.name = "RayTracingController"
	if developer and str(args.get("rt_profile", "")) == "on":
		tracer.enable_frame_costs()
	host.add_child(tracer)
	controller = tracer
	var sky_ambient: Variant = request.get("sky_ambient")
	if sky_ambient is Callable:
		tracer.sky_ambient = sky_ambient
	tracer.trace_lights = str(args.rt_lights) != "off" if args.has("rt_lights") else bool(profile.trace_lights)
	# VQ-RT-O1 ambient and VQ-RT-R0 specular rays, lane engine only.
	tracer.ambient_samples = clampi(int(args.rt_ambient), 0, 16) if args.has("rt_ambient") else int(profile.ambient_samples)
	# VQ-RT-S8: the ambient rays' reach from the profile; `--rt_ambient_range` overrides it for comparisons.
	tracer.ambient_range_m = clampf(float(args.rt_ambient_range), 0.25, 16.0) if args.has("rt_ambient_range") \
		else float(profile.get("ambient_range_m", tracer.ambient_range_m))
	tracer.specular_samples = clampi(int(args.rt_specular), 0, 4) if args.has("rt_specular") else int(profile.specular_samples)
	if args.has("rt_specular_range") and str(args.rt_specular_range).is_valid_float():
		var reach := float(args.rt_specular_range)
		if is_finite(reach):
			tracer.specular_range_m = clampf(reach, 0.05, 100.0)
	tracer.specular_hit_color = str(args.get("rt_specular_hit", "on")) != "off" # lane patch 0010 hit colour
	tracer.world_casters = str(args.rt_world) == "on" if args.has("rt_world") else bool(profile.world_casters) # VQ-RT-S5
	var whole_field := "trace_whole_field" in tracer # the controller may not offer it yet
	if whole_field:
		tracer.trace_whole_field = str(args.rt_whole_field) == "on" if args.has("rt_whole_field") \
			else bool(profile.get("trace_whole_field", false))
	var vegetation_arg := str(args.get("rt_vegetation", "on")) # VQ-RT-M1b comparison runs: on, off or a reach in metres
	var vegetation_reach_m := float(vegetation_arg) if vegetation_arg.is_valid_float() else float(profile.vegetation_reach_m)
	Controller.StaticCasters.vegetation_casters = vegetation_arg != "off"
	Controller.StaticCasters.vegetation_reach_limit_m = clampf(vegetation_reach_m, 50.0,
			Controller.StaticCasters.VEGETATION_REACH_M)
	tracer.world_root = request.get("world_root") as Node3D
	tracer.workbench = request.get("workbench") as MeshInstance3D
	tracer.audit_gates = developer and mode == "full" and str(args.get("rt_gate_audit", "")) == "on"
	tracer.native_light_slots = developer and mode == "full" and str(args.get("rt_slots", "")) == "native"
	tracer.native_flag = developer and mode == "full" and str(args.get("rt_flag", "")) == "native"
	tracer.request_lamp_strips = developer and mode == "full" and str(args.get("rt_strips", "")) == "on"
	tracer.request_lamp_apertures = (developer or maximum) and mode == "full" and str(args.get("rt_apertures", "on" if tracer.request_lamp_strips else "")) == "on"
	tracer.reflect_field = (developer or maximum) and mode == "full" and str(args.get("rt_field", "")) == "on"
	tracer.caster_scene = caster_scene
	tracer.player_full = not developer and mode == "full"
	var balance := str(args.get("rt_sun_to_ambient", "")).split_floats(",")
	if balance.size() == 3:
		tracer.sun_to_ambient_override = Vector3(balance[0], balance[1], balance[2])
	# Lane comparison captures: engine debug bits (patch 0013 bit 0 bounds off, patch 0018 bit 1 quad sharing off).
	if args.has("rt_debug_flags"):
		tracer.requested_debug_flags = int(args.rt_debug_flags)
	if not developer:
		if preference.ray_tracing_quality == "maximum":
			admission.maximum_active = maximum
		admission.profile = {"samples": samples, "ambient_samples": tracer.ambient_samples,
			"specular_samples": tracer.specular_samples, "ambient_range_m": tracer.ambient_range_m,
			"world_casters": tracer.world_casters,
			"trace_lights": tracer.trace_lights, "caster_scene": caster_scene,
			"vegetation_reach_m": Controller.StaticCasters.vegetation_reach_limit_m}
		if whole_field:
			admission.profile.trace_whole_field = bool(tracer.trace_whole_field)
		tracer.bind_finished.connect(record_self_test)
	var rotors: Variant = request.get("rotors", [])
	if not tracer.configure(vehicle, request.get("camera") as Camera3D, request.get("sun") as DirectionalLight3D,
			request.get("environment") as Environment, samples, rotors if rotors is Array else []):
		push_warning("Ray tracing unavailable: " + str(tracer.reason))
		if not admission.is_empty():
			admission.configure_error = str(tracer.reason)
		_release()
		return null
	if interactive and not developer and not workbench:
		tracer.retiring.connect(_remember_flight, CONNECT_ONE_SHOT)
	var paint_source := _paint_source(developer, maximum, args)
	if not paint_source.is_empty() and mode == "full" and tracer.activation().caster_scene.effective == "engine" \
			and tracer.requested_debug_flags >= 0 and (tracer.requested_debug_flags & RESIDENT_ALBEDO) != 0 \
			and RenderingServer.has_method(&"openrc_rt_get_status"):
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		if status.get("surface_table_available", false) and status.get("baked_albedo_available", false):
			var layers: RefCounted = load("res://render/ray_tracing/hero_layers.gd").new()
			var bound: bool = layers.bind_live(root) if paint_source == "live" else \
				layers.bind(root, OS.get_environment("OPENRC_RT_ARRAYS"), str(args.rt_baked))
			if bound:
				tracer.hero_layers = layers
			if not developer:
				admission.paint_layer_bound = bound
	return tracer


## VQ-RT-S3: what the player route decided, for the status line. Data only. `effective_mode` is the mode the
## activity starts with ("off" when refused) and `notes` what the resolver said beside its reasons; a started
## activity adds the applied `profile`.
func note_admission(preference: Dictionary, reasons: Array, may_start: bool, samples: int,
		tested_hardware := false, effective_mode := "off", notes: Array = []) -> void:
	admission = {"route": route if not route.is_empty() else "default", "requested": preference.duplicate(),
		"reasons": reasons.duplicate(), "reason": str(reasons[0]) if not reasons.is_empty() else "",
		"may_start": may_start, "samples": samples, "tested_hardware": tested_hardware,
		"effective_mode": effective_mode, "notes": notes.duplicate(),
		"self_test": {"ran": false, "passed": false}}


## Only a confirmed draw can claim an active mode. Bind success still precedes the shadow
## handoff. At night the sun can be suspended independently of traced lights and ambient.
func _outcome(draw: Dictionary) -> Dictionary:
	var result := {"mode": "off", "quality": "", "reason": ""}
	var state := str(draw.get("state", "NOT_STARTED"))
	var why := str(draw.get("reason", ""))
	var engine_scene: bool = draw.get("seam") == "integrated" and draw.get("caster_scene", {}).get("effective") == "engine"
	var night: bool = state == "SUSPENDED" and engine_scene and draw.get("lamps_confirmed", false)
	if state == "FAILED" or admission.has("configure_error"):
		result.reason = why if why in ["self_test_failed", "flight_shell", "renderer_unsupported"] else "bind_failed"
	elif state in ["BINDING", "READY"]:
		result.reason = "starting"
	elif state == "SUSPENDED" and not draw.get("scene_live", false):
		result.reason = "shadow_suspended"
	elif state == "SUSPENDED" and not night and not draw.get("scene_confirmed", false):
		result.reason = "unconfirmed"
	elif state in ["ACTIVE", "SUSPENDED"]:
		var full: bool = night or (engine_scene and draw.get("engine_owns_casters", false))
		result.mode = "full" if full else "aircraft_shadows"
		result.quality = admission.requested.ray_tracing_quality
		if result.quality == "maximum" and not (full and admission.get("maximum_active", false)):
			result.quality = "high"
		if state == "SUSPENDED" or not draw.get("owns_aircraft", false):
			result.reason = "shadow_suspended"
		elif not full and admission.requested.ray_tracing == "full":
			result.reason = "aircraft_only"
	elif state == "NOT_STARTED":
		result.reason = Settings.describe(admission).reason
	return result


func _player_result() -> Dictionary:
	if admission.is_empty():
		return {}
	return _outcome(controller.activation() if is_instance_valid(controller) else
		{"reason": admission.get("configure_error", "")})


static func menu_result(resolved: Dictionary = {}) -> Dictionary:
	var session: Object = _menu_session.get_ref() if _menu_session != null else null
	var result: Dictionary = session._player_result().merged({"current": true}) if session != null else _last_flight.duplicate()
	# Keep the flight's Off result, but show recovery only while a foreign marker blocks the preview.
	# Polls and Off requests have no admission check to reuse.
	if result.get("reason") == "crash_latch_open":
		var blocked: bool
		if resolved.is_empty() or resolved.requested.ray_tracing == "off":
			blocked = Admission.latch_open(_preview_owner())
		else:
			blocked = "crash_latch_open" in resolved.reasons
		if not blocked:
			result.reason = ""
	return result


static func _preview_owner() -> String:
	var session: Object = _menu_session.get_ref() if _menu_session != null else null
	if session == null and _workbench_session != null:
		session = _workbench_session.get_ref()
	return session._latch_owner if session != null else ""


static func preview(request: Dictionary, activity: String, native: bool, shell: bool) -> Dictionary:
	return Admission.resolve(request, activity, native, shell, _preview_owner())


func _remember_flight() -> void:
	if _menu_session != null and _menu_session.get_ref() == self:
		_last_flight = _player_result()
		if _last_flight.get("reason") == "starting":
			_last_flight.reason = "unconfirmed"
		_menu_session = null


## Preserve admission diagnostics, including the requested profile, separately from the observed route.
func status() -> Dictionary:
	var result: Dictionary = controller.describe() if is_instance_valid(controller) else {"state": "NOT_STARTED",
		"reason": str(admission.get("configure_error", admission.get("reason", ""))),
		"owns_aircraft": false, "samples": 0, "seam": ""}
	if not admission.is_empty():
		result.admission = admission.duplicate(true)
		var observed := _outcome(result)
		result.admission.planned_mode = admission.effective_mode
		result.admission.effective_mode = observed.mode
		result.admission.effective_quality = observed.quality
		result.admission.runtime_reason = observed.reason
		if observed.mode != admission.effective_mode:
			result.admission.tested_hardware = false
			result.admission.maximum_active = false
	return result


## VQ-RT-F4: the controller ran the runtime self-test while binding; remember its verdict for this GPU, driver and
## build so Settings and later activities know it. Other bind failures say nothing about the self-test.
func record_self_test(error: String) -> void:
	# The self-test runs first while binding: a later bind failure means it passed.
	if not admission.is_empty():
		admission.self_test = {"ran": true, "passed": error != "self_test_failed", "bind_error": error}
	if error == "self_test_failed":
		Admission.record_self_test(false)
	elif error.is_empty():
		Admission.record_self_test(true)


func _claim_latch(label: String, samples: int) -> Error:
	if latched:
		return ERR_ALREADY_IN_USE
	var lease := PacketPeerUDP.new()
	var error := lease.bind(0, "127.0.0.1")
	if error != OK:
		return error
	var owner := Crypto.new().generate_random_bytes(16).hex_encode()
	if owner.is_empty() or lease.get_local_port() <= 0:
		lease.close()
		return ERR_CANT_CREATE
	error = Admission.open_latch({"aircraft": label, "samples": samples, "owner": owner,
		"lease_port": lease.get_local_port()})
	if error != OK:
		lease.close()
		return error
	_latch_lease = lease
	_latch_owner = owner
	latched = true
	return OK


## VQ-RT-F4: ends this activity's ray tracing (crash, replaced visual or exit) and closes the crash latch it opened.
## Idempotent. The controller node stays with its host, retired, until the host frees it.
func retire() -> void:
	_remember_flight()
	if _workbench_session != null and _workbench_session.get_ref() == self:
		_workbench_session = null
	if is_instance_valid(controller):
		controller.retire()
	if latched:
		if not _latch_owner.is_empty():
			var error := Admission.close_latch(_latch_owner)
			if error != OK:
				push_warning("Could not retire ray tracing marker: " + error_string(error))
				if error != ERR_ALREADY_IN_USE:
					return # Keep the lease until a later retirement or session destruction.
			_latch_owner = ""
		latched = false
		if _latch_lease != null:
			_latch_lease.close()
			_latch_lease = null


## VQ-RT-S3: the magnifier inset draws the vehicle in its own viewport, which has no composite, so while it is on
## screen the ray-traced mode yields and the vehicle casts into the shadow maps for both views. One yield per
## opening, released when the inset closes; a controller replaced or retired meanwhile is released harmlessly.
## Call once per frame with the inset's `shown`.
func hold_for_magnifier(shown: bool) -> void:
	var holder: Object = _magnifier_hold.get_ref() if _magnifier_hold != null else null
	var wanted: Node = controller if shown and is_instance_valid(controller) else null
	if holder == wanted:
		return
	if is_instance_valid(holder):
		holder.resume()
	_magnifier_hold = weakref(wanted) if wanted != null else null
	if wanted != null:
		wanted.yield_ownership()


## OPENRC_RT_CAPTURE: one evidence frame per process, whether or not ray tracing started (official-engine comparison).
func _schedule_environment_capture(host: Node) -> void:
	var path := OS.get_environment(CAPTURE_ENVIRONMENT).strip_edges()
	if path.is_empty() or _capture_scheduled or host == null or not host.is_inside_tree():
		return
	_capture_scheduled = true
	var delay := OS.get_environment(CAPTURE_DELAY_ENVIRONMENT)
	_capture_later.call_deferred(host, path, float(delay) if delay.is_valid_float() else 4.0)


func _capture_later(host: Node, path: String, delay_s: float) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return
	var tree := host.get_tree()
	await tree.create_timer(delay_s, true, false, true).timeout
	await settle()
	for _frame in 2:
		if DisplayServer.get_name() == "headless":
			await tree.process_frame # no frame is drawn headless
		else:
			await RenderingServer.frame_post_draw
	if not is_instance_valid(host):
		return
	var image: Image = null if DisplayServer.get_name() == "headless" else host.get_viewport().get_texture().get_image()
	var error := image.save_png(path) if image != null else ERR_UNAVAILABLE # headless draws no image
	print("saved %s (error %d)" % [path, error])
	if active() or not admission.is_empty():
		print("ray_tracing ", JSON.stringify(status()))
	retire()
	tree.quit(0 if error == OK else 1)


## Retires and frees a previous controller before a new start, so the engine's scene is free to claim again.
func _release() -> void:
	retire()
	if not is_instance_valid(controller):
		controller = null
		return
	var old: Node = controller
	controller = null
	if old.get_parent() != null:
		old.get_parent().remove_child(old)
	old.queue_free()


## True while a live controller exists (bound or binding, not yet freed).
func active() -> bool:
	return is_instance_valid(controller)


## A late failure releases the engine claim but still holds our recovery marker.
## Keep the empty session for this selection so Home does not retry every draw.
func poll_workbench() -> Node:
	if active() and controller.state == Controller.State.FAILED:
		_release()
	return controller


## Capture support: lets a requested ray-traced scene bind, take over and finish its acceleration structures before a
## frame is saved. Returns at once when nothing was started. Bounded: 40 frames for the script scene, 240 for the
## engine scene, then up to 600 while the engine still builds.
func settle() -> void:
	if not is_instance_valid(controller):
		return
	for _frame: int in 40 if controller.caster_scene != "engine" else 240:
		if not is_instance_valid(controller) or controller.owns_aircraft() or controller.state == controller.State.FAILED:
			break
		await RenderingServer.frame_post_draw
	for _frame: int in 600:
		if not is_instance_valid(controller) or not controller.engine_builds_pending():
			break
		await RenderingServer.frame_post_draw
	for _frame: int in 300: # VQ-RT-S7: the field cues' hand-over
		if not is_instance_valid(controller) or controller.cues_settled():
			break
		await RenderingServer.frame_post_draw
