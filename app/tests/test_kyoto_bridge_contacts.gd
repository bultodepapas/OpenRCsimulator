extends SceneTree

const FieldLoader := preload("res://data/field_loader.gd")
const Kyoto := preload("res://landscapes/kyoto_pontocho/landscape.gd")
const AircraftData := preload("res://physics/aircraft_data.gd")
const RigidBody := preload("res://physics/rigid_body.gd")
const Scenarios := preload("res://sim/scenarios.gd")
const Collision := preload("res://sim/scenery_collision.gd")
const CollisionWorld := preload("res://scenery/collision_world.gd")

# West and east abutments in Godot x/z metres. Test routes are relative to these
# landmarks, independent of the obstacle inventory being tested.
const SHIJO := [-148.0, -94.0, -145.0, -10.0]
const SANJO := [427.0, -83.0, 443.0, -4.0]
const SPEED := 18.0
const TICK_HZ := 240.0

var world: Dictionary
var model: Dictionary
var failures := 0


func _initialize() -> void:
	var field := FieldLoader.load_from(Kyoto.FIELD_PATH)
	var aircraft := AircraftData.load_file(Scenarios.AIRCRAFT)
	if not field.ok or not aircraft.ok:
		printerr("Kyoto field or Jensen Ugly Stik failed to load")
		quit(1)
		return
	var built := Kyoto.collision_world(field.field)
	if not built.ok:
		printerr(built.errors)
		quit(1)
		return
	world = built.world
	var rebuilt := Kyoto.build_contacts({proxies = []})
	if not rebuilt.ok or Kyoto.baked_contact_bytes() != var_to_bytes(world) \
			or not Kyoto.contacts_match_source(world, rebuilt.world):
		printerr("The packed contact inventory differs from the source geometry or broadphase")
		failures += 1
	else:
		_check_bake_comparison(rebuilt.world)
		_check_bin_boundary_roundoff()
		_check_tree_roundoff()
	var other: Dictionary = Kyoto.collision_world(field.field).world
	var first_id: String = world.proxies[0].id
	other.proxies[0].id = "changed-in-another-flight"
	other.bins.clear()
	if world.proxies[0].id != first_id or world.bins.is_empty():
		printerr("Two Kyoto flights share mutable collision data")
		failures += 1
	model = aircraft.model
	for bridge: Array in [SHIJO, SANJO]:
		var name := "Shijo" if bridge == SHIJO else "Sanjo"
		_across(name + " Stik flies through the open centre span", bridge, 0.55, 0.65, "")
		_across(name + " Stik hits the west pier", bridge, 0.29, 0.65, "bridge:" + name + ":Pier-1")
		_sweep(name + " descending Stik strikes the slab", _position(bridge, 0.55, -2.0, 3.5),
			_position(bridge, 0.55, 2.0, 1.65), "bridge:" + name + ":Deck")
		var fascia_y := 1.60 if bridge == SHIJO else 1.50
		_across(name + " leading edge of the fascia is solid below the slab", bridge, 0.55, fascia_y,
			"bridge:" + name + ":Fascia-1", true)
	_across("Shijo Stik clears the space between lanterns", SHIJO, 0.55, 5.2, "")
	_across("Shijo Stik strikes the lamp shaft", SHIJO, 0.5, 5.2, "bridge:Shijo:LampShaft-1")
	_across("Shijo glass housing sticks out beyond the shaft", SHIJO, 0.502, 6.31, "bridge:Shijo:Lantern-1", true)
	_across("Shijo cap projects beyond the housing", SHIJO, 0.5032, 6.64, "bridge:Shijo:LampCap-1", true)
	# Halfway between two posts, just above the middle rail. The probe isolates
	# the 29.5 cm vertical opening that a filled parapet used to close.
	_across("Sanjo opens between horizontal timber rails", SANJO, 15.5 / 30.0, 3.34, "", true)
	_across("Sanjo middle rail stops a wing probe", SANJO, 15.5 / 30.0, 3.13, "bridge:Sanjo:Rail-1", true)
	# The east approach ends 14 m beyond the abutment. Its deck is about 0.17 m
	# high at 13.5 m and the walk adds another 0.165 m.
	var ramp_fraction := 1.0 + 13.5 / sqrt(3.0 * 3.0 + 84.0 * 84.0)
	_sweep("Shijo approach toe clears at 0.50 m", _position(SHIJO, ramp_fraction, -13.0, 0.50),
		_position(SHIJO, ramp_fraction, -5.0, 0.50), "", true)
	_sweep("Shijo approach kerb stops a low wing", _position(SHIJO, ramp_fraction, -13.0, 0.29),
		_position(SHIJO, ramp_fraction, -5.0, 0.29), "bridge:Shijo:ApproachWalk1", true)
	print("Kyoto bridge contacts: %d failures" % failures)
	quit(1 if failures else 0)


