extends SceneTree
## Sample the GP-06c reserve drops against the actual propeller disc and the
## authored hull. This tests the two stated flat-ground attitudes only; it is
## neither an RC gear-strength measurement nor proof for arbitrary attitudes.
const Data := preload("res://physics/aircraft_data.gd")
const Ground := preload("res://physics/ground_contact.gd")
const Hull := preload("res://physics/hull_contact.gd")
const RB := preload("res://physics/rigid_body.gd")
const RK := preload("res://physics/integrator.gd")
const M := preload("res://physics/math3d.gd")
const Sim := preload("res://sim/simulation.gd")
const Reserve := preload("res://tests/test_gear_reserve_energy.gd")

func _initialize() -> void:
	var loaded := Data.load_file("res://data/aircraft/extra_300_electric.json")
	if not loaded.ok:
		printerr("FAIL aircraft data: ", loaded.errors)
		quit(1)
		return
	var model: Dictionary = loaded.model
	var gear: Dictionary = model.landing_gear
	var hull: PackedFloat64Array = model.crash_hull
	var disc := Hull.prop_disc(model.propulsion)
	if disc.is_empty() or hull.is_empty():
		printerr("FAIL missing propeller disc or hull")
		quit(1)
		return
	var failures := 0
	for pitch: float in [0.0, Reserve.support_pitch(gear)]:
		var pose := M.q_from_euler(0.0, pitch, 0.0)
		var probe := RB.make_state(M.v3(0, 0, 0), M.v3(0, 0, 0), pose, M.v3(0, 0, 0))
		var lowest := -INF
		for depth: float in Ground.compressions(probe, gear):
			lowest = maxf(lowest, depth)
		var state := RB.make_state(M.v3(0, 0, -lowest), M.q_rotate(M.q_conj(pose), M.v3(0, 0, Reserve.RESERVE_SINK_MPS)), pose, M.v3(0, 0, 0))
		var mass: float = model.mass_kg
		var inertia: PackedFloat64Array = model.inertia
		var inverse := RB.inertia_inverse(inertia)
		var loads := func(s: PackedFloat64Array) -> PackedFloat64Array:
			var contact := Ground.loads(s, gear)
			var force := PackedFloat64Array([0.0, 0.0, 0.0])
			var moment := PackedFloat64Array([0.0, 0.0, 0.0])
			if not contact.is_empty():
				force = contact.slice(0, 3)
				moment = contact.slice(3, 6)
			return RB.derivative(s, mass, inertia, inverse, force, moment, Reserve.G / 3.0)
		var max_hull_depth := -INF
		var max_prop_depth := -INF
		var finite := true
		var dt := 1.0 / float(Reserve.HZ)
		for tick in roundi(Reserve.DURATION_S * Reserve.HZ) + 1:
			var orientation: PackedFloat64Array = state.slice(RB.ATT, RB.ATT + 4)
			for index in range(0, hull.size(), 3):
				var world_point := M.q_rotate(orientation, hull.slice(index, index + 3))
				max_hull_depth = maxf(max_hull_depth, state[RB.POS + 2] + world_point[2])
			max_prop_depth = maxf(max_prop_depth, float(Hull.prop_disc_depth(state, disc).depth))
			state = RK.rk4_step(state, dt, loads)
			if not Sim.state_is_valid(state):
				finite = false
				break
		var ok := finite and max_hull_depth < 0.0 and max_prop_depth < 0.0
		if not ok: failures += 1
		print(("ok   " if ok else "FAIL ") + "reserve-drop envelope pitch %.2f deg: hull clearance %.2f mm, disc clearance %.2f mm" % [rad_to_deg(pitch), -1000.0 * max_hull_depth, -1000.0 * max_prop_depth])
	print("Extra 300 gear envelope: 2 checks, %d failed" % failures)
	quit(0 if failures == 0 else 1)
