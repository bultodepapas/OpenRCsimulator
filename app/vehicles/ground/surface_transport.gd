## RCV-33. Four independent tread / liner / exposed panel stores.
## Mirror of native/src/surface_transport.hpp for an absent or older extension.
extends RefCounted

const Dynamics := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const DT := 1.0 / 240.0
const STRIDE := 11
const INPUTS := 9
enum { TREAD, POCKET, PANEL, FILM, WIPED, THROWN, RINSED, PICKUP, SHED, REVERSE_PANEL, FINE_DUST }

var native: Object
var stocks := PackedFloat64Array()
var samples := PackedFloat64Array()
var native_steps := 0


func _init(model: Dictionary = {}) -> void:
	stocks.resize(4 * STRIDE)
	samples.resize(4 * INPUTS)
	native = Dynamics.native_method(&"surface_transport_v1", model)


func set_wheel(i: int, radius: float, spin: float, travel: float, slip: float,
		load_ratio: float, soil: float, dust: float, immersion: float, compression: float) -> void:
	var b := i * INPUTS
	samples[b] = radius
	samples[b + 1] = spin
	samples[b + 2] = travel
	samples[b + 3] = slip
	samples[b + 4] = load_ratio
	samples[b + 5] = soil
	samples[b + 6] = dust
	samples[b + 7] = immersion
	samples[b + 8] = compression


func step() -> bool:
	if native != null:
		var result: PackedFloat64Array = native.surface_transport_v1(stocks, samples)
		if result.size() != 4 * STRIDE:
			return false
		stocks = result
		native_steps += 1
		return true
	for i in 4:
		var b := i * INPUTS
		var offset := i * STRIDE
		for j in INPUTS:
			if not is_finite(samples[b + j]):
				return false
		for j in 4:
			if not is_finite(stocks[offset + j]) or stocks[offset + j] < 0 or stocks[offset + j] > 1:
				return false
		var dust := stocks[offset + FINE_DUST]
		if not is_finite(dust) or dust < 0 or dust > 1:
			return false
		var reverse := stocks[offset + REVERSE_PANEL]
		if not is_finite(reverse) or reverse < 0 or reverse > stocks[offset + PANEL]:
			return false
		if samples[b] < 0.001 or samples[b] > 1 or absf(samples[b + 1]) > 1.0e5 \
				or absf(samples[b + 2]) > 1000 or samples[b + 3] < 0 or samples[b + 3] > 1000 \
				or samples[b + 4] < 0 or samples[b + 4] > 1.0e6:
			return false
		for j in range(5, INPUTS):
			if samples[b + j] < 0 or samples[b + j] > 1:
				return false
	for i in 4:
		_advance(i * STRIDE, i * INPUTS)
	return true


func _advance(b: int, x: int) -> void:
	var r := samples[x]
	var speed := absf(samples[x + 2])
	var rim := absf(samples[x + 1]) * r
	var water := samples[x + 7]
	var soil := samples[x + 5]
	var sweep := minf(1.0, (speed + 0.65 * samples[x + 3]) * DT / r) * minf(1.0, samples[x + 4])
	var stick := soil * (1 - water) * (1 - water)
	var dry := samples[x + 6] * (1 - soil) * (1 - water)
	stocks[b + PICKUP] = (1 - stocks[b]) * (sweep * (0.22 * stick))
	stocks[b] += stocks[b + PICKUP]
	stocks[b + WIPED] = stocks[b] * sweep * (0.045 - 0.035 * stick)
	stocks[b] -= stocks[b + WIPED]
	var fling := stocks[b] * (DT * 3 * clampf((rim * rim / (9.81 * r) - 0.6) / 12, 0, 1))
	stocks[b] -= fling
	# Hub-relative flight to the suspension shield and the exposed sill.
	var flight := 0.4 * r / maxf(0.001, 0.38 * rim)
	var fall := 0.5 * 9.81 * flight * flight / r
	var lift := 0.50 * samples[x + 8]
	var low := -0.643 + 0.766 * (0.4 / 0.38) - fall + lift
	var high := -0.423 + 0.906 * (0.4 / 0.38) - fall + lift
	var shield := clampf((low + 0.3) * 4, 0, 1) * clampf((0.85 - low) * 4, 0, 1)
	var sill := clampf((high - 0.12) * 4, 0, 1) * clampf((1.2 - high) * 4, 0, 1)
	var capacity := 0.85 - 0.50 * samples[x + 8]
	stocks[b + SHED] = maxf(0, stocks[b + POCKET] - capacity)
	stocks[b + POCKET] -= stocks[b + SHED]
	var caught := minf(capacity - stocks[b + POCKET], fling * shield * 0.46)
	var splash := minf(1 - stocks[b + PANEL], (fling - caught) * sill * 0.36)
	stocks[b + POCKET] += caught
	stocks[b + PANEL] += splash
	if samples[x + 1] < 0:
		stocks[b + REVERSE_PANEL] += splash
	stocks[b + THROWN] = fling - caught - splash + stocks[b + SHED]
	var rinse := water * (0.18 + minf(9, speed + rim * 0.5)) * DT
	var exposed := exp(-1.35 * rinse)
	var sheltered := exp(-0.32 * water * rinse)
	var tread := exp(-3.0 * rinse)
	stocks[b + RINSED] = stocks[b] * (1 - tread) + stocks[b + PANEL] * (1 - exposed) + stocks[b + POCKET] * (1 - sheltered)
	stocks[b] *= tread
	stocks[b + PANEL] *= exposed
	stocks[b + REVERSE_PANEL] *= exposed
	stocks[b + POCKET] *= sheltered
	stocks[b + FINE_DUST] = (stocks[b + FINE_DUST] + (1 - stocks[b + FINE_DUST]) * sweep * 0.003 * dry) * tread
	stocks[b + FILM] = clampf(stocks[b + FILM] + (1 - stocks[b + FILM]) * DT * (8 * water + stick * 0.8) - DT * 0.045, 0, 1)
