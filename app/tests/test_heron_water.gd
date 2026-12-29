## FLP-04. Water loads, accepted crash events, recovery and journal integrity.
extends SceneTree

const Session := preload("res://sim/floatplane_session.gd")
const M := Session.M
const RB := Session.RB
const Boat := Session.TwinFloats.Boat

var failures := 0


func _check(ok: bool, label: String) -> void:
	print("ok  " if ok else "FAIL ", label)
	if not ok: failures += 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var s := Session.new()
	s.input_enabled = false
	s.external_driver_enabled = true
	root.add_child(s)
	if not s.prepare_floatplane():
		s.free()
		quit(1)
		return
	var launch: PackedFloat64Array = s.sim.state.duplicate()
	var water := s.lake_context()
	var force := s.floats.water_loads(launch, water, 0.0)
	var up := M.q_rotate(RB._att(launch), force.slice(0, 3))
	_check(absf(up[2] + s.aircraft.model.mass_kg * Boat.GRAVITY) < 1e-7 and
			M.norm(force.slice(3, 6)) < 1e-8, "rest displacement balances mass and pitch")
	var moving := launch.duplicate()
	moving[3] = 2.0
	var right := s.floats.water_loads(moving, water, 0.2)
	var left := s.floats.water_loads(moving, water, -0.2)
	_check(right[5] > 0 and absf(right[5] + left[5]) < 1e-8, "immersed steering is reversible")
	_check(s.floats.water_loads(launch, water, 0.2) == force, "no steering at rest")
	var old_evaluator := s.floats.evaluator
	s.floats.evaluator = Callable()
	for altitude: float in [0.6, 90.0]:
		moving[2] = water.water_level_down_m - altitude
		_check(s.floats.water_loads(moving, water, -0.2).is_empty(), "airborne skips hull evaluator at %s m" % altitude)
	s.floats.evaluator = old_evaluator
	var point := launch.duplicate()
	point[0] = 0.0
	_check(s.floats.water_loads(point, water, 0.0).is_empty(), "no lake extension onto dry field")
	var near := launch.duplicate()
	near[1] = 170.0
	var shore_cells := s.floats._active_cells(near, water)
	_check(shore_cells.size() > 0 and shore_cells.size() < s.floats.cells.size(), "partial shore clips support")
	var a := PackedFloat64Array([110, 115, 0.045, 0, 0, 5.68, 1, 0, 0, 0, 0, 0, 0])
	var b := a.duplicate()
	b[2] += 0.016
	b[5] = 2.0
	var hit := s.floats.impact(a, b, water)
	_check(hit.get("rule") == "float_overload" and hit.fraction > 0 and hit.fraction < 1,
			"decelerating entry survives endpoint speed rejection")
	_check(s._water_support_impact(a, b, 1, Callable(), 0.01).is_empty() and
			s._water_support_impact(a, b, 1, Callable(), 0.99).get("ok", false),
			"earlier contact wins in either order")
	a[2] -= 0.008
	b[2] -= 0.008
	_check(s.floats.impact(a, b, water).is_empty(), "late entry below threshold remains recoverable")
	a[2] += 0.008
	var checkpoint := s.checkpoint()
	_check(s.restore_checkpoint(checkpoint), "float checkpoint accepts its own law and geometry")
	for ground in [true, false]:
		var pose := a.duplicate()
		if ground:
			pose[0] = 0.0
			pose[2] -= water.water_level_down_m
		s._water_pose = pose
		s.reset()
		s.resume()
		for tick in 3:
			if not s.prepare_external_tick({roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}).ok: break
			if not s.step_external_tick() or not s.crash.is_empty(): break
		var expected := "float_ground" if ground else "float_overload"
		var events: Array = s.contact_events().events
		_check(s.sim.paused and not s.crash.is_empty() and s.crash.impact.component_name == "float"
				and s.crash.impact.trigger == ("hull_contact" if ground else "water"), expected)
		_check(events.size() == 1 and events[0].response == "terminal" and
				events[0].policy == Session.TwinFloats.LAW and
				s.ContactEvents.validate_events(events, s.sim.tick, s._contact_bindings), "one bound terminal event")
		_check(ground or not s.engine_running, "overload stops engine")
		s._water_pose = launch
		s.reset()
		_check(s.sim.state == launch and s.sim.tick == 0 and s.crash.is_empty() and
				s.sim.paused and s.contact_events().events.is_empty(), "restart clears incident and restores waterline")
	s.free()
	quit(int(failures > 0))
