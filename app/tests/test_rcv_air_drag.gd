## RCV-54. Still-air drag on the ground vehicles, in both backends, and the top speed it allows.
extends SceneTree

const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Nitro := preload("res://physics/ground_vehicle/nitro_dynamics.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const RHO := 1.225

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL: ", label, "  ", detail)


func _flat(_north: float, _east: float) -> Dictionary:
	return {"height_m": 0.0, "normal_ned": PackedFloat64Array([0.0, 0.0, -1.0]), "mu": 0.85, "rolling": 1.0}


func _run() -> void:
	for id: String in ["mt8-bisonte", "monster-car-2", "sendero-318", "neve-360"]:
		var loaded := Data.load_vehicle(id)
		_check(id + " declares a drag area", loaded.ok and loaded.model.get("drag_area_m2", 0.0) > 0.0)
		if loaded.ok:
			_glide(id, loaded.model)
	_top_speeds()
	print("RCV air drag: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


## A vehicle thrown high above the road: the drag must equal the loss of momentum.
func _glide(id: String, model: Dictionary) -> void:
	var still := model.duplicate(true)
	still.erase("drag_area_m2")
	var state: PackedFloat64Array = Vehicle.initialize(model, _flat).state
	state[Vehicle.POS + 2] -= 20.0
	state[Vehicle.VEL] = 12.0
	state[Vehicle.VEL + 1] = 3.0
	var ends := []
	for backend in ["native", "gdscript_reference"]:
		if not Vehicle.set_backend_override_for_tests(backend):
			_check("reference backend is available", backend == "native")
			print("SKIP native: no library")
			continue
		var with_air := Vehicle.derivative(state, model, Vehicle.DEFAULT_CONTROLS, _flat)
		var without := Vehicle.derivative(state, still, Vehicle.DEFAULT_CONTROLS, _flat)
		var speed := sqrt(153.0)
		var expected: float = -0.5 * RHO * model.drag_area_m2 * speed
		var mass: float = model.sprung_mass_kg + 4.0 * model.unsprung_mass_kg
		var dx := with_air[Vehicle.VEL] - without[Vehicle.VEL]
		var dy := with_air[Vehicle.VEL + 1] - without[Vehicle.VEL + 1]
		_check("%s %s drag opposes the motion" % [id, backend], dx < 0.0 and dy < 0.0
			and absf(dx * mass / (expected * 12.0) - 1.0) < 0.10, "%f %f" % [dx * mass, expected * 12.0])
		var x := state.duplicate()
		for i in 240:
			x = Vehicle.step(x, model, Vehicle.DEFAULT_CONTROLS, 1.0 / 240.0, _flat)
		ends.append(x)
	Vehicle.set_backend_override_for_tests("")
	if ends.size() == 2:
		var worst := 0.0
		for i in ends[0].size():
			worst = maxf(worst, absf(ends[0][i] - ends[1][i]))
		_check(id + " native and reference glides agree", worst < 1.0e-9, str(worst))


func _top_speeds() -> void:
	# Nitro monster trucks of this class are sold as 45 mph (20 m/s) or a little over.
	var model: Dictionary = Data.load_vehicle("monster-car-2").model
	var x: PackedFloat64Array = Nitro.initialize(model, _flat).state
	var full := {"throttle": 1.0, "steering": 0.0, "brake": 0.0, "reverse": false}
	var before := 0.0
	for i in 240 * 20:
		if i == 240 * 18:
			before = x[Vehicle.VEL]
		x = Nitro.step(x, model, full, 1.0 / 240.0, _flat)
	_check("Monster Car 2 settles at the top speed of its class", x[Vehicle.VEL] > 17.0 and x[Vehicle.VEL] < 23.0
		and absf(x[Vehicle.VEL] - before) < 0.1, "%.2f m/s, %.2f two seconds before" % [x[Vehicle.VEL], before])
	print("RCV_TOP_SPEED monster-car-2 %.2f m/s" % x[Vehicle.VEL])
	for id: String in ["mt8-bisonte", "sendero-318", "neve-360"]:
		model = Data.load_vehicle(id).model
		var still := model.duplicate(true)
		still.erase("drag_area_m2")
		var speeds := []
		for car: Dictionary in [still, model]:
			x = Vehicle.initialize(car, _flat).state
			for i in 240 * 8:
				x = Vehicle.step(x, car, full, 1.0 / 240.0, _flat)
			speeds.append(x[Vehicle.VEL])
		_check(id + " loses speed to the air but keeps most of it", speeds[1] < speeds[0] and speeds[1] > 0.75 * speeds[0], str(speeds))
		print("RCV_TOP_SPEED %s %.2f m/s (%.2f without air)" % [id, speeds[1], speeds[0]])
