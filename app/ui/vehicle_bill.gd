extends Node
## Shows the repair bill of a car or boat on the same card airplanes use: a short notice while it moves, the full card
## once it rests, and the previous bill behind a small button after a repair. It only reads accepted damage.

const Report := preload("res://ui/accident_report.gd")
const HealthIncident := preload("res://economy/health_incident.gd")
const Settlement := preload("res://economy/settlement.gd")
const Reports := preload("res://economy/report_archive.gd")

var card: CanvasLayer
var report := {}
var _vehicle_id := ""
var _vehicle_name := ""
var _damage := PackedFloat64Array()
var _incident := 1
var _rest_since := -1.0
var _tick := -1
## The full card opens once for each bill. New damage makes a new bill.
var _settled := false


## Null when the player or a scripted run turned accident reports off, or the vehicle has no prices.
static func create(host: Node, vehicle_id: String, vehicle_name: String, enabled := true, bottom_inset := 0.0) -> Node:
	if not enabled or "--accident-report=off" in OS.get_cmdline_user_args() or HealthIncident.parts(vehicle_id).is_empty():
		return null
	var bill: Node = load("res://ui/vehicle_bill.gd").new()
	bill.name = "VehicleBill"
	bill._vehicle_id = vehicle_id
	bill._vehicle_name = vehicle_name
	bill.card = Report.new()
	bill.card.vehicle_wording = true
	bill.card.bottom_inset = bottom_inset
	bill.add_child(bill.card)
	host.add_child(bill)
	return bill


## Call with accepted state, never during a replay. `finished` means the run is over, however long it rested.
func observe(damage: PackedFloat64Array, tick: int, time_s: float, speed_mps: float, rate_rad_s: float, finished := false) -> void:
	if damage != _damage:
		if _repaired(damage):
			_archive()
		_damage = damage.duplicate()
		var next := HealthIncident.report(_vehicle_id, _vehicle_name, damage, tick, _incident)
		if next.get("lines", []) != report.get("lines", []):
			report = next
			if not report.is_empty():
				if not Reports.validate_report(report, true).ok:
					push_error("Repair bill refused: " + str(Reports.validate_report(report, true).errors))
				_settled = false
				card.show_assessment(report, false)
	var restarted := tick < _tick
	_tick = tick
	if report.is_empty():
		return
	if restarted:
		card.dismiss_settled()
	if not finished and not Settlement.is_stable(true, speed_mps, rate_rad_s):
		_rest_since = -1.0
		card.dismiss_settled()
		return
	if _rest_since < 0.0 or time_s < _rest_since:
		_rest_since = time_s
	if not _settled and (finished or time_s - _rest_since >= Settlement.REQUIRED_STABLE_S):
		_settled = true
		card.show_settled(report)


func suspend(on: bool) -> void:
	card.suspend(on)


## Damage only grows until somebody repairs the vehicle.
func _repaired(damage: PackedFloat64Array) -> bool:
	for i: int in mini(damage.size(), _damage.size()):
		if damage[i] < _damage[i]:
			return true
	return false


func _archive() -> void:
	_incident += 1
	_rest_since = -1.0
	_settled = false
	if not report.is_empty():
		card.show_archived(report)
	report = {}
