extends SceneTree

const AirplaneBuilder := preload("res://render/airplane.gd")
const AircraftDetail := preload("res://render/aircraft_detail.gd")
const OilMarks := preload("res://render/exhaust_oil_marks.gd")

const COMBUSTION_AIRCRAFT := [
	{"id": "p51d-mustang-120", "propulsion": {"kind": "glow_prop", "liquid_fuel": {"law": "gasoline_bsfc_v1"}}},
	{"id": "f4u-corsair-250", "propulsion": {"kind": "glow_prop", "liquid_fuel": {"law": "gasoline_bsfc_v1"}}},
	{"id": "big-gasser-123", "propulsion": {"kind": "glow_prop", "liquid_fuel": {"law": "gasoline_bsfc_v1"}}},
	{"id": "jensen-das-ugly-stik-60", "propulsion": {"kind": "glow_prop", "glow": {"family": "glow_2t"}}},
]
const NON_COMBUSTION_AIRCRAFT := [
	{"id": "stik-electric-6s", "propulsion": {"kind": "electric_prop"}},
	{"id": "sebart-avanti-s-a200-p100rx", "propulsion": {"kind": "turbine"}},
]

var _checks := 0
var _failed := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failed += 1
	print("%s %s %s" % ["ok  " if ok else "FAIL", label, detail])


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_state_math()
	await _test_airframe_conformance()
	await _test_non_combustion()
	await _test_live_flights()
	print("Exhaust oil marks: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _test_state_math() -> void:
	var s := OilMarks.OilMarkState.new()
	var s0 := s.snapshot()
	_check("clean start has zero oil/soot/wetness", s0.oil_deposit == 0.0 and s0.soot_deposit == 0.0 and s0.wetness == 0.0)

	# Non-combustion, stopped, and non-finite inputs are strict no-ops.
	for fam: String in ["electric_clear", "turbine_clear", "unsupported"]:
		s.observe(0, fam, "", true, 0.8, 0.8, 25.0, 10.0, 1.0, 1.0, 0.5)
		s.observe(240, fam, "", true, 0.8, 0.8, 25.0, 10.0, 1.0, 1.0, 0.5)
	_check("non-combustion families accumulate nothing", s.oil_deposit == 0.0 and s.soot_deposit == 0.0)

	s.observe(0, "gasoline_light", "p51d-mustang-120", false, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	s.observe(240, "gasoline_light", "p51d-mustang-120", false, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	_check("stopped clean engine accumulates nothing", s.oil_deposit == 0.0 and s.soot_deposit == 0.0)

	s.observe(240, "gasoline_light", "p51d-mustang-120", true, NAN, 0.5, 20.0, 5.0, 0.0, 0.0, 0.0)
	s.observe(480, "gasoline_light", "p51d-mustang-120", true, 0.5, 0.5, 20.0, 5.0, INF, 0.0, 0.0)
	_check("non-finite inputs are ignored", s.oil_deposit == 0.0 and s.soot_deposit == 0.0)

	# Startup/accel accumulates noticeably faster than steady cruise.
	var cruise := OilMarks.OilMarkState.new()
	var burst := OilMarks.OilMarkState.new()
	for step in 40:
		var t := step * 12 # 0.05 s steps -> 2.0 s total
		cruise.observe(t, "gasoline_light", "p51d-mustang-120", true, 0.35, 0.35, 18.0, 8.0, 0.0, 0.0, 0.0)
		burst.observe(t, "gasoline_light", "p51d-mustang-120", true, 0.75, 0.95, 18.0, 14.0, 0.9, 0.9, 0.0)
	_check("startup + throttle snap deposits more oil than steady cruise",
		burst.oil_deposit > cruise.oil_deposit * 3.0,
		"burst=%.4f cruise=%.4f" % [burst.oil_deposit, cruise.oil_deposit])
	_check("startup + throttle snap deposits more soot than steady cruise",
		burst.soot_deposit > cruise.soot_deposit * 3.0,
		"burst=%.4f cruise=%.4f" % [burst.soot_deposit, cruise.soot_deposit])

	# Monotonic reach and flow phase.
	var prev_reach := burst.streak_reach
	var prev_phase := burst.flow_phase
	for step in 60:
		var t := (40 + step) * 12
		burst.observe(t, "gasoline_light", "p51d-mustang-120", true, 0.6, 0.6, 32.0, 12.0, 0.0, 0.0, 0.0)
	_check("streak_reach grows monotonically with flight and airflow", burst.streak_reach >= prev_reach)
	_check("flow_phase advances monotonically under airflow", burst.flow_phase > prev_phase)

	# Shutdown keeps deposits persistent while wetness slowly settles.
	var oil_cut := burst.oil_deposit
	var soot_cut := burst.soot_deposit
	var wet_cut := burst.wetness
	var cut_tick := 100 * 12
	for step in 120:
		burst.observe(cut_tick + (step + 1) * 24, "gasoline_light", "p51d-mustang-120", false, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	_check("oil and soot persist after engine shutdown",
		is_equal_approx(burst.oil_deposit, oil_cut) and is_equal_approx(burst.soot_deposit, soot_cut))
	_check("fresh wetness relaxes after shutdown", burst.wetness < wet_cut, "%.3f -> %.3f" % [wet_cut, burst.wetness])

	# Rewind resets state.
	burst.observe(0, "gasoline_light", "p51d-mustang-120", true, 0.5, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0)
	_check("tick rewind resets deposits", burst.oil_deposit == 0.0 and burst.soot_deposit == 0.0 and burst.flow_phase == 0.0)

	# Family chemistry: glow_oil is oil-dominant vs gasoline_light higher soot; Corsair radial deposits more than P-51.
	var glow2 := OilMarks.OilMarkState.new()
	var glow4 := OilMarks.OilMarkState.new()
	var p51 := OilMarks.OilMarkState.new()
	var f4u := OilMarks.OilMarkState.new()
	for step in 80:
		var t := step * 24
		glow2.observe(t, "glow_oil", "jensen-das-ugly-stik-60", true, 0.6, 0.6, 20.0, 8.0, 0.3, 0.2, 0.0)
		glow4.observe(t, "glow_four_stroke", "jensen-das-ugly-stik-60", true, 0.6, 0.6, 20.0, 8.0, 0.3, 0.2, 0.0)
		p51.observe(t, "gasoline_light", "p51d-mustang-120", true, 0.6, 0.6, 20.0, 8.0, 0.3, 0.2, 0.0)
		f4u.observe(t, "gasoline_light", "f4u-corsair-250", true, 0.6, 0.6, 20.0, 8.0, 0.3, 0.2, 0.0)
	_check("glow 2T is more oil-dominant than gasoline",
		glow2.oil_deposit / maxf(glow2.soot_deposit, 1e-5) > p51.oil_deposit / maxf(p51.soot_deposit, 1e-5))
	_check("glow 2T deposits more oil than glow 4T", glow2.oil_deposit > glow4.oil_deposit)
	_check("Corsair radial deposits more oil and soot than P-51D",
		f4u.oil_deposit > p51.oil_deposit and f4u.soot_deposit > p51.soot_deposit)


func _test_airframe_conformance() -> void:
	for entry: Dictionary in COMBUSTION_AIRCRAFT:
		var aid: String = entry.id
		var plane: Dictionary = AirplaneBuilder.build(aid)
		var model_root: Node3D = plane.root
		root.add_child(model_root)
		await process_frame
		var oil := OilMarks.new()
		var ok: bool = oil.configure(model_root, plane.get("exhausts", []), entry.propulsion, aid)
		var st := oil.stats()
		_check("%s configure() succeeds" % aid, ok, str(st))
		if ok:
			_check("%s mesh vertex/triangle counts valid" % aid,
				int(st.vertex_count) >= 100 and int(st.triangle_count) >= 100,
				"v=%d t=%d cov=%.2f" % [int(st.vertex_count), int(st.triangle_count), float(st.valid_coverage)])
			_check("%s valid_coverage >= 0.65" % aid, float(st.valid_coverage) >= 0.65, "%.3f" % float(st.valid_coverage))
			var outlet_pos: Vector3 = plane.get("exhausts", [{}])[0].get("position", Vector3.ZERO)
			var anchor_pt: Vector3 = st.anchor_point
			var anchor_n: Vector3 = st.anchor_normal
			_check("%s anchor lies within 0.15 m of exhaust outlet" % aid,
				anchor_pt.distance_to(outlet_pos) <= 0.15,
				"dist=%.4f anchor=%s outlet=%s" % [anchor_pt.distance_to(outlet_pos), str(anchor_pt), str(outlet_pos)])
			if aid == "f4u-corsair-250":
				_check("%s anchor is on lower-left exterior" % aid,
					anchor_pt.x < 0.0 and anchor_pt.y < 0.0 and anchor_n.x < -0.1,
					"anchor=%s n=%s" % [str(anchor_pt), str(anchor_n)])
			elif aid == "jensen-das-ugly-stik-60":
				_check("%s anchor is on +X fuselage flank" % aid,
					anchor_pt.x > 0.0 and anchor_n.x > 0.7,
					"anchor=%s n=%s" % [str(anchor_pt), str(anchor_n)])
			elif aid in ["p51d-mustang-120", "big-gasser-123"]:
				_check("%s anchor faces downward on belly" % aid,
					anchor_n.y < -0.7,
					"anchor=%s n=%s" % [str(anchor_pt), str(anchor_n)])
			var mi := model_root.get_node_or_null("ExhaustOilMarks") as MeshInstance3D
			_check("%s ExhaustOilMarks metadata and shadow settings" % aid,
				mi != null and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				and bool(mi.get_meta("airframe_scuff_skip", false))
				and bool(mi.get_meta("crash_no_bounds", false))
				and bool(mi.get_meta("exhaust_oil_mark", false)))
			_check("%s starts hidden when clean" % aid, mi != null and not mi.visible)

			# Surface distance check for every valid vertex (color.a > 0.5).
			var bad_dist := _max_valid_vertex_distance(model_root, mi)
			_check("%s valid vertices lie within 3.0 mm of airframe skin" % aid,
				bad_dist <= 0.003, "max_dist=%.4f m" % bad_dist)

			# Accumulate oil -> visible; Low detail -> hidden; reset -> hidden.
			for step in 40:
				oil.observe(step * 24, true, 0.7, 0.85, 22.0, 10.0, 0.8, 0.7, 0.0)
			oil.apply(true)
			_check("%s becomes visible after oil accumulates" % aid, mi != null and mi.visible)
			oil.apply(false)
			_check("%s hides on Low detail" % aid, mi != null and not mi.visible)
			oil.apply(true)
			oil.reset()
			_check("%s resets cleanly and hides" % aid, mi != null and not mi.visible and oil.state.oil_deposit == 0.0)
		oil.cleanup()
		model_root.queue_free()
		await process_frame


func _max_valid_vertex_distance(model_root: Node3D, mi: MeshInstance3D) -> float:
	if mi == null or mi.mesh == null:
		return INF
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var candidates: Array[Dictionary] = []
	for item in model_root.find_children("*", "MeshInstance3D", true, false):
		var m := item as MeshInstance3D
		if not OilMarks._eligible_mesh(m, model_root):
			continue
		var xf := OilMarks._local_to_root(m, model_root)
		var faces := AircraftDetail.scuff_faces(model_root, m.mesh)
		if faces.is_empty():
			continue
		faces = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * OilMarks.MM), Vector3.ZERO) * faces
		var bvh := TriangleMesh.new()
		if not bvh.create_from_faces(faces):
			continue
		candidates.append({"node": m, "bvh": bvh, "xf": xf, "inv": xf.affine_inverse(), "basis": xf.basis, "local_aabb": m.get_aabb().grow(0.01)})
	var worst := 0.0
	for i in verts.size():
		if cols[i].a <= 0.5:
			continue
		var p := verts[i]
		var n := norms[i].normalized()
		var hit := OilMarks._cast_nearest(candidates, p + n * 0.008, p - n * 0.008, p)
		if hit.is_empty():
			return INF
		worst = maxf(worst, (hit.point as Vector3).distance_to(p))
	return worst


func _test_non_combustion() -> void:
	for entry: Dictionary in NON_COMBUSTION_AIRCRAFT:
		var aid: String = entry.id
		var plane: Dictionary = AirplaneBuilder.build(aid)
		var model_root: Node3D = plane.root
		root.add_child(model_root)
		await process_frame
		var oil := OilMarks.new()
		var ok: bool = oil.configure(model_root, plane.get("exhausts", []), entry.propulsion, aid)
		_check("%s non-combustion returns configure()==false" % aid, not ok)
		_check("%s attaches zero ExhaustOilMarks nodes" % aid, model_root.get_node_or_null("ExhaustOilMarks") == null)
		oil.cleanup()
		model_root.queue_free()
		await process_frame


func _test_live_flights() -> void:
	for aid: String in ["p51d-mustang-120", "f4u-corsair-250", "jensen-das-ugly-stik-60"]:
		var flight: Node = load("res://main.tscn").instantiate()
		flight.aircraft_id = aid
		flight.interactive_start = true
		flight.external_controller_selection = true
		flight.start_choice = "runway"
		flight.crash_effects_enabled = false
		flight.accident_reports_enabled = false
		flight.set_user_args(PackedStringArray([
			"--aircraft=" + aid,
			"--quick-flight",
			"--soundscape=off",
			"--birds=off",
			"--companions=0",
			"--presentation-cadence=0",
			"--accident-report=off",
		]))
		root.add_child(flight)
		await process_frame
		flight.set_process(false)
		flight.set_process_unhandled_input(false)
		flight.session.set_physics_process(false)
		flight.session.sim.set_physics_process(false)
		flight.session.input_enabled = false
		flight.session.crash_auto_restart = false
		flight.session.sim.process_mode = Node.PROCESS_MODE_DISABLED
		flight.set_overlays_visible(false)
		flight.session.sim.set_paused(false)
		flight._wheel_brake_key_held = true

		_check("live %s has _oil_marks configured" % aid, flight._oil_marks != null)
		if flight._oil_marks != null:
			flight.session.sim.inputs[3] = 0.0
			for i in 120:
				flight.session.sim.step()
			flight._flush_presentation_observers()
			flight._update_smoke(flight.session.sim.time())
			flight.session.sim.inputs[3] = 0.95
			flight._wheel_brake_key_held = false
			for i in 360:
				flight.session.sim.step()
			flight._flush_presentation_observers()
			flight._update_smoke(flight.session.sim.time())
			var st: Dictionary = flight._oil_marks.stats()
			_check("live %s accumulates oil during startup + throttle snap" % aid,
				float(st.oil_deposit) > 0.01 and bool(st.visible),
				"oil=%.4f soot=%.4f wet=%.3f vis=%s" % [float(st.oil_deposit), float(st.soot_deposit), float(st.wetness), str(st.visible)])
			flight._on_resetting()
			var st_after: Dictionary = flight._oil_marks.stats()
			_check("live %s clears oil marks on _on_resetting()" % aid,
				float(st_after.oil_deposit) == 0.0 and not bool(st_after.visible))
		flight.queue_free()
		await process_frame
		await process_frame
