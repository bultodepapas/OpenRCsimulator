## FWU-10. Compare actual strip diagnostics, the wake driver and the blend selector.
extends SceneTree

const AircraftData := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const P51 := "p51d-mustang-120"
const WING := "moonrunner-x99"

var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _same(actual: float, expected: float, label: String) -> void:
	_check(is_finite(actual) and PackedFloat64Array([actual]).to_byte_array() ==
		PackedFloat64Array([expected]).to_byte_array(), label + " got %s expected %s" % [actual, expected])


func _initialize() -> void:
	for id: String in [Catalog.DEFAULT_ID, P51, WING]:
		var model: Dictionary = AircraftData.load_file(Catalog.entry(id).data).model
		_check_wake(id, model)
		_check_selector(id, model.duplicate(true))
		if id != WING:
			_check_tail(id, model)
	print("FWU-10 strip evaluators: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _check_wake(id: String, model: Dictionary) -> void:
	var d := {aileron_left = 0.17, aileron_right = -0.11, elevator = 0.08, rudder = -0.03}
	for flap: float in ([0.0, 0.47] if id == P51 else [0.0]):
		d.flap = flap
		for alpha: float in [-PI, -0.38, -0.16, 0.0, 0.18, 0.33, PI/2, PI, NAN]:
			var flow := M.v3(0, 0, 0) if is_nan(alpha) else M.v3(21*cos(alpha), 0.2, 21*sin(alpha))
			var rates := M.v3(0, 0, 0) if is_nan(alpha) else M.v3(0.7, -0.21, 0.13)
			var state := RB.make_state(M.v3(0, 0, -0.25), flow, M.q_identity(), rates)
			var air := Air.compute(state, M.v3(0, 0, 0))
			for ground: float in [NAN, 0.0]:
				var label := "%s flap=%s alpha=%s ground=%s" % [id, flap, "still" if is_nan(alpha) else str(alpha), ground]
				var rows := Aero.wing_strip_loads(state, air, d, model, 1.225, NAN, ground)
				_check(rows.size() == model.envelope.station_ys.size() and not rows.is_empty(), label)
				var coefficient := 0.0
				var velocity := 0.0
				for row: Dictionary in rows:
					coefficient += float(row.cl) / rows.size()
					velocity += float(row.lift_velocity_mps) / rows.size()
				_same(Aero.wing_lift_coefficient(state, air, d, model, ground), coefficient, label + " CL")
				_same(Aero.wing_wake_velocity(state, air, d, model, ground), velocity, label + " Vp*CL")


# Make just one station control the blend, well away from the saturated endpoints.
# This exercises every station on both sides of the wing, including swept elevons.
func _check_selector(id: String, model: Dictionary) -> void:
	var state := RB.make_state(M.v3(0, 0, -10), M.v3(23, 0, 0.24), M.q_identity(), M.v3(0.15, 0.23, -0.13))
	var air := Air.compute(state, M.v3(0, 0, 0))
	var d := {aileron_left = 0.021, aileron_right = -0.013, elevator = 0.017, rudder = 0.0}
	var limit: float = model.surfaces.attached_limit
	var twist := PackedFloat64Array()
	twist.resize(model.envelope.station_ys.size())
	model.surfaces.station_incidence = twist
	var neutral := Aero.wing_strip_loads(state, air, d, model, 1.225, 0.0)
	_same(Aero.local_flow_weight(state, air, d, model, 0.0), 0.0, id + " attached control")
	var saw_flap := false
	for i in twist.size():
		for direction: float in [-1.0, 1.0]:
			var edge: float = model.envelope.a1 if direction > 0.0 else model.envelope.n1
			twist[i] = direction * (limit + 0.37 * (edge - limit)) - neutral[i].alpha_geometric_rad
			model.surfaces.station_incidence = twist
			var rows := Aero.wing_strip_loads(state, air, d, model, 1.225, 0.0)
			var angle: float = rows[i].alpha_geometric_rad
			var x := (absf(angle) - limit) / (edge - limit)
			var label := "%s strip %d sign %s" % [id, i, direction]
			_check(direction * angle > 0.0 and x > 0.0 and x < 1.0, label + " interior")
			var expected := x * x * (3.0 - 2.0 * x)
			_same(Aero.local_flow_weight(state, air, d, model, 0.0), expected, label)
			if id == P51:
				# loads() selects on the clean wing, then adds the local flap increment.
				var deployed := d.duplicate()
				deployed.flap = 0.47
				var flapped := Aero.wing_strip_loads(state, air, deployed, model, 1.225, 0.0)
				saw_flap = saw_flap or flapped[i].alpha_geometric_rad != angle
				_same(Aero.local_flow_weight(state, air, deployed, model, 0.0), expected, label + " deployed")
				var global := Aero._global_loads(state, air, d, model, 1.225, 0.0)
				var local := Aero._local_loads(state, air, d, model, 1.225, 0.0)
				var combined := Aero._local_loads(state, air, deployed, model, 1.225, 0.0)
				for axis in 6:
					combined[axis] += (1.0 - expected) * (global[axis] - local[axis])
				_check(Aero.loads(state, air, deployed, model, 1.225, 0.0).to_byte_array() ==
					combined.to_byte_array(), label + " clean blend plus local flap increment")
			twist[i] = 0.0
	if id == P51:
		_check(saw_flap, id + " flap must actually shift a force-producing strip")


# With wings level, drive only the free tail into the blend via a held wake.
func _check_tail(id: String, model: Dictionary) -> void:
	var state := RB.make_state(M.v3(0, 0, -10), M.v3(23, 0, 0), M.q_identity(), M.v3(0, 0, 0))
	var air := Air.compute(state, M.v3(0, 0, 0))
	var d := {aileron_left = 0.0, aileron_right = 0.0, elevator = 0.037, rudder = 0.0}
	var tail: Dictionary = model.surfaces.horizontal
	var limit: float = model.surfaces.attached_limit
	var span: float = model.surfaces.tail_local_limit - limit
	for direction: float in [-1.0, 1.0]:
		var offset: float = tail.elevator_tau * d.elevator + tail.free_incidence
		var wake: float = 23.0 * tan(offset + direction * (limit + 0.5 * span)) / tail.downwash_per_cl
		var angle := wrapf(-M.atan2_(tail.downwash_per_cl * wake, 23.0)
			+ tail.elevator_tau * d.elevator + tail.free_incidence, -PI, PI)
		var camber: float = tail.get("elevator_camber_gain", 0.0) * d.elevator
		var domain := maxf(absf(angle), absf(wrapf(angle - camber, -PI, PI))) if camber != 0.0 else absf(angle)
		var x := (domain - limit) / span
		_check(x > 0.0 and x < 1.0, id + " tail interior")
		_same(Aero.local_flow_weight(state, air, d, model, wake), x * x * (3.0 - 2.0 * x), id + " held wake")
