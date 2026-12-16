# H14: the scalar tilted-shaft propulsion loads must equal the frozen vector oracle byte for byte.
extends SceneTree
const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Air := preload("res://physics/air_data.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const Reference := preload("res://tests/propulsion_reference.gd")
const M := preload("res://physics/math3d.gd")

const CASES_PER_AIRCRAFT := 5000


# H14's historical lookup intentionally differs beyond a final value below its floor.
# Keep this frozen vector oracle on the domain where the old and current laws agree;
# test_propeller_table_continuity.gd independently checks the changed continuation.
func _historical_lookup_domain(v: PackedFloat64Array, rpm: float, prop: Dictionary) -> bool:
	if rpm < Propulsion.STOPPED_RPM or Propulsion.source_kind(prop) == "turbine":
		return true
	var along: float = v[0] if not prop.has("axis") else M.dot(v, prop.axis)
	var j: float = maxf(along, 0.0) / (rpm / 60.0 * float(prop.diameter))
	for pair in [["ct", Propulsion.CT_FLOOR], ["cp", minf(Propulsion.CP_FLOOR, float(prop.get("cp_min", 0.0)))],
			["normal_force", 0.0], ["pfactor_moment", 0.0]]:
		var table: PackedFloat64Array = prop.get(pair[0], PackedFloat64Array())
		if not table.is_empty() and j > table[table.size() - 2] and table[table.size() - 1] < float(pair[1]):
			return false
	return true


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 51414
	var checks := 0
	var failures := 0
	var tilted := 0
	var tilted_crossflow := 0
	var still_air := 0
	var stopped := 0
	var changed_continuation := 0
	for id in Catalog.airplane_flyable_ids(): # TT-06: previews carry no data file
		var flight := Flight.new()
		flight.setup(Catalog.entry(id).data)
		root.add_child(flight)
		var prop: Dictionary = flight.aircraft.model.propulsion.duplicate()
		# Restore the frozen H14 normal-force table. BG-03 checks the blend separately.
		prop.erase("hover_h_force")
		# H14 freezes the historical Ct/Cp solver. The explicit glow annular law has
		# independent passivity and carrier/shaft fixtures in test_glow_flight_physics.
		if Propulsion.is_glow(prop):
			flight.free()
			continue
		var start_rpm: float = flight.start.rpm
		var has_axis := prop.has("axis")
		for sample in CASES_PER_AIRCRAFT:
			var v := PackedFloat64Array([rng.randf_range(-10.0, 45.0), rng.randf_range(-15.0, 15.0),
				rng.randf_range(-25.0, 25.0)])
			var rpm := rng.randf_range(0.0, 1.3) * start_rpm
			if sample % 7 == 0: # static run-up: no crossflow terms
				v = PackedFloat64Array([0.0, 0.0, 0.0])
				still_air += 1
			if sample % 11 == 0:
				rpm = rng.randf_range(0.0, 2.0) # either side of STOPPED_RPM (1 rpm)
			if rpm < Propulsion.STOPPED_RPM:
				stopped += 1
			var rho := Air.RHO_SEA_LEVEL * rng.randf_range(0.8, 1.05)
			if not _historical_lookup_domain(v, rpm, prop):
				changed_continuation += 1
				continue
			var expected: PackedFloat64Array = Reference.loads(v, rpm, prop, rho)
			var actual: PackedFloat64Array = Propulsion.loads(v, rpm, prop, rho)
			checks += 1
			if has_axis and rpm >= Propulsion.STOPPED_RPM:
				tilted += 1
				if v[1] != 0.0 or v[2] != 0.0:
					tilted_crossflow += 1
			if actual.to_byte_array() != expected.to_byte_array():
				failures += 1
				if failures <= 5:
					printerr("FAIL ", id, " sample ", sample, ": ", actual, " != ", expected)
		flight.free()
	# The comparison is not vacuous: a one-ulp change in a single component must be rejected.
	var one := PackedFloat64Array([1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
	var moved := one.duplicate()
	moved[5] = 6.000000000000001
	checks += 1
	if moved.to_byte_array() == one.to_byte_array():
		failures += 1
		printerr("FAIL comparator accepted a one-ulp change")
	if tilted_crossflow < 3000 or still_air < 2000 or stopped < 600:
		failures += 1
		printerr("FAIL coverage: %d tilted (%d with crossflow), %d still air, %d stopped"
			% [tilted, tilted_crossflow, still_air, stopped])
	print("H14 propulsion: %d byte-exact comparisons (%d tilted-shaft, %d with crossflow, %d still air, %d stopped); %d changed-continuation cases excluded, %d failed"
		% [checks, tilted, tilted_crossflow, still_air, stopped, changed_continuation, failures])
	quit(1 if failures else 0)
