## Put the previous damage view in baseline.gd next to a scratch copy of this script.
## Each pair uses the same imported model, damage sequence and engine process.
extends SceneTree

const Bisonte := preload("res://vehicles/ground/mt8_model.gd")
const Nitro := preload("res://vehicles/ground/monster_car_2_model.gd")
const Candidate := preload("res://vehicles/ground/ground_damage_view.gd")
const IMPACTS := [
	{"body_front_damage": 0.75},
	{"body_left_damage": 0.5},
	{"body_front_damage": 0.8, "body_rear_damage": 0.65, "body_left_damage": 0.3,
		"body_right_damage": 0.95, "body_bottom_damage": 0.7},
]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var baseline := load(get_script().resource_path.get_base_dir().path_join("baseline.gd")) as Script
	if baseline == null:
		quit(1)
		return
	for adapter in [Bisonte, Nitro]:
		var visual: Dictionary = adapter.build()
		if not visual.get("ok", false):
			push_error(str(visual.get("error")))
			quit(1)
			return
		root.add_child(visual.root)
		var body: MeshInstance3D = visual.nodes.Body
		var source := body.mesh
		var expected := []
		for script in [baseline, Candidate, Candidate, baseline, baseline, Candidate, Candidate, baseline]:
			var view: RefCounted = script.new()
			var start := Time.get_ticks_usec()
			if not view.prepare(visual) or body.mesh != source:
				push_error("Could not prepare the intact body")
				quit(1)
				return
			var prepare_us := Time.get_ticks_usec() - start
			var observations := []
			var impact_us := []
			for damage in IMPACTS:
				start = Time.get_ticks_usec()
				if not view.update(damage) or body.mesh == source:
					push_error("Could not apply body damage")
					quit(1)
					return
				impact_us.append(Time.get_ticks_usec() - start)
				for surface in body.mesh.get_surface_count():
					var arrays := body.mesh.surface_get_arrays(surface)
					observations.append(var_to_bytes(arrays))
					observations.append(body.mesh.surface_get_material(surface))
				observations.append(visual.nodes.Bumper_F.transform)
				observations.append(visual.nodes.Bumper_R.transform)
			view.reset()
			if body.mesh != source or (not expected.is_empty() and observations != expected):
				push_error("Body surfaces, bumper transforms or repair differ")
				quit(1)
				return
			expected = observations
			print("DAMAGE_VIEW ", adapter.resource_path.get_file(), " ",
				"baseline" if script == baseline else "candidate", " prepare_us=", prepare_us,
				" impact_us=", impact_us)
		visual.root.free()
	print("DAMAGE_VIEW_PARITY_OK")
	quit()
