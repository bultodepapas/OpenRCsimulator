# Static force and moment of the 5 m blimp against the angle of the airflow, for comparison with airship tunnel tests.
# Prints cross force / (q V^2/3) and moment about the center of buoyancy / (q V); a positive moment turns the nose
# further from the airflow (unstable). The ideal Munk moment lives in the C_A term, so it is added to the loads here.
# Run it through tools/godot/run_checked.py; see docs/research/rc-airship/akron-tunnel-data-2026-12-25.md.
extends SceneTree

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Data := preload("res://physics/airship/airship_data.gd")
const Dynamics := preload("res://physics/airship/airship_dynamics.gd")
const RHO := 1.225
const G := 9.80665


func _initialize() -> void:
	var loaded := Data.load_file("res://data/airships/rc-blimp-5m.json")
	if not loaded.ok:
		push_error("; ".join(loaded.errors))
		quit(1)
		return
	var model: Dictionary = Data.derive(loaded.data, RHO, G, 0.0).model
	var bare: Dictionary = model.duplicate(true)
	for fin: Dictionary in bare.fins:
		fin.area = 0.0
	# Trial only: the fin gain that the Akron tunnel data suggest (see akron_tail.py).
	var trial: Dictionary = model.duplicate(true)
	for fin: Dictionary in trial.fins:
		fin.lift_slope = float(fin.lift_slope) * 1.4 / float(fin.lift_slope_scale)
	# The candidate of fin-strength-trial-2026-12-25.md: slope from slender-body theory, plus vortex lift.
	var vortex: Dictionary = model.duplicate(true)
	for fin: Dictionary in vortex.fins:
		fin.lift_slope = float(fin.lift_slope) * 1.5 / float(fin.lift_slope_scale)
		fin.vortex_lift = 2.6
	print("volume %.3f m^3, center of buoyancy %s" % [model.envelope.volume, model.cb])
	for speed: float in [2.0, 6.0]:
		print("speed %.0f m/s | angle | yaw: force, moment | pitch: force, moment | yaw without fins: force, moment | yaw, fin scale 1.4 | yaw, scale 1.5 and vortex" % speed)
		for angle: float in [3.0, 6.0, 9.0, 12.0, 15.0, 18.0, 20.0, 30.0, 45.0, 60.0, 90.0]:
			var yaw := _coefficients(model, speed, angle, true)
			var pitch := _coefficients(model, speed, angle, false)
			var hull := _coefficients(bare, speed, angle, true)
			var tuned := _coefficients(trial, speed, angle, true)
			var candidate := _coefficients(vortex, speed, angle, true)
			print("%5.0f | %6.3f %7.4f | %6.3f %7.4f | %6.3f %7.4f | %6.3f %7.4f | %6.3f %7.4f" % [angle, yaw[0], yaw[1],
				pitch[0], pitch[1], hull[0], hull[1], tuned[0], tuned[1], candidate[0], candidate[1]])
	print("static_stability complete")
	quit()


func _coefficients(model: Dictionary, speed: float, angle_deg: float, yaw: bool) -> PackedFloat64Array:
	var angle := deg_to_rad(angle_deg)
	var u := speed * cos(angle)
	var c := speed * sin(angle)
	var v := PackedFloat64Array([u, c, 0.0]) if yaw else PackedFloat64Array([u, 0.0, c])
	var still := PackedFloat64Array([0.0, 0.0, 0.0])
	var body := RB.make_state(M.v3(0.0, 0.0, -50.0), v, PackedFloat64Array([1.0, 0.0, 0.0, 0.0]), still)
	var continuous := PackedFloat64Array()
	continuous.resize(Data.CONTINUOUS_SIZE)
	continuous[Data.SOC] = 1.0
	var volume: float = model.envelope.volume
	var loads: PackedFloat64Array = Dynamics.evaluate(model, body, continuous, PackedFloat64Array([0.0, 0.0, 0.0, 0.0]),
		still, Callable(), false).loads
	var buoyancy := RHO * volume * G
	var cb: PackedFloat64Array = model.cb
	var force := PackedFloat64Array([loads[0], loads[1], loads[2] + buoyancy])
	# The buoyancy moment about O leaves the loads with the force; what remains is aerodynamic.
	var aero := M.sub(loads.slice(3, 6), M.cross(cb, PackedFloat64Array([0.0, 0.0, -buoyancy])))
	var momentum := PackedFloat64Array([0.0, 0.0, 0.0])
	for i in 3:
		for k in 3:
			momentum[i] += float(model.m_a[6 * i + k]) * v[k]
	var moment := M.sub(M.sub(aero, M.cross(v, momentum)), M.cross(cb, force))
	var q := 0.5 * RHO * speed * speed
	if yaw:
		return PackedFloat64Array([-force[1] / (q * pow(volume, 2.0 / 3.0)), -moment[2] / (q * volume)])
	return PackedFloat64Array([-force[2] / (q * pow(volume, 2.0 / 3.0)), moment[1] / (q * volume)])
