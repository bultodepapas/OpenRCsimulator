## VQ-RT-F3/F4: runtime admission of the optional ray-traced shadow, shared by Settings and the flight
## (docs/plans/optional-ray-tracing.md §4.6). It joins the pure resolver (settings.gd) and the pure device admission
## (capabilities.gd) with this process's facts: renderer, device, the persisted self-test verdict and the crash latch.
## Static state is limited to caches and the applied preference. Nothing here runs per frame, and an Off request
## queries no device and reads no file. Rendering only: no simulation access.
extends RefCounted

const Capabilities := preload("res://render/ray_tracing/capabilities.gd")
const RayTracingSettings := preload("res://render/ray_tracing/settings.gd")
const RendererGuard := preload("res://app_state/renderer_guard.gd")

## Tests point the crash latch and the self-test record at a temporary directory; empty means user://.
static var state_dir_override := ""
## Tests replace the device facts and optionally renderer name. Empty means query the engine.
static var device_override: Dictionary = {}
static var _policy: Dictionary = {}
static var _policy_loaded := false
static var _device: Dictionary = {}
## The applied request (RayTracingSettings.normalize). AppRoot sets it with the other presentation preferences;
## menu-launched flights read it once at start. Empty until it is set or first read: the default request depends
## on the running engine, which is not asked while this class loads.
static var _preference: Dictionary = {}


static func set_preference(config: Dictionary) -> void:
	_preference = RayTracingSettings.normalize(config)


static func preference() -> Dictionary:
	if _preference.is_empty():
		_preference = RayTracingSettings.default_request()
	return _preference.duplicate(true)


static func state_dir() -> String:
	return state_dir_override if not state_dir_override.is_empty() else "user://"


## res://data/gpu/ray_tracing_policy.json, read once per process.
static func policy() -> Dictionary:
	if not _policy_loaded:
		_policy = Capabilities.load_policy()
		_policy_loaded = true
	return _policy


## This process's device. The RenderingDevice does not change while the game runs, so the engine is asked once.
static func device() -> Dictionary:
	if not device_override.is_empty():
		return device_override.duplicate(true)
	if _device.is_empty():
		_device = Capabilities.device_facts(RenderingServer.get_rendering_device())
	return _device.duplicate(true)


## The self-test runs again when the GPU, driver or build changes (RendererGuard's build identity).
static func self_test_key() -> String:
	var facts := device()
	return Capabilities.self_test_key(str(facts.get("adapter_name", "")), str(facts.get("driver_version", "")),
		RendererGuard.build_identity())


## Section 5 working peak allowances. Hold the full allowance even on Low until a smaller
## footprint is measured. A saved, unavailable research level uses the normal High profile.
static func reserve_mib(scope: String, quality: String) -> int:
	if scope == Capabilities.SCOPE_ENGINE_FULL:
		return 512 if quality == "maximum" and RayTracingSettings.offers_maximum() else 256
	return 32


static func capability(scope := "", quality := "high", preview_owner := "") -> Dictionary:
	var dir := state_dir()
	var state := {"self_test": Capabilities.load_self_test(dir), "expected_self_test_key": self_test_key(),
		"render_scope": scope, "crash_latch_open": Capabilities.latch_open(dir)}
	# An in-flight Settings preview is for the next flight. Ignore only this session's own
	# published marker. The real start still checks the latch and claims it atomically.
	if state.crash_latch_open and not preview_owner.is_empty():
		var marker := {}
		if _read_latch(dir, marker) == OK and marker.get("owner") is String and marker.owner == preview_owner:
			state.crash_latch_open = false
	var current := device()
	var allowance := reserve_mib(scope, quality)
	var allocations := int(current.get("local_allocations_mib", 0))
	if device_override.is_empty() and int(current.vram_mib) > 0:
		allocations = Capabilities.local_allocations_mib(RenderingServer.get_rendering_device())
	# Use the same sample for the policy and the flight receipt. An allowance alone cannot establish usage.
	if allocations > 0:
		current.required_mib = allocations + allowance
	var result := Capabilities.evaluate(current, policy(), state)
	result.vram_mib = int(current.get("vram_mib", 0))
	result.local_allocations_mib = allocations
	result.reserve_mib = allowance
	result.required_mib = int(current.get("required_mib", 0))
	return result


## Facts for RayTracingSettings.resolve. Ray tracing applies only to the main viewport's 3D view. `scene_queries`
## says whether the running engine is the ray-tracing lane, which decides what the "full" mode can trace.
static func facts(activity: String, native_sun_shadow_effective: bool, request: Dictionary = {}, preview_owner := "") -> Dictionary:
	var integrated := RayTracingSettings.engine_offers_scene_queries()
	var scope := Capabilities.SCOPE_SCRIPT_SHADOWS
	if integrated:
		scope = Capabilities.SCOPE_ENGINE_FULL if request.get("ray_tracing") == "full" else Capabilities.SCOPE_INTEGRATED_SHADOWS
	var renderer := str(device_override.get("renderer", RenderingServer.get_current_rendering_method()))
	return {"renderer": renderer, "activity": activity, "main_viewport": true,
		"native_sun_shadow_effective": native_sun_shadow_effective, "scene_queries": integrated,
		"capability": capability(scope, str(request.get("ray_tracing_quality", "high")), preview_owner)}


## Off resolves without querying the device or reading any file.
static func resolve(config: Dictionary, activity: String, native_sun_shadow_effective: bool, flight_shell := false,
		preview_owner := "") -> Dictionary:
	var request := RayTracingSettings.normalize(config)
	if request.ray_tracing == "off":
		return RayTracingSettings.resolve(request, {})
	var current := facts(activity, native_sun_shadow_effective, request, preview_owner)
	current.flight_shell = flight_shell
	var result := RayTracingSettings.resolve(request, current, RayTracingSettings.delivered_modes())
	result.memory = {"status": current.capability.memory_status, "vram_mib": current.capability.vram_mib,
		"local_allocations_mib": current.capability.local_allocations_mib, "reserve_mib": current.capability.reserve_mib,
		"required_mib": current.capability.required_mib}
	return result


