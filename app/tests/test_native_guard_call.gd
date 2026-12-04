extends SceneTree
## NK-11 D1: OpenRCNativeKernel.guards_match runs the weather and configuration guards in one call, behind one opening
## check, and NativeStage.configuration_matches uses it (switch native_guard_call_enabled).
## - One mutation table. On every row the kernel's two calls (weather_guard_matches and configuration_guard_matches)
##   and its combined call give the same answer, NativeStage gives the same answer with the switch on and off, and
##   that answer is the row's expected verdict. Rows: every in-place leaf mutation of test_native_guard_leaves (freeze
##   off); every guarded session, environment, simulation and vehicle field replaced by a changed value
##   (test_native_configuration); every weather field, spatial and thermal value, nested spatial containers, signed
##   zeros (test_native_weather); owners, scripts, layout sizes, pending reset, turbulence index and dt; frozen roots
##   replaced by equal copies and packed leaves written through an alias or directly (test_native_frozen_configuration);
##   a wrong owner holding the installed model, a stale helper after a reset, a freed session, guards prepared for
##   different sessions or disarmed (the kernel's non-shared path), and a helicopter.
## - Flights over glow, liquid, turbine and finite-pack electric aircraft, on the runway and airborne, with gusty and
##   spatial weather, are byte-identical with the switch on and off. With it on the kernel answers every check in one
##   call (guards_match) and the two calls are never made; with it off the reverse.
## - The diagnostic profiles (configuration_guard_profile, weather_guard_profile) split every plan watch by category.
## - NK-11f: the session values NativeStage binds at installation (NativeConfiguration.INSTALLATION_FIELDS: the
##   propeller disc and the lake's bank bounds) are guarded. Rows write each in place (an element, a resize, an append,
##   a key) or replace it, and a flight written that way refuses its next native tick (a fault, reset required) instead
##   of flying on with the installation's stale disc or bounds.
## - NK-11 leaf references: on every row the kernel's guards_match_leaf_refs equals guards_match, and NativeStage
##   answers alike with native_guard_leaf_refs_enabled on and off. Frozen packed leaves of the aircraft, the hull
##   contact and the lake are also resized, appended to and filled through an alias.
## - NK-11i: tables marked frozen also freeze the live weather providers' containers (NativeWeather), and the guard's
##   weather plan proves them by identity. There a nested write cannot be made; each frozen weather root replaced by an
##   equal writable copy refuses. Writable tables keep the in-place weather rows. On every row NativeStage answers alike
##   with native_weather_frozen_enabled on and off (the frozen plan and the snapshot plan).
## - NK-11h: the session's collision world is not a guard root; its protection is the freeze and the reach world
##   preparation. Rows on a flight with the stock world: the guard's verdict stays true while the world is frozen, a
##   bin's packed list is written through an alias, the world is replaced by an equal writable copy or replaced through
##   set_collision_world; the scenery reach proof is given exactly while the installed world is frozen.
## --require-native (or OPENRC_REQUIRE_NATIVE=1) fails without a verified library binding guards_match; otherwise that
## is a visible skip. "NK11_GUARD_CALL_NATIVE verdict=pass" is printed only after the native checks pass.

