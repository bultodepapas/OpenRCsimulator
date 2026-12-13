## Stock Club corridor and acoustic listener used by the Blackbird pass.
extends RefCounted

const EYE := Vector3(0, 1.7, 0)
const EYE_TOLERANCE := 0.05
const BODY_RADIUS := 19.
const FLAT_RADIUS := 800.

var calm := false


## A straight segment lies inside the convex flat field if both ends do.
## Expand each obstacle by the body radius before testing the swept center.
static func route_clear(world: Dictionary, route: PackedVector3Array) -> bool:
	if str(world.get("identity", "")).is_empty() or world.get("proxies", []).is_empty() \
			or route.size() != 2 or route[0].is_equal_approx(route[1]):
		return false
	for point in route:
		if not point.is_finite() or Vector2(point.x, point.z).length() + BODY_RADIUS > FLAT_RADIUS \
				or point.y <= BODY_RADIUS:
			return false
	for proxy: Dictionary in world.proxies:
		var lower := Vector3(proxy.bounds_east_min, -proxy.bounds_down_max, -proxy.bounds_north_max)
		var upper := Vector3(proxy.bounds_east_max, -proxy.bounds_down_min, -proxy.bounds_north_min)
		var obstacle := AABB(lower, upper - lower).grow(BODY_RADIUS)
		if obstacle.intersects_segment(route[0], route[1]) != null:
			return false
	return true


func can_hear(listener: Vector3) -> bool:
	return calm and listener.is_finite() and listener.distance_to(EYE) <= EYE_TOLERANCE
