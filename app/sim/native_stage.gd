## Native continuous aircraft stages. Discrete tick, event and collision policies
## remain owned by each session. A source-bound receipt and exact preparation
## guards are required before a native evaluator replaces its reference.
## Linux/Windows x86_64; macOS ARM64 defaults to native inside the supported stock domain.
## The owner retains this helper for the installed callback lifetime.
extends RefCounted

const Aero := preload("res://physics/aero.gd")
const Wheels := preload("res://physics/ground_wheels.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const LakeSurface := preload("res://physics/lake_surface.gd")
const Turbine := preload("res://physics/turbine.gd")
const HullContact := preload("res://physics/hull_contact.gd")
const SceneryCollision := preload("res://sim/scenery_collision.gd")
const FuelSample := preload("res://sim/fuel_sample.gd")
const GlowFlight := preload("res://physics/glow/flight.gd")
const NativeConfiguration := preload("res://sim/native/native_configuration.gd")
const NativeWeather := preload("res://sim/native/native_weather.gd")
const WeatherAdapter := preload("res://sim/native/weather_adapter.gd")
const ElectricAdapter := preload("res://sim/native/electric_stage_adapter.gd")
const LiquidAdapter := preload("res://sim/native/liquid_stage_adapter.gd")
const GlowAdapter := preload("res://sim/native/glow_stage_adapter.gd")
const PrescribedAdapter := preload("res://sim/native/prescribed_stage_adapter.gd")
const HelicopterAdapter := preload("res://sim/native/helicopter_stage_adapter.gd")
const StageConfig := preload("res://sim/native/stage_config.gd")
const NativePackage := preload("res://app_state/native_package.gd")
const MacosAdmission := preload("res://sim/native_macos_admission.gd")
const MacosPackageAdmission := preload("res://sim/native_macos_package_admission.gd")
const MacosDomain := preload("res://sim/native_macos_domain.gd")

const EXTENSION_PATH := "res://native/kernel/openrc_native_kernel.gdextension"
const RECEIPT_PATH := "res://native/kernel/build-receipt.json"
const LIBRARY_FILE := "libopenrc_native_kernel.so"
const RECEIPT_FORMAT := "openrc-native-kernel-receipt"
const BACKEND_REFERENCE := "gdscript_reference"
const BACKEND_NATIVE := "native"
const BACKEND_VERSION := "openrc-native-kernel-stage-v2"
const ABI_VERSION := 2
const NATIVE_CLASS := "OpenRCNativeKernel"
const REFERENCE_STAGE_METHOD := &"_wheel_evaluate"
# Match research/native-kernel/build.py: no feature override or dependency may select unchecked code.
const EXPECTED_DESCRIPTOR := (
	"; NK-3 native stage, installed by research/native-kernel/build.py --install-app.\n"
	+ "; .gdignore prevents discovery; app/sim/native_stage.gd loads it after receipt checks.\n"
	+ "[configuration]\n"
	+ "entry_symbol = \"openrc_native_kernel_library_init\"\n"
	+ "compatibility_minimum = \"4.7\"\n"
	+ "reloadable = false\n\n"
	+ "[libraries]\n"
	+ "linux.x86_64 = \"res://native/kernel/libopenrc_native_kernel.so\"\n"
)
## NK-4: the Windows source-tree installation (MinGW-w64 build with the engine's msvcrt/libmingwex math). Its own
## descriptor and receipt live beside the Linux ones, so neither installation can replace the other's identity.
const WINDOWS_EXTENSION_PATH := "res://native/kernel/openrc_native_kernel_windows.gdextension"
const WINDOWS_RECEIPT_PATH := "res://native/kernel/build-receipt-windows.json"
const WINDOWS_LIBRARY_FILE := "openrc_native_kernel.dll"
const EXPECTED_WINDOWS_DESCRIPTOR := (
	"; NK-4 native stage, installed by research/native-kernel/build_windows.py --install-app.\n"
	+ "; .gdignore prevents discovery; app/sim/native_stage.gd loads it after receipt checks.\n"
	+ "[configuration]\n"
	+ "entry_symbol = \"openrc_native_kernel_library_init\"\n"
	+ "compatibility_minimum = \"4.7\"\n"
	+ "reloadable = false\n\n"
	+ "[libraries]\n"
	+ "windows.x86_64 = \"res://native/kernel/openrc_native_kernel.dll\"\n"
)
const MACOS_EXTENSION_PATH := "res://native/kernel/openrc_native_kernel_macos.gdextension"
const MACOS_RECEIPT_PATH := "res://native/kernel/build-receipt-macos.json"
const MACOS_LIBRARY_FILE := "libopenrc_native_kernel.dylib"
const MACOS_QUALIFICATION_SCOPE := "macos-arm64-fixed-wing-experimental-v1"
const MACOS_SYSTEM_VERSION_PATH := "/System/Library/CoreServices/SystemVersion.plist"
const MACOS_SYSTEM_VERSION_MAX_BYTES := 65536
const EXPECTED_MACOS_DESCRIPTOR := (
	"; DT-MAC native stage, installed by research/native-kernel/build_macos.py --install-app.\n"
	+ "; .gdignore prevents discovery; app/sim/native_stage.gd loads it after receipt checks.\n"
	+ "[configuration]\n"
	+ "entry_symbol = \"openrc_native_kernel_library_init\"\n"
	+ "compatibility_minimum = \"4.7\"\n"
	+ "reloadable = false\n\n"
	+ "[libraries]\n"
	+ "macos.arm64 = \"res://native/kernel/libopenrc_native_kernel.dylib\"\n"
)
const EXPECTED_PACKAGE_DESCRIPTOR := (
	"; NK-3 packaged stage; loaded explicitly after embedded identity verification.\n"
	+ "[configuration]\n"
	+ "entry_symbol = \"openrc_native_kernel_library_init\"\n"
	+ "compatibility_minimum = \"4.7\"\n"
	+ "reloadable = false\n\n"
	+ "[libraries]\n"
	+ "linux.x86_64 = \"libopenrc_native_kernel.so\"\n"
)
## NK-4 package (owner decision 2026-11-18, "native kernel always"): the Windows release beside its executable.
const EXPECTED_WINDOWS_PACKAGE_DESCRIPTOR := (
	"; NK-4 packaged stage; loaded explicitly after embedded identity verification.\n"
	+ "[configuration]\n"
	+ "entry_symbol = \"openrc_native_kernel_library_init\"\n"
	+ "compatibility_minimum = \"4.7\"\n"
	+ "reloadable = false\n\n"
	+ "[libraries]\n"
	+ "windows.x86_64 = \"openrc_native_kernel.dll\"\n"
)
const EXPECTED_MACOS_PACKAGE_DESCRIPTOR := (
	"; DT-MAC packaged stage; loaded explicitly after embedded identity verification.\n"
	+ "[configuration]\n"
	+ "entry_symbol = \"openrc_native_kernel_library_init\"\n"
	+ "compatibility_minimum = \"4.7\"\n"
	+ "reloadable = false\n\n"
	+ "[libraries]\n"
	+ "macos.arm64 = \"../Frameworks/libopenrc_native_kernel.dylib\"\n"
)

static var _library_checked := false
static var _library_error := ""
static var _receipt_row: Dictionary = {}
static var _macos_loaded_receipt_sha256 := ""
static var _macos_loaded_package_identity: Dictionary = {}

var reason := "not prepared"
var _native: Object = null
var _prepared := false
var _installed := false
var _reference_stage := Callable()
var _reference_pre_tick := Callable()
var _reference_loads := Callable()
var _reference_rotor := Callable()
var _body_only := false
var _installed_model: RefCounted = null
## NK-5a: the loaded library binds stage_wing_wake (checked once per installation, not per tick).
var _wing_wake_bound := false
## NK-5d: the collision world (and its proxies array) whose bounds the native contact reach holds.
var _contact_reach_bound := false
var _reach_world: Dictionary = {}
var _reach_proxies: Array = []
var _reach_size := -1
## NK-11h counters: reach world preparations, and those refused because the world, its proxies array or a proxy was
## writable (the kernel then proves nothing for scenery).
var reach_world_preparations := 0
var reach_world_unfrozen := 0
## NK-5h: the kernel's callbacks as installed, built once per installation instead of on every owns_stage call.
var _native_stage_callable := Callable()
var _native_body_loads := Callable()
var _native_body_rotor := Callable()
## NK-5e: the loaded library binds stage_compressions (checked once per installation).
var _compressions_bound := false
## NK-5i: and stage_endpoint_facts (the statistics sampler's endpoint evaluations in one answer).
var _facts_bound := false
var _glow_firing_bound := false
var _glow_mass_bound := false
## NK-6f: and stage_hull_scrape_rows (the hull-scrape observation's endpoint diagnostics).
var _hull_rows_bound := false
## NK-6l: the installation prepared the guard's hull checks (prepare_hull_guard) for the session's hull.
var _hull_guard_bound := false
var _guard_hull: Dictionary = {}
## NK-6k: the installation prepared its propeller disc (prepare_prop_strike); the session's disc and lake it read.
var _prop_strike_bound := false
var _strike_disc: Dictionary = {}
var _strike_lake: Dictionary = {}
## NK-6h: the liquid installation prepared its quiet hull terminal (prepare_liquid_terminal).
var _liquid_terminal_bound := false
## NK-6t: the liquid installation answers LiquidFlight.valid (stage_liquid_store_valid).
var _liquid_store_bound := false
## NK-6u: the kernel counts the installed session's substeps from FlightSession.native_substep_plan.
var _substeps_bound := false
## NK-11b: the kernel answers the installed session's rotor_momentum (FlightSession.native_rotor_momentum_plan).
var _rotor_bound := false
## NK-11a: the kernel holds the installed session's electric step plan (FlightSession.native_electric_plan_binding).
var _electric_plan_bound := false
## NK-11a: the kernel holds the installed session's glow plan (FlightSession.native_glow_plan_binding).
var _glow_plan_bound := false
## NK-11g: the library answers GlowFlight.finish on a tick with the engine off
## (FlightSession._native_glow_engine_admitted).
var _glow_engine_off_ready := false
## NK-11a: the prepared glow evaluator the kernel bound with its finish terms (null: none), for FlightSession._native_glow_bits.
var _glow_bound_evaluator: Object = null
## NK-6v: the kernel proves a clear contact step (FlightSession._clear_contact_step).
var _clear_contact_bound := false
## NK-11d: the kernel has the tight reach proof's switch and counters (set_contact_reach_tight, contact_reach_stats).
var _reach_tight_bound := false
## NK-8b: the kernel samples the prepared ground for render callers (FlightSession.render_terrain_sample).
var _render_terrain_bound := false
## NK-6i: the glow installation prepared its quiet hull terminal (prepare_glow_terminal).
var _glow_terminal_bound := false
## NK-5g: the installed stage prepared its native pre-step; with turbulence it also owns sim.modes[1] on an answer.
var _pre_step_bound := false
var _pre_step_turbulent := false
## NK-11 step 5: the kernel whose set_flight_tick the owning session calls for the whole tick context, or null (the
## family setters through tick_context). Bound at installation.
var flight_tick_native: Object = null
## The kernel's family codes for prepare_flight_tick (the index of _family).
const FLIGHT_TICK_FAMILIES := ["wheel", "electric", "liquid", "glow", "prescribed"]
## NK-11 step 6: the session's clear-contact plan is bound in the kernel (prepare_clear_plan), with the propeller disc
## and lake bank bounds it was measured with; the collision world whose bits clear_world_bits last computed.
var _clear_marker_bound := false
var _clear_disc: Variant = null
var _clear_bank := PackedFloat64Array()
var _clear_world: Variant = null
var _clear_proxies: Variant = null
var _clear_size := -1
var _clear_world_bits := 0
## Diagnostic: ticks clear_world_bits kept the marker off, by reason.
var clear_marker_refusals := {}
var _config := {}
var _configuration_identity: RefCounted
var _weather_identity: RefCounted
var _family := ""
var _macos_domain_context: Dictionary = {}
var _macos_automatic_marker: Dictionary = {}
## NK-11 D1: configuration_matches runs the weather and configuration guards in one kernel call (guards_match), behind
## one opening check, with exactly the two calls' answer. Off, or with an older library, it makes the two calls.
## Eligible: checks of an owned stage whose library binds guards_match, whatever the switch (answers / eligible is the
## served rate); refusals: combined calls that answered false.
var native_guard_call_enabled := true
var native_guard_call_answers := 0
var native_guard_call_eligible := 0
var native_guard_call_refusals := 0
var _guard_call_bound := false
## NK-11i switch, applied at preparation and on every change between ticks: true lets the weather guard prove the frozen
## provider containers by identity; false keeps their deep snapshots (the plan before NK-11i). Both refuse the same
## changes. An older library without set_weather_frozen_roots keeps its own plan.
var native_weather_frozen_enabled := true:
	set(value):
		native_weather_frozen_enabled = value
		if _weather_frozen_bound and _native != null:
			_native.set_weather_frozen_roots(value)
var _weather_frozen_bound := false
## NK-11i counters from the kernel (admission rules 2 and 5): weather guard passes that proved a frozen root by identity,
## and the passes with a frozen root available whatever the switch, so answers / eligible is the served rate.
var native_weather_frozen_answers: int:
	get: return int(_weather_frozen_stats().get("answers", 0))
var native_weather_frozen_eligible: int:
	get: return int(_weather_frozen_stats().get("eligible", 0))


func _weather_frozen_stats() -> Dictionary:
	return _native.weather_frozen_stats() if _weather_frozen_bound and _native != null else {}
## NK-11 leaf references: the combined call compares the configuration guard's packed leaves of read-only parents through
## the reference each held at preparation, without their parent lookup (guards_match_leaf_refs), with the same answer.
## Off, or with an older library, guards_match runs. Eligible: combined calls whose library binds it, whatever the switch.
var native_guard_leaf_refs_enabled := true
var native_guard_leaf_refs_answers := 0
var native_guard_leaf_refs_eligible := 0
var _guard_leaf_refs_bound := false
## NK-M1a: the Mac domain's packed-leaf watch reads each leaf's array in place through the reference it holds since
## preparation (macos_domain_guard_matches_held), with the same answer. Off, or with an older library,
## macos_domain_guard_matches runs. Eligible: Mac domain checks that reach the packed-leaf watch with a library binding
## the method, whatever the switch.
var native_macos_held_leaves_enabled := true
var native_macos_held_leaves_answers := 0
var native_macos_held_leaves_eligible := 0
var _macos_held_leaves_bound := false
## NK-M1b: the Mac domain's start guard compares the live start with a snapshot in the kernel (macos_start_guard_matches)
## instead of encoding it; it accepts only what the byte comparison accepts. Published conditions: a Mac domain context
## whose library binds the call and whose snapshot, armed in prepare(), encodes to the guard's start bytes. A refusal,
## the switch off or an older library runs the byte comparison. Eligible: Mac domain checks under those conditions,
## whatever the switch; refusals: native compares that answered false (the byte comparison then decided).
var native_macos_start_enabled := true
var native_macos_start_answers := 0
var native_macos_start_eligible := 0
var native_macos_start_refusals := 0
var _macos_start_bound := false



## {ok, reason}: the library is installed, matches its receipt and loaded (checked once per process).
static func library_status(allow_experimental_macos := false) -> Dictionary:
	return _library_status_for_os(OS.get_name(), allow_experimental_macos)


## The opt-in refusal is per request, never a process-wide cached failure or success.
static func _library_status_for_os(os_name: String, allow_experimental_macos: bool) -> Dictionary:
	if os_name == "macOS" and not allow_experimental_macos:
		return {ok = false, reason = "native stage on macOS requires explicit experimental fixed-wing opt-in"}
	if not _library_checked:
		_library_checked = true
		_library_error = _load_library()
	return {ok = _library_error.is_empty(), reason = _library_error}


static func reference_identity() -> Dictionary:
	return {backend = BACKEND_REFERENCE}


## Session identity of the stage backend: the reference unless this helper has a native stage installed.
func backend_identity() -> Dictionary:
	if not _installed:
		return reference_identity()
	return {backend = BACKEND_NATIVE, backend_version = BACKEND_VERSION, abi_version = ABI_VERSION,
		binary_sha256 = str(_receipt_row.binary_sha256), source_sha256 = str(_receipt_row.source_sha256),
		lock_sha256 = str(_receipt_row.lock_sha256)}


## One-line form for checkpoint configuration hashes and trace metadata.
func identity_text() -> String:
	if not _installed:
		return BACKEND_REFERENCE
	return "%s/%s/abi%d/%s" % [BACKEND_NATIVE, BACKEND_VERSION, ABI_VERSION, str(_receipt_row.binary_sha256)]


func is_installed() -> bool:
	return _installed


func owns_stage(session: Node) -> bool:
	if not _installed or session.sim.model != _installed_model: return false
	if _body_only:
		return not _installed_model.stage.is_valid() and _installed_model.loads == _native_body_loads \
			and _installed_model.rotor_momentum == _native_body_rotor
	return _installed_model.stage == _native_stage_callable


## Detach without changing this helper. A transaction can restore its pointer and original model on refusal.
func restore_reference_callback(session: Node) -> void:
	if owns_stage(session):
		if _body_only:
			_installed_model.loads = _reference_loads
			_installed_model.rotor_momentum = _reference_rotor
		else:
			_installed_model.stage = _reference_stage
		if _reference_pre_tick.is_valid():
			_installed_model.pre_tick = _reference_pre_tick


## Once per tick, no native decoding or large-context serialization. Automatic Mac admission
## also checks a bounded start identity and the frozen context's packed leaves. Detect bypassed setters and
## in-place model edits before the prepared native equations can read stale data. Normal setters rebuild once.
func configuration_matches(session: Node) -> bool:
	if not owns_stage(session):
		return false
	if _guard_call_bound:
		native_guard_call_eligible += 1
	if native_guard_call_enabled and _guard_call_bound:
		native_guard_call_answers += 1
		var matched := false
		if _guard_leaf_refs_bound:
			native_guard_leaf_refs_eligible += 1
		if native_guard_leaf_refs_enabled and _guard_leaf_refs_bound:
			native_guard_leaf_refs_answers += 1
			matched = _native.guards_match_leaf_refs(session)
		else:
			matched = _native.guards_match(session)
		if not matched:
			native_guard_call_refusals += 1
			return false
		return _macos_domain_matches(session)
	return _native.weather_guard_matches(session) and _native.configuration_guard_matches(session) \
		and _macos_domain_matches(session)


func _macos_domain_matches(session: Node) -> bool:
	if _macos_domain_context.is_empty(): return true
	var start_matched := false
	if _macos_start_bound:
		native_macos_start_eligible += 1
		if native_macos_start_enabled:
			start_matched = _native.macos_start_guard_matches(session.get("start"))
			if start_matched: native_macos_start_answers += 1
			else: native_macos_start_refusals += 1
	if not MacosDomain.guard_matches(session, _macos_domain_context.guard, start_matched): return false
	if _macos_held_leaves_bound:
		native_macos_held_leaves_eligible += 1
		if native_macos_held_leaves_enabled:
			native_macos_held_leaves_answers += 1
			return _native.macos_domain_guard_matches_held(session._collision_world, session._runway_field)
	return _native.macos_domain_guard_matches(session._collision_world, session._runway_field)


## A refused start restores the accepted selection as well as the physical endpoint.
func restore_macos_selection_after_refusal(session: Node) -> void:
	if _macos_domain_context.is_empty(): return
	session.start_choice = _macos_domain_context.guard.start_choice
	session.trim_throttle = _macos_domain_context.guard.trim_throttle


## A refused transaction may restore equal values into new containers. Rebind
## their identities against the original immutable preparation snapshot; never
## recapture the live values as a new configuration.
func restore_configuration_guard(session: Node) -> bool:
	if not owns_stage(session) or not _native.weather_guard_matches(session):
		return false
	var installed: Callable = _installed_model.stage
	_installed_model.stage = _configuration_identity.reference_stage
	var restored: Dictionary = _native.prepare_configuration_guard(session, _configuration_identity)
	_installed_model.stage = installed
	return restored.get("ok", false) and configuration_matches(session)


func last_failure() -> String:
	if _native == null: return reason
	return str(_native.heli_last_failure()) if _family == "helicopter" else reason


func stage_stats() -> Dictionary:
	return _native.stage_stats() if _native != null else {stage_calls = 0, context_calls = 0}


## NK-10: clear this helper's kernel method rows and switch their timing on or off (nk_method_timing.hpp). Results
## are identical either way. Does nothing with an older library.
func reset_method_stats(enabled: bool) -> void:
	if _native != null and _native.has_method("reset_method_stats"):
		_native.reset_method_stats(enabled)


## NK-10: this helper's kernel method rows, columnar: enabled, names, calls, total_ns, max_ns, callback_ns, engine_ns,
## nested_ns, overflow. Other kernel instances (audio, shadows, statistics) keep their own rows. {} without the method.
func method_stats() -> Dictionary:
	return _native.method_stats() if _native != null and _native.has_method("method_stats") else {}

## Decode the session's committed aircraft, field, lake, hull, layout and weather into the native stage.
## {ok, reason}; a refusal leaves the session untouched and records `reason`.
func prepare(session: Node) -> Dictionary:
	_prepared = false
	if _installed: return _refuse("uninstall before preparing again")
	_macos_domain_context = {}
	_macos_automatic_marker = {}
	var is_macos := OS.get_name() == "macOS"
	var package_admission := {}
	if is_macos:
		var session_admission := _macos_session_admission(session)
		if not session_admission.get("ok", false): return _refuse(str(session_admission.reason))
		package_admission = session_admission.get("package_admission", {})
		if not session.experimental_native_macos:
			var selected := MacosDomain.screen_session(session, true)
			# Native is the product default; performance promotion is a separate report.
			# Keep the stock domain and all loader/configuration checks mandatory.
			if not selected.get("ok", false):
				return _refuse(str(selected.get("reason", "Mac stock selection refused")))
			if selected.get("profile") != "production":
				return _refuse("Mac native default requires the stock production trim profile")
			_macos_domain_context = MacosDomain.freeze_for_session(session, true)
			if not _macos_domain_context.get("ok", false):
				return _refuse(str(_macos_domain_context.get("reason", "Mac stock context refused")))
		else:
			# Exercise the same context guard in explicitly selected stock research flights.
			# Unsupported experiments retain their explicit research scope, never automatic admission.
			var screened := MacosDomain.screen_session(session, true)
			if screened.get("ok", false):
				_macos_domain_context = MacosDomain.freeze_for_session(session, true)
				if not _macos_domain_context.get("ok", false):
					return _refuse("screened Mac stock context could not be frozen")
	var status := library_status(is_macos)
	if not status.ok: return _refuse(status.reason)
	if is_macos and not session.experimental_native_macos:
		var domain_sha := str(_receipt_row.mirrored_sources.get("app/sim/native_macos_domain.gd", ""))
		if domain_sha.length() != 64 or (not OS.has_feature("template_release") \
				and domain_sha != FileAccess.get_sha256("res://sim/native_macos_domain.gd")):
			return _refuse("Mac native default domain differs from the loaded receipt")
	var source_error := ""
	if is_macos and OS.has_feature("template_release"):
		# A cached library may not silently inherit a newly replaced package or
		# receipt, even for the explicit experimental route.
		var current := _macos_verified_package_snapshot()
		var cached_error := MacosPackageAdmission.loaded_identity_error(
			_macos_loaded_package_identity, current.get("identity", {}))
		if not cached_error.is_empty(): return _refuse(cached_error)
		if session.automatic_native_macos and not session.experimental_native_macos:
			var pair_error := MacosPackageAdmission.pair_error(current.native.manifest.get("engine_pair"), _receipt_row)
			if not pair_error.is_empty(): return _refuse(pair_error)
		var actual_os_error := _macos_runtime_os_error(_receipt_row)
		if not actual_os_error.is_empty(): return _refuse(actual_os_error)
		if not _macos_automatic_marker.is_empty():
			if package_admission.get("identity", {}) != _macos_loaded_package_identity \
					or not _macos_package_marker_unchanged(package_admission):
				return _refuse("Mac package default changed after admission; restart required")
		# The current package snapshot has already checked its actual bundle;
		# reuse it for the existing receipt-row boundary without another full scan.
		source_error = _macos_package_source_error(current.get("native", {}), _receipt_row)
	elif is_macos and FileAccess.get_sha256(MACOS_RECEIPT_PATH) != _macos_loaded_receipt_sha256:
		return _refuse("Mac native receipt differs from the loaded library; restart required")
	elif not _macos_automatic_marker.is_empty():
		var cached_error := MacosAdmission.loaded_identity_error(_macos_automatic_marker, _macos_loaded_receipt_sha256, _receipt_row)
		if not cached_error.is_empty(): return _refuse(cached_error)
	if not is_macos or not OS.has_feature("template_release"):
		source_error = _mirrored_source_error()
	if not source_error.is_empty(): return _refuse(source_error)
	if session == null or session.get("sim") == null or not session.aircraft.get("ok", false):
		return _refuse("no committed aircraft and simulation")
	if _native == null: _native = ClassDB.instantiate(NATIVE_CLASS)
	var identity: Dictionary = _native.backend_identity()
	if identity.get("backend_version") != BACKEND_VERSION or identity.get("abi_version") != ABI_VERSION \
			or identity.get("aero_law") != Aero.LOADS_LAW or identity.get("rolling_law") != Wheels.ROLLING_LAW:
		return _refuse("native contract differs from the loaded application")
	var boundary: Dictionary
	var result: Dictionary
	var float_plan := {}
	if session.get_script() == load("res://sim/helicopter_flight_session.gd"):
		_family = "helicopter"
		boundary = NativeConfiguration.prepare_helicopter(session)
		if not boundary.get("ok", false): return _refuse(str(boundary.get("reason", "helicopter configuration refused")))
		result = _native.prepare_heli_stage(boundary.snapshot, boundary.weather)
		_config = boundary.snapshot
	elif session.get_script() == load("res://sim/flight_session.gd") or session.has_method("native_float_plan"):
		# A floatplane is an ordinary fixed-wing stage plus the loads of its floats, which the kernel owns.
		float_plan = session.native_float_plan() if session.has_method("native_float_plan") else {}
		if session.has_method("native_float_plan") and (is_macos or float_plan.is_empty()):
			return _refuse("floatplane stage needs prepared floats on Linux or Windows")
		var builder: Callable
		if Propulsion.is_absent(session.aircraft.model.propulsion):
			# SG-01 uses only the airframe and soft hull. No shaft, wheel or wash state.
			if not session.sim.continuous.is_empty() or not session._prop_disc.is_empty():
				return _refuse("unpowered stage requires a body-only model without a rotor")
			_family = "absent"
			builder = WeatherAdapter.config_for
		elif session.glow_is_active():
			_family = "glow"
			builder = GlowAdapter.config_for
		elif session.liquid_fuel_is_active():
			_family = "liquid"
			builder = LiquidAdapter.config_for
		elif Propulsion.is_electric(session.aircraft.model.propulsion):
			_family = "electric"
			builder = ElectricAdapter.config_for
		elif not PrescribedAdapter.kind_for(session).is_empty():
			_family = "prescribed"
			builder = PrescribedAdapter.config_for
		else:
			_family = "wheel"
			builder = WeatherAdapter.config_for
		boundary = NativeConfiguration.prepare(session, builder)
		if not boundary.get("ok", false): return _refuse(str(boundary.get("reason", "aircraft configuration refused")))
		result = _native.prepare_stage(boundary.config)
		_config = boundary.config
	else:
		return _refuse("unsupported session owner")
	if not result.get("ok", false): return _refuse("native stage refused: " + str(result.get("error", "invalid prepared source")))
	if not float_plan.is_empty() and not (_native.has_method("prepare_floats") and _native.prepare_floats(float_plan)):
		return _refuse("native stage refused the floats")
	_configuration_identity = boundary.identity
	_weather_identity = boundary.weather_identity
	if not _macos_domain_context.is_empty():
		if not _native.has_method("prepare_macos_domain_guard"):
			return _refuse("Mac stock packed context guard is unavailable")
		var domain_guard: Dictionary = _native.prepare_macos_domain_guard(_macos_domain_context.world, _macos_domain_context.field)
		if not domain_guard.get("ok", false):
			return _refuse("Mac stock packed context guard refused")
		_macos_domain_context["native_guard"] = domain_guard.duplicate(true)
		_macos_held_leaves_bound = _native.has_method(&"macos_domain_guard_matches_held")
		# NK-M1b: arm the start snapshot from the start the reference guard encoded, and bind it only if that start
		# still encodes to the guard's bytes and the snapshot accepts it. Otherwise the byte comparison runs.
		_macos_start_bound = false
		if _native.has_method(&"prepare_macos_start_guard") and _native.has_method(&"macos_start_guard_matches"):
			var start: Variant = session.get("start")
			var armed: Dictionary = _native.prepare_macos_start_guard(start)
			_macos_start_bound = armed.get("ok", false) \
				and MacosDomain._start_bytes(start) == _macos_domain_context.guard.start_bytes \
				and _native.macos_start_guard_matches(start)
			_macos_domain_context["native_start_guard"] = armed
	# NK-6p: the kernel accepted the stage; freeze before the guard builds its plan (a fixed-wing flight only).
	if _family != "helicopter" and NativeConfiguration.freeze_guarded_configuration:
		NativeConfiguration.freeze_guarded(session)
	# NK-11i: the live weather providers' containers at the same moment, for both families.
	if NativeWeather.freeze_weather_containers:
		NativeWeather.freeze_providers(_weather_identity)
	_weather_frozen_bound = _native.has_method(&"set_weather_frozen_roots")
	if _weather_frozen_bound:
		_native.set_weather_frozen_roots(native_weather_frozen_enabled)
	var weather_guard: Dictionary = _native.prepare_weather_guard(session, _weather_identity)
	var configuration_guard: Dictionary = _native.prepare_configuration_guard(session, _configuration_identity)
	if not weather_guard.get("ok", false) or not configuration_guard.get("ok", false):
		return _refuse("native preparation identity changed before installation")
	_guard_call_bound = _native.has_method(&"guards_match")
	_guard_leaf_refs_bound = _native.has_method(&"guards_match_leaf_refs")
	_prepared = true
	reason = ""
	return {ok = true, reason = ""}

## Swap the session's reference callbacks for the prepared native evaluator. Returns the previous stage Callable,
## which may be empty on a successful body-only/split installation; use is_installed() to check success.
## A session that owns this helper (`session._native_stage == self`) calls tick_context() from `_kernel_pre_step`;
## for any other helper (research, tests, an unpatched session) `pre_tick` is wrapped to hand over the same context.
func install(session: Node) -> Callable:
	if not _prepared or _installed: return Callable()
	var model: RefCounted = session.sim.model
	if model.stage != _configuration_identity.reference_stage \
			or not _native.weather_guard_matches(session) or not _native.configuration_guard_matches(session):
		reason = "prepared reference owner or configuration changed before installation"
		return Callable()
	_reference_stage = model.stage
	_body_only = session.sim.continuous.is_empty()
	_reference_loads = model.loads
	_reference_rotor = model.rotor_momentum
	if session.get("_native_stage") != self:
		_reference_pre_tick = model.pre_tick
		var inner: Callable = _reference_pre_tick
		model.pre_tick = func(aux: PackedFloat64Array, inputs: PackedFloat64Array, dt: float) -> Variant:
			if not configuration_matches(session): return PackedFloat64Array()
			var next: Variant = inner.call(aux, inputs, dt) if inner.is_valid() else aux
			if next is PackedFloat64Array and not tick_context(session, next, inputs): return PackedFloat64Array()
			return next
	if _body_only:
		model.loads = Callable(_native, "body_loads")
		model.rotor_momentum = Callable(_native, "body_rotor")
	if _body_only or _reference_pre_tick.is_valid():
		# Capture every retained callback before the stage swap. Body-only native
		# loads and rotor callbacks replace their reference owners here.
		_configuration_identity.vehicle_values = NativeConfiguration._capture(model, NativeConfiguration.VEHICLE_FIELDS)
		var rebound: Dictionary = _native.prepare_configuration_guard(session, _configuration_identity)
		if not rebound.get("ok", false):
			if _reference_pre_tick.is_valid(): model.pre_tick = _reference_pre_tick
			if _body_only:
				model.loads = _reference_loads
				model.rotor_momentum = _reference_rotor
			_reference_pre_tick = Callable()
			reason = "cannot retain the native tick handoff owner"
			return Callable()
	_native_stage_callable = HelicopterAdapter.stage_callable(session, _native) if _family == "helicopter" else Callable(_native, "stage")
	if not _body_only: model.stage = _native_stage_callable
	if not _macos_domain_context.is_empty():
		session._collision_world = _macos_domain_context.world
		session._runway_field = _macos_domain_context.field
	_installed_model = model
	_native_body_loads = Callable(_native, "body_loads")
	_native_body_rotor = Callable(_native, "body_rotor")
	_wing_wake_bound = _native.has_method("stage_wing_wake")
	_contact_reach_bound = _native.has_method("contact_reach")
	_reach_tight_bound = _contact_reach_bound and _native.has_method("set_contact_reach_tight") \
		and _native.has_method("contact_reach_stats") and _native.has_method("reset_contact_reach_stats")
	if _reach_tight_bound:
		_native.set_contact_reach_tight(session.get("native_tight_reach_enabled") != false)
	_compressions_bound = _native.has_method("stage_compressions") and _family != "helicopter"
	_facts_bound = _compressions_bound and _native.has_method("stage_endpoint_facts")
	_glow_firing_bound = _family == "glow" and _native.has_method("stage_glow_firing")
	_glow_mass_bound = _family == "glow" and _native.has_method("prepare_glow_validity") \
		and bool(_native.prepare_glow_validity(_glow_validity_bounds(session)))
	_hull_rows_bound = _family != "helicopter" and _native.has_method("stage_hull_scrape_rows")
	_liquid_store_bound = _family == "liquid" and _native.has_method("stage_liquid_store_valid")
	_liquid_terminal_bound = _family == "liquid" and _native.has_method("prepare_liquid_terminal") \
		and bool(_native.prepare_liquid_terminal(HullContact.crash_depth(session._hull_contact), _liquid_sample_static_ok(session)))
	_glow_terminal_bound = _family == "glow" and _native.has_method("prepare_glow_terminal") and _prepare_glow_terminal(session)
	_prop_strike_bound = _family not in ["helicopter", "absent"] \
		and _native.has_method("prepare_prop_strike") and _prepare_prop_strike(session)
	_clear_contact_bound = _family != "helicopter" and _native.has_method("stage_contact_clear")
	_render_terrain_bound = _family != "helicopter" and _native.has_method("stage_terrain_sample")
	_substeps_bound = false
	if _native.has_method("prepare_substeps"): # always, so a plan never outlives its installation
		_substeps_bound = bool(_native.prepare_substeps(session, session.native_substep_plan() \
			if _family != "helicopter" and session.has_method("native_substep_plan") else {}))
	_bind_tick_answers(session)
	_guard_hull = {}
	_hull_guard_bound = _family != "helicopter" and _native.has_method("prepare_hull_guard") \
		and session.get("_hull_contact") is Dictionary and not session._hull_contact.is_empty() \
		and bool(_native.prepare_hull_guard(HullContact.crash_depth(session._hull_contact)))
	if _hull_guard_bound:
		_guard_hull = session._hull_contact
	_pre_step_bound = false
	_pre_step_turbulent = false
	if _family != "helicopter" and _native.has_method("prepare_pre_step"):
		var pre_config: Dictionary = StageConfig.pre_step_config_for(session)
		_pre_step_bound = bool(_native.prepare_pre_step(pre_config).get("ok", false))
		_pre_step_turbulent = _pre_step_bound and bool(pre_config.turbulence)
	if _contact_reach_bound and _family != "helicopter":
		_prepare_reach_world(session._collision_world) # at installation, not on the first flying tick
	flight_tick_native = null
	if _native.has_method("prepare_flight_tick") and bool(_native.prepare_flight_tick(
			session.native_flight_tick_plan(FLIGHT_TICK_FAMILIES.find(_family)) # always, so no plan outlives its installation
			if _family != "helicopter" and session.has_method("native_flight_tick_plan") else {})):
		flight_tick_native = _native
	_clear_marker_bound = false
	_clear_world = null
	if _native.has_method("prepare_clear_plan"): # always, so no plan outlives its installation
		var plan: Dictionary = session.native_clear_plan() if _clear_contact_bound and _contact_reach_bound 			and session.has_method("native_clear_plan") else {}
		_clear_marker_bound = bool(_native.prepare_clear_plan(session if not plan.is_empty() else null, plan))
		if _clear_marker_bound:
			_clear_disc = session._prop_disc
			_clear_bank = session._lake_bank_bounds.duplicate()
	_installed = true
	if session.get("_carried_load") is PackedFloat64Array and not session._carried_load.is_empty():
		_native.set_carried_load(session._carried_load)
	return _reference_stage

## NK-11: the kernel's bindings of the installed session's own tick callbacks, prepared at every installation so a
## binding never outlives it, and again when one of their switches changes between ticks (rebind_tick_answers).
func _bind_tick_answers(session: Node) -> void:
	_rotor_bound = false
	if _native.has_method("prepare_rotor_momentum"):
		_rotor_bound = bool(_native.prepare_rotor_momentum(session, session.native_rotor_momentum_plan() \
			if _family != "helicopter" and session.has_method("native_rotor_momentum_plan") else {}))
	_electric_plan_bound = false
	if _native.has_method("prepare_electric_plan"): # after the substep plan, which counts its contact pieces
		_electric_plan_bound = bool(_native.prepare_electric_plan(session, session.native_electric_plan_binding() \
			if _family != "helicopter" and session.has_method("native_electric_plan_binding") else PackedInt64Array()))
	_glow_engine_off_ready = _native.has_method("glow_steady_finish_off_component")
	_glow_plan_bound = false
	_glow_bound_evaluator = null
	if _native.has_method("prepare_glow_plan"):
		var glow_binding: Dictionary = session.native_glow_plan_binding() \
			if _family == "glow" and session.has_method("native_glow_plan_binding") else {}
		_glow_plan_bound = bool(_native.prepare_glow_plan(session, glow_binding))
		if _glow_plan_bound and not glow_binding.terms.is_empty():
			_glow_bound_evaluator = glow_binding.evaluator


## NK-11: rebinds the installed session's tick answers after one of their switches changed between ticks. Nothing while
## this helper is not installed for that session.
func rebind_tick_answers(session: Node) -> void:
	if _installed and _native != null and session.get("sim") != null and session.sim.model == _installed_model:
		_bind_tick_answers(session)


## NK-11 counters from the kernel's tick_stats (admission rules 2 and 5): the native answers, and the ticks that reached
## the decision (eligible), so answers / eligible is the served rate.
var native_rotor_momentum_answers: int:
	get: return _tick_stat("rotor_answers")
var native_rotor_momentum_eligible: int:
	get: return _tick_stat("rotor_answers") + _tick_stat("rotor_calls")
var native_electric_plan_answers: int:
	get: return _tick_stat("electric_plan_answers")
var native_electric_plan_eligible: int:
	get: return _tick_stat("electric_plan_answers") + _tick_stat("electric_plan_calls")
var native_glow_plan_answers: int:
	get: return _tick_stat("glow_plan_answers")
var native_glow_plan_eligible: int:
	get: return _tick_stat("glow_plan_ticks")
var native_glow_engine_off_answers: int:
	get: return _tick_stat("glow_engine_off_answers")
var native_glow_engine_off_eligible: int:
	get: return _tick_stat("glow_engine_off_ticks")


func _tick_stat(key: String) -> int:
	return int(_native.tick_stats().get(key, 0)) if _native != null and _native.has_method("tick_stats") else 0


## Restore the reference stage (and pre_tick if it was wrapped). Returns the stage Callable that was in place.
func uninstall(session: Node) -> Callable:
	if not _installed:
		return Callable()
	var model: RefCounted = session.sim.model
	var previous: Callable = model.stage
	restore_reference_callback(session)
	_reference_stage = Callable()
	_reference_pre_tick = Callable()
	_reference_loads = Callable()
	_reference_rotor = Callable()
	_body_only = false
	_installed = false
	_prepared = false
	_installed_model = null
	_contact_reach_bound = false
	_reach_tight_bound = false
	_compressions_bound = false
	_facts_bound = false
	_glow_firing_bound = false
	_glow_mass_bound = false
	_hull_rows_bound = false
	_liquid_terminal_bound = false
	_liquid_store_bound = false
	_glow_terminal_bound = false
	if _substeps_bound and _native != null:
		_native.prepare_substeps(null, {})
	_substeps_bound = false
	if _rotor_bound and _native != null:
		_native.prepare_rotor_momentum(null, {})
	_rotor_bound = false
	if flight_tick_native != null:
		_native.prepare_flight_tick({})
	flight_tick_native = null
	if _clear_marker_bound:
		_native.prepare_clear_plan(null, {})
	_clear_marker_bound = false
	_clear_disc = null
	_clear_world = null
	if _electric_plan_bound and _native != null:
		_native.prepare_electric_plan(null, PackedInt64Array())
	_electric_plan_bound = false
	if _glow_plan_bound and _native != null:
		_native.prepare_glow_plan(null, {})
	_glow_plan_bound = false
	_glow_bound_evaluator = null
	_glow_engine_off_ready = false
	_clear_contact_bound = false
	_render_terrain_bound = false
	_pre_step_bound = false
	_prop_strike_bound = false
	_strike_disc = {}
	_strike_lake = {}
	_hull_guard_bound = false
	_guard_hull = {}
	_pre_step_turbulent = false
	_reach_world = {}
	_reach_proxies = []
	_reach_size = -1
	reason = "uninstalled"
	return previous


## FlightSession.set_carried_load, already checked: six values, or empty for none.
func set_carried_load(values: PackedFloat64Array) -> bool:
	return bool(_native.set_carried_load(values))


## Per-tick context, once per kernel tick after the pre-step: the aux the kernel installs, the inputs, the
## session's own deflections for that aux and the tick's time. No-op while the reference stage is in use.
func tick_context(session: Node, aux: PackedFloat64Array, inputs: PackedFloat64Array, time_now := NAN) -> bool:
	if not _installed: return false
	var at: float = session.sim.time() if is_nan(time_now) else time_now
	var accepted := false
	match _family:
		"helicopter": accepted = _native.set_heli_tick_context(HelicopterAdapter.tick(session, inputs))
		"electric": accepted = ElectricAdapter.set_context(session, _native, aux, inputs, at)
		"liquid": accepted = LiquidAdapter.set_context(session, _native, aux, inputs, at)
		"glow": accepted = GlowAdapter.set_context(session, _native, aux, inputs, at)
		"prescribed": accepted = PrescribedAdapter.set_context(session, _native, aux, inputs, at)
		"wheel", "absent":
			var d: Dictionary = session._deflections(aux)
			accepted = _native.set_tick_context(aux, inputs, StageConfig.pack_deflections(d), at)
	if not accepted: reason = "native tick context refused"
	return accepted

## NK-6q: Simulation.state_is_valid and SceneryCollision._state_is_valid, exact, through the prepared kernel.
func state_valid(s: PackedFloat64Array) -> bool:
	return _native.state_valid(s)


func scenery_state_valid(s: PackedFloat64Array) -> bool:
	return _native.scenery_state_valid(s)


## F5b: the glow propeller's torque at (rpm, axial speed) and at (rpm, 0) from the prepared glow stage; empty without one.
func glow_blade_torques(rpm: float, axial_speed: float, density: float) -> PackedFloat64Array:
	if not _installed or _family != "glow":
		return PackedFloat64Array()
	return _native.stage_glow_blade_torques(rpm, axial_speed, density)


## NK-5a: Aero.wing_wake_velocity for the session's pre-step downwash lag through the prepared fixed-wing stage.
## The caller passes its own air_data(s), _deflections(aux) and _ground_up(s); NaN means "use the reference".
func wing_wake(s: PackedFloat64Array, air: Dictionary, d: Dictionary, ground_up: float) -> float:
	if not _installed or not _wing_wake_bound or _family == "helicopter" or _native == null: return NAN
	var v: Variant = air.get("v_air")
	if not v is PackedFloat64Array or (v as PackedFloat64Array).size() != 3: return NAN
	return _native.stage_wing_wake(s, PackedFloat64Array([v[0], v[1], v[2], float(air.get("V", NAN)), float(air.get("alpha", NAN)),
		float(air.get("beta", NAN)), float(air.get("qbar", NAN))]),
		StageConfig.pack_deflections(d), ground_up)


## NK-5d: contact reach proofs for the accepted tick (FlightSession.REACH_* bits); 0 proves nothing. The proxy
## bounds follow the session's collision world by identity; set_collision_world installs a new private, frozen copy
## (NK-11h), and only a frozen world is prepared.
func contact_reach(session: Node, previous: PackedFloat64Array, candidate: PackedFloat64Array,
		hull: PackedFloat64Array, extra_reach: float, lake_threshold: float,
		lake_bank := PackedFloat64Array()) -> int:
	if not _installed or not _contact_reach_bound or _native == null: return 0
	var world: Dictionary = session._collision_world
	var proxies: Variant = world.get("proxies", [])
	if not is_same(world, _reach_world) or not is_same(proxies, _reach_proxies) \
			or not proxies is Array or (proxies as Array).size() != _reach_size:
		_prepare_reach_world(world)
	return int(_native.contact_reach(previous, candidate, hull, extra_reach, lake_threshold, lake_bank))


## NK-11d: FlightSession.native_tight_reach_enabled for this installation's reach proofs (an older library keeps the
## NK-5d box whatever the switch says).
func set_reach_tight(tight: bool) -> void:
	if _installed and _reach_tight_bound and _native != null:
		_native.set_contact_reach_tight(tight)


## NK-11d: the reach proofs' answers and refusals per bit since the last reset; empty without them.
func contact_reach_stats(reset := false) -> Dictionary:
	if not _installed or not _reach_tight_bound or _native == null: return {}
	var out: Dictionary = _native.contact_reach_stats()
	if reset: _native.reset_contact_reach_stats()
	return out


## NK-6v: FlightSession._clear_contact_step's proof in one kernel call (stage_contact_clear): 1 or 2 when the tick's
## contact step touches nothing, 0 to run the reference step. The proxy bounds follow the session's collision world
## by identity, as contact_reach's do.
func clear_contact_step(session: Node, previous: PackedFloat64Array, candidate: PackedFloat64Array,
		hull: PackedFloat64Array, extra_reach: float, lake_threshold: float, lake_bank: PackedFloat64Array,
		previous_values: PackedFloat64Array, candidate_values: PackedFloat64Array, mode: int, store_index: int,
		hull_reach: float) -> int:
	if not _installed or not _clear_contact_bound or _native == null: return 0
	if mode & 24:
		if not _contact_reach_bound: return 0
		var world: Dictionary = session._collision_world
		var proxies: Variant = world.get("proxies", [])
		if not is_same(world, _reach_world) or not is_same(proxies, _reach_proxies) \
				or not proxies is Array or (proxies as Array).size() != _reach_size:
			_prepare_reach_world(world)
	return int(_native.stage_contact_clear(previous, candidate, hull, extra_reach, lake_threshold, lake_bank,
		previous_values, candidate_values, mode, store_index, hull_reach))


## NK-15e: FlightSession._rc_track_hit's gates and hull sweep for this tick from the installed circuit: [1, fraction,
## hull point index (-1: no contact), uncertainty], [0] where the sweep refuses the tick, or [] to run the reference.
func rc_track_hit(previous: PackedFloat64Array, candidate: PackedFloat64Array, hull: PackedFloat64Array) -> PackedFloat64Array:
	if not _installed or _native == null or _family == "helicopter": return PackedFloat64Array()
	return _native.stage_rc_track_hit(previous, candidate, hull)


## NK-11 step 6: the session bits of this tick's clear proof for set_flight_tick: 4 (the session's conditions hold), with
## 8 for a collision world with proxies and 16 when that world is valid (SceneryCollision._world_is_valid), as
## _clear_contact_step computes its mode bits. The bits follow the world by identity, as the reach world does, and
## the reach world is prepared for it here. 0 keeps the reference callback: no bound plan, or a propeller disc or lake
## bank bounds other than those the plan was measured with.
func clear_world_bits(session: Node) -> int:
	if not _clear_marker_bound:
		return 0
	if not is_same(session._prop_disc, _clear_disc) or session._lake_bank_bounds != _clear_bank:
		var why := "prop_disc" if not is_same(session._prop_disc, _clear_disc) else "lake_bank"
		clear_marker_refusals[why] = int(clear_marker_refusals.get(why, 0)) + 1
		return 0
	var world: Dictionary = session._collision_world
	var proxies: Variant = world.get("proxies", [])
	if not is_same(world, _clear_world) or not is_same(proxies, _clear_proxies) or not proxies is Array 			or (proxies as Array).size() != _clear_size:
		_clear_world_bits = 4
		if not world.is_empty() and proxies is Array and not (proxies as Array).is_empty():
			_clear_world_bits |= 8
			if SceneryCollision._world_is_valid(world):
				_clear_world_bits |= 16
		_clear_world = world
		_clear_proxies = proxies
		_clear_size = (proxies as Array).size() if proxies is Array else -1
	if not is_same(world, _reach_world) or not is_same(proxies, _reach_proxies) 			or not proxies is Array or (proxies as Array).size() != _reach_size:
		_prepare_reach_world(world)
	return _clear_world_bits


## NK-11 step 6: the kernel's clear-marker counters (answers, quiet, reference_calls, each refusal reason) with this
## helper's own refusals; {} with an older library.
func clear_marker_stats() -> Dictionary:
	if _native == null or not _native.has_method("clear_marker_stats"):
		return {}
	var out: Dictionary = _native.clear_marker_stats()
	out.session = clear_marker_refusals.duplicate()
	return out


## NK-5g: the session's _pre_step(aux, inputs, dt) through the prepared stage; empty means "use the reference". With
## turbulence an answer also leaves the reference's RNG state in sim.modes[1], as _pre_step does.
func pre_step(session: Node, aux: PackedFloat64Array, inputs: PackedFloat64Array, dt: float) -> PackedFloat64Array:
	if not _installed or not _pre_step_bound or _native == null: return PackedFloat64Array()
	var sim: Node = session.sim
	var modes: PackedInt64Array = sim.modes
	if _pre_step_turbulent and modes.size() < 2: return PackedFloat64Array()
	var deflections := PackedFloat64Array()
	if session.downwash_index() >= 0:
		var d: Dictionary = session._deflections(aux)
		deflections = StageConfig.pack_deflections(d)
	var next: PackedFloat64Array = _native.pre_step(aux, inputs, dt, sim.state, sim.continuous, sim.time(),
		session.engine_running, session._flap_mix_owner == "simulator", deflections, modes[1] if modes.size() > 1 else 0)
	if not next.is_empty() and _pre_step_turbulent:
		sim.modes[1] = int(_native.pre_step_rng_state())
	return next


## NK-8b: GroundTerrain.sample(north, east, surfaces) for render callers from the prepared ground when `surfaces` is its
## table (byte for byte); empty means "sample in GDScript".
func render_terrain_sample(north: float, east: float, surfaces: PackedFloat64Array) -> PackedFloat64Array:
	if not _installed or not _render_terrain_bound or _native == null: return PackedFloat64Array()
	return _native.stage_terrain_sample(north, east, surfaces)


## NK-5e: the session's gear_compressions(s) at the accepted endpoint `s` with its aux, from the fixed-wing stage
## and the tick context of the guarded pre-step; empty means "use the reference".
func endpoint_compressions(s: PackedFloat64Array, aux: PackedFloat64Array) -> PackedFloat64Array:
	if not _installed or not _compressions_bound or _native == null: return PackedFloat64Array()
	return _native.stage_compressions(s, aux)


## NK-5i: [V, terrain height, slope north, slope east, collapsed (1/0), compressions...] at the accepted endpoint `s`
## with its aux and time, from the fixed-wing stage and the tick context of the guarded pre-step; empty means "use
## the reference". The session owns the publication checks (FlightSession.published_endpoint_facts).
## NK-7i: [wind NED, v_air, V] at the published endpoint `s` with its aux and time (stage_endpoint_air); empty means
## "use the reference". The session owns the publication checks (FlightSession.published_endpoint_air).
func endpoint_air(s: PackedFloat64Array, aux: PackedFloat64Array, time_s: float) -> PackedFloat64Array:
	if not _installed or not _facts_bound or _native == null or not _native.has_method(&"stage_endpoint_air"):
		return PackedFloat64Array()
	return _native.stage_endpoint_air(s, aux, time_s)


## NK-7m: [shaft torque at (rpm, axial speed), at (rpm, 0)] at the published endpoint `s` (stage_endpoint_torques);
## empty means "use the reference". The session owns the publication checks (FlightSession.published_endpoint_torques).
func endpoint_torques(s: PackedFloat64Array, aux: PackedFloat64Array, time_s: float, rpm: float) -> PackedFloat64Array:
	if not _installed or not _facts_bound or _native == null or not _native.has_method(&"stage_endpoint_torques"):
		return PackedFloat64Array()
	return _native.stage_endpoint_torques(s, aux, time_s, rpm)


## NK-8c: [Slipstream.wake(v_air, thrust, torque, prop, rho).w] at the published endpoint `s` for the exhaust smoke's
## wash (stage_endpoint_wash); empty means "use the reference". The session owns the publication checks
## (FlightSession.published_endpoint_wash).
func endpoint_wash(s: PackedFloat64Array, aux: PackedFloat64Array, time_s: float, rpm: float) -> PackedFloat64Array:
	if not _installed or not _facts_bound or _native == null or not _native.has_method(&"stage_endpoint_wash"):
		return PackedFloat64Array()
	return _native.stage_endpoint_wash(s, aux, time_s, rpm)


func endpoint_facts(s: PackedFloat64Array, aux: PackedFloat64Array, time_s: float) -> PackedFloat64Array:
	if not _installed or not _facts_bound or _native == null: return PackedFloat64Array()
	return _native.stage_endpoint_facts(s, aux, time_s)


## NK-6o: Wheels.evaluate's per-wheel diagnostics and frames at the accepted endpoint `s` with its aux, from the
## fixed-wing stage and the installed tick context: [1, n, rows], [0] beyond the terrain's reach, or empty to use the
## reference. The session owns the publication checks (FlightSession.published_wheel_rows).
func wheel_rows(s: PackedFloat64Array, aux: PackedFloat64Array, steer: float, anchors: PackedFloat64Array,
		speeds: PackedFloat64Array, brake: float) -> PackedFloat64Array:
	if not _installed or not _compressions_bound or _native == null or not _native.has_method("stage_wheel_rows"):
		return PackedFloat64Array()
	return _native.stage_wheel_rows(s, aux, steer, anchors, speeds, brake)


## NK-7j: wheel_rows and, from those rows, the ground audio's loaded rows in one call (stage_wheel_audio_rows): empty
## to use the reference, [rows] to build the audio rows from the wheel rows, [rows, row...] answered. The session owns
## the publication checks (FlightSession.published_wheel_audio_rows).
func wheel_audio_rows(s: PackedFloat64Array, aux: PackedFloat64Array, steer: float, anchors: PackedFloat64Array,
		speeds: PackedFloat64Array, brake: float, arms: PackedFloat64Array, ids: PackedStringArray, reference_load: float,
		time_s: float, surfaces: PackedFloat64Array, support: Dictionary) -> Array:
	if not _installed or not _compressions_bound or _native == null \
			or not _native.has_method(&"stage_wheel_audio_rows"):
		return []
	return _native.stage_wheel_audio_rows(s, aux, steer, anchors, speeds, brake, arms, ids, reference_load, time_s,
		surfaces, support)


## NK-7k: the ground audio's approach speeds, one per contact, from the stage's wheel frames at the endpoint `s`
## (stage_wheel_approach_speeds); empty means "use the reference". The session owns the publication checks
## (FlightSession.published_approach_speeds).
func approach_speeds(s: PackedFloat64Array, aux: PackedFloat64Array, steer: float,
		arms: PackedFloat64Array) -> PackedFloat64Array:
	if not _installed or not _compressions_bound or _native == null \
			or not _native.has_method(&"stage_wheel_approach_speeds"):
		return PackedFloat64Array()
	return _native.stage_wheel_approach_speeds(s, aux, steer, arms)


## NK-6l: the pre-tick guard's hull checks for this installation's hull, which the session passes by identity: bit 1
## when HullContact.terminal(previous, s, hull) must return no event, bit 2 when HullContact.contacts(previous, s, hull)
## must return no contact; 0 to use the reference for both. The session owns the tick checks.
func hull_guard(previous: PackedFloat64Array, s: PackedFloat64Array, hull: Dictionary) -> int:
	if not _installed or not _hull_guard_bound or _native == null or not is_same(hull, _guard_hull):
		return 0
	return int(_native.stage_hull_guard(previous, s))


## NK-6k: 1 when HullContact.prop_disc_depth(s, disc, lake, time).depth <= 0 for this installation's propeller disc
## and lake, which the session passes by identity; -1 to use the reference. The session owns the tick checks.
func prop_strike_clear(s: PackedFloat64Array, disc: Dictionary, lake: Dictionary) -> int:
	if not _installed or not _prop_strike_bound or _native == null or not is_same(disc, _strike_disc) \
			or not is_same(lake, _strike_lake):
		return -1
	return int(_native.stage_prop_strike_clear(s))


## NK-6k: hand the session's propeller disc to the native stage; its lake is the one the stage configuration read.
func _prepare_prop_strike(session: Node) -> bool:
	_strike_disc = {}
	_strike_lake = {}
	var disc: Variant = session.get("_prop_disc")
	var lake: Variant = session.get("_lake")
	if not disc is Dictionary or disc.is_empty() or not lake is Dictionary or not disc.get("hub") is PackedFloat64Array \
			or not disc.get("axis") is PackedFloat64Array or typeof(disc.get("radius")) != TYPE_FLOAT:
		return false
	if not bool(_native.prepare_prop_strike(disc.hub, disc.axis, float(disc.radius))):
		return false
	_strike_disc = disc
	_strike_lake = lake
	return true


## NK-6j: FlightSession.gear_collapsed(s) for the pre-tick guard from the installed tick context's endpoint
## compressions: 1 or 0, or -1 to use the reference. The session owns the tick checks.
func guard_collapsed(s: PackedFloat64Array, aux: PackedFloat64Array) -> int:
	if not _installed or not _compressions_bound or _native == null or not _native.has_method("stage_guard_collapsed"):
		return -1
	return int(_native.stage_guard_collapsed(s, aux))


## NK-6e: the glow installation's bounds that GlowFlight.valid and mass_context read, captured at installation; the
## configuration guard refuses a tick after any later change to them.
static func _glow_validity_bounds(session: Node) -> Dictionary:
	var install: Dictionary = session.aircraft.model.propulsion.glow
	var line: Dictionary = install.get("feed_line", {})
	var family: Variant = install.profile.get("family")
	var cycle: Variant = install.profile.identity.get("cycle_revolutions")
	if typeof(cycle) not in [TYPE_INT, TYPE_FLOAT]:
		return {}
	return {max_rpm = float(install.profile.operation.max_rpm), total_capacity_kg = float(install.total_capacity_kg),
		capacity_fuel_kg = float(install.capacity_fuel_kg), line_capacity_kg = float(line.get("capacity_kg", 0.0)),
		unusable_fuel_kg = float(install.unusable_fuel_kg), cycle_revolutions = float(cycle), has_line = not line.is_empty(),
		family_ok = family in ["glow_2t", "glow_4t"] and cycle == (1 if family == "glow_2t" else 2)}


## NK-6h: 1 when HullContact.terminal_at_properties for the liquid contact sample at fraction 0 must answer no event;
## 0 or -1 to evaluate the reference. The session owns the tick checks.
## NK-6t: LiquidFlight.valid(session, values) from the prepared liquid stage: 1 or 0 as the reference decides, -1 to use
## the reference. The session owns the tick checks (FlightSession._native_liquid_store_check).
func liquid_store_valid(values: PackedFloat64Array, index: int) -> int:
	if not _installed or not _liquid_store_bound or _native == null: return -1
	return int(_native.stage_liquid_store_valid(values, index))


func liquid_terminal_quiet(previous: PackedFloat64Array, s: PackedFloat64Array, usable_before: float) -> int:
	if not _installed or not _liquid_terminal_bound or _native == null: return -1
	return int(_native.stage_liquid_terminal_quiet(previous, s, usable_before))


## NK-6i: 1 when HullContact.terminal_at_properties for the glow contact sample at fraction 0 must answer no event;
## 0 or -1 to evaluate the reference. total and line are the start store's fuel coordinates. The session owns the
## tick checks and calls only with a valid sampler, whose start store passed GlowFlight.mass_context.
func glow_terminal_quiet(previous: PackedFloat64Array, s: PackedFloat64Array, total: float, line: float) -> int:
	if not _installed or not _glow_terminal_bound or _native == null: return -1
	return int(_native.stage_glow_terminal_quiet(previous, s, total, line))


## NK-6i: the glow contact sample's tanks (GlowFlight.mass_context of the installed store) as [capacity, unusable]
## pairs, and whether FuelSample.build accepts them at both ends of each store's range.
func _prepare_glow_terminal(session: Node) -> bool:
	var context: Dictionary = GlowFlight.mass_context(session, session.sim.continuous)
	if not context.get("ok", false) or not context.get("tanks") is Array:
		return false
	var tanks: Array = context.tanks
	if tanks.is_empty() or tanks.size() > 2:
		return false
	var stores := PackedFloat64Array()
	for tank: Variant in tanks:
		if not tank is Dictionary or typeof(tank.get("capacity_kg")) not in [TYPE_FLOAT, TYPE_INT] \
				or typeof(tank.get("unusable_kg")) not in [TYPE_FLOAT, TYPE_INT]:
			return false
		stores.append(float(tank.capacity_kg))
		stores.append(float(tank.unusable_kg))
	var unit := {ok = true, mass_kg = 1.0, cg_body_m = PackedFloat64Array([0.0, 0.0, 0.0]),
		inertia = PackedFloat64Array([1.0, 1.0, 1.0, 0.0, 0.0, 0.0]), inverse = PackedFloat64Array([1.0, 1.0, 1.0, 0.0, 0.0, 0.0])}
	var static_ok := true
	for end in 2:
		var remaining := {}
		for k in tanks.size():
			remaining[str(tanks[k].id)] = stores[2 * k + 1] if end == 0 else stores[2 * k]
		static_ok = static_ok and FuelSample.build(unit, tanks, remaining, 1, 0.0, true).get("ok", false)
	return bool(_native.prepare_glow_terminal(HullContact.crash_depth(session._hull_contact), stores, static_ok))


## NK-6h: FuelSample.build of the liquid contact sample accepts every in-range amount: its tanks pass at the bounds of
## the range LiquidFlight.contact_sampler clamps to (its other checks read only the mass properties, tick and time).
static func _liquid_sample_static_ok(session: Node) -> bool:
	var config: Dictionary = session.aircraft.model.propulsion.get("liquid_fuel", {})
	var tanks: Variant = session.aircraft.model.get("fuel_system", {}).get("tanks", [])
	if config.is_empty() or not tanks is Array:
		return false
	var unit := {ok = true, mass_kg = 1.0, cg_body_m = PackedFloat64Array([0.0, 0.0, 0.0]),
		inertia = PackedFloat64Array([1.0, 1.0, 1.0, 0.0, 0.0, 0.0]), inverse = PackedFloat64Array([1.0, 1.0, 1.0, 0.0, 0.0, 0.0])}
	for amount: float in [float(config.unusable_kg), float(config.capacity_kg)]:
		if not FuelSample.build(unit, tanks, {str(config.tank_id): amount}, 1, 0.0, true).get("ok", false):
			return false
	return true


## NK-6f: HullContact.loads (properties empty) or loads_at_properties (packed properties) endpoint diagnostics:
## [1, n, n x (index, f_up, f_n, f_e, vn, ve)], or [0] or empty to use the reference. The session owns the tick checks.
func hull_scrape_rows(s: PackedFloat64Array, properties: PackedFloat64Array) -> PackedFloat64Array:
	if not _installed or not _hull_rows_bound or _native == null: return PackedFloat64Array()
	return _native.stage_hull_scrape_rows(s, properties)


## NK-6e: GlowFlight.valid(values) (`with_mass` false) or GlowFlight.mass_context(values).ok (true) from the prepared glow
## stage: 1 or 0 as the reference decides, -1 to use the reference. The session owns the tick checks.
func glow_mass_check(values: PackedFloat64Array, with_mass: bool) -> int:
	if not _installed or not _glow_mass_bound or _native == null: return -1
	return _native.stage_glow_mass_check(values, with_mass)


## NK-6b: GlowFlight.point(owner, body, values, time_s).firing_fraction from the prepared glow stage and the tick
## context of the guarded pre-step; NaN means "use the reference". The session owns the tick checks
## (FlightSession.native_glow_firing).
## NK-7g: flight audio's glow key set from the prepared glow stage (stage_glow_audio_keys); {} to assemble it in GDScript.
func glow_audio_keys(body: PackedFloat64Array, values: PackedFloat64Array, time_s: float, geometry: PackedFloat64Array,
		family: Variant, geometry_family: Variant, frame: PackedFloat64Array) -> Dictionary:
	if not _installed or not _glow_firing_bound or _native == null or not _native.has_method(&"stage_glow_audio_keys"):
		return {}
	return _native.stage_glow_audio_keys(body, values, time_s, geometry, family, geometry_family, frame)


func glow_firing(body: PackedFloat64Array, values: PackedFloat64Array, time_s: float) -> float:
	if not _installed or not _glow_firing_bound or _native == null: return NAN
	return _native.stage_glow_firing(body, values, time_s)


## NK-11h: the kernel copies the proxy bounds once; afterwards each proof follows the world by identity only. That is
## sound only for a world whose bounds cannot change in place: the world, its proxies array and every proxy read-only
## (FlightSession._freeze_collision_world; the bounds are scalars, which the kernel checks). Any other world leaves the
## kernel without bounds, so its scenery proofs refuse and the reference sweeps run.
func _prepare_reach_world(world: Dictionary) -> void:
	_reach_world = world
	var proxies: Variant = world.get("proxies", [])
	_reach_proxies = proxies if proxies is Array else []
	_reach_size = _reach_proxies.size()
	reach_world_preparations += 1
	var frozen := _reach_world_frozen(world, _reach_proxies)
	if not frozen and not _reach_proxies.is_empty():
		reach_world_unfrozen += 1
	if _reach_proxies.is_empty() or not frozen or not bool(_native.prepare_reach_world(_reach_proxies)):
		_native.clear_reach_world()


static func _reach_world_frozen(world: Dictionary, proxies: Array) -> bool:
	if not world.is_read_only() or not proxies.is_read_only():
		return false
	for proxy: Variant in proxies:
		if not proxy is Dictionary or not (proxy as Dictionary).is_read_only():
			return false
	return true


## prepare_stage() input: committed model, gear, surface table, lake, prepared hull, layout, density and
## ground-effect reach and explicit capability flags; family adapters add their validated source snapshots.
static func config_for(session: Node) -> Dictionary:
	return StageConfig.config_for(session)


func _refuse(why: String) -> Dictionary:
	reason = why
	return {ok = false, reason = why}


## Reject before consulting or populating the process-wide library cache.
static func _macos_session_error(session: Node) -> String:
	return str(_macos_session_admission(session).get("reason", ""))


static func _macos_session_admission(session: Node) -> Dictionary:
	if not is_instance_valid(session) or session.get_script() != load("res://sim/flight_session.gd"):
		return {ok = false, reason = "native stage on macOS supports experimental fixed-wing sessions only"}
	var opt_in: Variant = session.get("experimental_native_macos")
	if typeof(opt_in) == TYPE_BOOL and opt_in: return {ok = true, reason = ""}
	if session.get("automatic_native_macos") == true and OS.get_name() == "macOS" \
			and Engine.get_architecture_name() == "arm64":
		return {ok = true, reason = ""}
	return {ok = false, reason = "Mac native stage requires an Apple Silicon app session or explicit research opt-in"}


## Reference and native package readers bind the final executable, PCK,
## receipts, manifest and sidecars. Return no partially verified snapshot.
static func _macos_verified_package_snapshot() -> Dictionary:
	var executable := OS.get_executable_path()
	var architecture := Engine.get_architecture_name()
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	var native := NativePackage.mac_native_identity(executable, architecture, args)
	if not native.get("ok", false) or not native.get("reference_identity") is Dictionary: return {}
	if not FileAccess.file_exists(NativePackage.MAC_NATIVE_MANIFEST_PATH): return {}
	var reference: Dictionary = native.reference_identity
	if not NativePackage.macos_process_reference_error(reference).is_empty(): return {}
	var manifest_sha := FileAccess.get_sha256(NativePackage.MAC_NATIVE_MANIFEST_PATH)
	var identity := MacosPackageAdmission.package_identity(native, reference, manifest_sha)
	if identity.is_empty(): return {}
	return {native = native, reference = reference, identity = identity}


## A replay may inspect a verified package before it has loaded a stage. Once
## loading has been attempted, its identity must also match the process cache.
## Recording and the final replay check require an already loaded stage.
static func macos_package_replay_identity(require_loaded := false) -> Dictionary:
	var unavailable := {kind = "unavailable", sha256 = "unavailable-export"}
	if OS.get_name() != "macOS" or not OS.has_feature("template_release") \
			or Engine.get_architecture_name() != "arm64": return unavailable
	if _library_checked and not _library_error.is_empty(): return unavailable
	return _macos_replay_identity_from_snapshot(_macos_verified_package_snapshot(),
		_macos_loaded_package_identity, require_loaded or _library_checked)


## Only the production package readers construct snapshot. Kept separate so a
## disposable fixture can exercise the real receipt readers and replacement.
static func _macos_replay_identity_from_snapshot(snapshot: Dictionary, loaded: Dictionary, require_loaded: bool) -> Dictionary:
	var unavailable := {kind = "unavailable", sha256 = "unavailable-export"}
	var native: Variant = snapshot.get("native")
	var current: Variant = snapshot.get("identity")
	if not native is Dictionary or not current is Dictionary or current.is_empty(): return unavailable
	if (require_loaded or not loaded.is_empty()) \
			and not MacosPackageAdmission.loaded_identity_error(loaded, current).is_empty(): return unavailable
	if not native.get("manifest") is Dictionary: return unavailable
	var row := _platform_row(native.manifest.get("native_receipt"), "macos")
	if row.is_empty(): return unavailable
	return {kind = native.kind, sha256 = native.sha256,
		stage_backend = {backend = BACKEND_NATIVE, backend_version = row.backend_version,
			abi_version = int(row.abi_version), binary_sha256 = row.binary_sha256,
			source_sha256 = row.source_sha256, lock_sha256 = row.lock_sha256}}


## Package promotion remains disabled until an independent producer validates
## pair provenance, packaged execution, fleet, replay and performance evidence.
## The source-editor marker remains on its original route.
static func _macos_automatic_admission() -> Dictionary:
	if not OS.has_feature("template_release"):
		var marker := MacosAdmission.read_marker()
		return {} if marker.is_empty() else {marker = marker}
	if not MacosPackageAdmission.ENABLED or OS.get_name() != "macOS" \
			or Engine.get_architecture_name() != "arm64": return {}
	var bundle := OS.get_executable_path().get_base_dir().get_base_dir().get_base_dir()
	var marker_path := bundle + MacosPackageAdmission.MARKER_SUFFIX
	var parent := DirAccess.open(bundle.get_base_dir())
	if parent == null or parent.is_link(bundle.get_file()) or parent.is_link(marker_path.get_file()): return {}
	var document := MacosAdmission._read_document(marker_path)
	var marker: Variant = document.get("data")
	if not marker is Dictionary or marker.get("format") != MacosPackageAdmission.FORMAT \
			or not MacosPackageAdmission._evidence_error(marker.get("evidence")).is_empty(): return {}
	# A missing or malformed optional marker does not trigger a full bundle hash.
	var verified := _macos_verified_package_snapshot()
	if verified.is_empty(): return {}
	var row: Dictionary = verified.native.manifest.native_receipt.platforms.macos
	var actual_os_error := _macos_runtime_os_error(row)
	if not MacosPackageAdmission.marker_error(marker, verified.native, verified.reference,
			verified.identity.manifest_sha256, OS.get_processor_name(), OS.get_model_name(), actual_os_error).is_empty(): return {}
	if parent.is_link(marker_path.get_file()) \
			or MacosAdmission._read_document(marker_path) != document: return {}
	return {marker = marker, identity = verified.identity, marker_path = marker_path,
		marker_sha256 = document.sha256}


static func _macos_package_marker_unchanged(admission: Dictionary) -> bool:
	var path: Variant = admission.get("marker_path")
	if typeof(path) != TYPE_STRING or path.is_empty(): return false
	var parent := DirAccess.open(path.get_base_dir())
	if parent == null or parent.is_link(path.get_file()): return false
	var document := MacosAdmission._read_document(path)
	return document.get("sha256") == admission.get("marker_sha256") \
		and document.get("data") == admission.get("marker") and not parent.is_link(path.get_file())


## Return the supported source/debug process target; unknown targets refuse.
static func _source_platform() -> String:
	return _source_platform_for(OS.get_name(), Engine.get_architecture_name())


static func _source_platform_for(os_name: String, architecture: String) -> String:
	if architecture == "x86_64":
		match os_name:
			"Linux": return "linux"
			"Windows": return "windows"
	if os_name == "macOS" and architecture == "arm64":
		return "macos"
	return ""


static func _load_library() -> String:
	var platform := _source_platform()
	if platform.is_empty():
		return "native stage: Linux/Windows x86_64 or experimental macOS ARM64 source only"
	if OS.has_feature("template_release"):
		if platform == "macos": return _load_macos_package_library()
		return _load_package_library(platform)
	var extension_path := EXTENSION_PATH
	var receipt_path := RECEIPT_PATH
	if platform == "windows":
		extension_path = WINDOWS_EXTENSION_PATH
		receipt_path = WINDOWS_RECEIPT_PATH
	elif platform == "macos":
		extension_path = MACOS_EXTENSION_PATH
		receipt_path = MACOS_RECEIPT_PATH
	if not FileAccess.file_exists(extension_path) or not FileAccess.file_exists(receipt_path):
		return "native stage library not installed"
	var receipt := JSON.new()
	if receipt.parse(FileAccess.get_file_as_string(receipt_path)) != OK:
		return "native stage receipt is malformed or for another backend version or ABI"
	var row := _platform_row(receipt.data, platform)
	if row.is_empty():
		return "native stage receipt is malformed or for another backend version or ABI"
	if platform == "macos":
		var os_error := _macos_runtime_os_error(row)
		if not os_error.is_empty(): return os_error
	if row.get("engine_version") != Engine.get_version_info().string \
			or str(row.get("engine_sha256", "")).length() != 64 \
			or FileAccess.get_sha256(OS.get_executable_path()) != row.engine_sha256:
		return "native stage requires the exact verified Godot executable; reinstall after verification"
	var descriptor_error := _descriptor_error(platform)
	if not descriptor_error.is_empty():
		return descriptor_error
	if not _binary_matches(str(row.binary_sha256), platform):
		return "native stage binary does not match its receipt"
	var source_error := _source_error(row)
	if not source_error.is_empty():
		return source_error
	var load_error := _initialize_library(extension_path, row)
	if platform == "macos" and load_error.is_empty():
		_macos_loaded_receipt_sha256 = FileAccess.get_sha256(receipt_path)
	return load_error


static func _load_package_library(platform := "linux") -> String:
	var package := NativePackage.identity()
	if not package.ok:
		return str(package.reason)
	var row := _platform_row(package.manifest.native_receipt, platform)
	if row.is_empty() or row.get("engine_version") != package.manifest.engine_version:
		return "native package has no valid verified %s receipt" % ("Windows" if platform == "windows" else "Linux")
	var directory := NativePackage.directory()
	var descriptor := directory.path_join("openrc_native_kernel.gdextension")
	var library := directory.path_join(WINDOWS_LIBRARY_FILE if platform == "windows" else LIBRARY_FILE)
	var expected := EXPECTED_WINDOWS_PACKAGE_DESCRIPTOR if platform == "windows" else EXPECTED_PACKAGE_DESCRIPTOR
	if not FileAccess.file_exists(descriptor) or FileAccess.get_file_as_string(descriptor) != expected:
		return "native package descriptor differs from the verified loader contract"
	if not FileAccess.file_exists(library) or FileAccess.get_sha256(library) != row.binary_sha256:
		return "native package binary differs from its embedded identity"
	return _initialize_library(descriptor, row)


static func _load_macos_package_library() -> String:
	var snapshot := _macos_verified_package_snapshot()
	if snapshot.is_empty(): return "Mac native package identity is unavailable or changed"
	var package: Dictionary = snapshot.native
	var row := _platform_row(package.manifest.native_receipt, "macos")
	if row.is_empty() or row.get("engine_version") != Engine.get_version_info().string:
		return "Mac native package has no valid verified ARM64 receipt"
	var os_error := _macos_runtime_os_error(row)
	if not os_error.is_empty(): return os_error
	var bundle := OS.get_executable_path().get_base_dir().get_base_dir().get_base_dir()
	var descriptor := bundle.path_join(NativePackage.MAC_NATIVE_DESCRIPTOR)
	var library := bundle.path_join(NativePackage.MAC_NATIVE_LIBRARY)
	if package.descriptor_path != descriptor or package.library_path != library \
			or FileAccess.get_file_as_string(descriptor) != EXPECTED_MACOS_PACKAGE_DESCRIPTOR:
		return "Mac native package descriptor differs from the verified loader contract"
	if FileAccess.get_sha256(library) != row.binary_sha256:
		return "Mac native package binary differs from its embedded identity"
	var load_error := _initialize_library(descriptor, row)
	if not load_error.is_empty(): return load_error
	var after := _macos_verified_package_snapshot()
	if after.get("identity", {}) != snapshot.identity:
		return "Mac package changed while loading the native library; restart required"
	_macos_loaded_package_identity = snapshot.identity.duplicate(true)
	return ""


static func _initialize_library(descriptor: String, row: Dictionary) -> String:
	# An already loaded extension ran initialization before these checks, and Godot does not identify its loaded
	# binary. Do not select it even if the present files match: restart after removing the stale cache registration.
	if GDExtensionManager.is_extension_loaded(descriptor) or ClassDB.class_exists(NATIVE_CLASS):
		return "native stage was loaded before verification; restart after clearing the cached extension registration"
	var status: int = GDExtensionManager.load_extension(descriptor)
	if status != GDExtensionManager.LOAD_STATUS_OK:
		return "native stage library failed to load (status %d)" % status
	if not ClassDB.class_exists(NATIVE_CLASS):
		return "native stage class is missing after loading"
	var identity: Variant = ClassDB.instantiate(NATIVE_CLASS).call("backend_identity")
	if typeof(identity) != TYPE_DICTIONARY or identity.get("backend") != BACKEND_NATIVE \
			or identity.get("backend_version") != BACKEND_VERSION or not _abi_matches(identity.get("abi_version")):
		return "native stage identity does not match its receipt"
	_receipt_row = row
	return ""


## Only the one checked file may be loaded. Extra feature entries or dependencies could select other code.
static func _descriptor_error(platform := "linux") -> String:
	var path := WINDOWS_EXTENSION_PATH if platform == "windows" else EXTENSION_PATH
	var expected := EXPECTED_WINDOWS_DESCRIPTOR if platform == "windows" else EXPECTED_DESCRIPTOR
	if platform == "macos":
		path = MACOS_EXTENSION_PATH
		expected = EXPECTED_MACOS_DESCRIPTOR
	return "" if FileAccess.get_file_as_string(path) == expected \
			else "native stage descriptor differs from the verified loader contract"


static func _platform_row(value: Variant, platform := "linux") -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY or value.get("format") != RECEIPT_FORMAT or value.get("backend") != BACKEND_NATIVE \
			or value.get("backend_version") != BACKEND_VERSION or not _abi_matches(value.get("abi_version")) \
			or typeof(value.get("platforms")) != TYPE_DICTIONARY:
		return {}
	var row: Variant = value.platforms.get(platform)
	if typeof(row) != TYPE_DICTIONARY or row.get("backend_version") != BACKEND_VERSION \
			or not _abi_matches(row.get("abi_version")) or typeof(row.get("mirrored_sources")) != TYPE_DICTIONARY:
		return {}
	if platform == "windows" and (row.get("platform") != "windows" or row.get("architecture") != "x86_64"):
		return {}
	if platform == "macos" and (row.get("platform") != "macos" or row.get("architecture") != "arm64" \
			or row.get("backend") != BACKEND_NATIVE or row.get("qualification_scope") != MACOS_QUALIFICATION_SCOPE \
			or typeof(row.get("runtime_os_version")) != TYPE_STRING or str(row.runtime_os_version).is_empty() \
			or typeof(row.get("runtime_os_build")) != TYPE_STRING or str(row.runtime_os_build).is_empty()):
		return {}
	for key: String in ["binary_sha256", "source_sha256", "lock_sha256"]:
		var digest: String = str(row.get(key, ""))
		if digest.length() != 64 or not digest.is_valid_hex_number():
			return {}
	if row.mirrored_sources.is_empty():
		return {}
	for source: Variant in row.mirrored_sources:
		if typeof(source) != TYPE_STRING or not source.begins_with("app/"):
			return {}
		var relative: String = source.trim_prefix("app/")
		var components := relative.split("/", true)
		var source_digest: Variant = row.mirrored_sources[source]
		if components.has("") or components.has(".") or components.has("..") or "\\" in relative \
				or typeof(source_digest) != TYPE_STRING or source_digest.length() != 64 \
				or not source_digest.is_valid_hex_number():
			return {}
	return row


static func _abi_matches(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and value == ABI_VERSION


## The observed SystemVersion.plist is XML. Unknown formats fail closed; no child process is started.
static func _macos_runtime_os_error(row: Dictionary) -> String:
	var file := FileAccess.open(MACOS_SYSTEM_VERSION_PATH, FileAccess.READ)
	if file == null:
		return "native stage cannot read the macOS system version"
	var size := file.get_length()
	if size <= 0 or size > MACOS_SYSTEM_VERSION_MAX_BYTES:
		return "native stage cannot read the macOS system version"
	var bytes := file.get_buffer(size)
	if bytes.size() != size:
		return "native stage cannot read the macOS system version"
	return _macos_os_identity_error(row, _parse_macos_system_version(bytes))


static func _macos_os_identity_error(row: Dictionary, actual: Dictionary) -> String:
	if actual.is_empty():
		return "native stage cannot parse the macOS system version"
	if row.get("runtime_os_version") != actual.get("version") or row.get("runtime_os_build") != actual.get("build"):
		return "native stage requires the exact verified macOS version and build"
	return ""


## Parse only a bounded XML plist with one top-level ProductVersion and ProductBuildVersion string.
## Product values have deliberately narrow ASCII forms; unknown forms require new qualification.
static func _parse_macos_system_version(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MACOS_SYSTEM_VERSION_MAX_BYTES:
		return {}
	var parser := XMLParser.new()
	if parser.open_buffer(bytes) != OK:
		return {}
	var stack: Array[String] = []
	var root_seen := false
	var dict_seen := false
	var expecting_key := true
	var reading_key := false
	var reading_target := false
	var current_key := ""
	var content := ""
	var targets := {}
	var result := parser.read()
	while result == OK:
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var name := parser.get_node_name()
				if stack.is_empty():
					if root_seen or name != "plist": return {}
					root_seen = true
				elif stack == ["plist"]:
					if dict_seen or name != "dict": return {}
					dict_seen = true
				elif stack == ["plist", "dict"]:
					if expecting_key:
						if name != "key" or parser.is_empty(): return {}
						reading_key = true
						content = ""
					else:
						if name not in ["string", "integer", "real", "true", "false", "data", "date", "array", "dict"]:
							return {}
						if current_key in ["ProductVersion", "ProductBuildVersion"]:
							if name != "string" or parser.is_empty(): return {}
							reading_target = true
							content = ""
						expecting_key = true
				elif reading_key or reading_target:
					return {}
				if parser.is_empty():
					if name == "plist" or (name == "dict" and stack == ["plist"]): return {}
				else:
					stack.append(name)
			XMLParser.NODE_ELEMENT_END:
				var name := parser.get_node_name()
				if stack.is_empty() or stack.back() != name: return {}
				stack.pop_back()
				if reading_key and stack == ["plist", "dict"]:
					reading_key = false
					current_key = content.strip_edges()
					if current_key.is_empty(): return {}
					if current_key in ["ProductVersion", "ProductBuildVersion"] and targets.has(current_key): return {}
					expecting_key = false
				elif reading_target and stack == ["plist", "dict"]:
					reading_target = false
					targets[current_key] = content
			XMLParser.NODE_TEXT, XMLParser.NODE_CDATA:
				var data := parser.get_node_data()
				if reading_key or reading_target:
					content += data
				elif (stack.is_empty() or stack == ["plist"] or stack == ["plist", "dict"]) \
						and not data.strip_edges().is_empty():
					return {}
			XMLParser.NODE_UNKNOWN:
				if root_seen: return {}
		result = parser.read()
	if result != ERR_FILE_EOF or not root_seen or not dict_seen or not stack.is_empty() or not expecting_key \
			or reading_key or reading_target or targets.size() != 2:
		return {}
	var version: String = targets.get("ProductVersion", "")
	var build: String = targets.get("ProductBuildVersion", "")
	var pieces := version.split(".", true)
	if version.length() > 32 or pieces.size() < 2 or pieces.size() > 3 or build.is_empty() or build.length() > 32:
		return {}
	for piece: String in pieces:
		if piece.is_empty() or not _ascii_digits(piece): return {}
	for i in build.length():
		var code := build.unicode_at(i)
		if not ((code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122)):
			return {}
	return {version = version, build = build}


static func _ascii_digits(value: String) -> bool:
	for i in value.length():
		var code := value.unicode_at(i)
		if code < 48 or code > 57: return false
	return true


static func _binary_matches(expected_sha256: String, platform := "linux") -> bool:
	var filename := WINDOWS_LIBRARY_FILE if platform == "windows" else LIBRARY_FILE
	if platform == "macos": filename = MACOS_LIBRARY_FILE
	var path := "res://native/kernel/" + filename
	return FileAccess.file_exists(path) and FileAccess.get_sha256(path) == expected_sha256


## Every GDScript file the port mirrors must still hash as it did when the oracles verified this binary.
static func _mirrored_source_error() -> String:
	if OS.has_feature("template_release"):
		# The embedded manifest was checked against the oracle-qualified sources at export. Compiled resources
		# are bound by the exact final executable hash, rather than pretending loose .gd files still exist.
		if OS.get_name() == "macOS":
			var mac_package := NativePackage.mac_native_identity(OS.get_executable_path(), Engine.get_architecture_name(),
				OS.get_cmdline_args() + OS.get_cmdline_user_args())
			return _macos_package_source_error(mac_package, _receipt_row)
		var package := NativePackage.identity()
		return "" if package.ok else str(package.reason)
	return _source_error(_receipt_row)


## Revalidate the exact admitted row at a packaged reset/restore boundary.
static func _macos_package_source_error(package: Dictionary, expected: Dictionary) -> String:
	if typeof(package.get("ok")) != TYPE_BOOL or not package.ok:
		return str(package.get("reason", "Mac native package identity unavailable"))
	if package.get("kind") != NativePackage.MAC_NATIVE_IDENTITY_KIND or typeof(package.get("manifest")) != TYPE_DICTIONARY:
		return "Mac native package identity kind or manifest differs"
	var row := _platform_row(package.manifest.get("native_receipt"), "macos")
	return "" if not row.is_empty() and row == expected else "Mac native package receipt changed after admission"


static func _source_error(row: Dictionary) -> String:
	var sources: Dictionary = row.get("mirrored_sources", {})
	if sources.is_empty():
		return "native stage receipt lists no mirrored sources"
	for name: String in sources:
		var path := "res://" + name.trim_prefix("app/")
		var actual := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
		if actual != str(sources[name]):
			return "mirrored source differs from the verified native build: " + name
	return ""
