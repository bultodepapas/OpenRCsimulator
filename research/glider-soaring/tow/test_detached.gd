## First common RK stage against the solo solver. Both see the same held inputs.
extends SceneTree
const Actor := preload("res://vehicles/glider/tow_actor.gd")
const Wind := preload("res://physics/wind_config.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var native := "--native" in OS.get_cmdline_user_args()
	for name: String in ["turbo_lumber_evolution", "glider/glider_trainer", "stik_electric_6s", "glider/minuet_e"]:
		var a := Actor.new()
		var speed := 13.0 if name.contains("turbo") or name.contains("trainer") else 15.0
		var err := a.prepare("res://data/aircraft/" + name + ".json", speed, not name.begins_with("glider/"), Wind.spatial_defaults(), native)
		print(name, " ", err, " native=", a.native)
		if not err.is_empty() or native and not a.native:
			print(a.evaluator.stage_backend_status())
			failures += 1
			a.close()
			continue
		var b := Actor.new()
		err = b.prepare(a.path, speed, a.powered, Wind.spatial_defaults(), native)
		if not err.is_empty(): failures += 1
		var s := b.evaluator.sim
		for i in 8:
			s.inputs[0] = a.controls[0] + 0.1
			var av := a.sample(s.state, s.continuous, s.aux, s.inputs, {tick = i, dt = s.dt()})
			var loads := a.stage(s.state, s.continuous, av, s.inputs, s.time(), s.time(), PackedFloat64Array([0,0,0,0,0,0]))
			s.step()
			if s.tick != i + 1 or loads.is_empty() or loads.loads != s.last_loads:
				failures += 1
				print("mismatch ", s.fault_reason, " trial ", loads, " expected ", s.last_loads)
				break
		b.close()
		a.close()
	print("Detached failures ", failures)
	quit(int(failures > 0))
