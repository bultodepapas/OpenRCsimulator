## Inspect the four-contact approximation against real, moving rocker poses.
## Distances use the unloaded roller radius, excluding the thickness of the shoe.
extends SceneTree

const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Rig := preload("res://vehicles/ground/neve_360_model.gd")
const Frames := preload("res://render/frames.gd")
const DT := 1.0 / 240.0
const DRIVER := {"throttle": 0.19, "steering": 0.0, "reverse": false, "brake": 0.0, "armed": true}

var obstacle := ""
var slope := 0.0
var cross_slope := 0.0
var model: Dictionary
var rig: Dictionary
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func road(n: float, e: float) -> Dictionary:
	var h := n * slope + e * cross_slope
	var dn := slope
	var de := cross_slope
	var offset := n - 0.22
	if obstacle == "ridge":
		offset -= 0.5 * e
	if obstacle == "slot":
		if absf(offset) < 0.015:
			h -= 0.025
	elif obstacle == "ridge" or (obstacle == "block" and e < 0.0):
		# A rounded 8 mm high obstacle, with a 30 mm approach on each face.
		var side := absf(offset) - 0.015
		h += 0.004 * (1.0 + cos(PI * clampf(side / 0.03, 0.0, 1.0)))
		if side > 0.0 and side < 0.03:
			dn = -signf(offset) * (0.004 * PI / 0.03) * sin(PI * side / 0.03)
			if obstacle == "ridge":
				de = -0.5 * dn
	var inv := 1.0 / sqrt(1.0 + dn * dn + de * de)
	return {"height_m": h, "normal_ned": PackedFloat64Array([-dn * inv, -de * inv, -inv]),
		"mu": 0.82, "rolling": 1.0, "surface_id": "rc_dirt"}


func _run() -> void:
	model = Data.load_vehicle("neve-360").model
	rig = Rig.build()
	if not rig.ok:
		quit(1)
		return
	root.add_child(rig.root)
	var native := {}
	for backend in [Vehicle.BACKEND_NATIVE, Vehicle.BACKEND_GDSCRIPT_REFERENCE]:
		if not Vehicle.set_backend_override_for_tests(backend) or Vehicle.backend_identity(model).backend != backend:
			printerr("Backend unavailable ", backend)
			errors += 1
			continue
		for fixture in ["block", "ridge", "slot"]:
			obstacle = fixture
			var trace := _crawl(backend)
			if trace.is_empty():
				errors += 1
			elif backend == Vehicle.BACKEND_NATIVE:
				native[fixture] = trace
			elif native.has(fixture):
				var worst := 0.0
				for i in trace.size():
					worst = maxf(worst, absf(trace[i] - native[fixture][i]))
				print(fixture, " maximum position difference (m) ", worst)
				if worst > 0.001:
					errors += 1
	obstacle = ""
	Vehicle.set_backend_override_for_tests("")
	for grade in [8.0, 15.0, 25.0, 35.0]:
		_incline(grade, 0.0)
	_incline(15.0, 3.0)
	_incline(15.0, -3.0)
	rig.root.free()
	print("Support checks finished with ", errors, " errors")
	quit(1 if errors else 0)


func _crawl(backend: String) -> PackedFloat64Array:
	var x: PackedFloat64Array = Vehicle.initialize(model, road).state
	var trace := PackedFloat64Array()
	var gap := INF
	var peak := 0.0
	var lifted := 0
	for tick in 360:
		x = Vehicle.step(x, model, DRIVER, DT, road)
		if x.is_empty(): return PackedFloat64Array()
		trace.append_array(x.slice(0, 3))
		var t := Vehicle.telemetry(x, model, road, DRIVER)
		if not t.ok: return PackedFloat64Array()
		for load_n: float in t.wheel_load_n:
			peak = maxf(peak, load_n)
		if t.wheel_in_contact.has(0):
			lifted += 1
		var pose := Frames.root_transform(Frames.quat_to_render(x.slice(6, 10)),
			Frames.ned_to_render(x.slice(0, 3)), Vector3.UP * model.cg_height_above_chassis_datum_m)
		if not Rig.draw(rig, x, model.cg_height_above_chassis_datum_m, road, pose, t.wheel_in_contact):
			return PackedFloat64Array()
		for node in rig.nodes:
			if not node.begins_with("Roller_"): continue
			var point: Vector3 = rig.nodes[node].global_position
			gap = minf(gap, point.y - Rig.ROLLER_RADIUS - road(-point.z, point.x).height_m)
	print("%s %s north %.3f m, lowest roller gap %.2f mm, peak %.2f N, unloaded ticks %d" % [
		backend, obstacle, x[0], gap * 1000.0, peak, lifted])
	if x[0] < 0.36 or not is_finite(gap) or not is_finite(peak):
		errors += 1
	return trace


func _incline(grade: float, bank: float) -> void:
	# Tilt a level pose around the chassis axes so the ground normal matches.
	slope = 0.0
	cross_slope = 0.0
	var x: PackedFloat64Array = Vehicle.initialize(model, road).state
	var pitch := deg_to_rad(grade)
	var roll := -deg_to_rad(bank)
	slope = tan(pitch)
	cross_slope = -tan(roll) / cos(pitch)
	x[2] /= cos(pitch) * cos(roll)
	x[6] = cos(pitch * 0.5) * cos(roll * 0.5)
	x[7] = cos(pitch * 0.5) * sin(roll * 0.5)
	x[8] = sin(pitch * 0.5) * cos(roll * 0.5)
	x[9] = -sin(pitch * 0.5) * sin(roll * 0.5)
	var u := DRIVER.duplicate()
	for tick in 360:
		u.throttle = 0.0 if tick < 120 else 0.72
		u.brake = 1.0 if tick < 120 else 0.0
		x = Vehicle.step(x, model, u, DT, road)
		if x.is_empty():
			errors += 1
			return
	print("Grade ", grade, " bank ", bank, " north ", x[0], " east ", x[1])
	if x[0] <= 0.0 or (bank == 0.0 and absf(x[1]) > 0.01):
		errors += 1
