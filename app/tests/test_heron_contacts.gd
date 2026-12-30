## FLP-04. The floats are ordinary solid probes against scenery. They support
## water loads independently and must never be in the terminal aircraft lake hull.
extends SceneTree

const Session := preload("res://sim/floatplane_session.gd")
const World := preload("res://scenery/collision_world.gd")
const M := Session.M
var failures := 0


class CountingSession extends Session:
	var wet_queries := 0

	func _water_support_impact(previous: PackedFloat64Array, candidate: PackedFloat64Array,
			next_tick: int, mass_at_fraction: Callable, limit: float) -> Dictionary:
		wet_queries += 1
		return super._water_support_impact(previous, candidate, next_tick, mass_at_fraction, limit)


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		print("FAIL ", message)
		failures += 1


func _run() -> void:
	for variant: String in ["g30", "n120", "e6s"]:
		var s := CountingSession.new()
		s.input_enabled = false
		s.external_driver_enabled = true
		root.add_child(s)
		if s.prepare_floatplane(variant):
			_case(s, variant)
		else:
			_check(false, variant + " setup")
		s.free()
	print("Heron contacts failures: ", failures)
	quit(int(failures > 0))


func _case(s: CountingSession, variant: String) -> void:
	var spawn := s._water_pose.duplicate()
	_check(not s.touches_ground(spawn), variant + " solid bed stays clear at the waterline")
	var submerged := spawn.duplicate()
	submerged[2] = 6.0
	_check(s.touches_ground(submerged), variant + " submerged hull reaches the solid bed")
	var dry := s._flat_ground_hit_outside_lake(spawn, spawn, 1)
	_check(dry.impact == null and dry.fraction == INF, variant + " lake owns the whole hull at spawn")
	var outside := spawn.duplicate()
	outside[1] = 190.0
	outside[2] = 1.0
	_check(s.touches_ground(outside), variant + " dry land keeps the flat pre-tick guard")
	var high := spawn.duplicate()
	high[2] = -10.0
	dry = s._flat_ground_hit_outside_lake(high, outside, 1)
	_check(dry.impact != null and dry.fraction > 0.0 and dry.fraction < 1.0,
			variant + " sweep leaving the bank still hits dry ground")
	var air := PackedFloat64Array([110, 125, -8, 12, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	var props: Array[Dictionary] = []
	# A 1 cm post directly ahead of the left float tip alone. A 5 cm
	# step crosses both faces. The body and wing are well clear.
	var bow := M.add(air.slice(0, 3), s.floats.keels.slice(0, 3))
	World._add_box_at_down(props, "heron:post", "building", "post", "hard_terminal",
			bow[0] + 0.025, bow[1], bow[2], 0.04, 0.04, 0.01, 0.0)
	World._assign_damage_profiles(props)
	var world := {format = World.FORMAT, identity = "float-only-post-" + variant,
			cell_size_m = World.CELL_SIZE_M, proxies = props, bins = World._build_bins(props)}
	_check(s.set_collision_world(world), variant + " install post")
	s._water_pose = air
	s.reset()
	s.resume()
	var command := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
	_check(s.prepare_external_tick(command).ok and s.step_external_tick(), variant + " accepted tick")
	_check(s.wet_queries == 0, variant + " clear above lake skips support sweep")
	_check(not s.crash.is_empty() and s.crash.impact.trigger == "scenery" and
			s.crash.impact.point_index == s._first_float_probe and s.crash.impact.obstacle_id == "heron:post",
			variant + " isolated bow contact")
	var events: Array = s.contact_events().events
	_check(events.size() == 1 and events[0].get("probe_id") == "float_000" and
			s.ContactEvents.validate_events(events, s.sim.tick, s._contact_bindings),
			variant + " scenery event identifies the float")
	s._water_pose = spawn
	s.reset()
	_check(not s.set_lake_context({}), variant + " cannot remove installed water support")
	s.resume()
	if not s.lake_context().is_empty():
		s.wet_queries = 0
		_check(s.prepare_external_tick(command).ok and s.step_external_tick() and s.wet_queries == 1 and
				s.crash.is_empty(), variant + " restart returns to nonterminal support")
	# A changed probe can reach dry land even with the datum at the water spawn.
	var hull: PackedFloat64Array = s.aircraft.model.crash_hull
	var saved := hull.slice(0, 3)
	hull[0] = 120.0
	hull[2] = 1.0
	var level := PackedFloat64Array([110, 125, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	_check(s.touches_ground(level), variant + " changed hull invalidates the bed clearance bound")
	dry = s._flat_ground_hit_outside_lake(level, level, 1)
	_check(dry.impact != null and dry.impact.point_index == 0, variant + " changed hull invalidates prepared reach")
	for axis in 3:
		hull[axis] = saved[axis]