func _check_bake_comparison(rebuilt: Dictionary) -> void:
	var modified := rebuilt.duplicate(true)
	var proxy: Dictionary = modified.proxies[0]
	if proxy.shape != "box":
		printerr("Expected the first Kyoto contact to be a building box")
		failures += 1
		return
	proxy.sin_heading += 1e-14
	var north_extent: float = absf(proxy.sin_heading) * proxy.half_x + absf(proxy.cos_heading) * proxy.half_z
	var east_extent: float = absf(proxy.cos_heading) * proxy.half_x + absf(proxy.sin_heading) * proxy.half_z
	proxy.bounds_north_min = proxy.north - north_extent
	proxy.bounds_north_max = proxy.north + north_extent
	proxy.bounds_east_min = proxy.east - east_extent
	proxy.bounds_east_max = proxy.east + east_extent
	var indexed := CollisionWorld.with_city_obstacles({proxies = modified.proxies.duplicate(true)}, [], [], [])
	if not indexed.ok:
		printerr("A last-bit Kyoto heading change must produce a valid broadphase")
		failures += 1
		return
	modified = indexed.world.duplicate(true)
	if not Kyoto.contacts_match_source(modified, rebuilt):
		printerr("Cross-platform heading and derived-bound roundoff should match the source")
		failures += 1
	modified.identity = rebuilt.identity
	if Kyoto.contacts_match_source(modified, rebuilt):
		printerr("The baked inventory must retain its own exact identity")
		failures += 1
	modified = indexed.world.duplicate(true)
	modified.bins.clear()
	if Kyoto.contacts_match_source(modified, rebuilt):
		printerr("The baked inventory must retain its own broadphase")
		failures += 1
	modified = indexed.world.duplicate(true)
	proxy = modified.proxies[0]
	proxy.north += 0.01
	indexed = CollisionWorld.with_city_obstacles({proxies = modified.proxies.duplicate(true)}, [], [], [])
	if not indexed.ok or Kyoto.contacts_match_source(indexed.world, rebuilt):
		printerr("A displaced collision proxy should fail source verification")
		failures += 1


func _check_bin_boundary_roundoff() -> void:
	var building := {id = "roundoff", north = 33.0, east = 0.0, width = 200.0,
		height = 2.0, length = 2.0, heading = 0.0}
	var source := CollisionWorld.with_city_obstacles({proxies = []}, [building], [], [])
	building.heading = 1e-14
	var shifted := CollisionWorld.with_city_obstacles({proxies = []}, [building], [], [])
	if not source.ok or not shifted.ok or source.world.bins == shifted.world.bins \
			or not Kyoto.contacts_match_source(shifted.world, source.world):
		printerr("A last-bit heading can change the valid broadphase at a cell boundary")
		failures += 1


