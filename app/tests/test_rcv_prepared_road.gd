## A rejected airfield preparation must leave the accepted session intact, without script diagnostics.
extends SceneTree

const Session := preload("res://sim/ground_vehicle/session.gd")
const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const Field := preload("res://data/field_loader.gd")
const Airfield := preload("res://physics/ground_vehicle/airfield_course.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	var vehicle: Dictionary = Data.load_default()
	var course: Dictionary = Airfield.build(Field.load_from())
	_check("fixtures load", vehicle.ok and course.ok)
	for backend in ["", Vehicle.BACKEND_GDSCRIPT_REFERENCE]:
		_check("select backend", Vehicle.set_backend_override_for_tests(backend))
		var session := Session.new()
		_check("prepare accepted session", session.prepare(vehicle, course))
		var accepted := var_to_bytes(session.checkpoint())
		for key in ["mu", "rolling"]:
			for value: Variant in [{}, NAN]:
				var invalid: Dictionary = course.duplicate(true)
				invalid.course.track[key] = value
				_check("reject malformed track " + key, not session.prepare(vehicle, invalid))
				_check("retain session after invalid track factor", var_to_bytes(session.checkpoint()) == accepted)
		var missing_bound: Dictionary = course.duplicate(true)
		missing_bound.course.track.walls[0].erase("east_min_m")
		_check("reject wall with missing coordinate", not session.prepare(vehicle, missing_bound))
		_check("retain session after invalid wall", var_to_bytes(session.checkpoint()) == accepted)
		for mutation in [
			{"key": "surface_rects", "value": "bad"},
			{"key": "surface_rects", "value": PackedFloat64Array([NAN])},
			{"key": "track", "value": "bad"},
			{"key": "lake", "value": "bad"},
		]:
			var bad: Dictionary = course.duplicate(true)
			bad.course[mutation.key] = mutation.value
			_check("reject malformed " + str(mutation.key), not session.prepare(vehicle, bad))
			_check("retain accepted checkpoint", var_to_bytes(session.checkpoint()) == accepted)
		session.free()
	_check("restore selection", Vehicle.set_backend_override_for_tests(""))
	print("RCV prepared road: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: " + label)
