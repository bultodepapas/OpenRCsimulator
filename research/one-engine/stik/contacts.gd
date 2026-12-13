extends SceneTree

## Isolate the flat hull, including transitions hard to reach in a controlled landing.
const Aircraft := preload("res://physics/aircraft_data.gd")
const Scenarios := preload("res://sim/scenarios.gd")
const RB := preload("res://physics/rigid_body.gd")
const M := preload("res://physics/math3d.gd")
const Hull := preload("res://physics/hull_contact.gd")


func _write(file: FileAccess, m: Dictionary) -> bool:
	var hull := Hull.prepare(m.crash_hull, m.mass_kg, m.inertia, {}, PackedFloat64Array(),
		m.get("crash_tolerance", {}))
	var disc := Hull.prop_disc(m.propulsion)
	for pitch in [0.0, -0.22, -PI / 2.0, 0.45]:
		for roll in [0.0, 0.4, -0.65]:
			var q := M.q_from_euler(0.2, pitch, roll)
			var lowest := -INF
			for j in range(0, hull.points.size(), 3):
				lowest = maxf(lowest, M.q_rotate(q, hull.points.slice(j, j + 3))[2])
			for depth in [-0.001, 0.0001, 0.035, 0.079999, 0.080001]:
				for sink in [-0.1, 0.5, 10.0]:
					var local := M.q_rotate(M.q_conj(q), M.v3(12, 1, sink))
					var state := RB.make_state(M.v3(0, 0, depth - lowest), local, q, M.v3(-1, 0.2, 2))
					var loads := Hull.loads(state, hull)
					var hit: bool = Hull.prop_disc_depth(state, disc).depth > 0.0
					for sliding in [false, true]:
						var previous := state.duplicate()
						if not sliding:
							previous[2] = -lowest - 0.001
						var terminal := Hull.terminal(previous, state, hull)
						var record := PackedFloat64Array([terminal.index, int(hit), loads.size()])
						record.append_array(previous)
						record.append_array(state)
						record.append_array(loads)
						if not file.store_buffer(record.to_byte_array()):
							return false
	return true


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var data := Aircraft.load_file(Scenarios.AIRCRAFT)
	if not data.ok or args.size() != 1 or FileAccess.file_exists(args[0]):
		quit(1)
		return
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	var ok := file != null and _write(file, data.model)
	if file:
		file.close()
	quit(0 if ok else 1)
