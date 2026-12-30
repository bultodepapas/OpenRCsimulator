# E3b2: runway start in static equilibrium. The threshold spot from the field; the two-stage solve converges; after
# 1 s (and 10 s) at idle the airplane has not moved (|v| < 1e-6 m/s), ΣN = m·g + the idle thrust's downward part within 0.1 %, attitude within 0.1° of
# the solve, every wheel still stuck. Independent checks: anchors balance the thrust, the nose load matches a
# quasi-static moment balance with thrust, the lean onto the anchors is T/Σk. Aircraft without stiction are refused.
# Run: godot --headless --path . --script res://tests/test_runway_start.gd
extends SceneTree

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Ground := preload("res://physics/ground_contact.gd")
const GroundStart := preload("res://physics/ground_start.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const Slipstream := preload("res://physics/slipstream.gd")
const Air := preload("res://physics/air_data.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Trial := preload("res://workshop/trial.gd")
const Qualification := preload("res://workshop/start_qualification.gd")
const WindConfig := preload("res://physics/wind_config.gd")
const StartErrorText := preload("res://ui/start_error_text.gd")

const G := 9.80665

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _initialize() -> void:
	var f := FieldLoader.load_from()
	_check("default field loads", f.ok)
	var field: Dictionary = f.field
	var spot := GroundStart.threshold(field)
	var runway: Dictionary = {}
	for s in field.surfaces:
		if s.type == "runway":
			runway = s
	_check("threshold: west end + 3 m, runway centre line, heading east", spot.ok and spot.north == runway.center_north
		and spot.east == runway.center_east - runway.length_east_west / 2.0 + 3.0 and spot.heading == PI / 2.0, str(spot))
	var west := GroundStart.threshold(field, false)
	_check("west-bound threshold: east end − 3 m, heading west", west.ok and west.east == runway.center_east + runway.length_east_west / 2.0 - 3.0
		and west.heading == -PI / 2.0)
	_check("a field without a runway has no threshold", not GroundStart.threshold({ surfaces = [] }).ok)

	var session := FlightSession.new()
	session.setup()
	root.add_child(session)
	session.input_enabled = false
	_check("Stik session on the field", session.set_field(field))
	var ok: bool = session.reset_on_runway(spot.north, spot.east, spot.heading)
	_check("runway start solves and resets", ok and session.sim.fault_reason.is_empty())
	if not ok:
		print("%d checks, %d failed" % [_count, _failures])
		quit(1)
		return
	var model: Dictionary = session.aircraft.model
	var gear: Dictionary = model.landing_gear
	var solved: PackedFloat64Array = session.sim.state.duplicate()
	var anchors: PackedFloat64Array = session.sim.aux.slice(FlightSession.AUX_ANCHORS, FlightSession.AUX_ANCHORS + 9)
	_check("every wheel starts stuck, engine idling at closed throttle", anchors[2] == 1.0 and anchors[5] == 1.0 and anchors[8] == 1.0
		and session.engine_running and session.sim.inputs[3] == 0.0 and session.sim.aux[0] == float(model.propulsion.idle_rpm))
	_physics_checks(session, model, gear, solved, anchors, spot)
	# Run 1 s, then 10 s: nothing moves.
	var worst_v := 0.0
	var worst_w := 0.0
	var one_second: PackedFloat64Array
	for i in roundi(10.0 / session.sim.dt()):
		session.sim.step()
		var s: PackedFloat64Array = session.sim.state
		worst_v = maxf(worst_v, sqrt(s[RB.VEL] ** 2 + s[RB.VEL + 1] ** 2 + s[RB.VEL + 2] ** 2))
		worst_w = maxf(worst_w, sqrt(s[RB.RATE] ** 2 + s[RB.RATE + 1] ** 2 + s[RB.RATE + 2] ** 2))
		if i + 1 == roundi(1.0 / session.sim.dt()):
			one_second = s.duplicate()
			_check("after 1 s: |v| < 1e-6 m/s", worst_v < 1e-6, "max %s m/s" % String.num_scientific(worst_v))
			var n_sum := _normal_sum(one_second, gear, session.ground_surfaces)
			var weight: float = model.mass_kg * G
			# The idle thrust, tilted by the nose-down lean, presses down too (FUEL-05f's forward CG leans the nose further).
			var idle_thrust: float = Propulsion.thrust_torque(PackedFloat64Array([0.0, 0.0, 0.0]), session.sim.aux[0],
				model.propulsion, Air.RHO_SEA_LEVEL)[0]
			var t_down: float = _rows(one_second)[2][0] * idle_thrust
			_check("after 1 s: ΣN = m·g + the idle thrust's downward component %.4f N within 0.1 %%" % t_down,
				absf(n_sum - weight - t_down) < 0.001 * weight, "%.5f N vs %.5f N" % [n_sum, weight + t_down])
			_check("after 1 s: attitude within 0.1° of the solve", _angle(one_second, solved) < deg_to_rad(0.1),
				"%s°" % String.num_scientific(rad_to_deg(_angle(one_second, solved))))
	var s10: PackedFloat64Array = session.sim.state
	var a10: PackedFloat64Array = session.sim.aux.slice(FlightSession.AUX_ANCHORS, FlightSession.AUX_ANCHORS + 9)
	var moved := sqrt((s10[RB.POS] - solved[RB.POS]) ** 2 + (s10[RB.POS + 1] - solved[RB.POS + 1]) ** 2)
	_check("10 s at idle: |v| and |ω| < 1e-6 throughout, moved < 1 µm, anchors unchanged", worst_v < 1e-6 and worst_w < 1e-6
		and moved < 1e-6 and a10 == anchors, "v %s, ω %s, %s m" % [String.num_scientific(worst_v), String.num_scientific(worst_w), String.num_scientific(moved)])
	# The other end of the runway works too.
	_check("west-bound runway start solves", session.reset_on_runway(west.north, west.east, west.heading))
	_refusals(field)
	_capacity_retry(field)
	_friction_sharing(field)
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func _physics_checks(session: Node, model: Dictionary, gear: Dictionary, solved: PackedFloat64Array, anchors: PackedFloat64Array, spot: Dictionary) -> void:
	var rows := _rows(solved)
	var thrust: float = Propulsion.thrust_torque(PackedFloat64Array([0.0, 0.0, 0.0]), session.sim.aux[0], model.propulsion, Air.RHO_SEA_LEVEL)[0]
	var ground := Ground.loads(solved, gear, session.sim.aux[3], session.ground_surfaces, anchors, session.sim.continuous.slice(session.wheel_index()))
	# FWU-34: an idling propeller's wake also loads the tail at rest (the Stik family carries the segmented wake since
	# docs/research/fixed-wing-unification/FWU-stik-family-promotion.md); it is part of the static balance.
	var lag: int = session.downwash_index()
	var wash := Slipstream.loads(solved, Air.compute(solved, M.v3(0.0, 0.0, 0.0), Air.RHO_SEA_LEVEL), session._deflections(session.sim.aux),
		model, session.sim.aux[0], Air.RHO_SEA_LEVEL, session.sim.aux[lag] if lag >= 0 else NAN)
	# Horizontal balance in NED: thrust along body x, the wake's force and the ground's tangential force.
	var gn: float = rows[0][0] * ground[0] + rows[0][1] * ground[1] + rows[0][2] * ground[2]
	var ge: float = rows[1][0] * ground[0] + rows[1][1] * ground[1] + rows[1][2] * ground[2]
	var tn: float = rows[0][0] * thrust + rows[0][0] * wash[0] + rows[0][1] * wash[1] + rows[0][2] * wash[2]
	var te: float = rows[1][0] * thrust + rows[1][0] * wash[0] + rows[1][1] * wash[1] + rows[1][2] * wash[2]
	_check("anchors hold the idle thrust and wake: Σ horizontal = 0 within 1e-9 N", absf(gn + tn) < 1e-9 and absf(ge + te) < 1e-9,
		"thrust %.4f N, wake [%.6f, %.6f, %.6f] N, ground north %s N, east %.6f N" % [thrust, wash[0], wash[1], wash[2], String.num_scientific(gn), ge])
	# Lean onto the anchors relative to the engine-off rest pose: T/Σk.
	var sum_k := 0.0
	for c in gear.contacts:
		sum_k += c.anchor_stiffness
	var rest := GroundStart.solve(model, session.ground_surfaces, spot.north, spot.east, spot.heading,
		session._deflections(session.sim.aux), session.sim.aux[3], session.sim.aux[0], Air.RHO_SEA_LEVEL, G, PackedFloat64Array([0.0, 0.0, 0.0]), true)
	# Each wheel's ground point leans past its anchor by about T/Σk (the springs act at the wheels, not at the CG).
	var lean := INF
	var lean_max := 0.0
	for i in gear.contacts.size():
		var r: PackedFloat64Array = gear.contacts[i].position
		var p_e: float = solved[RB.POS + 1] + rows[1][0] * r[0] + rows[1][1] * r[1] + rows[1][2] * r[2]
		var d: float = p_e - anchors[i * Ground.ANCHOR_STRIDE + 1]
		lean = minf(lean, d)
		lean_max = maxf(lean_max, d)
	_check("solve converged (residual < 1e-11 in %d iterations) and is the session's start" % rest.iterations,
		rest.ok and rest.residual < GroundStart.TOLERANCE and rest.state == solved)
	_check("each wheel leans past its anchor by ≈ T/Σk = %.3f mm (within 5 %%)" % (thrust / sum_k * 1000.0),
		absf(lean - thrust / sum_k) < 0.05 * thrust / sum_k and absf(lean_max - thrust / sum_k) < 0.05 * thrust / sum_k,
		"%.4f–%.4f mm" % [lean * 1000.0, lean_max * 1000.0])
	# Nose load from a side-view balance in world axes at the solved attitude (heading east: X east, Z up), using only
	# geometry and equilibrium: vertical ΣN + T_Z = W and moments about the CG, with the anchors' horizontal pull shared
	# by spring stiffness at the wheels' ground points.
	var weight: float = model.mass_kg * G
	var t_x: float = rows[1][0] * thrust # east component of the thrust (body x)
	var t_z: float = -rows[2][0] * thrust # up component
	var p_r: PackedFloat64Array = M.v3(-model.propulsion.offset[0], model.propulsion.offset[1], -model.propulsion.offset[2])
	var p_x: float = rows[1][0] * p_r[0] + rows[1][1] * p_r[1] + rows[1][2] * p_r[2]
	var p_z: float = -(rows[2][0] * p_r[0] + rows[2][1] * p_r[1] + rows[2][2] * p_r[2])
	var xs := PackedFloat64Array()
	var zs := PackedFloat64Array()
	for c in gear.contacts:
		var r: PackedFloat64Array = c.position
		xs.append(rows[1][0] * r[0] + rows[1][1] * r[1] + rows[1][2] * r[2])
		zs.append(-(rows[2][0] * r[0] + rows[2][1] * r[1] + rows[2][2] * r[2]))
	# Unknowns: mains total N_m (at the mains' mean X) and nose N_n. Tangential pull per wheel f_i = −(k_i/Σk)·T_X.
	var x_m: float = 0.5 * (xs[0] + xs[1])
	var friction_moment := 0.0
	for i in 3:
		friction_moment += -zs[i] * (-gear.contacts[i].anchor_stiffness / sum_k * t_x)
	var thrust_moment: float = p_x * t_z - p_z * t_x
	# N_m + N_n = W − T_Z ; x_m·N_m + x_n·N_n + friction_moment + thrust_moment = 0
	var vertical: float = weight - t_z
	var w_up: float = -(rows[2][0] * wash[0] + rows[2][1] * wash[1] + rows[2][2] * wash[2])
	var nose_expect: float = (-(friction_moment + thrust_moment) - x_m * vertical) / (xs[2] - x_m)
	var comp := Ground.compressions(solved, gear, session.ground_surfaces)
	var nose: float = gear.contacts[2].stiffness * comp[2]
	_check("nose load %.4f N matches the world side-view moment balance %.4f N within 0.5 %%" % [nose, nose_expect], absf(nose - nose_expect) < 0.005 * nose_expect)
	# On micro-relief, normals and anchor forces are tilted. Compare total upward support,
	# not the sum of scalar normal magnitudes, with the independent vertical weight/thrust balance.
	var support_up: float = -(rows[2][0] * ground[0] + rows[2][1] * ground[1] + rows[2][2] * ground[2])
	_check("terrain-projected ground support balances weight, vertical thrust and the wake's lift within 1e-9 N",
		absf(support_up - (vertical - w_up)) < 1e-9, "support %.9f N, expected %.9f N" % [support_up, vertical - w_up])


## FWU runway idle stage: after the authored 10 mm / 0.1° caps refuse, the solver retries once with caps raised to the
## pose change its anchor springs allow inside their own friction capacity. A 1.5× Workshop Stik needs 10.2 mm.
func _capacity_retry(field: Dictionary) -> void:
	var stik: Dictionary = Catalog.entry(Catalog.DEFAULT_ID)
	var frozen: Dictionary = Trial.freeze({"base_id": Catalog.DEFAULT_ID, "base_bytes": FileAccess.get_file_as_bytes(str(stik.data)),
		"recipe": {"scale": 1.5}})
	var scaled: Dictionary = Qualification.qualify(frozen, field, WindConfig.defaults(), "runway") if frozen.get("ok", false) else {}
	var diagnostics: Dictionary = scaled.get("diagnostics", {}).get("runway_diagnostics", {})
	var retry: Dictionary = diagnostics.get("capacity_fallback", {})
	var shift: PackedFloat64Array = diagnostics.get("achieved_minus_requested", PackedFloat64Array())
	var offset: float = sqrt(shift[0] * shift[0] + shift[1] * shift[1]) if shift.size() == 4 else INF
	_check("1.5× Workshop Stik starts through the capacity retry, offset beyond 10 mm but inside the derived cap",
		scaled.get("available", false) and retry.get("accepted", false) and offset > 0.010
		and offset <= float(retry.get("horizontal_cap_m", 0.0)) + 1e-9
		and absf(shift[3]) <= float(retry.get("heading_cap_rad", 0.0)) + 1e-9
		and not diagnostics.has("friction_sharing_fallback"),
		"offset %.3f mm, cap %.3f mm" % [offset * 1000.0, float(retry.get("horizontal_cap_m", NAN)) * 1000.0])
	# FWU 2026-12-18: the Stik's crosswind start was refused on a main wheel's fore-aft hold with the springs sharing the
	# load by stiffness (1.62 of that wheel's capacity); a sharing inside every limit exists (0.74, exact min-max 0.743),
	# so the friction-sharing fallback now starts it (docs/research/fixed-wing-unification/FWU-runway-idle-stage.md).
	var spot := GroundStart.threshold(field)
	var windy := FlightSession.new()
	windy.setup()
	root.add_child(windy)
	windy.input_enabled = false
	windy.setup_weather(WindConfig.preset("crosswind"))
	windy.reset()
	windy.input_enabled = false
	windy.set_field(field)
	var started: bool = windy.reset_on_runway(spot.north, spot.east, spot.heading)
	var windy_diagnostics: Dictionary = windy.runway_start_outcome.get("diagnostics", {})
	_check("Stik crosswind start: the idle solve and the capacity retry refuse, the friction-sharing fallback starts it",
		started and not windy_diagnostics.get("capacity_fallback", {}).get("accepted", true)
		and windy_diagnostics.get("friction_sharing_fallback", {}).get("accepted", false), str(windy.start_error))
	if started:
		_shared_start_holds("Stik crosswind", windy, windy_diagnostics)
	windy.queue_free()


## FWU runway idle stage, friction-sharing fallback. A synthetic light-tail Mega Stick (the stock data with both main
## contacts 100 mm aft: engine-off tail load 9 % of weight) saturates its tail wheel's fore-aft hold at idle while the
## mains have spare (requests −0.79 / 0.79 N at the tail, −3.9 / 5.3 and −4.0 / 5.1 N at the mains). The idle solve and
## the capacity retry refuse; the fallback shares the friction, re-seats the anchors and starts it. With a quarter of the
## rolling resistance the holds total less than the idle thrust needs, and the start still refuses with its message.
func _friction_sharing(field: Dictionary) -> void:
	var spot := GroundStart.threshold(field)
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/aircraft/mega_stick.json"))
	for contact: Dictionary in source.landing_gear.contacts:
		if str(contact.name).begins_with("main"):
			contact.position.value[0] = float(contact.position.value[0]) + 0.100
	var light := _fixture_session(source, "user://test_runway_light_tail.json", field)
	var started: bool = light.reset_on_runway(spot.north, spot.east, spot.heading)
	var diagnostics: Dictionary = light.runway_start_outcome.get("diagnostics", {})
	var rest: PackedFloat64Array = light.runway_start_outcome.get("rest_state", PackedFloat64Array())
	var gear: Dictionary = light.aircraft.model.landing_gear
	var tail_share := NAN
	if rest.size() == 13:
		var compression := Ground.compressions(rest, gear, light.ground_surfaces)
		tail_share = float(gear.contacts[2].stiffness) * compression[2] / (float(light.aircraft.model.mass_kg) * light.sim.gravity)
	_check("light-tail fixture: engine-off tail load 7–10 % of weight", tail_share >= 0.07 and tail_share <= 0.10,
		"%.2f %%" % (tail_share * 100.0))
	_check("light-tail fixture: the idle solve and the capacity retry refuse, the friction-sharing fallback starts it",
		started and not diagnostics.get("capacity_fallback", {}).get("accepted", true)
		and diagnostics.get("friction_sharing_fallback", {}).get("accepted", false), str(light.start_error))
	if started:
		_shared_start_holds("light-tail fixture", light, diagnostics)
	var light_outcome: Dictionary = light.runway_start_outcome.duplicate(true)
	light.queue_free()
	# The same fixture with a quarter of the rolling resistance: every hold together is below the idle pull.
	source.landing_gear.rolling_resistance.value = float(source.landing_gear.rolling_resistance.value) * 0.25
	var weak := _fixture_session(source, "user://test_runway_light_tail_weak.json", field)
	var refused: bool = not weak.reset_on_runway(spot.north, spot.east, spot.heading)
	var sharing: Dictionary = weak.runway_start_outcome.get("diagnostics", {}).get("friction_sharing_fallback", {})
	_check("holds below the idle pull: still refused with the unchanged message; the fallback reports what binds",
		refused and weak.start_error.ends_with("idle support pose unresolved: bounded line search found no feasible descent step")
		and not sharing.get("accepted", true) and str(sharing.get("reason", "")) == "friction needed exceeds capacity"
		and float(sharing.get("largest_fraction", 0.0)) > 1.0 and not str(sharing.get("binds", "")).is_empty(),
		"%s; %s at %s" % [weak.start_error, sharing.get("binds", ""), sharing.get("largest_fraction", "")])
	_check("a player reads plain words, and any other refusal keeps its own",
		StartErrorText.for_player(weak.start_error, weak.runway_start_outcome) == StartErrorText.CANNOT_HOLD
		and StartErrorText.for_player("other", {}) == "other" and StartErrorText.for_player("other", light_outcome) == "other")
	for locale: String in ["de", "es", "fr", "it", "ja", "pt_BR", "ru", "zh_Hans"]:
		_check("the start message is translated: " + locale,
			TranslationServer.get_translation_object(locale).get_message(StartErrorText.CANNOT_HOLD) != &"")
	weak.queue_free()
	for path in ["user://test_runway_light_tail.json", "user://test_runway_light_tail_weak.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _fixture_session(source: Dictionary, path: String, field: Dictionary) -> Node:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(source))
	file.close()
	var session := FlightSession.new()
	session.setup(path)
	root.add_child(session)
	session.input_enabled = false
	session.set_field(field)
	return session


## A start the fallback admitted: the anchors moved instead of the airplane (offset < 1 mm), every stuck spring is at or
## below (1 − margin) of its capacity in the session's own state, and 10 s at idle move nothing and change no anchor.
func _shared_start_holds(label: String, session: Node, diagnostics: Dictionary) -> void:
	var gear: Dictionary = session.aircraft.model.landing_gear
	var n: int = gear.contacts.size()
	var anchors: PackedFloat64Array = session.sim.aux.slice(FlightSession.AUX_ANCHORS, FlightSession.AUX_ANCHORS + 3 * n)
	var support: Dictionary = GroundStart._contact_feasibility(session.sim.state, gear, session.ground_surfaces, anchors, true,
		session.sim.aux[3], session.wheel_count() > 0)
	var largest := 0.0
	for c: Dictionary in support.get("contacts", []):
		var along := float(c.longitudinal_anchor_request_n)
		var across := float(c.lateral_anchor_request_n)
		largest = maxf(largest, maxf(absf(along) / float(c.longitudinal_hold_limit_n),
			sqrt(along * along + across * across) / float(c.lateral_friction_limit_n)))
	_check(label + ": every stuck spring at or below %.0f %% of its capacity in the session's state" % (100.0 * (1.0 - GroundStart.SHARING_MARGIN)),
		support.get("ok", false) and largest <= 1.0 - GroundStart.SHARING_MARGIN, "%.4f" % largest)
	var shift: PackedFloat64Array = diagnostics.get("achieved_minus_requested", PackedFloat64Array())
	_check(label + ": anchors re-seated instead of moving the airplane (offset < 1 mm, heading < 0.05°)", shift.size() == 4
		and sqrt(shift[0] * shift[0] + shift[1] * shift[1]) < 0.001 and absf(shift[3]) < deg_to_rad(0.05), str(shift))
	var start: PackedFloat64Array = session.sim.state.duplicate()
	var worst_v := 0.0
	var worst_w := 0.0
	var changed := 0
	for i in roundi(10.0 / session.sim.dt()):
		session.sim.step()
		var s: PackedFloat64Array = session.sim.state
		worst_v = maxf(worst_v, sqrt(s[RB.VEL] ** 2 + s[RB.VEL + 1] ** 2 + s[RB.VEL + 2] ** 2))
		worst_w = maxf(worst_w, sqrt(s[RB.RATE] ** 2 + s[RB.RATE + 1] ** 2 + s[RB.RATE + 2] ** 2))
		if session.sim.aux.slice(FlightSession.AUX_ANCHORS, FlightSession.AUX_ANCHORS + 3 * n) != anchors:
			changed += 1
	var s10: PackedFloat64Array = session.sim.state
	var moved := sqrt((s10[RB.POS] - start[RB.POS]) ** 2 + (s10[RB.POS + 1] - start[RB.POS + 1]) ** 2)
	_check(label + ": 10 s at idle, |v| and |ω| < 1e-6, moved < 1e-7 m, attitude within 1e-4°, no anchor change",
		worst_v < 1e-6 and worst_w < 1e-6 and moved < 1e-7 and _angle(s10, start) < deg_to_rad(1e-4) and changed == 0
		and session.sim.fault_reason.is_empty(),
		"v %s, ω %s, %s m, %s°, %d anchor changes" % [String.num_scientific(worst_v), String.num_scientific(worst_w),
			String.num_scientific(moved), String.num_scientific(rad_to_deg(_angle(s10, start))), changed])


func _refusals(field: Dictionary) -> void:
	var spot := GroundStart.threshold(field)
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.entry(Catalog.DEFAULT_ID).data))
	source.landing_gear.erase("breakaway_factor")
	var path := "user://test_runway_no_stiction.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(source))
	file.close()
	var other := FlightSession.new()
	other.setup(path)
	root.add_child(other)
	other.input_enabled = false
	other.set_field(field)
	var refused: bool = not other.reset_on_runway(spot.north, spot.east, spot.heading)
	_check("missing stiction data is refused and keeps its normal flying start", refused and other.is_flyable()
		and -other.sim.state[RB.POS + 2] > 5.0)
	other.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _normal_sum(s: PackedFloat64Array, gear: Dictionary, surfaces := PackedFloat64Array()) -> float:
	var comp := Ground.compressions(s, gear, surfaces)
	var n := 0.0
	for i in comp.size():
		if comp[i] > 0.0:
			n += gear.contacts[i].stiffness * comp[i]
	return n


func _angle(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	var dot := absf(a[RB.ATT] * b[RB.ATT] + a[RB.ATT + 1] * b[RB.ATT + 1] + a[RB.ATT + 2] * b[RB.ATT + 2] + a[RB.ATT + 3] * b[RB.ATT + 3])
	return 2.0 * acos(clampf(dot, 0.0, 1.0))


func _rows(s: PackedFloat64Array) -> Array:
	var w := s[RB.ATT]
	var x := s[RB.ATT + 1]
	var y := s[RB.ATT + 2]
	var z := s[RB.ATT + 3]
	return [
		[1.0 - 2.0 * (y * y + z * z), 2.0 * (x * y - w * z), 2.0 * (x * z + w * y)],
		[2.0 * (x * y + w * z), 1.0 - 2.0 * (x * x + z * z), 2.0 * (y * z - w * x)],
		[2.0 * (x * z - w * y), 2.0 * (y * z + w * x), 1.0 - 2.0 * (x * x + y * y)],
	]
