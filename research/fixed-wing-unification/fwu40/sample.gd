## FWU-40 spanwise-drag-v1. Replay installed section solves offline.
## The reference local and global laws and the production blend are untouched.
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Air := preload("res://physics/air_data.gd")
const Aero := preload("res://physics/aero.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Trim := preload("res://physics/trim.gd")
const Lateral := preload("res://tests/test_lateral_regime_consistency.gd")
const RHO := Lateral.RHO
const ZERO := [0.0, 0.0, 0.0]
const LABELS := ["oracle", "local", "profile", "total"]
const COMPONENTS := {CYb = 1, Clb = 3, Cnb = 5}

var probe := Lateral.new()
var strips: FileAccess
var report: FileAccess
var count := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures <= 10:
			printerr("FAIL ", label)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or DirAccess.dir_exists_absolute(args[0]) \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		printerr("Pass a new absolute directory for samples and derivatives.")
		probe.free()
		quit(2)
		return
	strips = FileAccess.open(args[0].path_join("strips.bin"), FileAccess.WRITE)
	report = FileAccess.open(args[0].path_join("derivatives.csv"), FileAccess.WRITE)
	if strips == null or report == null:
		probe.free()
		quit(2)
		return
	strips.store_32(0x46575540)
	strips.store_32(0)
	report.store_line("aircraft,step_deg,law,CYb,Clb,Cnb")
	var seen := []
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		var loaded := AD.load_file(entry.data)
		_check(loaded.ok, entry.id + " load")
		if loaded.ok:
			_sample(entry.id, loaded.model)
			seen.append(entry.id)
	for id: String in Lateral.EXCEPTIONS:
		_check(id in seen, id + " missing")
	_check("jensen-das-ugly-stik-60" in seen, "reference missing")
	_check(count > 0 and strips.get_position() == 8 + 37*8*count, "receipt size")
	strips.seek(4)
	strips.store_32(count)
	strips.close()
	report.close()
	probe.free()
	print("FWU-40 ", seen.size(), " airplanes, ", count, " strips, ", failures, " failures")
	quit(int(failures > 0))


func _sample(id: String, m: Dictionary) -> void:
	var speed: float = m.start_speed
	var trim := Trim.solve("level", speed, m, Lateral.G, m.controls.throw_rad)
	_check(trim.ok, id + " trim")
	if not trim.ok:
		return
	var d := {elevator = trim.elevator, aileron_right = 0.0, aileron_left = 0.0, rudder = 0.0}
	var q_s: float = 0.5 * RHO * speed * speed * m.reference.S
	var coarse := {}
	for step: float in [Lateral.BETA_STEP_DEG, 0.5 * Lateral.BETA_STEP_DEG]:
		var h := deg_to_rad(step)
		var positive := _loads(m, probe._state(speed, trim.alpha, h, 0.0), d)
		var negative := _loads(m, probe._state(speed, trim.alpha, -h, 0.0), d)
		for j in LABELS.size():
			var values := PackedStringArray([id, str(step), LABELS[j]])
			for quantity: String in COMPONENTS:
				var k: int = COMPONENTS[quantity]
				var scale: float = 2.0*h*q_s * (1.0 if k == 1 else m.reference.b)
				var slope: float = (positive[j][k] - negative[j][k]) / scale
				var oracle: float = (positive[0][k] - negative[0][k]) / scale
				var tolerance := maxf(Lateral.FLOORS[quantity], Lateral.BANDS[quantity]*absf(oracle))
				var exception: bool = j == 1 and quantity in Lateral.EXCEPTIONS.get(id, {})
				var key: String = id + " " + LABELS[j] + " " + quantity
				_check(is_finite(slope) and (absf(slope-oracle) > tolerance) == exception, key)
				if coarse.has(key):
					_check(absf(slope-coarse[key]) < 0.0001, key + " step sensitivity")
				else:
					coarse[key] = slope
				values.append(String.num(slope, 12))
			report.store_csv_line(values)
	var axial := _loads(m, probe._state(speed, trim.alpha, 0.0, 0.0), d)
	_check(axial[1] == axial[2] and axial[1] == axial[3], id + " zero span flow")
	# Nonzero angular rates make the local span velocities depend on height and sweep.
	for sign_rate: float in [-1, 1]:
		d.aileron_right = 0.1 * sign_rate
		d.aileron_left = -d.aileron_right
		for alpha: float in [trim.alpha, 0.3, 0.8, -0.8]:
			var s: PackedFloat64Array = probe._state(speed, alpha, 0.2, 1.5*sign_rate)
			s[11] = -0.3 * sign_rate
			s[12] = 0.75 * sign_rate
			_loads(m, s, d)
	var span := PackedFloat64Array([0, 0, -100, 0, speed, 0, 1, 0, 0, 0, 0, 0, 0])
	var degenerate := _loads(m, span, d)
	_check(degenerate[1] == degenerate[2] and degenerate[1] == degenerate[3], id + " zero section speed")


func _loads(m: Dictionary, s: PackedFloat64Array, d: Dictionary) -> Array:
	var air := Air.compute(s, PackedFloat64Array(ZERO), RHO)
	var rows := []
	var base := Aero._local_loads(s, air, d, m, RHO, NAN, rows)
	var result := [Aero._global_loads(s, air, d, m, RHO), base, base.duplicate(), base.duplicate()]
	var arp: PackedFloat64Array = m.reference.arp_le
	var cg: PackedFloat64Array = m.cg_le
	var wing: Dictionary = m.surfaces.get("tailless", {})
	var twist: PackedFloat64Array = m.surfaces.get("station_incidence", PackedFloat64Array())
	_check(rows.size() == m.envelope.station_ys.size(), "strip diagnostics")
	for i in rows.size():
		var row: Dictionary = rows[i]
		var x: float = cg[0] - (arp[0] if wing.is_empty() else wing.station_x[i])
		var y: float = arp[1] - cg[1] + row.y_m
		var z: float = cg[2] - arp[2]
		var area: float = m.reference.S / rows.size()
		var control: float = d.aileron_right if row.y_m > 0.0 else d.aileron_left
		var gain: float = m.surfaces.wing_aileron_effectiveness
		var coverage := 1.0
		if not wing.is_empty():
			control += d.elevator
			gain = wing.tau
			coverage = wing.elevon_coverage[i]
		var receipt := PackedFloat64Array([x, y, z, area, m.envelope.station_chords[i],
			0.0 if twist.is_empty() else twist[i], gain, coverage])
		receipt.append_array(air.v_air)
		receipt.append_array(s.slice(10, 13))
		receipt.append_array(PackedFloat64Array([control, RHO, m.aero.CD0, row.cl, row.cd,
			row.stall_weight, row.section_pitch_couple_nm, row.alpha_geometric_rad]))
		receipt.append_array(row.force_body_n)
		receipt.append_array(row.moment_body_nm)
		var vy: float = air.v_air[1] + (s[12]*x - s[10]*z)
		var scale: float = -0.5 * RHO * row.plane_speed_mps * area
		for j in [2, 3]:
			var cd: float = minf(m.aero.CD0, row.cd) if j == 2 else row.cd
			var fy: float = scale * cd * (1.0 - row.stall_weight) * vy
			var mx: float = y * row.force_body_n[2] - z * fy
			var mz: float = x * fy - y * row.force_body_n[0]
			receipt.append_array(PackedFloat64Array([fy, mx, mz]))
			result[j][1] += fy
			result[j][3] -= z * fy
			result[j][5] += x * fy
		var shift: float = m.surfaces.get("wing_separated_force_offset", 0.0) * row.stall_weight
		if shift != 0.0:
			var vx: float = air.v_air[0] + (s[11]*z - s[12]*y)
			var vz: float = air.v_air[2] + (s[10]*y - s[11]*x)
			shift *= Aero._separated_offset_fraction(atan2(vz, vx))
		receipt.append_array(PackedFloat64Array([m.surfaces.get("wing_cm_ac", 0.0),
			shift, wing.get("moment_per_rad", 0.0)]))
		strips.store_buffer(receipt.to_byte_array())
		count += 1
	return result
