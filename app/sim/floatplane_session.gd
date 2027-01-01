## Experimental Heron activity. The native kernel flies it with the float loads in its own stage (nk_floats.hpp);
## the GDScript reference stays selectable. Contact events always run here.
extends "res://sim/flight_session.gd"

const TwinFloats := preload("res://physics/twin_floats.gd")
const HeronGeometry := preload("res://aircraft/heron_110_geometry.gd")
const BoatSession := preload("res://sim/boat/session.gd")

var floats: TwinFloats
var _first_float_probe := 0
var _prepared_hull := PackedFloat64Array()
var _solid_probes := PackedFloat64Array()
var _contact_radius := INF
var _water_pose := PackedFloat64Array()


func prepare_floatplane(variant := "g30", backend := "gdscript_reference") -> bool:
	if variant not in ["g30", "n120", "e6s"] or floats != null:
		return false
	var loaded := LakeLoader.load_from()
	if not loaded.ok or not setup_stage_backend(backend):
		return false
	crash_auto_restart = false
	setup("res://data/floatplanes/heron_110_%s.json" % variant, "heron-110-" + variant)
	if not is_flyable(): return false
	var water: Dictionary = loaded.lake.duplicate(true)
	water.waves = []
	water.identity = LakeLoader.identity(water)
	if not set_lake_context(water): return false
	floats = TwinFloats.new()
	floats.prepare(HeronGeometry, aircraft.model.cg_le, BoatSession.native_evaluator())
	_prepared_hull = aircraft.model.crash_hull.duplicate()
	_solid_probes = _prepared_hull.duplicate()
	_solid_probes.append_array(floats.keels)
	_contact_radius = maxf(TwinFloats.RADIUS, _contact_probe_reach())
	for i in range(0, _solid_probes.size(), 3):
		_contact_radius = maxf(_contact_radius, M.norm(_solid_probes.slice(i, i + 3)))
	_first_float_probe = _contact_bindings.hull_probes.size()
	for i in range(0, floats.keels.size(), 3):
		_contact_bindings.hull_probes.append({
			id = "float_%03d" % (i / 3), point_index = _first_float_probe + i / 3,
			position = floats.keels.slice(i, i + 3), hull_label = "float",
			visual_section_id = "", visual_section_status = "unbound"})
	_water_pose = floats.equilibrium(aircraft.model.mass_kg, water, 110.0, 95.0, PI * 0.5)
	if _water_pose.size() != RB.SIZE: return false
	reset()
	return is_flyable() and sim.state == _water_pose


## What the native stage needs for _ground_evaluation and _ground_up. Empty until the floats are prepared: the setup
## before that runs on the reference, and the reset that launches the airplane selects the backend again.
func native_float_plan() -> Dictionary:
	if floats == null or not _lake.get("waves", [0]).is_empty(): return {}
	return {cells = floats.cells, keels = floats.keels, origin = floats.origin, half_track = floats.half_track}


## The kernel proves reach from the aircraft's own hull, which knows nothing of the floats below it.
func _native_contact_reach(_previous: PackedFloat64Array, _candidate: PackedFloat64Array) -> int:
	return 0


func set_lake_context(normalized_lake: Dictionary) -> bool:
	# Float trim, calm-plane entry and the airborne bound share this datum.
	if floats != null: return normalized_lake == _lake
	return super.set_lake_context(normalized_lake)


func _scenery_probes() -> PackedFloat64Array:
	return _solid_probes if floats != null else super._scenery_probes()


func _resolve_collision_step_with_lake(previous: PackedFloat64Array, candidate: PackedFloat64Array,
		next_tick: int, mass_at_fraction: Callable = Callable()) -> PackedFloat64Array:
	# Every rotated probe stays inside this sphere, and the datum moves
	# linearly during the sweep. Still test obstacles throughout the flight.
	if maxf(previous[2], candidate[2]) + _contact_radius < 0.0 and aircraft.model.crash_hull == _prepared_hull:
		_last_lake_event = null
		return _resolve_land_and_scenery(previous, candidate, next_tick, mass_at_fraction)
	return super._resolve_collision_step_with_lake(previous, candidate, next_tick, mass_at_fraction)


func touches_ground(s: PackedFloat64Array) -> bool:
	# The pre-tick guard tests solid ground only. Both ring distances can
	# shrink by at most the probe reach, and the validated bed deepens
	# monotonically with shoreline inset. Keep water entry on its own sweep.
	if floats != null and aircraft.get("ok", false) and aircraft.model.crash_hull == _prepared_hull \
			and SceneryCollision._state_is_valid(s):
		var reach := _contact_radius + LakeSurface.CONTACT_EPSILON_M
		var deepest := s[2] + reach
		if deepest < 0.0:
			return false
		var inset := LakeSurface.shore_distance_validated(_lake, s[0], s[1]) - reach
		if inset > 0.0 and LakeSurface._signed_polygon_distance(_lake.bank_ne_m, s[0], s[1]) > reach \
				and deepest < float(_lake.water_level_down_m) + LakeSurface._bed_depth(_lake.bed_profile, inset):
			return false
	return super.touches_ground(s)


func _flat_ground_hit_outside_lake(previous: PackedFloat64Array, candidate: PackedFloat64Array,
		next_tick: int) -> Dictionary:
	# The lake owns terrain throughout the bank. When the entire rotating
	# hull stays inside, every flat-ground crossing would be discarded.
	if floats != null and aircraft.model.crash_hull == _prepared_hull \
			and SceneryCollision._state_is_valid(previous) and SceneryCollision._state_is_valid(candidate):
		var travel := absf(candidate[0] - previous[0]) + absf(candidate[1] - previous[1])
		var reach := travel + _contact_radius + LakeSurface.CONTACT_EPSILON_M
		if LakeSurface._signed_polygon_distance(_lake.bank_ne_m, previous[0], previous[1]) > reach:
			return {impact = null, fraction = INF}
	return super._flat_ground_hit_outside_lake(previous, candidate, next_tick)