const Flight := preload("res://sim/flight_session.gd")
const HelicopterSession := preload("res://sim/helicopter_flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const NativeConfiguration := preload("res://sim/native/native_configuration.gd")
const NativeWeather := preload("res://sim/native/native_weather.gd")
const Weather := preload("res://physics/wind_config.gd")
const WeatherField := preload("res://physics/wind_field.gd")
const SimEnvironment := preload("res://sim/environment.gd")
const VehicleModel := preload("res://sim/vehicle_model.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")

## [aircraft, weather, freeze]
const TABLE := [
	["f4u-corsair-250", "gusty", false], ["f4u-corsair-250", "spatial", true],
	["jensen-das-ugly-stik-60", "spatial", false], ["jensen-das-ugly-stik-60", "calm", true],
	["stik-glow-61fx-2t", "gusty", false], ["stik-glow-61fx-2t", "spatial", true],
]
## [aircraft, start, weather]
const FLIGHTS := [
	["stik-glow-61fx-2t", Flight.START_RUNWAY, "gusty"], ["f4u-corsair-250", Flight.START_RUNWAY, "spatial"],
	["f4u-corsair-250", Flight.START_AIRBORNE, "turbulent"], ["sebart-avanti-s-a200-p100rx", Flight.START_AIRBORNE, "gusty"],
	["stik-electric-6s", Flight.START_RUNWAY, "calm"], ["jensen-das-ugly-stik-60", Flight.START_AIRBORNE, "spatial"],
]
const TICKS := 1200
const KINDS := ["initial", "float", "zero_sign", "int", "bool", "string", "packed", "packed_inplace", "packed_zero_sign",
	"type", "erase", "add", "array", "container_copy", "session_field", "environment_field", "sim_field", "vehicle_field",
	"weather_field", "spatial_field", "thermal_field", "weather_nested", "weather_zero_sign", "owner", "layout", "pending",
	"turbulence_index", "dt", "frozen_copy", "frozen_alias", "frozen_element", "wrong_owner", "stale_helper",
	"freed_session", "unshared", "disarmed", "script", "helicopter", "reprepared", "installation_field",
	"installation_inplace", "installation_tick", "restored", "world_frozen", "world_alias", "world_writable",
	"world_replaced", "weather_frozen_copy"]

var _checks := 0
var _failures := 0
var _rows := 0
var _refused_rows := 0
var _kinds := {}
var _field: Dictionary
var _lake: Dictionary
var _negative_zero: float
var _counts := {}


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	var required := OS.get_environment("OPENRC_REQUIRE_NATIVE") == "1" \
		or "--require-native" in OS.get_cmdline_user_args()
	var status: Dictionary = NativeStage.library_status()
	if not status.get("ok", false) or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"guards_match"):
		if required:
			printerr("FAIL the combined guard call is required but unavailable: ", status)
			quit(1)
		else:
			print("NK11_GUARD_CALL_SKIP no verified native library with guards_match")
			quit(0)
		return
	_negative_zero = PackedByteArray([0, 0, 0, 0, 0, 0, 0, 128]).decode_double(0)
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	for spec: Array in TABLE:
		_table(spec[0], spec[1], spec[2])
	_owners_and_pairs()
	_installation_ticks()
	_scripts()
	_helicopter()
	_collision_world_rows()
	for spec: Array in FLIGHTS:
		_pair(spec[0], spec[1], spec[2])
	NativeConfiguration.freeze_guarded_configuration = true
	for kind: String in KINDS:
		_check("the table covered " + kind, _kinds.has(kind))
	print("NK11_GUARD_CALL rows=%d refused=%d kinds=%d counts=%s" % [_rows, _refused_rows, _kinds.size(), str(_counts)])
	print("native guard call: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0 and _rows > 0:
		print("NK11_GUARD_CALL_NATIVE verdict=pass")
	quit(1 if _failures > 0 or _rows == 0 else 0)


func _weather_config(weather: String) -> Variant:
	match weather:
		"gusty": return Weather.preset("gusty")
		"turbulent": return Weather.preset("turbulent")
		"spatial": return Weather.preset("spatial-thermal-soaring-v2")
	return null


func _session(id: String, start: String, weather: String) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.cost_observations_enabled = true
	s.start_choice = start
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	var mode: String = "pack" if Catalog.has_battery_mode(id, "pack") else Catalog.default_battery_mode(id)
	s.setup(Catalog.data_for(id, mode), id)
	if not s.aircraft.get("ok", false):
		s.free()
		return null
	s.set_field(_field)
	s.set_lake_context(_lake)
	var config: Variant = _weather_config(weather)
	if config != null and not s.setup_weather(config):
		_check("%s accepts weather %s" % [id, weather], false, s.weather_error)
		s.free()
		return null
	s.reset()
	if s.glow_is_active() and not bool(s.glow_state().get("running", false)):
		s.glow_start()
	if s.stage_backend_identity().backend != NativeStage.BACKEND_NATIVE:
		_check("%s/%s/%s flies natively" % [id, start, weather], false, str(s.stage_backend_status()))
		s.free()
		return null
	return s


func _tick(s: Node) -> void:
	var dt: float = s.sim.dt()
	s._physics_process(dt)
	s.sim._physics_process(dt)


## NK-11 diagnostics: each guard's profile splits its plan by category; the category counts cover every plan watch.
func _profiles(s: Node, label: String) -> void:
	var kernel: Object = s._native_stage._native
	if not kernel.has_method("weather_guard_profile"):
		return
	var configuration: Dictionary = kernel.configuration_guard_profile(s, 1)
	var weather: Dictionary = kernel.weather_guard_profile(s, 1)
	for pair: Array in [["configuration", configuration.get("plan", {}), int(configuration.get("plan_watches", -1))],
			["weather", weather, int(weather.get("plan_watches", -1))]]:
		var plan: Dictionary = pair[1]
		var counted := 0
		for row: Dictionary in (plan.get("categories", {}) as Dictionary).values():
			counted += int(row.get("count", 0))
		_check("%s: the %s profile splits every plan watch by category" % [label, pair[0]],
			counted == pair[2] and counted > 0 and plan.has("opening_ns") and plan.has("snapshots_ns"),
			"%d / %d" % [counted, pair[2]])
	_check(label + ": the weather profile covers each root snapshot",
		(weather.get("snapshots", {}) as Dictionary).size() == int(weather.get("plan_snapshots", -1)), str(weather.keys()))


## One table row: the kernel's two calls and its combined call agree, NativeStage agrees with the switch on and off
## (and counts an answer exactly when it owns the stage), and the answer is the expected verdict. `kernel` is the
## kernel queried; `helper`, when not null, the NativeStage asked through configuration_matches.
func _row(kernel: Object, helper: RefCounted, s: Object, kind: String, label: String, expected: bool) -> void:
	_kinds[kind] = true
	_rows += 1
	var weather: bool = kernel.weather_guard_matches(s)
	var configuration: bool = kernel.configuration_guard_matches(s)
	var two: bool = weather and configuration
	var one: bool = kernel.guards_match(s)
	if kernel.has_method("guards_match_leaf_refs"):
		var refs: bool = kernel.guards_match_leaf_refs(s)
		_check("%s [%s]: the leaf-reference call equals the combined call (%s / %s)" % [label, kind, refs, one], refs == one)
	_check("%s [%s]: the combined call equals the two calls (%s / %s %s)" % [label, kind, one, weather, configuration],
		one == two)
	_check("%s [%s]: the verdict is %s" % [label, kind, expected], two == expected)
	if not two:
		_refused_rows += 1
	if helper == null:
		return
	# NK-11i: the weather plan with frozen roots proved by identity, and with their snapshots, answer alike.
	helper.native_weather_frozen_enabled = false
	var snapshot_plan: bool = helper.configuration_matches(s)
	helper.native_weather_frozen_enabled = true
	var frozen_plan: bool = helper.configuration_matches(s)
	_check("%s [%s]: NativeStage answers alike with the frozen weather rule on and off (%s / %s)" % [label, kind,
		frozen_plan, snapshot_plan], frozen_plan == snapshot_plan)
	var owned: bool = helper.owns_stage(s)
	helper.native_guard_call_enabled = false
	var answers: int = helper.native_guard_call_answers
	var eligible: int = helper.native_guard_call_eligible
	var off: bool = helper.configuration_matches(s)
	_check("%s [%s]: the switch off makes no combined call" % [label, kind], helper.native_guard_call_answers == answers)
	helper.native_guard_call_enabled = true
	helper.native_guard_leaf_refs_enabled = false
	var plain: bool = helper.configuration_matches(s)
	helper.native_guard_leaf_refs_enabled = true
	var leaf_answers: int = helper.native_guard_leaf_refs_answers
	answers = helper.native_guard_call_answers
	var refusals: int = helper.native_guard_call_refusals
	var on: bool = helper.configuration_matches(s)
	_check("%s [%s]: NativeStage answers alike with leaf references on and off (%s / %s)" % [label, kind, on, plain],
		on == plain)
	_check("%s [%s]: an owned stage's check is answered through the leaf references" % [label, kind],
		helper.native_guard_leaf_refs_answers == leaf_answers + (1 if owned else 0))
	_check("%s [%s]: NativeStage answers alike with the switch on and off (%s / %s)" % [label, kind, on, off], on == off)
	_check("%s [%s]: an owned stage is answered by the combined call" % [label, kind],
		helper.native_guard_call_answers == answers + (1 if owned else 0)
		and helper.native_guard_call_refusals == refusals + (1 if owned and not one else 0))
	_check("%s [%s]: an owned stage's check is eligible with the switch on and off" % [label, kind],
		helper.native_guard_call_eligible == eligible + (3 if owned else 0))


## A row on a session's own installed helper and kernel.
func _srow(s: Node, kind: String, label: String, expected: bool) -> void:
	_row(s._native_stage._native, s._native_stage, s, kind, label, expected)


func _table(id: String, weather: String, freeze: bool) -> void:
	NativeConfiguration.freeze_guarded_configuration = freeze
	NativeWeather.freeze_weather_containers = freeze
	var s := _session(id, Flight.START_RUNWAY, weather)
	if s == null:
		NativeConfiguration.freeze_guarded_configuration = true
		NativeWeather.freeze_weather_containers = true
		return
	var label := "%s/%s/%s" % [id, weather, "frozen" if freeze else "writable"]
	s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.6}
	for i in 120:
		_tick(s)
	_check(label + ": the guards are shared", bool(s._native_stage._native.guards_shared()))
	_srow(s, "initial", label + " after 120 ticks", true)
	_profiles(s, label)
	if freeze:
		_frozen(s, label)
	else:
		_walk(s, label, s.aircraft, [], 0)
		_nested_model(s, label)
	_fields(s, s, NativeConfiguration.SESSION_FIELDS, "session_field", label)
	_fields(s, s.environment, NativeConfiguration.ENVIRONMENT_FIELDS, "environment_field", label)
	_fields(s, s.sim, NativeConfiguration.SIM_FIELDS, "sim_field", label)
	_fields(s, s.sim.model, NativeConfiguration.VEHICLE_FIELDS, "vehicle_field", label)
	_fields(s, s, NativeConfiguration.INSTALLATION_FIELDS, "installation_field", label)
	_installation_rows(s, label)
	_weather(s, label)
	_owner_rows(s, label)
	_srow(s, "restored", label + " after every restore", true)
	NativeConfiguration.freeze_guarded_configuration = true
	NativeWeather.freeze_weather_containers = true
	s.free()


