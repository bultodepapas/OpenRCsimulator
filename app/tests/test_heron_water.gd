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


func _check_open_water(s: Session, water: Dictionary, launch: PackedFloat64Array) -> void:
	var moving := launch.duplicate()
	moving[3] = 3.0
	var floats := Session.TwinFloats.new()
	floats.prepare(Session.HeronGeometry, s.aircraft.model.cg_le, s.floats.native)
	var shifted := water.duplicate(true)
	var exact := floats.water_loads(moving, shifted, 0.2)
	_check(floats.over_open_water(moving, water) and exact.size() == 6 and
			floats.water_loads(moving, water, 0.2).to_byte_array() == exact.to_byte_array(),
			"open water preserves hull and rudder loads")
	# Move this same polygon in place. Its old identity and center must not
	# authorize either the ground-effect shortcut or wet blades on dry land.
	for i in range(0, shifted.shoreline_ne_m.size(), 2):
		shifted.shoreline_ne_m[i] += 100.0
	_check(not floats.over_open_water(moving, shifted) and floats.water_loads(moving, shifted, 0.2).is_empty(),
			"changed shoreline invalidates the open water disc")


func _check_blades(floats: Session.TwinFloats, water: Dictionary) -> void:
	var level: float = water.water_level_down_m
	var tip := floats.keels.slice(-3)
	var b := RB.make_state(M.v3(110, 170.70, level - tip[2] + 0.01),
			M.v3(2, 0, 0), M.q_from_euler(PI * 0.5, 0, 0), M.v3(0, 0, 0))
	var loads := floats.water_loads(b, water, 0.2)
	_check(floats._active_cells(b, water).is_empty() and loads.size() == 6 and loads[5] > 0,
			"one wet rudder still steers with all strip centers ashore")
	b[1] = 125
	for roll: float in [0.0, 0.05]:
		var q := M.q_from_euler(0, 0.35, roll)
		for i in 4: b[6+i] = q[i]
		b[2] = level - M.q_rotate(q, tip)[2]
		if roll == 0.0:
			# Both blades have 23 mm underwater along the blade axis. No hull touches.
			b[2] += 0.023 * cos(0.35)
			loads = floats.water_loads(b, water, 0.2)
			_check(loads.size() == 6 and loads[1] < 0 and
					absf(-loads[3] / loads[1] - (tip[2] - 0.0115)) < 1e-10,
					"inclined rudders load the submerged centroid")
		else:
			b[2] -= 0.001
			loads = floats.water_loads(b, water, 0.2)
			_check(loads.is_empty() or M.norm(loads.slice(0, 3)) == 0.0,
					"inclined blade one millimeter above water has no steering force")


func _check_sweep(s: Session, water: Dictionary) -> void:
	var floats := s.floats
	var tip := floats.keels.slice(-3)
	var pitch := atan2(-tip[0], tip[2])
	var radius := sqrt(tip[0]*tip[0] + tip[2]*tip[2])
	# The blade descends then rises. At the midpoint its tip is directly
	# below the datum, either on the dry field or at the Club shoreline.
	for shore in [false, true]:
		var surface := float(water.water_level_down_m) if shore else 0.0
		var pos := M.v3(110, 170 - tip[1] if shore else 180, surface - radius*cos(0.075))
		var a := RB.make_state(pos, M.v3(0,0,0), M.q_from_euler(0, pitch - 0.15, 0), M.v3(0,0,0))
		var b := a.duplicate()
		var q := M.q_from_euler(0, pitch + 0.15, 0)
		for i in 4: b[6+i] = q[i]
		var hit := floats.impact(a, b, water)
		var t := float(hit.get("fraction", 0.0))
		var state := Session.SceneryCollision.state_at_fraction(a, b, t)
		var point := M.add(pos, M.q_rotate(RB._att(state), tip))
		var ground := Boat.Lake._terrain_down(water, point[0], point[1])
		_check(hit.get("rule") == "float_ground" and t > 0.0 and t < 0.5 and
				absf(point[2] - ground) <= Boat.Lake.CONTACT_EPSILON_M,
				"rotating tip hits between clear endpoints, shoreline=%s" % shore)
		var mid := Session.SceneryCollision.state_at_fraction(a, b, 0.5)
		var half := floats.impact(a, mid, water)
		# The first half traces the same arc with a slightly different nlerp clock.
		var pose := Session.SceneryCollision.state_at_fraction(a, mid, half.get("fraction", 0.0))
		var refined := M.add(pos, M.q_rotate(RB._att(pose), tip))
		_check(half.get("rule") == "float_ground" and M.norm(M.sub(refined, point)) < 0.000005,
				"half-step resolves the same contact pose, shoreline=%s" % shore)
		a[2] = surface - radius - 0.001
		b[2] = a[2]
		_check(floats.impact(a, b, water).is_empty(), "grazing miss, shoreline=%s" % shore)
		if not shore:
			# A double root is ambiguous for the analytic flat-plane crossing.
			a[2] = -radius
			b[2] = -radius
			var rejected := s._water_support_impact(a, b, 1, Callable(), INF)
			_check(not rejected.get("ok", true), "ambiguous tangent refuses the contact candidate")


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
	_check_open_water(s, water, launch)
	_check_blades(s.floats, water)
	_check_sweep(s, water)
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
	_check(not s.floats.over_open_water(near, water), "long jump to the shore leaves the open water disc")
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