## A flight may start the controller when the request is admitted, or when the only missing step is the runtime
## self-test: the controller runs it while binding and the flight records the verdict. Every other reason blocks.
static func may_start(resolved: Dictionary) -> bool:
	var requested: Variant = resolved.get("requested")
	var reasons: Variant = resolved.get("reasons")
	if not (requested is Dictionary) or not (reasons is Array) or str(requested.get("ray_tracing", "off")) == "off":
		return false
	return reasons.is_empty() or (reasons.size() == 1 and str(reasons[0]) == "self_test_pending")


## Solar-disc samples for the requested quality, also while the self-test is still pending.
static func samples(resolved: Dictionary) -> int:
	return int(profile(resolved).samples)


## The mode the request stands for on this engine, whether or not it may run: the requested mode, or
## "aircraft_shadows" for a "full" request the engine cannot trace as such (note `scene_queries_unavailable`).
static func planned_mode(resolved: Dictionary) -> String:
	var requested: Variant = resolved.get("requested", {})
	var mode := str(requested.get("ray_tracing", "off")) if requested is Dictionary else "off"
	var notes: Variant = resolved.get("notes", [])
	if mode == "full" and notes is Array and notes.has("scene_queries_unavailable"):
		return "aircraft_shadows"
	return mode


## The mode a flight starts with: the planned mode when the flight may start (also while only the self-test is
## pending, when the effective mode is still "off"), else "off".
static func start_mode(resolved: Dictionary) -> String:
	return planned_mode(resolved) if may_start(resolved) else "off"


## What the flight traces (RayTracingSettings.profile) for the planned mode and the requested quality.
static func profile(resolved: Dictionary) -> Dictionary:
	var requested: Variant = resolved.get("requested", {})
	var quality := str(requested.get("ray_tracing_quality", "")) if requested is Dictionary else ""
	return RayTracingSettings.profile(planned_mode(resolved), quality)


## Persists the controller's self-test verdict for this GPU, driver and build. An unchanged verdict is not rewritten.
static func record_self_test(passed: bool) -> Error:
	var dir := state_dir()
	var key := self_test_key()
	var previous := Capabilities.load_self_test(dir)
	if str(previous.get("key", "")) == key and previous.get("passed") is bool and bool(previous.passed) == passed:
		return OK
	var facts := device()
	return Capabilities.save_self_test(dir, {"key": key, "passed": passed,
		"adapter": str(facts.get("adapter_name", "")), "driver_version": str(facts.get("driver_version", "")),
		"build": RendererGuard.build_identity()})


## Durable marker written before a controller starts. A later start that still finds it refuses with
## crash_latch_open until the player keeps ray tracing Off (Settings) or a clean end closes it.
static func open_latch(info: Dictionary = {}) -> Error:
	var dir := state_dir()
	var made := DirAccess.make_dir_recursive_absolute(dir)
	if made != OK and made != ERR_ALREADY_EXISTS:
		return made
	var guard := Capabilities.latch_path(dir) + ".lock"
	var acquired := DirAccess.make_dir_absolute(guard)
	if acquired != OK:
		return ERR_BUSY if DirAccess.dir_exists_absolute(guard) else acquired
	# Another flight may have started between the capability check and publication.
	var result := ERR_ALREADY_IN_USE if Capabilities.latch_open(dir) else Capabilities.set_latch(dir, info)
	DirAccess.remove_absolute(guard)
	return result


## The guard covers only the file transaction. A crashed process releases its loopback
## lease automatically. No packets are sent. Starting a flight with RT Off does no work here.
static func close_latch(owner := "") -> Error:
	var dir := state_dir()
	if not Capabilities.latch_open(dir):
		return OK
	var guard := Capabilities.latch_path(dir) + ".lock"
	var acquired := DirAccess.make_dir_absolute(guard)
	if acquired != OK:
		return ERR_BUSY if DirAccess.dir_exists_absolute(guard) else acquired
	var result := _clear_owned_latch(dir, owner)
	DirAccess.remove_absolute(guard)
	return result


static func _read_latch(dir: String, marker: Dictionary) -> Error:
	var file := FileAccess.open(Capabilities.latch_path(dir), FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var parser := JSON.new()
	var error := parser.parse(file.get_as_text()) if file.get_length() <= 4096 else ERR_INVALID_DATA
	file.close()
	if error != OK or not parser.data is Dictionary:
		return ERR_INVALID_DATA
	marker.assign(parser.data)
	return OK


static func _clear_owned_latch(dir: String, owner: String) -> Error:
	var marker := {}
	var error := _read_latch(dir, marker)
	if error != OK:
		return error
	if not owner.is_empty():
		if not marker.get("owner") is String or marker.owner != owner:
			return ERR_ALREADY_IN_USE
	elif marker.has("owner") or marker.has("lease_port"):
		var port: Variant = marker.get("lease_port")
		if not (marker.get("owner") is String and typeof(port) in [TYPE_INT, TYPE_FLOAT] \
				and port >= 1 and port <= 65535 and int(port) == port):
			return ERR_INVALID_DATA
		# Settings can recover an abandoned marker, or an older marker without a lease.
		var probe := PacketPeerUDP.new()
		if probe.bind(int(port), "127.0.0.1") != OK:
			return OK # still in use, leave cleanup to the owning session
		probe.close()
	return Capabilities.clear_latch(dir)


static func latch_open() -> bool:
	return Capabilities.latch_open(state_dir())
