# RC-TRACK: the RC car circuit on the airplane field. One surface for the wheels, the car course and the
# rendered dirt; hull contact with the raised dirt; solid dressing in the collision world; session identity;
# the flight render budget; and the Automatic setting.
# Run: godot --headless --path app --script res://tests/test_rc_track_flight.gd
extends SceneTree

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Field := preload("res://data/field_loader.gd")
const Course := preload("res://physics/ground_vehicle/airfield_course.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const GroundTerrain := preload("res://physics/ground_terrain.gd")
const GroundSurfaces := preload("res://physics/ground_surfaces.gd")
const Ground := preload("res://physics/ground_contact.gd")
const Collision := preload("res://sim/scenery_collision.gd")
const CollisionWorld := preload("res://scenery/collision_world.gd")
const Session := preload("res://sim/flight_session.gd")
const Flight := preload("res://main.gd")
const GroundActivity := preload("res://vehicles/ground/ground_scene.gd")
const View := preload("res://vehicles/ground/airfield_track_view.gd")
const RcTrackField := preload("res://render/rc_track_field.gd")
const Option := preload("res://scenery/rc_track_option.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const SettingsScreen := preload("res://ui/settings_screen.gd")

var _count := 0
var _failures := 0


func _initialize() -> void:
	await process_frame
	var loaded := Field.load_from()
	var track_result := Track.load_default()
	_check("default field and circuit load", loaded.ok and track_result.ok)
	if not loaded.ok or not track_result.ok:
		quit(1)
		return
	var field: Dictionary = loaded.field
	var track: Dictionary = track_result.track
	var table := GroundSurfaces.load_table()
	var rects: PackedFloat64Array = GroundSurfaces.build(table.table, field).rects
	_test_shared_surface(loaded, track, rects)
	_test_wheels(track, rects)
	_test_session(field, track)
	_test_hud_ground(field, track)
	_test_hull_contact(field, track)
	_test_collision_world(field, track)
	_test_dressing_matches_render(track)
	_test_flight_render(field, track, rects)
	_test_option(field)
	print("%d RC circuit flight checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


## The wheels' composition equals the car course's sampler bit for bit, over the circuit and its margins.
func _test_shared_surface(loaded: Dictionary, track: Dictionary, rects: PackedFloat64Array) -> void:
	var built := Course.build(loaded)
	var course: Dictionary = built.course
	var equal := true
	var max_height := 0.0
	var bounds := Track.bounds_ne(track)
	for ni in range(0, 141):
		var north := lerpf(bounds[0] - 1.0, bounds[1] + 1.0, float(ni) / 140.0)
		for ei in range(0, 177):
			var east := lerpf(bounds[2] - 1.0, bounds[3] + 1.0, float(ei) / 176.0)
			var car: Dictionary = Course.sample(course, north, east)
			var plane := Track.composed(GroundTerrain.sample_validated(north, east, rects), track, north, east)
			equal = equal and car.height_m == plane[0] and car.track_coverage == plane[3]
			max_height = maxf(max_height, float(Track.sample(track, north, east).height_m))
	_check("aircraft terrain equals the car course height and coverage exactly", equal)
	_check("height bound holds the sampled relief", max_height <= Track.max_height_m(track)
		and max_height > float(track.bank_height_m), "max %.4f bound %.4f" % [max_height, Track.max_height_m(track)])
	var outside := Track.sample(track, bounds[0] - 0.01, 0.0)
	_check("relief is zero outside the footprint bounds", float(outside.height_m) == 0.0
		and float(Track.sample(track, 39.6, bounds[3] + 0.01).height_m) == 0.0)


## A wheel on the banked turn is compressed against the raised surface; without the circuit it is airborne.
func _test_wheels(track: Dictionary, rects: PackedFloat64Array) -> void:
	var north := 39.6
	var east := float(track.center_east_m) + float(track.half_straight_m) + float(track.radius_m) + 1.4
	var raised := Track.composed(GroundTerrain.sample_validated(north, east, rects), track, north, east)
	_check("probe point sits on the high side of the bank", raised[0] > 0.5, "h %.4f" % raised[0])
	var gear := {reach = 1.0, contacts = [{name = "probe", position = PackedFloat64Array([0.0, 0.0, 0.0]),
		stiffness = 400.0, damping = 4.0, max_compression = 0.05}], side_friction = 0.6, rolling_resistance = 0.04}
	# CG 1 cm below the circuit surface: compressed with the overlay, 0.5 m clear of the flat field without.
	var state := RB.make_state(PackedFloat64Array([north, east, -(raised[0] - 0.01)]), PackedFloat64Array([0.0, 0.0, 0.0]),
		M.q_from_euler(0.0, 0.0, 0.0), PackedFloat64Array([0.0, 0.0, 0.0]))
	var with_track := Ground.compressions(state, gear, rects, {}, track)
	var without := Ground.compressions(state, gear, rects, {})
	var expected := 0.01 / sqrt(1.0 + raised[1] * raised[1] + raised[2] * raised[2])
	_check("wheel compression follows the circuit surface", absf(with_track[0] - expected) < 1.0e-12,
		"%.9f vs %.9f" % [with_track[0], expected])
	_check("the same wheel is airborne over the flat field", without[0] < -0.4)
	var loads := Ground.evaluate(state, gear, 0.0, rects, PackedFloat64Array(), PackedFloat64Array([0.0]), 0.0, true, {}, track)
	_check("wheel loads push up the circuit normal", loads.loads.size() == 6 and loads.loads[2] < 0.0)
	var no_track := Ground.evaluate(state, gear, 0.0, rects, PackedFloat64Array(), PackedFloat64Array([0.0]), 0.0, true, {})
	_check("no circuit, no wheel load at this height", no_track.loads.is_empty())
	var dirt := Track.surface_factors(track)
	_check("dirt tyre factors are the course's own", is_equal_approx(dirt[0] * Track.DRY_PAVEMENT_MU, float(track.mu))
		and dirt[1] == float(track.rolling) and Track.DRY_PAVEMENT_MU == Course.DRY_PAVEMENT_MU)


func _test_session(field: Dictionary, track: Dictionary) -> void:
	var session := _new_session(field)
	var plain_config: String = session._checkpoint_configuration()
	var plain_identity: Dictionary = session.environment.identity()
	_check("session accepts the validated circuit", session.set_rc_track(track) and not session.rc_track_context().is_empty())
	_check("collision step runs with the circuit alone", session.sim.model.post_tick.is_valid())
	_check("the circuit is part of the configuration hash", session._checkpoint_configuration() != plain_config)
	_check("environment identity names the circuit", str(session.environment.identity().get("rc_track", "")) == Track.identity(track)
		and not plain_identity.has("rc_track"))
	var ground: PackedFloat64Array = session.environment.ground(39.6, 19.4)
	_check("environment ground includes the circuit", ground[0] > 0.3 and ground.size() == 3)
	_check("flight metadata carries the circuit identity", str(session.trace_meta().get("rc_track_identity", "")) == Track.identity(track))
	var malformed := track.duplicate(true)
	malformed.erase("mu")
	_check("an invalid circuit is refused", not session.set_rc_track(malformed) and session.rc_track_identity() == Track.identity(track))
	var checkpoint: Dictionary = session.checkpoint()
	_check("checkpoint records the circuit identity", str(checkpoint.get("rc_track_identity", "")) == Track.identity(track))
	var plain := _new_session(field)
	_check("a session without the circuit refuses its checkpoint", not checkpoint.is_empty() and not plain.restore_checkpoint(checkpoint))
	_check("and the circuit session restores it", session.restore_checkpoint(checkpoint))
	_check("removing the circuit restores the plain identity", session.set_rc_track({})
		and not session.environment.identity().has("rc_track") and session._checkpoint_configuration() == plain_config)
	session.free()
	plain.free()


func _test_hud_ground(field: Dictionary, track: Dictionary) -> void:
	var session := _new_session(field)
	var flight := Flight.new()
	flight.session = session
	flight.field = field
	var camera := Camera3D.new()
	root.add_child(camera)
	flight._camera = camera

	var original_surfaces := session.ground_surfaces
	var north := 12.345
	var east := -8.75
	session.ground_surfaces = PackedFloat64Array()
	session.sim.state = _state([north, east, -2.0], [8.0, 0.0, 3.1])
	_check("flight HUD measures the flat datum", flight._overlay_snapshot().telemetry.height_agl == 2.0)
	session.ground_surfaces = PackedFloat64Array([-INF, INF, -INF, INF, 0.3, GroundTerrain.ROLLING_ROUGH])
	var slope := GroundTerrain.sample(north, east, session.ground_surfaces)
	_check("flight HUD subtracts a sloped field at the same north/east point",
		absf(slope[1]) + absf(slope[2]) > 1.0e-4
		and absf(flight._overlay_snapshot().telemetry.height_agl - (2.0 - slope[0])) < 1.0e-12)
	session.ground_surfaces = PackedFloat64Array([NAN])
	_check("malformed terrain cannot give the flight HUD an altitude above ground",
		is_nan(flight._overlay_snapshot().telemetry.height_agl))
	session.ground_surfaces = original_surfaces

	north = 39.6
	east = float(track.center_east_m) + float(track.half_straight_m) + float(track.radius_m) + 1.4
	var height := Track.composed(GroundTerrain.sample(north, east, original_surfaces), track, north, east)[0]
	# Keep the angle beyond the threshold so the test isolates the altitude gate.
	session.aircraft.model.envelope.a1 = deg_to_rad(12.0)
	session.aircraft.model.envelope.n1 = deg_to_rad(12.0)
	session.sim.state = _state([north, east, -(height + 0.8)], [8.0, 0.0, 3.1])
	var without := flight._overlay_snapshot()
	_check("disabled circuit leaves this pose airborne with LOW and STALL",
		without.telemetry.height_agl > 1.0 and without.telemetry.alpha_deg > 12.0
		and without.warnings.has("low") and without.warnings.has("stall"), str(without.warnings))
	_check("HUD fixture installs the raised circuit", session.set_rc_track(track))
	var with_track := flight._overlay_snapshot()
	_check("the raised circuit removes LOW and STALL below the airborne threshold",
		absf(with_track.telemetry.height_agl - 0.8) < 1.0e-12
		and not with_track.warnings.has("low") and not with_track.warnings.has("stall"), str(with_track.warnings))
	session.sim.state = _state([north, east, -(height + 6.1)], [8.0, 0.0, 3.1])
	var near_ground := flight._overlay_snapshot()
	_check("flight HUD shows LOW above the bank at its terrain-relative warning threshold",
		absf(near_ground.telemetry.height_agl - 6.1) < 1.0e-12 and near_ground.warnings.has("low"),
		str(near_ground.warnings))
	_check("circuit can be disabled for the same HUD pose", session.set_rc_track({}))
	_check("removing the bank clears LOW at that pose", not flight._overlay_snapshot().warnings.has("low"))
	_check("circuit can be restored for measurements across the field", session.set_rc_track(track))

	for point: Array in [[36.0, -4.8], [35.6, -5.3], [39.6, east], [80.0, 0.0]]:
		var terrain := session.environment.ground(point[0], point[1])
		session.sim.state = _state([point[0], point[1], -(terrain[0] + 2.0)], [8.0, 0.0, 0.0])
		var before: PackedByteArray = session.sim.state.to_byte_array()
		_check("flight HUD agrees with contact ground at %s" % [point],
			absf(flight._overlay_snapshot().telemetry.height_agl - 2.0) < 1.0e-12
			and session.sim.state.to_byte_array() == before)
	flight.free()
	camera.free()
	session.free()


## The hull meets the tabletop deck at the exact surface; thin pad dirt stays with the flat datum.
func _test_hull_contact(field: Dictionary, track: Dictionary) -> void:
	var session := _new_session(field)
	session.aircraft.model.crash_hull = PackedFloat64Array([0.0, 0.0, 0.0])
	session.aircraft.model.landing_gear = {}
	session._prop_disc = {}
	_check("collision fixture installs the circuit", session.set_rc_track(track))
	var deck := {height_m = session.environment.ground(36.0, -4.8)[0]}
	var previous := _state([36.0, -4.8, -1.0], [0.0, 0.0, 0.0])
	var candidate := _state([36.0, -4.8, -0.3], [0.0, 0.0, 0.0])
	var hit: Dictionary = session._rc_track_hit(previous, candidate, 1)
	var expected := (1.0 - float(deck.height_m)) / 0.7
	_check("hull point meets the deck at the swept crossing", hit.impact != null
		and absf(float(hit.fraction) - expected) < 1.0e-6, "fraction %s expected %.6f" % [str(hit.fraction), expected])
	_check("impact carries the circuit normal and crossing", hit.impact != null and hit.impact.crossing.available
		and hit.impact.crossing.method == Session.RcTrackCrossing.LAW and hit.impact.has_kinematics)
	var pad_previous := _state([25.0, -10.0, -0.5], [0.0, 0.0, 0.0])
	var pad_candidate := _state([25.0, -10.0, -0.01], [0.0, 0.0, 0.0])
	_check("thin access-lane pad is not a relief obstacle", session._rc_track_hit(pad_previous, pad_candidate, 1).impact == null
		and float(Track.sample(track, 25.0, -10.0).height_m) < Session.RC_RELIEF_MIN_M)
	_check("a sweep far from the circuit is gated out", session._rc_track_hit(_state([-60.0, 0.0, -0.5], [0.0, 0.0, 0.0]),
		_state([-60.0, 0.0, 0.2], [0.0, 0.0, 0.0]), 1).impact == null)
	# Through the session's post-tick resolver (no lake, no scenery world): the sweep stops on the deck.
	session._resolving_contact = false
	var resolved: PackedFloat64Array = session._resolve_collision_step(previous, candidate, 1)
	var pending: Variant = session._pending_crash
	_check("tick resolution stops on the raised dirt", pending != null and resolved.size() == candidate.size()
		and absf(-resolved[RB.POS + 2] - float(deck.height_m)) < 1.0e-4
		and absf(-float(pending.detected_state[RB.POS + 2]) - float(deck.height_m)) < 1.0e-4,
		"up %.5f deck %.5f" % [-resolved[RB.POS + 2] if resolved.size() > 2 else NAN, float(deck.height_m)])
	var clear: PackedFloat64Array = session._resolve_collision_step(_state([36.0, -4.8, -2.0], [0.0, 0.0, 0.0]),
		_state([36.0, -4.8, -1.5], [0.0, 0.0, 0.0]), 2)
	_check("a clear sweep keeps its candidate", clear == _state([36.0, -4.8, -1.5], [0.0, 0.0, 0.0]))
	session.free()


func _test_collision_world(field: Dictionary, track: Dictionary) -> void:
	var scenery := {groups = []}
	var plain := CollisionWorld.build(field, scenery, {})
	var with_track := CollisionWorld.build(field, scenery, {}, track)
	_check("collision worlds build", plain.ok and with_track.ok)
	var circuit: Array = []
	for proxy: Dictionary in with_track.world.proxies:
		if str(proxy.kind) == "rc_track":
			circuit.append(proxy)
	_check("the circuit adds its 16 solid parts", circuit.size() == 16 and with_track.world.proxies.size() == plain.world.proxies.size() + 16,
		"%d parts" % circuit.size())
	_check("the circuit changes the world identity", str(plain.world.identity) != str(with_track.world.identity))
	_check("an empty circuit keeps the legacy identity", str(CollisionWorld.build(field, scenery, {}, {}).world.identity) == str(plain.world.identity))
	var session := _new_session(field)
	var model = session.aircraft.model
	var point := PackedFloat64Array([0.0, 0.0, 0.0])
	for heights: Array in [[1.24, 1.15], [0.98, 1.06]]:
		var velocity := [0.0, 0.0, (heights[0] - heights[1]) * 240.0]
		var hit := Collision.first_hit(_state([39.6, 0.0, -heights[0]], velocity),
			_state([39.6, 0.0, -heights[1]], velocity), point, with_track.world, 1, model.mass_kg, model.inertia)
		_check("swept hull meets the bridge from %.2f m" % heights[0],
			hit != null and hit.terminal and hit.obstacle_id == "rc_track:bridge:deck")
	_check("lower crossing has open air below the bridge", Collision.first_hit(
		_state([39.57, -0.04, -0.5], [14.4, 19.2, 0.0]), _state([39.63, 0.04, -0.5], [14.4, 19.2, 0.0]),
		point, with_track.world, 1, model.mass_kg, model.inertia) == null)
	var down := [0.0, 0.0, 24.0]
	var roof := Collision.first_hit(_state([39.6, -19.2, -2.21], down), _state([39.6, -19.2, -2.11], down),
		point, with_track.world, 1, model.mass_kg, model.inertia)
	_check("west tunnel roof stops a descending hull", roof != null and roof.terminal
		and roof.obstacle_id == "rc_track:wall:quarry_roof")
	_check("the curved road below the roof stays open", Collision.first_hit(
		_state([39.55, -19.2, -1.0], [24.0, 0.0, 0.0]), _state([39.65, -19.2, -1.0], [24.0, 0.0, 0.0]),
		point, with_track.world, 1, model.mass_kg, model.inertia) == null)
	session.free()
	_test_bridge_camera(with_track.world)
	var walls_exact := true
	var matched_walls := 0
	for wall: Dictionary in track.walls:
		for proxy: Dictionary in circuit:
			if str(proxy.id) == "rc_track:wall:" + str(wall.id):
				matched_walls += 1
				walls_exact = walls_exact and is_equal_approx(float(proxy.bounds_north_min), float(wall.north_min_m)) \
					and is_equal_approx(float(proxy.bounds_east_max), float(wall.east_max_m)) \
					and is_equal_approx(-float(proxy.bounds_down_min), float(wall.top_up_m)) \
					and proxy.response_class == "hard_terminal" and proxy.damage_profile == "masonry"
	_check("walls are the course's exact collision boxes", walls_exact and matched_walls == track.walls.size())
	var malformed := track.duplicate(true)
	malformed.erase("walls")
	_check("an invalid circuit is refused by the inventory", not CollisionWorld.build(field, scenery, {}, malformed).ok)


func _test_bridge_camera(world: Dictionary) -> void:
	var car := GroundActivity.new()
	car._render_road = Course.prepare_road(Course.build(Field.load_from()).course)
	car.visual = {root = null}
	car.camera = Camera3D.new()
	root.add_child(car.camera)
	car.camera_rig.bind_obstacles(world)
	car.camera_rig.zoom(2.0)
	car._update_camera(Vector3(0.0, 0.20, -39.6), Basis.looking_at(Vector3(0.8, 0.0, -0.6)), 0.0, false)
	var lower := car._drawn_surface(39.6, 0.0)
	_check("chase boom retracts below the slab on the lower road", car.camera.global_position.y < 0.94
		and car.camera.global_position.y > lower.height_m, "eye %.5f m" % car.camera.global_position.y)
	_check("lower road retains the underlying field relief", lower.surface_id != "bridge_deck"
		and lower.height_m == car._render_road.call(39.6, 0.0).height_m, "dirt %.5f m" % lower.height_m)
	car.camera_rig.reset()
	car._update_camera(Vector3(0.0, 1.35, -39.6), Basis.looking_at(Vector3(-0.8, 0.0, -0.6)), 0.0, false)
	var upper := car._drawn_surface(39.6, 0.0)
	_check("deck supports the drawn car, HUD and shadows", car.camera.global_position.y > 1.8
		and upper.surface_id == "bridge_deck" and is_equal_approx(upper.height_m, 1.195)
		and car._drawn_surface(42.0, 3.2).surface_id != "bridge_deck")
	car.camera_rig.reset()
	car._update_camera(Vector3(-19.2, 0.56, -39.6), Basis.IDENTITY, 0.0, false)
	_check("west tunnel keeps the long chase view below the roof", car.camera.global_position.y < 1.80
		and car.camera.global_position.y > 0.9)
	car.camera.free()
	car.free()


## Every rendered dressing node stands on its collision record (car profile, the owner's tested layout).
func _test_dressing_matches_render(track: Dictionary) -> void:
	var built := Course.build(Field.load_from())
	var course: Dictionary = built.course
	var road := func(n: float, e: float) -> Dictionary: return Course.sample(course, n, e)
	var view: Node3D = View.build(course, road)
	var by_id := {}
	for item: Dictionary in Track.dressing(track):
		by_id[str(item.id)] = item
	var nodes := {
		"rc_track:tape:south": "TrackServiceDetail/SouthJumpSafetyTape", "rc_track:tape:north": "TrackServiceDetail/NorthRollerSafetyTape",
		"rc_track:cabinet": "TrackServiceDetail/TimingControlCabinet",
		"rc_track:timing_post:south": "TrackFurniture/StartTimingGate/SouthTimingPost",
		"rc_track:timing_post:north": "TrackFurniture/StartTimingGate/NorthTimingPost",
	}
	var matched := true
	for id: String in nodes:
		var node := view.get_node_or_null(nodes[id]) as Node3D
		var item: Dictionary = by_id.get(id, {})
		# Every dressing parent stands at the view origin, so a node's local position is its field position.
		matched = matched and node != null and not item.is_empty() \
			and absf(-node.position.z - float(item.north)) < 1.0e-4 and absf(node.position.x - float(item.east)) < 1.0e-4
	_check("tape, cabinet and timing posts match their collision records", matched)
	_check("no sign mesh or invisible sign contact remains", view.find_children("*Sign", "", true, false).is_empty()
		and by_id.keys().all(func(id: String) -> bool: return not id.begins_with("rc_track:sign:")))
	var placements := Track.tyre_stacks(track)
	var stacks := view.get_node("TrackTyreStacks").get_children()
	var tyres_match := stacks.size() == placements.size()
	for index in mini(stacks.size(), placements.size()):
		var anchor := stacks[index] as Node3D
		# Render positions are float32 (34.9 m carries 1.5e-6 m of rounding).
		tyres_match = tyres_match and absf(anchor.position.x - float(placements[index].east)) < 1.0e-4 \
			and absf(-anchor.position.z - float(placements[index].north)) < 1.0e-4
	_check("tyre stacks match their collision records", tyres_match, "%d stacks: %s" % [stacks.size(),
		str(stacks.map(func(node: Node) -> Vector3: return (node as Node3D).position))])
	view.free()


func _test_flight_render(field: Dictionary, track: Dictionary, rects: PackedFloat64Array) -> void:
	var started := Time.get_ticks_usec()
	var view: Node3D = RcTrackField.build(field, track, {}, null)
	var first_ms := float(Time.get_ticks_usec() - started) / 1000.0
	_check("flight circuit builds", view != null and view.get_node_or_null("DirtLoopSurface") != null)
	if view == null:
		return
	var surface := view.get_node("DirtLoopSurface") as MeshInstance3D
	var dirt_mesh := surface.mesh
	var arrays := surface.mesh.surface_get_arrays(0)
	var dense_road := func(north: float, east: float) -> Dictionary:
		var sample := Track.composed(GroundTerrain.sample_validated(north, east, rects), track, north, east)
		return {height_m = sample[0], normal_ned = GroundTerrain.normal_from_up_slopes(sample[1], sample[2]),
			track_coverage = sample[3]}
	var dense := View._dirt_mesh(track, dense_road, View.FLIGHT_GRID_STEP_M)
	_check("flight band pruning preserves every array of the complete road grid", dense.surface_get_arrays(0) == arrays)
	var shadow := view.get_node_or_null("ReliefShadow") as MeshInstance3D
	var reference_shadow := View._relief_mesh(track, dense_road)
	_check("the flight relief caster matches the complete reference grid", shadow != null
		and reference_shadow != null and shadow.mesh.surface_get_arrays(0) == reference_shadow.surface_get_arrays(0))
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var exact := true
	for index in range(0, vertices.size(), 37):
		var v := vertices[index]
		var physics := Track.composed(GroundTerrain.sample_validated(-v.z, v.x, rects), track, -v.z, v.x)
		exact = exact and absf(v.y - float(physics[0]) - 0.002) < 1.0e-5
	_check("flight dirt vertices sit 2 mm over the wheels' surface", exact)
	var used := PackedByteArray()
	used.resize(vertices.size())
	for value in indices:
		used[value] = 1
	_check("the dirt buffer holds no unused vertices", used.count(0) == 0)
	_check("the dirt bounds stay on the circuit, clear of the pilot", surface.get_aabb().end.z < -15.0, str(surface.get_aabb()))
	var triangles := indices.size() / 3
	_check("flight dirt stays under 45k triangles", triangles > 10000 and triangles < 45000, "%d" % triangles)
	var tyres := view.get_node_or_null("TrackTyreStacks") as MultiMeshInstance3D
	_check("eight tyres draw as one instanced mesh", tyres != null and tyres.multimesh.instance_count == 8)
	var paint := tyres.material_override as ShaderMaterial
	_check("flight batch selects paint by tyre layer", tyres.multimesh.use_custom_data and paint != null
		and paint.get_shader_parameter("tyre_layer") == -1.0
		and paint.get_shader_parameter("arm_map") != null)
	if DisplayServer.get_name() != "headless":
		# The dummy renderer does not retain MultiMesh instance buffers.
		var slot := 0
		var stacked := true
		for stack: Dictionary in Track.tyre_stacks(track):
			for layer in int(stack.count):
				stacked = stacked and tyres.multimesh.get_instance_custom_data(slot).r == float(layer)
				slot += 1
		_check("each rendered stack starts with a ground-level tyre", stacked and slot == 8)
	var contacts := view.get_node_or_null("TrackInfieldContacts") as MeshInstance3D
	_check("soft contacts share a single near-field surface", contacts != null
		and contacts.mesh.get_surface_count() == 1 and contacts.mesh.surface_get_array_len(0) == 180
		and contacts.visibility_range_end == View.FLIGHT_FINE_RANGE_M
		and contacts.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_check("flush lane details need no separate paint meshes", view.get_node_or_null("TrackPaintDark") == null
		and view.get_node_or_null("TrackPaintLight") == null and view.get_node_or_null("StartGrid00") == null)
	var ranged := true
	var fine := 0
	for node: Node in view.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry == surface:
			continue
		ranged = ranged and geometry.visibility_range_end > 0.0
		fine += 1 if geometry.visibility_range_end <= View.FLIGHT_LABEL_RANGE_M else 0
	_check("every prop has a visibility range and fine hardware fades early", ranged and fine >= 10, "%d fine" % fine)
	_check("the renderer adds no physics bodies", view.find_children("*", "CollisionObject3D", true, false).is_empty())
	var exclusions := RcTrackField.grass_exclusions(track)
	_check("grass masks cover both diagonals, crossing, access and turns", _inside_any(exclusions, 39.6, 0.0)
		and _inside_any(exclusions, 36.0, -4.8) and _inside_any(exclusions, 36.0, 4.8)
		and _inside_any(exclusions, 39.6, 19.0) and _inside_any(exclusions, 26.0, -10.0))
	_check("grass masks leave two infields", not _inside_any(exclusions, 39.6, 12.0) and not _inside_any(exclusions, 39.6, -12.0))
	view.free()
	started = Time.get_ticks_usec()
	var again: Node3D = RcTrackField.build(field, track, {}, null)
	var cached_ms := float(Time.get_ticks_usec() - started) / 1000.0
	_check("a second flight reuses the cached dirt mesh", (again.get_node("DirtLoopSurface") as MeshInstance3D).mesh == dirt_mesh
		and cached_ms < first_ms, "first %.1f ms, cached %.1f ms" % [first_ms, cached_ms])
	print("RC circuit flight build: first %.1f ms, cached %.1f ms, %d dirt triangles" % [first_ms, cached_ms, triangles])
	again.free()
	var detail := preload("res://render/field_detail_preferences.gd")
	var turf := preload("res://render/ground.gd").grass_material()
	detail.apply(self, {ground_detail = "simple"})
	var simple := RcTrackField.build(field, track, {}, turf)
	root.add_child(simple)
	var road := simple.get_node("DirtLoopSurface") as MeshInstance3D
	var soil := road.material_override as ShaderMaterial
	_check("the road shader follows the crossover", soil.get_shader_parameter("rc_figure_eight") == true
		and soil.get_shader_parameter("rc_access_east") == track.access.east_m)
	_check("Simple retains the dirt mesh and coverage without loading photo maps", road.mesh == dirt_mesh
		and soil.get_shader_parameter("rc_track_surface") == true and soil.get_shader_parameter("rc_dirt_albedo") == null)
	detail.apply(self, {ground_detail = "full"})
	_check("Full restores soil detail on the track alone", soil.get_shader_parameter("rc_dirt_normal") != null
		and turf.get_shader_parameter("rc_dirt_normal") == null and road.mesh == dirt_mesh)
	root.remove_child(simple)
	detail.apply(self, {ground_detail = "simple"})
	root.add_child(simple)
	_check("returning Home releases the previous dirt maps at Simple", soil.get_shader_parameter("rc_dirt_normal") == null
		and soil.get_shader_parameter("rc_surface_enabled") == false)
	simple.free()
	detail.apply(self, {ground_detail = "full"})


func _test_option(field: Dictionary) -> void:
	for option: String in ["--quick-flight", "--multirotor=fpv"]:
		_check("direct play includes the circuit for " + option, Option.direct_play(PackedStringArray([option])))
		_check("recording with presentation options keeps the same circuit", Option.direct_play(
			PackedStringArray([option, "--flight-log=flight.orfl", "--time-of-day=12:00", "--soundscape=off"])))
		for technical: String in ["--trace=out", "--capture", "--scripted", "--frametimes", "--ambient-study",
				"--mode=performance", "--mode=temporal", "--native-qualification=session", "--flight-log-cli"]:
			_check(technical + " keeps " + option + " reproducible",
				not Option.direct_play(PackedStringArray([option, technical])))
	for level: String in ["low", "medium", "high", "extreme"]:
		for reason: String in ["dedicated GPU", "integrated GPU", "no GPU reported"]:
			_check("Automatic is on for %s / %s" % [level, reason],
				bool(Option.automatic({level = level, reason = reason}, level).enabled))
	for locale: String in ["es", "de", "fr", "it", "ja", "pt_BR", "ru", "zh_Hans"]:
		var catalog: Translation = load("res://i18n/%s.po" % locale)
		var translated := str(catalog.get_message(SettingsScreen.RC_TRACK_TOOLTIP))
		_check("%s translates the hardware-independent circuit description" % locale,
			not translated.is_empty() and translated != SettingsScreen.RC_TRACK_TOOLTIP)
	var previous := Option.preference()
	Option.set_preference("auto")
	_check("Automatic resolves the stock circuit", Track.identity(Option.resolve(field, true)) == Track.identity(Track.load_default().track))
	Option.set_preference("on")
	_check("menu flights follow On", not Option.resolve(field, true).is_empty())
	_check("traces and tests never read the preference", Option.resolve(field, false).is_empty())
	var custom := field.duplicate(true)
	custom.id = "custom"
	_check("custom fields never receive the circuit", Option.resolve(custom, true).is_empty())
	Option.set_preference("off")
	_check("Off disables it", Option.resolve(field, true).is_empty())
	Option.set_preference("bogus")
	_check("unknown preferences fall back to Automatic", Option.preference() == Option.AUTO)
	Option.set_preference(previous)
	_check("preferences mirror the option", DisplayPreferences.RC_TRACK_LEVELS == Option.PREFERENCES
		and DisplayPreferences.DEFAULTS.rc_track == Option.DEFAULT)
	var invalid := DisplayPreferences.DEFAULTS.duplicate(true)
	invalid.rc_track = "sometimes"
	_check("display preferences reject an unknown circuit value", not DisplayPreferences.validate(invalid).ok)


func _inside_any(records: Array[Dictionary], north: float, east: float) -> bool:
	for record: Dictionary in records:
		if Geometry2D.is_point_in_polygon(Vector2(north, east), record.points):
			return true
	return false


func _new_session(field: Dictionary) -> Session:
	var session: Session = Session.new()
	session.physics_enabled = false
	session.crash_auto_restart = false
	root.add_child(session)
	session.setup()
	_check("session installs the default field", session.set_field(field))
	return session


func _state(position: Array, velocity: Array) -> PackedFloat64Array:
	return RB.make_state(PackedFloat64Array(position), PackedFloat64Array(velocity),
		M.q_from_euler(0.0, 0.0, 0.0), PackedFloat64Array([0.0, 0.0, 0.0]))


func _check(label: String, ok: bool, detail: String = "") -> void:
	_count += 1
	if ok:
		print("PASS: ", label)
	else:
		_failures += 1
		print("FAIL: ", label, ("  " + detail) if not detail.is_empty() else "")
