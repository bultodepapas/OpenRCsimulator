extends SceneTree

const Field := preload("res://data/field_loader.gd")
const Loader := preload("res://data/lake_loader.gd")
const GroundStart := preload("res://physics/ground_start.gd")
const Hull := preload("res://physics/hull_contact.gd")
const Lake := preload("res://physics/lake_surface.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Flight := preload("res://sim/flight_session.gd")
const Analytic := preload("res://tests/fixtures/hull_contact_covered_reference.gd")

const FIELD_PATH := "res://landscapes/kyoto_pontocho/field.json"
const LAKE_PATH := "res://landscapes/kyoto_pontocho/kyoto_river.json"

var lake: Dictionary
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var field := Field.load_from(FIELD_PATH)
	var loaded := Loader.load_from(LAKE_PATH)
	if not field.ok or not loaded.ok:
		printerr("Cannot load the Kyoto runway and Kamo polygons")
		quit(1)
		return
	lake = loaded.lake
	var session := Flight.new()
	session.input_enabled = false
	session.crash_auto_restart = false
	session.soft_hull_contacts = true
	root.add_child(session)
	session.set_physics_process(false)
	session.setup()
	session.sim.process_mode = Node.PROCESS_MODE_DISABLED
	if not session.is_flyable() or not session.set_field(field.field) or not session.set_lake_context(lake):
		printerr("Cannot start the fixed-wing Kyoto flight fixture")
		session.free()
		quit(1)
		return
	var disc: Dictionary = session._prop_disc
	var level := M.q_from_euler(0.0, 0.0, 0.0)
	var threshold := GroundStart.threshold(field.field)
	var start := M.v3(threshold.north, threshold.east, -0.18)
	_check("dry threshold inside the old rectangle skips the rim", not Hull._disc_near_lake(_pose(start, level, disc), disc, lake)
		and not Lake._outside_expanded_polygon_aabb(lake.bank_ne_m, start[0], start[1], 0.0))
	# The bank changes direction at N25.2/E53. One offset sits in the dry
	# indentation, and the other crosses its slanted bank face.
	var sites := [start, M.v3(25.0, 52.0, 0.01), M.v3(25.30, 53.5, 0.01), M.v3(46.0, 37.0, 1.23)]
	var poses := [level, M.q_from_euler(1.22, -0.50, 0.36), M.q_from_euler(-1.4, -PI / 2.0, 0.9)]
	for i in sites.size():
		for j in poses.size():
			for time_s: float in [0.0, 1.45]:
				_parity("site %d attitude %d at %.2f s" % [i, j, time_s], _pose(sites[i], poses[j], disc), disc, time_s)
	var water := _pose(sites[3], poses[2], disc)
	var at_zero := Hull.prop_disc_depth(water, disc, lake, 0.0)
	var later := Hull.prop_disc_depth(water, disc, lake, 1.45)
	_check("moving Kamo surface changes the contact depth", absf(at_zero.depth - later.depth) > 0.003)

	# This bank edge lies on N25.2 at E37. Offset its normal by the padded
	# radius and the polygon's edge tolerance. Float32 would alias these poses.
	var edge := 25.2 - (5.0 * float(disc.radius) + 0.001) - Lake.EDGE_EPSILON_M
	for side: int in [-1, 1]:
		var state := _pose(M.v3(edge + side * 2.0e-10, 37.0, 0.02), level, disc)
		_check("signed-distance precision at side %d" % side, Hull._disc_near_lake(state, disc, lake) == (side > 0))
		_parity("grazing padding at side %d" % side, state, disc, 0.125)
		var tip_north := 25.2 + side * 0.000001
		var tip := Lake.sample_terrain_validated(lake, tip_north, 37.0)
		_check("physical bank separates the two grazing tips", bool(tip.covered) == (side > 0))
		var grazing_hub := M.v3(tip_north - float(disc.radius), 37.0, 0.02)
		_parity("rim tangent to the bank at side %d" % side,
			_pose(grazing_hub, M.q_from_euler(0.0, -PI / 2.0, 0.0), disc), disc, 1.55)
	var biggest := Hull.prop_disc({diameter = 2.0, offset = M.v3(0.0, 0.0, 0.0)})
	for tilt: float in [0.9e-9, 1.1e-9]:
		var nose_down := M.q_from_euler(0.0, -PI / 2.0 + tilt, 0.0)
		_parity("largest supported propeller near vertical, tilt %.12f" % tilt, _pose(start, nose_down, biggest), biggest, 0.0)

	# On the sloping bank the hub clears the terrain by 1 cm. The nearly
	# horizontal disc reaches higher ground near its outer rim.
	var terrain := Lake.sample_terrain_validated(lake, 26.70, 37.0)
	var hub := M.v3(26.70, 37.0, terrain.ground_down_m - 0.01)
	var bank_state := _pose(hub, M.q_from_euler(0.0, -PI / 2.0, 0.0), disc)
	_parity("bank rim strike", bank_state, disc, 0.0)
	var analytic := Analytic.prop_disc_depth(bank_state, disc, lake, 0.0)
	var actual := Hull.prop_disc_depth(bank_state, disc, lake, 0.0)
	_check("bank rim penetrates while the analytic hub clears", analytic.depth < -0.009 and actual.depth > 0.005)
	_check("prescribed bank pose is accepted", session.sim.reset(bank_state))
	session.resume()
	session._session_after_input()
	_check("powered Jensen strikes the bank, stops the engine and retains the airframe",
		not session.prop_strike.is_empty() and not session.engine_running and session.crash.is_empty())
	session.free()
	print("Kyoto propeller clearance: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _pose(hub: PackedFloat64Array, attitude: PackedFloat64Array, disc: Dictionary) -> PackedFloat64Array:
	var origin := M.sub(hub, M.q_rotate(attitude, disc.hub))
	return RB.make_state(origin, M.v3(0.0, 0.0, 0.0), attitude, M.v3(0.0, 0.0, 0.0))


func _parity(label: String, state: PackedFloat64Array, disc: Dictionary, time_s: float) -> void:
	# Reconstruct the pre-cull calculation at 92e13080f. The historical analytic
	# fixture uses the full terrain query. Call the existing 64-point rim evaluator
	# unconditionally, bypassing both the original rectangle and the candidate cull.
	var expected := Analytic.prop_disc_depth(state, disc, lake, time_s)
	var rim := Hull._deepest_rim_point(state, disc, lake, time_s)
	if float(rim.depth) > float(expected.depth) + 1.0e-9:
		expected = rim
	var actual := Hull.prop_disc_depth(state, disc, lake, time_s)
	var expected_values := PackedFloat64Array([expected.depth])
	expected_values.append_array(expected.point_ned)
	var actual_values := PackedFloat64Array([actual.depth])
	actual_values.append_array(actual.point_ned)
	_check(label + " reproduces the depth and contact coordinates bit for bit",
		expected_values.to_byte_array() == actual_values.to_byte_array())


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)