func _changed(value: Variant) -> Variant:
	match typeof(value):
		TYPE_BOOL: return not value
		TYPE_INT: return value + 1
		TYPE_FLOAT: return value + 1.0
		TYPE_STRING: return value + "_changed"
		TYPE_CALLABLE: return func() -> void: pass
		TYPE_DICTIONARY:
			var changed: Dictionary = value.duplicate(true)
			changed["nk11_guard_probe"] = 1
			return changed
		TYPE_ARRAY:
			var changed: Array = value.duplicate(true)
			changed.append({})
			return changed
		TYPE_PACKED_FLOAT64_ARRAY:
			var changed: PackedFloat64Array = value.duplicate()
			if changed.is_empty(): changed.append(1.0)
			else: changed[0] += 1.0
			return changed
		TYPE_PACKED_INT64_ARRAY:
			var changed: PackedInt64Array = value.duplicate()
			if changed.is_empty(): changed.append(1)
			else: changed[0] += 1
			return changed
	return null


## Each named property of `provider` replaced by a changed value, then restored. The helper installed before the
## change answers it: a setter that prepares the stage again (soft_hull_contacts) installs a new helper, which then
## matches the changed value.
func _fields(s: Node, provider: Object, names: Array, kind: String, label: String) -> void:
	for name: String in names:
		var original: Variant = provider.get(name)
		var changed: Variant = _changed(original)
		if changed == null:
			_check("%s: a mutation exists for %s (%s)" % [label, name, type_string(typeof(original))], false)
			continue
		var helper: RefCounted = s._native_stage
		provider.set(name, changed)
		_row(helper._native, helper, s, kind, "%s changed %s" % [label, name], false)
		if s._native_stage != helper:
			_srow(s, "reprepared", "%s changed %s, the helper its setter prepared" % [label, name], true)
		provider.set(name, original)
		_srow(s, "restored", "%s restored %s" % [label, name], true)


## The live weather providers: each guarded value changed, nested spatial and thermal containers, signed zeros.
## NK-11i: frozen providers cannot be written in place; their rows replace each root by an equal writable copy instead.
func _weather(s: Node, label: String) -> void:
	var field: RefCounted = s._weather
	var frozen: bool = (field.get("_config") as Dictionary).is_read_only()
	_fields(s, field, NativeWeather.FIELD_VALUES, "weather_field", label + " weather")
	if frozen:
		_frozen_weather(s, field, label)
	var spatial: Variant = field.get("_spatial")
	if spatial != null:
		_fields(s, spatial, NativeWeather.SPATIAL_VALUES, "spatial_field", label + " spatial")
		if not frozen:
			_spatial_in_place(s, spatial.get("_config"), label)
		var thermal: Variant = spatial.get("_thermal_field")
		if thermal != null:
			_fields(s, thermal, NativeWeather.THERMAL_VALUES, "thermal_field", label + " thermal")
			var thermal_config: Dictionary = thermal.get("_config")
			if not frozen and not thermal_config.cells.is_empty():
				var radius: float = thermal_config.cells[0].radius_m
				thermal_config.cells[0].radius_m += 1.0
				_srow(s, "weather_nested", label + " nested thermal cell", false)
				thermal_config.cells[0].radius_m = radius
		_srow(s, "restored", label + " spatial restored", true)
	var mean: PackedFloat64Array = field.get("_mean_ned")
	var flipped := mean.duplicate()
	flipped[0] = _other_bits(flipped[0])
	field.set("_mean_ned", flipped)
	_srow(s, "weather_zero_sign", label + " weather mean sign", false)
	field.set("_mean_ned", mean)
	if not frozen:
		var field_config: Dictionary = field.get("_config")
		for key: Variant in field_config.keys():
			if typeof(field_config[key]) == TYPE_FLOAT:
				var old: float = field_config[key]
				field_config[key] = old + 0.5
				_srow(s, "weather_field", "%s weather config %s in place" % [label, str(key)], false)
				field_config[key] = old
				break
	_srow(s, "restored", label + " weather restored", true)


