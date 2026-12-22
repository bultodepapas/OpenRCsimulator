## Resolve only on a wall strike. Reuse the same boxes, probes and overlap law as the solver.
extends RefCounted

const Body := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const Scenery := preload("res://physics/ground_vehicle/scenery_walls.gd")
const M := preload("res://physics/math3d.gd")


static func index(proxies: Array) -> Dictionary:
	var materials := {}
	for proxy: Dictionary in proxies:
		var id := "scenery:" + str(proxy.id)
		match proxy.get("damage_profile", ""):
			"wire": materials[id] = "wire"
			"wood", "wood_mark": materials[id] = "wood"
			"metal": materials[id] = "rail"
			"masonry": materials[id] = "stones"
		if str(proxy.get("part", "")).ends_with("_rail"):
			materials[id] = "rail"
	return materials


static func resolve(state: PackedFloat64Array, telemetry: Dictionary, model: Dictionary,
		course: Dictionary, materials: Dictionary) -> String:
	if state.size() < Body.STATE_SIZE:
		return "shell"
	var walls := Track.nearby_walls(course.get("track", {}), state[0], state[1])
	var near := Scenery.nearby(course.get("scenery_walls", []), course.get("scenery_bins", {}),
		state[0], state[1], Body.MAX_WALL_CONTACT_BOXES - walls.size())
	walls.append_array(near.walls)
	var attitude := M.q_normalized(state.slice(Body.ATT, Body.RATE))
	var origin := state.slice(0, 3)
	var centers: PackedFloat64Array = model.hull_probe_centers_frd_m
	var deepest := 0.0
	var kind := "shell"
	for key in ["wheel_wall_load_n", "hull_wall_load_n"]:
		var loads: PackedFloat64Array = telemetry.get(key, PackedFloat64Array())
		var hubs: Array = []
		for i in loads.size():
			if loads[i] <= 0.0:
				continue
			var offset: PackedFloat64Array
			var radius: float
			if key == "wheel_wall_load_n":
				if hubs.is_empty():
					hubs = Body._corner_geometry(state, model, state[Body.STEER], state[Body.STEER_RATE],
						0.0, Body.CornerDetail.HUBS).get("hub_position_body", [])
				if i >= hubs.size():
					continue
				offset = hubs[i]
				radius = model.tire_radius_m
			else:
				offset = centers.slice(3 * i, 3 * i + 3)
				radius = model.hull_probe_radii_m[i]
			var point := M.add(origin, M.q_rotate(attitude, offset))
			for wall: Dictionary in walls:
				var hit := Body._sphere_aabb_contact(point, radius, wall)
				if hit.get("penetration_m", 0.0) > deepest:
					deepest = hit.penetration_m
					# Track.dressing assigns masonry to the circuit's own barriers.
					# Their duplicate scenery proxies are removed during course setup.
					var id := str(wall.id).get_slice("#", 0)
					kind = materials.get(id, "shell") if id.begins_with("scenery:") else "stones"
	return kind