func _check_tree_roundoff() -> void:
	var site := {north = 12.0, east = 20.0, height = 6.0, species = 0}
	var source := CollisionWorld.with_city_obstacles({proxies = []}, [], [], [site])
	var shifted_site := site.duplicate()
	shifted_site.north += 1e-11
	shifted_site.east += 1e-11
	shifted_site.height += 1e-11
	var shifted := CollisionWorld.with_city_obstacles({proxies = []}, [], [], [shifted_site])
	if not source.ok or not shifted.ok or not Kyoto.contacts_match_source(shifted.world, source.world):
		printerr("Bounded river-tree site roundoff should match the source")
		failures += 1
		return
	var modified: Dictionary = shifted.world.duplicate(true)
	var crown: Dictionary = modified.proxies[0]
	var descriptor: Array = crown.fpv_tree
	descriptor[1] = float(descriptor[1]) + 1e-11
	var indexed := CollisionWorld.with_city_obstacles({proxies = modified.proxies.duplicate(true)}, [], [], [])
	if not indexed.ok or Kyoto.contacts_match_source(indexed.world, source.world):
		printerr("A river-tree FPV descriptor must agree with its physical proxy")
		failures += 1
	modified = shifted.world.duplicate(true)
	crown = modified.proxies[0]
	crown.bounds_north_min += 1e-11
	indexed = CollisionWorld.with_city_obstacles({proxies = modified.proxies.duplicate(true)}, [], [], [])
	if not indexed.ok or Kyoto.contacts_match_source(indexed.world, source.world):
		printerr("A river-tree bound must agree with its site geometry")
		failures += 1
	shifted_site.north += 0.001
	shifted = CollisionWorld.with_city_obstacles({proxies = []}, [], [], [shifted_site])
	if not shifted.ok or Kyoto.contacts_match_source(shifted.world, source.world):
		printerr("A displaced river tree must fail source verification")
		failures += 1
	shifted_site = site.duplicate()
	shifted_site.species = 1
	shifted = CollisionWorld.with_city_obstacles({proxies = []}, [], [], [shifted_site])
	if not shifted.ok or Kyoto.contacts_match_source(shifted.world, source.world):
		printerr("A changed river-tree species must fail source verification")
		failures += 1


func _across(label: String, bridge: Array, fraction: float, altitude: float, expected: String, point := false) -> void:
	_sweep(label, _position(bridge, fraction, -17.0, altitude), _position(bridge, fraction, 17.0, altitude),
		expected, point)


func _position(bridge: Array, fraction: float, transverse: float, altitude: float) -> PackedFloat64Array:
	var dx: float = bridge[2] - bridge[0]
	var dz: float = bridge[3] - bridge[1]
	var span := sqrt(dx * dx + dz * dz)
	return PackedFloat64Array([-lerpf(bridge[1], bridge[3], fraction) + transverse * dx / span,
		lerpf(bridge[0], bridge[2], fraction) + transverse * dz / span, -altitude])


func _sweep(label: String, start: PackedFloat64Array, finish: PackedFloat64Array, expected: String,
		point := false) -> void:
	var dn := finish[0] - start[0]
	var de := finish[1] - start[1]
	var dd := finish[2] - start[2]
	var ticks := ceili(sqrt(dn * dn + de * de + dd * dd) * TICK_HZ / SPEED)
	var yaw := atan2(de, dn)
	var attitude := PackedFloat64Array([cos(yaw * 0.5), 0.0, 0.0, sin(yaw * 0.5)])
	var velocity := PackedFloat64Array([sqrt(dn * dn + de * de) * TICK_HZ / ticks, 0.0, dd * TICK_HZ / ticks])
	var state := RigidBody.make_state(start, velocity, attitude, PackedFloat64Array([0.0, 0.0, 0.0]))
	var hull: PackedFloat64Array = PackedFloat64Array([0.0, 0.0, 0.0]) if point else model.crash_hull
	var hit: Collision.Event
	for tick in ticks:
		var next := state.duplicate()
		var fraction := (tick + 1.0) / ticks
		for axis in 3:
			next[axis] = lerpf(start[axis], finish[axis], fraction)
		hit = Collision.first_hit(state, next, hull, world, tick, model.mass_kg, model.inertia)
		if hit != null:
			break
		state = next
	var passed := hit == null if expected.is_empty() else (hit != null and hit.terminal and hit.obstacle_id.begins_with(expected))
	if passed:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label, " (first hit: ", hit.obstacle_id + " at " + str(hit.point_ned) if hit != null else "none", ")")