func _spatial_in_place(s: Node, spatial_config: Dictionary, label: String) -> void:
	var extent: float = spatial_config.domain.half_extent_north_m
	spatial_config.domain.half_extent_north_m += 1.0
	_srow(s, "weather_nested", label + " nested spatial domain", false)
	spatial_config.domain.half_extent_north_m = extent
	_srow(s, "restored", label + " nested spatial restored", true)
	var domain: Dictionary = spatial_config.domain
	spatial_config.domain = domain.duplicate(true)
	_srow(s, "weather_nested", label + " nested spatial domain replaced by an equal copy", not _holds_retained(domain))
	spatial_config.domain = domain
	var epoch: float = spatial_config.identity.epoch_offset_s
	spatial_config.identity.epoch_offset_s = _other_bits(epoch)
	_srow(s, "weather_zero_sign", label + " spatial epoch zero sign", false)
	spatial_config.identity.epoch_offset_s = epoch


## NK-11i: frozen providers. Every guarded container is read-only all the way down and proved by identity; each replaced
## by an equal writable copy refuses, and the original matches again.
func _frozen_weather(s: Node, field: RefCounted, label: String) -> void:
	var roots := [[field, "_config"], [field, "_atmosphere"]]
	var spatial: Variant = field.get("_spatial")
	if spatial != null:
		roots.append([spatial, "_config"])
		var thermal: Variant = spatial.get("_thermal_field")
		if thermal != null:
			roots.append([thermal, "_config"])
	var stats: Dictionary = s._native_stage._native.weather_frozen_stats()
	_check(label + ": the weather plan proves every frozen root by identity", int(stats.get("plan_frozen_roots", -1))
		== roots.size() and int(stats.get("available", -1)) == roots.size(), str(stats))
	for pair: Array in roots:
		var provider: Object = pair[0]
		var original: Variant = provider.get(pair[1])
		_check("%s: %s %s is read-only all the way down" % [label, provider.get_script().resource_path.get_file(),
			pair[1]], _deep_read_only(original))
		provider.set(pair[1], (original as Dictionary).duplicate(true))
		_srow(s, "weather_frozen_copy", "%s %s replaced by an equal writable copy" % [label, pair[1]], false)
		provider.set(pair[1], original)
		_srow(s, "restored", "%s %s restored" % [label, pair[1]], true)


func _deep_read_only(value: Variant) -> bool:
	if value is Dictionary:
		if not (value as Dictionary).is_read_only():
			return false
		for key: Variant in value:
			if not _deep_read_only(value[key]):
				return false
	elif value is Array:
		if not (value as Array).is_read_only():
			return false
		for item: Variant in value:
			if not _deep_read_only(item):
				return false
	return true


## A value with other bits: a zero of the other sign, or a zero for a nonzero value.
func _other_bits(value: float) -> float:
	return _negative_zero if atan2(value, -1.0) > 0.0 else 0.0


## Owners, scripts' owners, layout sizes and the weather guard's session and clock checks.
func _owner_rows(s: Node, label: String) -> void:
	var environment: RefCounted = s.environment
	s.environment = SimEnvironment.new()
	_srow(s, "owner", label + " environment replaced", false)
	s.environment = environment
	var field: RefCounted = s.environment.weather
	s.environment.weather = WeatherField.build(field.configuration()).field
	_srow(s, "owner", label + " weather provider replaced", false)
	s.environment.weather = field
	var turbulence: Callable = s.environment.turbulence
	s.environment.turbulence = func(_time: float) -> PackedFloat64Array: return PackedFloat64Array()
	_srow(s, "owner", label + " turbulence callback replaced", false)
	s.environment.turbulence = turbulence
	var model: RefCounted = s.sim.model
	s.sim.model = VehicleModel.new()
	_srow(s, "owner", label + " vehicle model replaced", false)
	s.sim.model = model
	_srow(s, "restored", label + " owners restored", true)
	for array_name: String in ["inputs", "aux", "continuous", "modes"]:
		var saved: Variant = s.sim.get(array_name)
		var grown: Variant = saved.duplicate()
		grown.append(0 if saved is PackedInt64Array else 0.0)
		s.sim.set(array_name, grown)
		_srow(s, "layout", "%s %s size changed" % [label, array_name], false)
		s.sim.set(array_name, saved)
	_srow(s, "restored", label + " layout restored", true)
	s._weather_pending_reset = true
	_srow(s, "pending", label + " pending weather reset", false)
	s._weather_pending_reset = false
	var index: int = s._turbulence_aux_index
	s._turbulence_aux_index = index + 1
	_srow(s, "turbulence_index", label + " turbulence index changed", false)
	s._turbulence_aux_index = index
	var dt: float = s.sim._fixed_dt
	s.sim._fixed_dt = dt * 2.0
	_srow(s, "dt", label + " fixed dt changed", false)
	s.sim._fixed_dt = dt
	_srow(s, "restored", label + " session checks restored", true)


func _nested_model(s: Node, label: String) -> void:
	var original: Dictionary = s.aircraft.model
	s.aircraft.model = original.duplicate(true)
	_srow(s, "container_copy", label + " model replaced by an equal copy", false)
	s.aircraft.model = original
	_srow(s, "restored", label + " model restored", true)


