## FWU-10. Run once per project snapshot with the same engine. Compare the
## per-input lines byte for byte. Independent of solver and receipt identities.
extends SceneTree

const AircraftData := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Slipstream := preload("res://physics/slipstream.gd")
const SAMPLES := 128


func _exercise(model: Dictionary) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var rng := RandomNumberGenerator.new()
	rng.seed = 221010
	for i in SAMPLES:
		var alpha := rng.randf_range(-PI, PI) if i % 3 == 0 else rng.randf_range(-0.4, 0.4)
		var velocity := M.v3(24*cos(alpha), rng.randf_range(-2.0, 2.0), 24*sin(alpha))
		var rates := M.v3(rng.randf_range(-2.0, 2.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		if i < 2:
			velocity = M.v3(0, 0, 0)
			rates = M.v3(0, 0, 0)
		var state := RB.make_state(M.v3(0, 0, -0.25), velocity, M.q_identity(), rates)
		var air := Air.compute(state, M.v3(0, 0, 0))
		var d := {aileron_left = rng.randf_range(-0.2, 0.2), aileron_right = rng.randf_range(-0.2, 0.2),
			elevator = rng.randf_range(-0.24, 0.24), rudder = rng.randf_range(-0.15, 0.15)}
		if i % 2 and not model.get("flaps", {}).is_empty():
			d.flap = 0.43
		var ground := 0.0 if i & 2 else NAN
		var wake := rng.randf_range(-4.0, 4.0) if i & 4 and model.surfaces.has("horizontal") else NAN
		var loads := Aero.loads(state, air, d, model, Air.RHO_SEA_LEVEL, wake, ground)
		var wash := Slipstream.stage_loads(state, air, d, model, 7500.0, Air.RHO_SEA_LEVEL, wake,
			PackedFloat64Array(), 1, PackedFloat64Array([12.0, 0.6]))
		var rows := Aero.wing_strip_loads(state, air, d, model, Air.RHO_SEA_LEVEL, wake, ground)
		var values := PackedFloat64Array([Aero.wing_lift_coefficient(state, air, d, model, ground),
			Aero.wing_wake_velocity(state, air, d, model, ground)])
		values.append_array(loads)
		values.append_array(wash)
		for row: Dictionary in rows:
			values.append_array(PackedFloat64Array([row.alpha_geometric_rad, row.alpha_effective_rad,
				row.stall_weight, row.cl, row.cd, row.lift_velocity_mps, row.section_pitch_couple_nm]))
			values.append_array(row.force_body_n)
			values.append_array(row.moment_body_nm)
		if rows.is_empty() or not Aero._spatial_finite(values, 14 + 13 * rows.size()):
			printerr("invalid sample ", i)
			return ""
		digest.update(values.to_byte_array())
	return digest.finish().hex_encode()


func _initialize() -> void:
	var count := 0
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		for battery: String in Catalog.BATTERY_MODES:
			if not Catalog.has_battery_mode(entry.id, battery):
				continue
			var path := Catalog.data_for(entry.id, battery)
			var data := AircraftData.load_file(path)
			var fingerprint := _exercise(data.model) if data.ok else ""
			if fingerprint.is_empty():
				printerr("FAIL ", path)
				quit(1)
				return
			print("FWU-10 ", entry.id, " ", battery, " ", FileAccess.get_sha256(path), " ", fingerprint)
			count += 1
	print("FWU-10 evaluated ", count, " inputs x ", SAMPLES, " states")
	quit(0 if count > 0 else 1)
