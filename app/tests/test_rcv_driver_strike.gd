## The driver is struck by the outside of the real vehicle, not by one box shared by every car.
extends SceneTree

const Activity := preload("res://vehicles/ground/ground_scene.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const PilotStrike := preload("res://render/lens/pilot_strike.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	# Half length and half width of each vehicle over its bumpers and tire centers, in metres.
	for row: Array in [["mt8-bisonte", 0.33, 0.23], ["monster-car-2", 0.32, 0.20],
			["sendero-318", 0.21, 0.11], ["neve-360", 0.18, 0.16]]:
		_strikes(row[0], row[1], row[2])
	print("RCV driver strike: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL: ", label, "  ", detail)


func _strikes(id: String, half_length: float, half_width: float) -> void:
	var model: Dictionary = Data.load_vehicle(id).model
	var outline: PackedFloat64Array = Activity.strike_outline(model)
	var x := 0.0
	var y := 0.0
	for i in range(0, outline.size(), 3):
		x = maxf(x, absf(outline[i]))
		y = maxf(y, absf(outline[i + 1]))
	print("RCV_STRIKE %s half length %.3f half width %.3f m" % [id, x, y])
	_check(id + " outline has its own length", absf(x - half_length) < 0.015, "%.3f" % x)
	_check(id + " outline has its own width", absf(y - half_width) < 0.015, "%.3f" % y)
	# Move slowly north at waist height. The nose must touch the driver when it arrives, not before.
	var level := PackedFloat64Array([1.0, 0.0, 0.0, 0.0])
	var station := PackedFloat64Array([0.0, 0.0, 0.0])
	var detector := PilotStrike.new()
	var struck := NAN
	var north := -1.5
	while north < 0.0 and is_nan(struck):
		var points := PilotStrike.hull_world(PackedFloat64Array([north, 0.0, -0.8]), level, outline)
		if not detector.observe(points, station, 1.6, 0.01).is_empty():
			struck = -north
		north += 0.005
	_check(id + " strikes the driver with its own nose", struck <= PilotStrike.RADIUS_M + x + 0.001 and struck > PilotStrike.RADIUS_M + 0.75 * x, str(struck))