## NK-11f: the propeller disc and the lake's bank bounds written in place, through the session's own field or an
## alias: an element, a resize, an append, the disc's radius key; and replaced by an equal copy (another disc instance
## refuses by identity; equal bank bounds are the same bytes and match).
func _installation_rows(s: Node, label: String) -> void:
	var disc: Dictionary = s._prop_disc
	if not disc.is_empty():
		var hub: PackedFloat64Array = disc.hub
		var old: float = hub[0]
		s._prop_disc.hub[0] = old + 0.25
		_srow(s, "installation_inplace", label + " disc hub element written in place", false)
		s._prop_disc.hub[0] = old
		_srow(s, "restored", label + " disc hub restored", true)
		var alias: PackedFloat64Array = s._prop_disc.hub
		alias.resize(4)
		_srow(s, "installation_inplace", label + " disc hub resized through an alias", false)
		alias.resize(3)
		_srow(s, "restored", label + " disc hub size restored", true)
		alias.append(1.0)
		_srow(s, "installation_inplace", label + " disc hub appended through an alias", false)
		alias.resize(3)
		var radius: float = disc.radius
		s._prop_disc.radius = radius + 0.01
		_srow(s, "installation_inplace", label + " disc radius written in place", false)
		s._prop_disc.radius = radius
		s._prop_disc = disc.duplicate(true)
		_srow(s, "installation_inplace", label + " disc replaced by an equal copy", false)
		s._prop_disc = disc
		_srow(s, "restored", label + " disc restored", true)
	var bounds: PackedFloat64Array = s._lake_bank_bounds
	if not bounds.is_empty():
		var held: float = bounds[0]
		s._lake_bank_bounds[0] = held - 1.0
		_srow(s, "installation_inplace", label + " lake bank bound written in place", false)
		s._lake_bank_bounds[0] = held
		var alias: PackedFloat64Array = s._lake_bank_bounds
		alias.resize(5)
		_srow(s, "installation_inplace", label + " lake bank bounds resized through an alias", false)
		alias.resize(4)
		alias.append(0.0)
		_srow(s, "installation_inplace", label + " lake bank bounds appended through an alias", false)
		alias.resize(4)
		s._lake_bank_bounds = bounds.duplicate()
		_srow(s, "installation_inplace", label + " lake bank bounds replaced by an equal copy (same bytes)", true)
		s._lake_bank_bounds = bounds
		_srow(s, "restored", label + " lake bank bounds restored", true)


## NK-11f: a flight whose installation-bound disc or bank bounds are written in place refuses its next native tick: the
## guarded pre-step reports the changed configuration and the tick faults, so nothing flies on with the stale binding.
func _installation_ticks() -> void:
	var writes := {"disc hub element": _write_hub_element, "disc hub resize": _write_hub_resize,
		"disc radius": _write_disc_radius, "disc replaced": _write_disc_replaced,
		"lake bank element": _write_bank_element, "lake bank append": _write_bank_append}
	for name: String in writes:
		var s := _session("jensen-das-ugly-stik-60", Flight.START_AIRBORNE, "gusty")
		if s == null:
			continue
		s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.02, yaw = 0.0, throttle = 0.7}
		for i in 30:
			_tick(s)
		var flying: bool = s.sim.fault_reason.is_empty() and s.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE
		(writes[name] as Callable).call(s)
		_kinds["installation_tick"] = true
		_check("%s: 30 native ticks before the write" % name, flying, s.sim.fault_reason)
		_check("%s: the guard refuses the written configuration" % name, not s._native_stage.configuration_matches(s))
		var tick: int = s.sim.tick
		_tick(s)
		_check("%s: the next native tick is refused" % name, s.sim.tick == tick and not s.sim.fault_reason.is_empty() \
			and str(s.stage_backend_error).contains("native prepared configuration changed"),
			"%d %s / %s" % [s.sim.tick, s.sim.fault_reason, s.stage_backend_error])
		s.free()


func _write_hub_element(s: Node) -> void:
	s._prop_disc.hub[0] = s._prop_disc.hub[0] + 0.25


func _write_hub_resize(s: Node) -> void:
	var alias: PackedFloat64Array = s._prop_disc.hub
	alias.resize(4)


func _write_disc_radius(s: Node) -> void:
	s._prop_disc.radius = float(s._prop_disc.radius) + 0.01


func _write_disc_replaced(s: Node) -> void:
	s._prop_disc = (s._prop_disc as Dictionary).duplicate(true)


func _write_bank_element(s: Node) -> void:
	s._lake_bank_bounds[0] = s._lake_bank_bounds[0] - 1.0


func _write_bank_append(s: Node) -> void:
	var alias: PackedFloat64Array = s._lake_bank_bounds
	alias.append(0.0)


## NK-6p: frozen roots replaced by equal writable copies, packed leaves written through an alias and directly.
func _frozen(s: Node, label: String) -> void:
	_check(label + ": the aircraft is read-only", s.aircraft.is_read_only())
	var hull: Dictionary = s._hull_contact
	s._hull_contact = hull.duplicate(true)
	_srow(s, "frozen_copy", label + " hull contact replaced by an equal writable copy", false)
	s._hull_contact = hull
	var aircraft: Dictionary = s.aircraft
	s.aircraft = aircraft.duplicate(true)
	_srow(s, "frozen_copy", label + " aircraft replaced by an equal writable copy", false)
	s.aircraft = aircraft
	_srow(s, "restored", label + " frozen roots restored", true)
	for root_name: String in ["aircraft", "_hull_contact", "lake"]:
		var root: Dictionary = s.environment.lake if root_name == "lake" else s.get(root_name)
		var leaf := _first_packed(root)
		if leaf.is_empty():
			continue
		var alias: PackedFloat64Array = leaf[0][leaf[1]]
		var old: float = alias[0]
		alias[0] = old + 1.0
		_srow(s, "frozen_alias", "%s alias write into the %s's packed leaf" % [label, root_name], false)
		alias[0] = old
		_srow(s, "restored", "%s %s packed leaf restored" % [label, root_name], true)
		var size := alias.size()
		alias.resize(size + 1)
		_srow(s, "frozen_alias", "%s the %s's packed leaf resized through an alias" % [label, root_name], false)
		alias.resize(size)
		_srow(s, "restored", "%s %s packed leaf size restored" % [label, root_name], true)
		alias.append(old)
		_srow(s, "frozen_alias", "%s the %s's packed leaf appended to through an alias" % [label, root_name], false)
		alias.resize(size)
		var kept := alias.duplicate()
		alias.fill(old + 3.0)
		_srow(s, "frozen_alias", "%s the %s's packed leaf filled through an alias" % [label, root_name], false)
		for i in size:
			alias[i] = kept[i]
		_srow(s, "restored", "%s %s packed leaf refilled" % [label, root_name], true)
	var element := _first_packed(s.aircraft)
	if not element.is_empty():
		var held: float = (element[0][element[1]] as PackedFloat64Array)[0]
		element[0][element[1]][0] = held + 2.0
		_srow(s, "frozen_element", label + " direct element write under a read-only parent", false)
		element[0][element[1]][0] = held
		_srow(s, "restored", label + " element restored", true)


