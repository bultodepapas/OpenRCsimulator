## RCV-33. A frozen survey of the bench after one cut, read by the real
## suspension. This checks height feedback separately from live yielding.
extends SceneTree

const Soil := preload("res://../research/rc-monster-truck/soil/reference.gd")
const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const DX := 0.02
const DT := 1.0 / 240.0
var tray := Soil.fresh()
var north0 := 0.0
var east0 := 0.0


func _height(n: int, e: int) -> float:
	if n < 0 or e < 0 or n >= Soil.ROWS or e >= Soil.COLS:
		return 0.0
	var i := (n * Soil.COLS + e) * 2
	return tray[i] - tray[i + 1] - Soil.LAYER


func _road(north: float, east: float) -> Dictionary:
	var x := (north - north0) / DX + 24.5
	var y := (east - east0) / DX + 11.5
	var n := floori(x)
	var e := floori(y)
	var a := _height(n, e)
	var b := _height(n + 1, e)
	var c := _height(n, e + 1)
	var d := _height(n + 1, e + 1)
	var z := lerpf(lerpf(a, b, x - n), lerpf(c, d, x - n), y - e)
	var dn := lerpf(b - a, d - c, y - e) / DX
	var de := lerpf(c - a, d - b, x - n) / DX
	var norm := sqrt(1.0 + dn * dn + de * de)
	return {"height_m": z, "normal_ned": PackedFloat64Array([-dn / norm, -de / norm, -1.0 / norm]),
		"mu": 0.75, "rolling": 0.025, "surface_id": "mud"}


func _initialize() -> void:
	Vehicle.set_backend_override_for_tests(Vehicle.BACKEND_GDSCRIPT_REFERENCE)
	var model: Dictionary = Data.load_default().model
	var start: PackedFloat64Array = Vehicle.initialize(model, _road).state
	var frame := Vehicle._corner_geometry(start, model, 0, 0, 0, Vehicle.CornerDetail.HUBS)
	north0 = frame.hub_position_body[0][0]
	east0 = frame.hub_position_body[0][1]
	var flat := Vehicle.telemetry(start, model, _road)
	var baseline := Vehicle.step(start, model, Vehicle.DEFAULT_CONTROLS, DT, _road)
	# The existing tire law handles this second encounter. Do not apply the
	# tray's tire spring or shear force again.
	var cut := Soil.step(tray, 24, 10, 0.003, 1.5, 0.0, DT)
	tray = cut.tray
	var rut: float = _road(north0, east0).height_m
	var ridge: float = _road(north0 + DX * 1.5, east0).height_m
	var before := tray.to_byte_array()
	var second := Vehicle.telemetry(start, model, _road)
	var loaded := Vehicle.step(start, model, Vehicle.DEFAULT_CONTROLS, DT, _road)
	var repeated := Vehicle.step(start, model, Vehicle.DEFAULT_CONTROLS, DT, _road)
	var ok: bool = rut < 0 and ridge > 0 and flat.ok and second.ok and baseline.size() == start.size() \
		and loaded.size() == start.size() and loaded.to_byte_array() == repeated.to_byte_array() \
		and before == tray.to_byte_array() and second.wheel_load_n[0] < flat.wheel_load_n[0] \
		and second.wheel_load_n.slice(1) == flat.wheel_load_n.slice(1) and loaded[17] < baseline[17]
	print("RCV soil reentry ok=", ok, " backend=", Vehicle.backend_identity(model).backend,
		" rut_mm=", -1000 * rut, " ridge_mm=", 1000 * ridge, " FL_N=", flat.wheel_load_n[0],
		" -> ", second.wheel_load_n[0], " FL_travel_rate_delta_mps=", loaded[17] - baseline[17])
	quit(0 if ok else 1)
