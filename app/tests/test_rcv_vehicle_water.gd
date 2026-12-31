## Each ground vehicle displaces water by its own size. It must sink, keep its tires on the lake bed and drive.
extends SceneTree

const Session := preload("res://sim/ground_vehicle/session.gd")
const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const Water := preload("res://physics/ground_vehicle/vehicle_environment.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const NEUTRAL := {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL: ", label, "  ", detail)


func _run() -> void:
	_values()
	var field: Variant = FieldLoader.load_from()
	var lake: Dictionary = LakeLoader.load_from().lake
	# Each drive takes about 100 s in GDScript. The two lightest vehicles are the ones that used to float.
	var native := Vehicle.set_backend_override_for_tests("native")
	Vehicle.set_backend_override_for_tests("")
	if not native:
		print("SKIP MT8 and Monster Car 2 drives: no native library")
	for id: String in ["sendero-318", "neve-360"] + (["mt8-bisonte", "monster-car-2"] if native else []):
		_drive_in(id, field, lake)
	print("RCV vehicle water: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _values() -> void:
	# The MT8 declares the numbers it has always used.
	var mt8: Dictionary = Data.load_default().model
	_check("MT8 water values are unchanged", mt8.water_cell_offset_m == PackedFloat64Array(Water.BODY_CELL_OFFSET_M)
		and mt8.water_cell_radius_m == 0.065 and mt8.water_cell_area_m2 == 0.009
		and mt8.water_cell_volume_m3 == 0.00035 and mt8.water_wheel_volume_m3 == 0.00030
		and mt8.water_wheel_spin_drag_n_m_s2 == 0.00015)
	var partial: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Data.SENDERO_PATH))
	partial.parameters.erase("water_cell_area_m2")
	_check("water values must be declared together", not Data.validate(partial).ok)


func _drive_in(id: String, field: Variant, lake: Dictionary) -> void:
	var car := Session.new()
	root.add_child(car)
	car.set_physics_process(false)
	if not car.prepare_airfield(field, {}, lake, id) or not car.reset("lake_shore"):
		_check(id + " starts at the lake shore", false, str(car.load_error))
		car.free()
		return
	var model := car.model_snapshot()
	_check(id + " declares its own water values", model.has_all(["water_cell_offset_m", "water_cell_volume_m3"]))
	car.tick_once(NEUTRAL)
	car.resume()
	var drive := NEUTRAL.duplicate()
	drive.throttle = 0.7
	var ran := true
	for i in 240 * 11:
		ran = ran and car.tick_once(drive)
	var report := car.telemetry_snapshot()
	var weight: float = (model.sprung_mass_kg + 4.0 * model.unsprung_mass_kg) * model.gravity_m_per_s2
	var lift: float = report.environment.buoyancy_n / weight
	var speed: float = report.speed_m_per_s
	var depth: float = report.environment.water_depth_m
	_check(id + " is under water after eleven seconds", ran and depth > 0.4, "depth %.2f m" % depth)
	_check(id + " water carries about half the weight", lift > 0.4 and lift < 0.55, "share %.2f" % lift)
	_check(id + " keeps driving on the lake bed", speed > 0.25 and report.wheel_in_contact.count(1) == 4,
		"%.2f m/s, tires %s" % [speed, report.wheel_in_contact])
	print("RCV_WATER %s depth=%.2f m lift/weight=%.2f speed=%.2f m/s" % [id, depth, lift, speed])
	car.free()