## [parent, key] of the first non-empty PackedFloat64Array found depth-first, or [].
func _first_packed(value: Variant) -> Array:
	if value is Dictionary:
		for key: Variant in value:
			var child: Variant = value[key]
			if child is PackedFloat64Array and not (child as PackedFloat64Array).is_empty():
				return [value, key]
			var found := _first_packed(child)
			if not found.is_empty():
				return found
	elif value is Array:
		for index: int in (value as Array).size():
			var child: Variant = value[index]
			if child is PackedFloat64Array and not (child as PackedFloat64Array).is_empty():
				return [value, index]
			var found := _first_packed(child)
			if not found.is_empty():
				return found
	return []


## test_native_guard_leaves: the first few leaves of each kind below depth 1, mutated in place and restored.
func _walk(s: Node, label: String, value: Variant, path: Array, depth: int) -> void:
	if depth > 12:
		return
	if value is Dictionary:
		var dict: Dictionary = value
		if depth >= 1 and _take("erase", label) and dict.size() > 1:
			var key: Variant = dict.keys()[dict.size() - 1]
			var saved: Variant = dict[key]
			dict.erase(key)
			_mutation(s, label, "erase", path + [key], func() -> void: dict[key] = saved)
		if depth >= 1 and _take("add", label):
			dict["nk11_probe"] = 1
			_mutation(s, label, "add", path + ["nk11_probe"], func() -> void: dict.erase("nk11_probe"))
		for key: Variant in dict.keys():
			_leaf(s, label, dict, key, path + [key], depth)
	elif value is Array:
		var array: Array = value
		for index: int in array.size():
			if array[index] is Dictionary or array[index] is Array:
				_walk(s, label, array[index], path + [index], depth + 1)
			elif (array[index] is float or array[index] is int) and _take("array", label):
				var saved: Variant = array[index]
				array[index] = saved + 1
				_mutation(s, label, "array", path + [index], func() -> void: array[index] = saved)


func _leaf(s: Node, label: String, dict: Dictionary, key: Variant, path: Array, depth: int) -> void:
	var saved: Variant = dict[key]
	if saved is Dictionary and depth >= 1 and _take("container_copy", label):
		dict[key] = (saved as Dictionary).duplicate(true)
		var retained := _holds_retained(saved)
		_srow(s, "container_copy", "%s an equal copy of %s" % [label, str(path)], not retained)
		dict[key] = saved
		_srow(s, "restored", "%s the original %s" % [label, str(path)], true)
	if saved is Dictionary or saved is Array:
		_walk(s, label, saved, path, depth + 1)
		return
	if depth < 1:
		return
	match typeof(saved):
		TYPE_FLOAT:
			if _take("float", label):
				dict[key] = saved + 0.5
				_mutation(s, label, "float", path, func() -> void: dict[key] = saved)
			if saved == 0.0 and _take("zero_sign", label):
				dict[key] = -saved
				_mutation(s, label, "zero_sign", path, func() -> void: dict[key] = saved)
			if _take("type", label):
				dict[key] = int(saved) if is_finite(saved) else 0
				_mutation(s, label, "type", path, func() -> void: dict[key] = saved)
		TYPE_INT:
			if _take("int", label):
				dict[key] = saved + 1
				_mutation(s, label, "int", path, func() -> void: dict[key] = saved)
		TYPE_BOOL:
			if _take("bool", label):
				dict[key] = not saved
				_mutation(s, label, "bool", path, func() -> void: dict[key] = saved)
		TYPE_STRING:
			if _take("string", label):
				dict[key] = saved + "x"
				_mutation(s, label, "string", path, func() -> void: dict[key] = saved)
		TYPE_PACKED_FLOAT64_ARRAY:
			var packed: PackedFloat64Array = saved
			if not packed.is_empty() and _take("packed", label):
				var changed: PackedFloat64Array = packed.duplicate()
				changed[changed.size() - 1] = changed[changed.size() - 1] + 1.0
				dict[key] = changed
				_mutation(s, label, "packed", path, func() -> void: dict[key] = saved)
			if not packed.is_empty() and _take("packed_inplace", label):
				var alias: PackedFloat64Array = dict[key]
				var old: float = alias[0]
				alias[0] = old + 1.0
				_mutation(s, label, "packed_inplace", path, func() -> void: alias[0] = old)
			var zero_at: int = packed.find(0.0)
			if zero_at >= 0 and _take("packed_zero_sign", label):
				var flipped: PackedFloat64Array = packed.duplicate()
				flipped[zero_at] = -flipped[zero_at]
				dict[key] = flipped
				_mutation(s, label, "packed_zero_sign", path, func() -> void: dict[key] = saved)


## Whether a value holds a leaf the guards' plan keeps a bitwise watch for: a ±0 float, a packed float array with a
## zero, a Callable. An equal copy of a container holding one is another instance at that watch: it refuses.
func _holds_retained(value: Variant) -> bool:
	if value is Dictionary:
		for item: Variant in (value as Dictionary).values():
			if _holds_retained(item):
				return true
		return false
	if value is Array:
		for item: Variant in value:
			if _holds_retained(item):
				return true
		return false
	match typeof(value):
		TYPE_FLOAT: return value == 0.0
		TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY: return value.find(0.0) >= 0
		TYPE_CALLABLE: return true
	return false


func _take(kind: String, label: String) -> bool:
	var count: int = int(_counts.get(kind + "|" + label, 0))
	if count >= 3:
		return false
	_counts[kind + "|" + label] = count + 1
	return true


func _mutation(s: Node, label: String, kind: String, path: Array, restore: Callable) -> void:
	_srow(s, kind, "%s %s %s" % [label, kind, str(path)], false)
	restore.call()
	_srow(s, "restored", "%s %s %s restored" % [label, kind, str(path)], true)


