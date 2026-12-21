## FWU-36. Compare the installed point with datum and rigid hub at identical
## body states. Keep the propeller tables, hover law and shaft speed fixed.
extends "../native-kernel/oracle.gd"

const Prop := preload("res://physics/propulsion.gd")
const RHO := 1.225


func _checks() -> void:
	_report.format = "openrc-fwu-combustion-hub v1"
	var pending := ["p51d-mustang-120", "f4u-corsair-250", "big-gasser-123", "stik-glow-61fx-2t", AIRCRAFT]
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		var loaded := AircraftData.load_file(entry.data)
		if not loaded.ok:
			_failures.append(entry.id + " did not load")
			continue
		var prop: Dictionary = loaded.model.propulsion
		if Prop.source_kind(prop) != "glow_prop":
			continue
		pending.erase(entry.id)
		_report.sources[entry.data] = FileAccess.get_sha256(entry.data)
		if not _installation(entry.id, prop, loaded.model.start_speed):
			_failures.append(entry.id + " invalid hub sample or insensitive comparison")
	if not pending.is_empty():
		_failures.append("Missing installations " + str(pending))


func _installation(id: String, prop: Dictionary, speed: float) -> bool:
	var glow := Prop.is_glow(prop)
	var hub := glow or prop.has("hover_h_force")
	if not glow:
		var geometry := {}
		for key: String in ["diameter", "offset", "ct", "cp", "rotor_inertia", "cp_min", "axis", "normal_force", "pfactor_moment", "hover_h_force"]:
			if prop.has(key):
				geometry[key] = prop[key]
		if not _native.prepare_propeller(geometry).ok:
			return false
	var arm := M.v3(-prop.offset[0], prop.offset[1], -prop.offset[2])
	var velocity := M.v3(speed, -1.0, 2.0)
	var rpm := Prop.steady_rpm(0.8, M.dot(velocity, Prop.axis(prop)), prop, RHO)
	if not is_finite(rpm) or rpm <= Prop.STOPPED_RPM:
		return false
	var base := Prop.loads(velocity, rpm, prop, RHO)
	var peak := PackedFloat64Array([0, 0, 0, 0, 0, 0])
	for rates: PackedFloat64Array in [M.v3(0, 0, 0), M.v3(2, 0, 0), M.v3(-2, 0, 0),
			M.v3(0, 2, 0), M.v3(0, -2, 0), M.v3(0, 0, 2), M.v3(0, 0, -2)]:
		var s := RB.make_state(M.v3(0, 0, -100), velocity, M.q_identity(), rates)
		var expected := M.add(velocity, M.cross(rates, arm))
		var point := Prop.stage_air_velocity(s, {v_air = velocity}, prop)
		if not point.ok or point.velocity_body != (expected if hub else velocity):
			return false
		var loads := Prop.loads(expected, rpm, prop, RHO)
		for i in 6:
			var change := absf(loads[i] - base[i])
			if not is_finite(change) or (rates == M.v3(0, 0, 0) and change != 0.0):
				return false
			peak[i] = maxf(peak[i], change)
		if glow:
			continue # Annular blade loads are outside the native Ct/Cp component.
		for local in [false, true]:
			var flow := expected if local or hub else velocity
			var got: Dictionary = _native.propeller_component(s, velocity, RHO, rpm, local, PackedFloat64Array())
			if not got.ok:
				return false
			var input := [id, rates, local]
			_compare("velocity", flow, got.velocity, input)
			_compare("thrust_torque", Prop.thrust_torque(flow, rpm, prop, RHO), got.thrust_torque, input)
			_compare("loads", Prop.loads(flow, rpm, prop, RHO), got.loads, input)
			# Explicit datum is a control even when the hover law forces hub sampling.
			var control: Dictionary = _native.propeller_component(s, velocity, RHO, rpm, local, velocity)
			if not control.ok:
				return false
			_compare("explicit_datum", base, control.loads, input)
	_report.coverage[id] = {installed = "hub" if hub else "datum", blade = glow, rpm = rpm,
		speed_mps = speed, peak_abs_load_delta = Array(peak)}
	return peak[4] > 0.0 and peak[5] > 0.0
