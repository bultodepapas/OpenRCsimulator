## Same compression and closure rate through aircraft contact and truck tires.
extends SceneTree

const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const Ground := preload("res://physics/ground_contact.gd")
const Wheels := preload("res://physics/ground_wheels.gd")
const Course := preload("res://physics/ground_vehicle/airfield_course.gd")
const Field := preload("res://data/field_loader.gd")
const DT := 1.0 / 240.0

var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)


func _flat(_north: float, _east: float) -> Dictionary:
	return {"height_m": 0.0, "normal_ned": PackedFloat64Array([0.0, 0.0, -1.0]),
		"mu": 0.85, "rolling": 0.025, "surface_id": "asphalt"}


func _initialize() -> void:
	_surface_cases()
	for id in ["mt8-bisonte", "monster-car-2", "sendero-318", "neve-360"]:
		var loaded := Data.load_vehicle(id)
		_check(loaded.ok, "load " + id)
		if loaded.ok:
			_contact_cases(id, loaded.model)
	print("RCV touchdown: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _surface_cases() -> void:
	var course: Dictionary = Course.build(Field.load_from()).course
	var rows: PackedFloat64Array = course.surface_rects
	for point in [[9.0, 0.0, 0, "runway"], [8.99999, 0.0, 6, "helicopter-pad-surface"],
			[21.0, 50.0, 0, "runway"], [15.0, 100.0, 12, "rough"], [20001.0, 20001.0, 18, "outside"]]:
		var n: float = point[0]
		var e: float = point[1]
		_check(Ground.surface_at(rows, n, e) == point[2] and Wheels.surface_at(rows, n, e) == point[2]
			and Course.sample(course, n, e).surface_id == point[3], "field overlap and edges " + str(point))
	_check(Ground.surface_at(PackedFloat64Array(), -0.0, 0.0) == 0, "empty flat fixture")


func _contact_cases(id: String, model: Dictionary) -> void:
	var rest: PackedFloat64Array = Vehicle.initialize(model, _flat).state
	var weight: float = (model.sprung_mass_kg + 4.0 * model.unsprung_mass_kg) * 9.80665
	var sag: float = weight / (4.0 * model.tire_stiffness_n_per_m)
	var damping: float = model.tire_damping_n_s_per_m
	var gear := {"position": PackedFloat64Array([0.0, 0.0, 0.0]), "stiffness": model.tire_stiffness_n_per_m,
		"damping": damping, "damping_onset": sag * 0.5}
	# At one quarter sag, the damping parabola has reached 75 percent.
	for point in [[-0.1, 1.0, 0.0], [0.25, 1.0, weight / 16.0 + 0.75 * damping],
			[0.5, 1.0, weight / 8.0 + damping], [1.0, 0.0, weight / 4.0], [0.25, -1.0, 0.0]]:
		var x := rest.duplicate()
		x[2] += (point[0] - 1.0) * sag
		x[5] = point[1]
		var active := Vehicle.telemetry(x, model, _flat)
		var reference := Vehicle._evaluate(x, model, Vehicle._with_preload(model, Vehicle.DEFAULT_CONTROLS), _flat)
		var expected: float = point[2]
		_check(active.ok and reference.ok and absf(active.wheel_load_n[0] - expected) < 1.0e-9
			and absf(reference.wheel_load_n[0] - expected) < 1.0e-9, id + " normal load " + str(point))
		var aircraft := x.slice(0, 13)
		aircraft[2] = point[0] * sag
		var frame := Wheels.frame(aircraft, gear, 0.0, PackedFloat64Array())
		_check(absf(frame.normal_load - expected) < 1.0e-9, id + " equivalent aircraft wheel")
	var touchdown := rest.duplicate()
	touchdown[2] -= sag + 0.0001
	touchdown[5] = 1.0
	var u := Vehicle.DEFAULT_CONTROLS
	var plan := Vehicle.begin_tick(touchdown, model, u, DT, _flat)
	_check(plan.ok and plan.substeps > 1 and plan.substeps <= Vehicle.MAX_TOUCHDOWN_SUBSTEPS,
		id + " rapid approach refines the tick")
	touchdown[5] = -1.0
	_check(Vehicle.begin_tick(touchdown, model, u, DT, _flat).substeps == 1, id + " separating wheel")
	touchdown[5] = 0.0
	touchdown[Vehicle.TRAVEL_RATE] = -1.0
	_check(Vehicle.begin_tick(touchdown, model, u, DT, _flat).substeps > 1, id + " extending hub")
	touchdown[Vehicle.RATE] = 0.25
	touchdown[Vehicle.TRAVEL + 2] = 0.002
	var full := Vehicle._corner_geometry(touchdown, model, 0.17, 0.25, -0.15)
	var preview := Vehicle._corner_geometry(touchdown, model, 0.0, 0.0, 0.0, Vehicle.CornerDetail.HUBS)
	_check(preview.ok and preview.spin_axis_body.is_empty() and preview.hub_bias_body.is_empty()
		and preview.hub_position_body == full.hub_position_body and preview.hub_speed_body == full.hub_speed_body,
		id + " tire approach matches full hub motion without steering or bias calculations")
	_layers(id, rest, sag, model)
	_drop(id, rest, sag, model)


func _layers(id: String, rest: PackedFloat64Array, sag: float, model: Dictionary) -> void:
	var x := rest.duplicate()
	var u := Vehicle.DEFAULT_CONTROLS
	# The road beneath the chassis is level. Only the front hubs meet the ramp.
	var front: float = model.corner_x_m[0]
	var slope := func(n: float, e: float) -> Dictionary:
		var sample := _flat(n, e)
		if n > front - 0.1:
			sample.normal_ned = PackedFloat64Array([-0.6, 0.0, -0.8])
			sample.height_m = 0.75 * (n - front + 0.1)
		return sample
	x[2] -= sag + 0.075 + 0.25 * model.tire_radius_m + 0.0001
	x[3] = 1.0
	_check(Vehicle.begin_tick(x, model, u, DT, slope).substeps > 1, id + " ramp under front hubs")
	var bridge := func(n: float, e: float) -> Dictionary:
		var sample := _flat(n, e)
		sample.walls = [{"id": "deck", "driveable": true, "frame": PackedFloat64Array([0., 0., 1., 0.]),
			"north_min_m": -1.0, "north_max_m": 1.0, "east_min_m": -1.0, "east_max_m": 1.0,
			"bottom_up_m": 0.9, "top_up_m": 1.0, "mu": 0.8}]
		return sample
	x = rest.duplicate()
	x[2] -= sag + 1.0001
	x[5] = 1.0
	_check(Vehicle.begin_tick(x, model, u, DT, bridge).substeps > 1
		and Vehicle.begin_tick(x, model, u, DT, _flat).substeps == 1, id + " refine above the deck")


func _drop(id: String, rest: PackedFloat64Array, sag: float, model: Dictionary) -> void:
	# Compare the chassis 125 ms after release from 40 mm above level ground.
	var results: Array[PackedFloat64Array] = []
	for hz in [240, 480, 960]:
		var x := rest.duplicate()
		x[2] -= 0.04 + sag
		for i in int(hz * 0.125):
			x = Vehicle.step(x, model, Vehicle.DEFAULT_CONTROLS, 1.0 / hz, _flat)
			if x.is_empty():
				_check(false, id + " rejected drop step")
				return
		results.append(x)
	for coarse in results.slice(0, 2):
		_check(absf(coarse[2] - results[2][2]) < 0.00025 and absf(coarse[5] - results[2][5]) < 0.004,
			id + " drop agrees within 0.25 mm and 4 mm/s")