## A wrong owner, a stale helper, a freed session, and guards the kernel cannot share (prepared for different
## sessions, or one disarmed).
func _owners_and_pairs() -> void:
	var a := _session("jensen-das-ugly-stik-60", Flight.START_RUNWAY, "gusty")
	var b := _session("jensen-das-ugly-stik-60", Flight.START_RUNWAY, "gusty")
	if a == null or b == null:
		for s: Variant in [a, b]:
			if s != null:
				(s as Node).free()
		return
	var helper: RefCounted = a._native_stage
	var kernel: Object = helper._native
	_row(kernel, helper, b, "wrong_owner", "another session", false)
	var b_model: RefCounted = b.sim.model
	b.sim.model = a.sim.model
	_row(kernel, helper, b, "wrong_owner", "another session holding the installed model", false)
	b.sim.model = b_model
	_row(kernel, helper, a, "restored", "the owner after a wrong owner", true)
	# A reset prepares a new helper and detaches the old one. The old guards watch the same instances (the reset kept
	# the configuration), so they still match; the old helper no longer owns the stage and answers false.
	a.reset()
	_check("the reset installed a new helper", a._native_stage != helper and a._native_stage != null)
	_check("the replaced helper no longer owns the stage", not helper.owns_stage(a) and not helper.configuration_matches(a))
	_row(kernel, helper, a, "stale_helper", "the replaced helper's kernel after a reset", true)
	var aircraft: Dictionary = a.aircraft
	a.aircraft = aircraft.duplicate(true)
	_row(kernel, helper, a, "stale_helper", "the replaced helper's kernel after a reset, aircraft replaced", false)
	a.aircraft = aircraft
	_srow(a, "restored", "the new helper after a reset", true)
	# A helper whose session was freed.
	var c := _session("jensen-das-ugly-stik-60", Flight.START_RUNWAY, "gusty")
	if c != null:
		var orphan: RefCounted = c._native_stage
		c.free()
		_row(orphan._native, orphan, a, "freed_session", "a helper whose session was freed, asked about another", false)
	# One kernel, the weather guard prepared for session a and the configuration guard for session b: not shared.
	var k: Object = ClassDB.instantiate("OpenRCNativeKernel")
	_check("a fresh kernel's guards are not shared", not bool(k.guards_shared()))
	_row(k, null, a, "disarmed", "a kernel with no prepared guard", false)
	var a_helper: RefCounted = a._native_stage
	var b_helper: RefCounted = b._native_stage
	_check("the weather guard prepares for session a", k.prepare_weather_guard(a, a_helper._weather_identity).get("ok", false))
	_row(k, null, a, "disarmed", "only the weather guard prepared", false)
	_check("the configuration guard prepares for session b", _prepare_configuration(k, b, b_helper))
	_check("guards prepared for different sessions are not shared", not bool(k.guards_shared()))
	_row(k, null, a, "unshared", "weather for a, configuration for b, asked about a", false)
	_row(k, null, b, "unshared", "weather for a, configuration for b, asked about b", false)
	_check("the configuration guard prepares for session a", _prepare_configuration(k, a, a_helper))
	_check("guards prepared for one session are shared", bool(k.guards_shared()))
	_row(k, null, a, "restored", "both guards for a", true)
	_check("the weather guard prepares for session b", k.prepare_weather_guard(b, b_helper._weather_identity).get("ok", false))
	_check("weather for b and configuration for a are not shared", not bool(k.guards_shared()))
	_row(k, null, a, "unshared", "weather for b, configuration for a, asked about a", false)
	_row(k, null, b, "unshared", "weather for b, configuration for a, asked about b", false)
	# A refused preparation disarms its guard and the pair.
	_check("the weather guard prepares for session a again", k.prepare_weather_guard(a, a_helper._weather_identity).get("ok", false))
	_check("shared again", bool(k.guards_shared()))
	_check("a preparation for the wrong session is refused", not k.prepare_configuration_guard(b, a_helper._configuration_identity).get("ok", true))
	_check("a refused preparation unshares the guards", not bool(k.guards_shared()))
	_row(k, null, a, "disarmed", "the configuration guard disarmed by a refused preparation", false)
	a.free()
	b.free()


## The configuration guard checks the session's reference stage, which the installation replaced; restore it for the
## preparation as NativeStage.restore_configuration_guard does.
func _prepare_configuration(kernel: Object, s: Node, helper: RefCounted) -> bool:
	var installed: Callable = s.sim.model.stage
	s.sim.model.stage = helper._configuration_identity.reference_stage
	var result: Dictionary = kernel.prepare_configuration_guard(s, helper._configuration_identity)
	s.sim.model.stage = installed
	return result.get("ok", false)


## A replaced script: the kernel only (the session's own scripts can no longer answer).
func _scripts() -> void:
	for name: String in ["model", "simulation", "session"]:
		var s := _session("jensen-das-ugly-stik-60", Flight.START_RUNWAY, "gusty")
		if s == null:
			continue
		var kernel: Object = s._native_stage._native
		_row(kernel, null, s, "restored", "before the %s script is replaced" % name, true)
		match name:
			"model": s.sim.model.set_script(null)
			"simulation": s.sim.set_script(null)
			"session": s.set_script(null)
		_row(kernel, null, s, "script", "the %s script replaced" % name, false)
		s.free()


func _helicopter() -> void:
	var s: Node = HelicopterSession.new()
	s.input_enabled = false
	s.physics_enabled = false
	var ok: bool = s.setup_stage_backend(NativeStage.BACKEND_NATIVE) and s.setup() and s.set_field(_field) \
		and s.set_start_choice("airborne") and s.reset()
	if not ok or s._native_stage == null or not s._native_stage.is_installed():
		_check("the helicopter flies natively", false, str(s.stage_backend_status()))
		s.free()
		return
	var label := "helicopter"
	_check(label + ": the guards are shared", bool(s._native_stage._native.guards_shared()))
	_srow(s, "helicopter", label + " initial", true)
	for name: String in NativeConfiguration.HELICOPTER_SESSION_FIELDS:
		var original: Variant = s.get(name)
		var changed: Variant = _changed(original)
		if changed == null:
			continue
		s.set(name, changed)
		_srow(s, "helicopter", "%s changed %s" % [label, name], false)
		s.set(name, original)
		_srow(s, "restored", "%s restored %s" % [label, name], true)
	_fields(s, s.environment, NativeConfiguration.ENVIRONMENT_FIELDS, "helicopter", label)
	_fields(s, s.sim, NativeConfiguration.SIM_FIELDS, "helicopter", label)
	_fields(s, s.sim.model, NativeConfiguration.VEHICLE_FIELDS, "helicopter", label)
	_fields(s, s.environment.weather, NativeWeather.FIELD_VALUES, "helicopter", label + " weather")
	for i in 4:
		s.sim.step()
	_srow(s, "helicopter", label + " after four ticks", true)
	s.free()


