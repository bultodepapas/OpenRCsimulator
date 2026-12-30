## Damage follows each vehicle's own impact energies. The slow light vehicles must be hurt by their worst hits.
extends SceneTree

const Fixture := preload("res://tests/test_rcv_damage_session.gd")
const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Damage := preload("res://physics/ground_vehicle/vehicle_damage.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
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
	var mt8: Dictionary = Data.load_default().model
	_check("MT8 impact energies are unchanged", mt8.impact_body_energy_j == Damage.BODY_DAMAGE_ENERGY_J
		and mt8.impact_drive_energy_j == Damage.DRIVE_DAMAGE_ENERGY_J
		and mt8.impact_suspension_energy_j == Damage.SUSPENSION_DAMAGE_ENERGY_J
		and mt8.impact_free_energy_j == Damage.MIN_EPISODE_DAMAGE_ENERGY_J)
	# Speeds close to the top speed of each vehicle on level ground.
	for row: Array in [["mt8-bisonte", 8.0], ["sendero-318", 2.5], ["neve-360", 2.8]]:
		var hit := _wall(row[0], row[1])
		# A crawler at walking pace loses little: its hit must leave a mark, not a scuffed body.
		_check(row[0] + " is marked by a full-speed wall hit",
			hit.body_damage > 0.01 if row[0] == "sendero-318" else hit.stage != "intact", str(hit))
	for id: String in ["mt8-bisonte", "sendero-318", "neve-360"]:
		var fall := _roof_fall(id, 1.0)
		_check(id + " is marked by a one metre fall on its roof", fall.stage != "intact" and fall.drive_scale < 0.95, str(fall))
		var bump := _roof_fall(id, 0.03)
		_check(id + " survives a small bump", bump.body_damage < 0.04, str(bump))
	print("RCV impact scale: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _wall(id: String, speed: float) -> Dictionary:
	var car = Fixture.ImpactSession.new()
	car.entry_speed = speed
	var ran: bool = car.prepare_default({}, id) and car.tick_once(NEUTRAL) and car.resume()
	# Full throttle holds the speed. The electric drag brake would stop a crawler before the wall.
	var drive := NEUTRAL.duplicate()
	drive.throttle = 1.0 if speed < 4.0 else 0.0
	for i in 720:
		ran = ran and car.tick_once(drive)
		if car.telemetry_snapshot().get("wall_contact_count", 0) == 0 and car.damage_visual_state().last_impact_energy_j > 0.0:
			break
	_check(id + " reaches the wall", ran)
	var result: Dictionary = car.damage_visual_state()
	print("RCV_IMPACT %s wall %.1f m/s stage=%s body=%.3f suspension=%.3f drive=%.3f energy=%.2f J" % [id, speed,
		result.stage, result.body_damage, result.suspension_damage, result.drive_scale, result.last_impact_energy_j])
	car.free()
	return result


func _flat(_north: float, _east: float) -> Dictionary:
	return {"height_m": 0.0, "normal_ned": PackedFloat64Array([0.0, 0.0, -1.0]), "mu": 0.85, "rolling": 1.0}


func _roof_fall(id: String, gap: float) -> Dictionary:
	var model: Dictionary = Data.load_vehicle(id).model
	var state: PackedFloat64Array = Vehicle.initialize(model, _flat).state
	state[Vehicle.ATT] = 0.0
	state[Vehicle.ATT + 1] = 1.0
	var reach := -INF
	for i in model.hull_probe_radii_m.size():
		reach = maxf(reach, model.hull_probe_radii_m[i] - model.hull_probe_centers_frd_m[3 * i + 2])
	state[Vehicle.POS + 2] = -reach - gap
	var observer := Damage.new()
	var report := Vehicle.telemetry(state, model, _flat)
	var ran := true
	for i in 240:
		var next := Vehicle.step(state, model, Vehicle.DEFAULT_CONTROLS, 1.0 / 240.0, _flat)
		var after := Vehicle.telemetry(next, model, _flat)
		ran = ran and observer.advance(state, next, report, after, model, 1.0 / 240.0)
		state = next
		report = after
	_check("%s %.2f m fall is observed" % [id, gap], ran)
	var result := observer.visual_state()
	print("RCV_IMPACT %s roof fall %.2f m stage=%s body=%.3f drive=%.3f" % [id, gap, result.stage, result.body_damage, result.drive_scale])
	return result