func reset(preserve_radio_readiness := false) -> void:
	super.reset(preserve_radio_readiness)
	if not _water_pose.is_empty(): sim.set_paused(true)


func _reset_airborne_candidate(release := PackedFloat64Array(), release_throttle := NAN, release_rpm := NAN,
		launch := ["airborne", "trimmed_airborne", ""], supplied_transaction: Dictionary = {}) -> Dictionary:
	if _water_pose.is_empty():
		return super._reset_airborne_candidate(release, release_throttle, release_rpm, launch, supplied_transaction)
	# Preserve the shared cruise trim. Only the launch has neutral controls.
	start = start.duplicate(true)
	start.state = _water_pose.duplicate()
	start.throttle = 0.0
	start.rpm = float(aircraft.model.propulsion.get("idle_rpm", 0.0))
	trims = {roll = 0.0, pitch = 0.0, yaw = 0.0}
	return super._reset_airborne_candidate(PackedFloat64Array(), NAN, NAN,
			["water", "floatplane", ""], supplied_transaction)


func _ground_evaluation(s: PackedFloat64Array, aux: PackedFloat64Array, values: PackedFloat64Array,
		stage_air: Dictionary = {}, properties: Dictionary = {}) -> Dictionary:
	if floats == null:
		return super._ground_evaluation(s, aux, values, stage_air, properties)
	# A float-only airframe has no tyre loads or wheel state. Skip surface
	# sampling and validation in the wheel solver on every flight stage.
	var ground: Dictionary
	if not soft_hull_contacts and _carried_load.is_empty() and aircraft.model.get("landing_gear", {}).is_empty():
		ground = {ok = true, loads = PackedFloat64Array(), derivative = PackedFloat64Array()}
	else:
		ground = super._ground_evaluation(s, aux, values, stage_air, properties)
		if not ground.ok: return ground
	# Calm air only. Additional equivalent drag areas of the two pontoons
	# and braces, evaluated at their center of pressure below the datum.
	var z := 0.31
	var u := s[3] + z*s[11]
	var v := s[4] - z*s[10]
	var scale := -0.5 * air_density(s)
	var fx := scale * 0.014 * absf(u)*u
	var fy := scale * 0.15 * absf(v)*v
	var drag := PackedFloat64Array([fx, fy, 0, -z*fy, z*fx, 0])
	if s[2] + TwinFloats.RADIUS >= float(_lake.water_level_down_m):
		var water := floats.water_loads(s, _lake, -float(_deflections(aux).rudder))
		if water.size() not in [0, 6]: return {ok = false}
		drag = _add_loads(drag, water)
	ground.loads = _add_loads(ground.loads, drag)
	return ground


func _ground_up(s: PackedFloat64Array) -> float:
	var up := super._ground_up(s)
	if floats == null or not is_finite(up): return up
	var blend := 1.0 if floats.over_open_water(s, _lake) else LakeSurface._blend_fraction(_lake, s[0], s[1])
	return lerpf(up, -float(_lake.water_level_down_m), blend)


func _water_support_impact(previous: PackedFloat64Array, candidate: PackedFloat64Array,
		next_tick: int, mass_at_fraction: Callable, limit: float) -> Dictionary:
	if floats == null: return {}
	var hit := floats.impact(previous, candidate, _lake)
	if not hit.get("ok", true): return {ok = false}
	if hit.is_empty() or hit.fraction >= limit - SceneryCollision.FRACTION_TIE: return {}
	var index: int = hit.index
	var binding: int = _first_float_probe + index
	if hit.rule == "float_overload":
		var probe := {index = binding, order = binding, kind = "hull", name = "float",
				body_point = floats.keels.slice(3 * index, 3 * index + 3)}
		var entry := {hit = true, fraction = hit.fraction, time_s = (next_tick - 1 + hit.fraction) * sim.dt()}
		var failure := {}
		var event := LakeCollision._event_at(_lake, previous, candidate, probe, entry, "water",
				0.0, 1.0, next_tick, sim.mass, sim.inertia, false, mass_at_fraction, failure, null, {})
		if event == null or not failure.is_empty(): return {ok = false}
		event.obstacle_kind = "hard_float_landing"
		event.soft_rule = hit.rule
		return {ok = true, impact = event, state = event.contact_state(), fraction = hit.fraction}
	var state := SceneryCollision.state_at_fraction(previous, candidate, hit.fraction)
	if state.is_empty(): return {ok = false}
	var impact := ImpactSnapshot.hull_point(state, next_tick, floats.keels, index, PackedFloat64Array(), "impact")
	impact.point_index = binding
	impact.component_name = "float"
	return {ok = true, impact = impact, state = state, fraction = hit.fraction}


func _impact_policy(impact: ImpactSnapshot.Snapshot) -> String:
	if impact.component_name == "float": return TwinFloats.LAW
	return super._impact_policy(impact)


func _configuration_for_weather(field: WeatherField, mix_owner := "") -> String:
	var base := super._configuration_for_weather(field, mix_owner)
	if floats == null: return base
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([base, TwinFloats.LAW, floats.cells, floats.keels, floats.native != null]))
	return digest.finish().hex_encode()


func trace_meta() -> Dictionary:
	var meta := super.trace_meta()
	if floats != null:
		meta.ground = "Club Lake calm water with stepped floats"
		meta.float_law = TwinFloats.LAW
		meta.float_backend = "native" if floats.native != null else "gdscript_reference"
	return meta
