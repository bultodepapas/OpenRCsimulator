## FWU-33. Count states with at least one adverse elevator increment on each side.
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Dynamics := preload("res://physics/dynamics.gd")
const Flaps := preload("res://physics/flaps.gd")
const Prop := preload("res://physics/propulsion.gd")
const M := preload("res://physics/math3d.gd")
const RHO := 1.225
const CONTROLS := {"p51d-mustang-120": 2, "sebart-avanti-s-a200-p100rx": 16}
# Maximum reversing states and minimum Nm/degree (rounded outwards).
# Other installations must remain monotone in both directions.
const DOWN_LIMIT := {
	"jensen-das-ugly-stik-60": [4, -0.000435],
	"stik-glow-61fx-2t": [3, -0.000900],
	"stik-glow-55ax-2t": [4, -0.000493],
	"stik-glow-fs64v-4t": [3, -0.000272],
	"gp-extra-300s-60": [3, -0.024111],
	"extra-300-electric": [2, -0.005750],
	"big-gasser-123": [2, -0.241330],
	"mega-stick": [4, -0.168168],
	"mega-stick-low-wing": [4, -0.175210],
	"mega-stick-forward-sweep": [4, -0.185275],
	"mega-stick-aft-sweep": [4, -0.161498],
	"mega-stick-glider": [4, -0.165745],
	"mega-stick-biplane": [4, -0.156401],
}


func _scan(id: String, m: Dictionary, control := false) -> bool:
	var stall := sqrt(2.0 * m.mass_kg * 9.80665 / (RHO * m.reference.S * m.envelope.CL_max))
	var limit := rad_to_deg(m.controls.throw_rad.elevator)
	var flaps := [0.0]
	if Flaps.enabled(m):
		flaps.append(deg_to_rad(m.flaps.max_angle_deg))
	var states := 0
	var reversals := [0, 0]
	var worst := [INF, INF]
	var wind := M.v3(0, 0, 0)
	for speed: float in [m.start_speed, 1.05 * stall]:
		for degrees: float in [4, 10, 16, 20, 25, 30]:
			var alpha := deg_to_rad(degrees)
			var s := PackedFloat64Array([0, 0, -300, speed*cos(alpha), 0, speed*sin(alpha), 1, 0, 0, 0, 0, 0, 0])
			var axial := M.dot(s.slice(3, 6), Prop.axis(m.propulsion))
			for rpm: float in [0.0, Prop.steady_rpm(1.0, axial, m.propulsion, RHO)]:
				for flap: float in flaps:
					var d := {elevator = 0.0, rudder = 0.0, aileron_left = 0.0, aileron_right = 0.0, flap = flap}
					var neutral := Dynamics.loads(s, m, d, rpm, RHO, wind)[4]
					if not is_finite(rpm) or not is_finite(neutral):
						return false
					states += 1
					for side in 2:
						var direction := -1.0 if side == 0 else 1.0
						var previous := neutral
						var reversal := false
						for step in range(1, ceili(limit - 1e-10) + 1):
							var angle := minf(step, limit)
							d.elevator = direction * deg_to_rad(angle)
							var pitch := Dynamics.loads(s, m, d, rpm, RHO, wind)[4]
							var slope := -direction * (pitch - previous) / (angle - (step - 1))
							if not is_finite(slope):
								return false
							worst[side] = minf(worst[side], slope)
							reversal = reversal or slope < -1e-9
							previous = pitch
						reversals[side] += int(reversal)
	print(id, "/0.5" if control else "", " states=", states, " up/down=", reversals, " min Nm/deg=", worst)
	if control:
		return states == 48 and reversals == [0, CONTROLS[id]]
	var bound: Array = DOWN_LIMIT.get(id, [0, -1e-9])
	return states == 24 * flaps.size() and reversals[0] == 0 and reversals[1] <= bound[0] and worst[1] >= bound[1]


func _initialize() -> void:
	var failures := 0
	var pending := CONTROLS.keys()
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		var loaded := AD.load_file(entry.data)
		if not loaded.ok:
			printerr(entry.id, " ", loaded.errors)
			failures += 1
			continue
		var m: Dictionary = loaded.model
		if m.surfaces.has("tailless"):
			continue
		if not _scan(entry.id, m):
			printerr("Failed installed scan ", entry.id)
			failures += 1
		if entry.id in CONTROLS:
			# Isolate the rejected small-signal choice on this private derived model.
			var tail: Dictionary = m.surfaces.horizontal
			tail.elevator_camber_gain = 0.5 * tail.elevator_tau
			pending.erase(entry.id)
			if not _scan(entry.id, m, true):
				printerr("Failed reversal control ", entry.id)
				failures += 1
	quit(int(failures > 0 or not pending.is_empty()))
