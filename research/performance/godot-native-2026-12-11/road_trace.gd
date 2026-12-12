## Diagnostic reconstruction uses the same fully blended runway points as the C++ probe.
extends SceneTree

const Ground := preload("res://physics/ground_terrain.gd")
const M := preload("res://physics/math3d.gd")


func _initialize() -> void:
	var surfaces := PackedFloat64Array([
		9.0, 21.0, -50.0, 50.0, 1.0, 2.5, 4.0, 32.0, -80.0, 80.0, 0.9, 5.0,
		-INF, INF, -INF, INF, 0.8, 7.5,
	])
	for east: float in [-30.0, -28.75, -25.0, -7.5, -3.75]:
		var result := Ground.sample(20.0, east, surfaces)
		var trace := PackedFloat64Array([east])
		trace.append_array(result)
		var h := 0.0
		var dn := 0.0
		var de := 0.0
		for term: Array in Ground.WAVES:
			var phase: float = Ground.TAU * (term[2] * 20.0 + term[3] * east) / term[1] + term[4]
			var s := M.sin_(phase)
			var c := M.cos_(phase)
			h += term[0] * s
			var scale: float = term[0] * Ground.TAU / term[1]
			dn += scale * c * term[2]
			de += scale * c * term[3]
			trace.append_array(PackedFloat64Array([phase, s, c, h, dn, de]))
		print("ROAD_TRACE ", trace.to_byte_array().hex_encode())
		if PackedFloat64Array([0.001 * h, 0.001 * dn, 0.001 * de]).to_byte_array() != result.to_byte_array():
			quit(1)
			return
	print("ROAD_TRACE_DONE")
	quit(0)