## NK-11h: rows on a flight with the stock collision world. The guard's verdict is unchanged by the world (it is not a
## guard root); the scenery reach proof at the session's own state is given exactly while the installed world is frozen.
func _collision_world_rows() -> void:
	var built: Dictionary = CollisionSetup.build(_field)
	var s := _session("jensen-das-ugly-stik-60", Flight.START_AIRBORNE, "calm") if built.get("ok", false) else null
	if s == null:
		_check("a native flight with the stock collision world", false)
		return
	s.set_collision_world(built.world) # before the first tick: a new frozen copy, prepared again on the next query
	var label := "Ugly Stik with the stock world"
	var stage: RefCounted = s._native_stage
	_world_row(s, "world_frozen", label + " frozen", true)
	var bins: Dictionary = s._collision_world.bins
	var alias: PackedInt64Array = bins[bins.keys()[0]]
	alias.append(0)
	_world_row(s, "world_alias", label + " a bin written through an alias", true)
	alias.resize(alias.size() - 1)
	var frozen: Dictionary = s._collision_world
	s._collision_world = frozen.duplicate(true)
	_world_row(s, "world_writable", label + " replaced by an equal writable copy", false)
	_check(label + ": the writable copy was refused once", stage.reach_world_unfrozen == 1, str(stage.reach_world_unfrozen))
	_check(label + ": set_collision_world replaces it", s.set_collision_world(built.world))
	_world_row(s, "world_replaced", label + " replaced through set_collision_world", true)
	s.free()


## One world row: the guard's verdict is true and the scenery reach proof is given iff `proved`.
func _world_row(s: Node, kind: String, label: String, proved: bool) -> void:
	_srow(s, kind, label, true)
	s.native_contact_reach_stats(true)
	var state: PackedFloat64Array = s.sim.state
	var reach: int = s._native_contact_reach(state, state)
	var stats: Dictionary = s.native_contact_reach_stats(true)
	_check("%s [%s]: the scenery proof is %s" % [label, kind, "given" if proved else "refused"],
		((reach & Flight.REACH_SCENERY_CLEAR) != 0) == proved and int(stats.get("scenery_unprepared", 0)) == (0 if proved else 1),
		str(stats))


## Byte-identical flights with the switch on and off; the kernel's method rows show which calls were made.
func _pair(id: String, start: String, weather: String) -> void:
	var on := _session(id, start, weather)
	var off := _session(id, start, weather)
	if on == null or off == null:
		for s: Variant in [on, off]:
			if s != null:
				(s as Node).free()
		return
	var label := "%s/%s/%s" % [id, start, weather]
	off._native_stage.native_guard_call_enabled = false
	on._native_stage.reset_method_stats(true)
	off._native_stage.reset_method_stats(true)
	var holder := {tick = 0}
	for s: Node in [on, off]:
		s.read_raw = func() -> Dictionary:
			return {roll = 0.05 if holder.tick > 900 else 0.0, pitch = 0.25 if holder.tick > 480 else 0.0, yaw = 0.05,
				throttle = 1.0}
	var flown := 0
	var mismatched := 0
	var first := ""
	for i in TICKS:
		holder.tick = int(on.sim.tick)
		_tick(on)
		_tick(off)
		flown += 1
		if _snapshot(on) != _snapshot(off):
			mismatched += 1
			if first.is_empty():
				first = "tick %d: %s / %s" % [on.sim.tick, on.sim.fault_reason, off.sim.fault_reason]
		if not on.sim.fault_reason.is_empty() or not on.crash.is_empty() \
				or not off.sim.fault_reason.is_empty() or not off.crash.is_empty():
			break
	_check(label + ": byte-identical with the combined call on and off", mismatched == 0 and flown >= 600,
		"%d of %d %s" % [mismatched, flown, first])
	var stats_on: Dictionary = on._native_stage.method_stats()
	var stats_off: Dictionary = off._native_stage.method_stats()
	var combined := _calls(stats_on, "guards_match") + maxi(0, _calls(stats_on, "guards_match_leaf_refs"))
	var answers: int = on._native_stage.native_guard_call_answers
	_check(label + ": on, every check is one combined call", combined > 0 and combined == answers
		and on._native_stage.native_guard_call_eligible == answers
		and _calls(stats_on, "weather_guard_matches") == 0 and _calls(stats_on, "configuration_guard_matches") == 0
		and on._native_stage.native_guard_call_refusals == 0,
		"%d calls, %d answers" % [combined, answers])
	_check(label + ": off, the two calls run and the combined one never",
		_calls(stats_off, "guards_match") == 0 and _calls(stats_off, "guards_match_leaf_refs") <= 0
		and off._native_stage.native_guard_call_answers == 0
		and off._native_stage.native_guard_call_eligible == combined
		and _calls(stats_off, "weather_guard_matches") == combined
		and _calls(stats_off, "configuration_guard_matches") == combined,
		"%d / %d" % [_calls(stats_off, "weather_guard_matches"), _calls(stats_off, "configuration_guard_matches")])
	print("NK11_GUARD_CALL_FLIGHT %s family=%s ticks=%d combined_calls=%d" % [label, on._native_stage._family, flown,
		combined])
	on.free()
	off.free()


func _calls(stats: Dictionary, name: String) -> int:
	var names: PackedStringArray = stats.get("names", PackedStringArray())
	var index := names.find(name)
	var calls: PackedInt64Array = stats.get("calls", PackedInt64Array())
	return calls[index] if index >= 0 and index < calls.size() else -1


func _snapshot(s: Node) -> PackedByteArray:
	var sim: Node = s.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.continuous, sim.aux, sim.modes, sim.last_loads,
		sim.fault_reason, s.crash])


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)
