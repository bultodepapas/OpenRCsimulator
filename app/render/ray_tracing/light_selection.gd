## VQ-RT-N1: which positional lights the integrated seam traces, and how far short of each light its shadow ray stops
## (docs/plans/optional-ray-tracing.md §6.4, docs/research/ray-tracing/VQ-RT-N1/README.md). Pure functions over plain
## data, so the policy is testable without a GPU; render/ray_tracing/controller.gd reads the light nodes.
extends RefCounted

## Entries the engine traces per frame (patch 0002 uses the first eight).
const MAX_LIGHTS := 8
## Priority classes, highest first: the aircraft's landing lights, its LED spill, then field lamps.
enum Kind { LANDING, SPILL, FIELD }
const KIND_NAMES: Array[String] = ["landing", "spill", "field"]
## Field lamps farther from the aircraft are not listed: its shadow from them is small and faint there.
const FIELD_RADIUS_M := 60.0
## Added beyond the airframe's bounding box, so a ray toward a lamp inside the airframe stops outside the skin.
const CARRIED_MARGIN_M := 0.05
## Shortest stop of an aircraft lamp, and the stop of one outside the airframe's box: clears its lens and housing.
const CARRIED_MIN_STOP_M := 0.10
## Longest stop of an aircraft lamp: a 1/4-scale nose ahead of a wing lamp; more would drop real occluders.
const CARRIED_MAX_STOP_M := 1.5
## Field lamps stand clear of every caster; the stop only clears the lamp head and its bracket.
const FIELD_STOP_M := 0.20
## A sun direction within this cosine (about 2.6°) of a directional light could match it (the engine tests 0.99999).
const DECOY_MAX_COS := 0.999
## Directions toward the light from below the ground, which no sun, moon or lightning light uses.
const DECOY_DIRECTIONS: Array[Vector3] = [Vector3(0.0, -1.0, 0.0), Vector3(0.6, -0.8, 0.0), Vector3(-0.6, -0.8, 0.0)]


## Rays per light, from the sun's sample count: 4 at High (16), 2 at Medium (8), 1 otherwise.
static func light_samples(sun_samples: int) -> int:
	return 4 if sun_samples >= 16 else 2 if sun_samples >= 8 else 1


## Chooses up to MAX_LIGHTS of `candidates` ({kind, position, stop, active}): active lights only, field lamps within
## FIELD_RADIUS_M of `aircraft`, by class and then nearest first. Returns {kind, position, stop, distance} entries.
static func select(candidates: Array, aircraft: Vector3) -> Array[Dictionary]:
	var chosen: Array[Dictionary] = []
	for index in candidates.size():
		var candidate: Dictionary = candidates[index]
		var position: Variant = candidate.get("position")
		if not bool(candidate.get("active", false)) or not (position is Vector3) or not (position as Vector3).is_finite():
			continue
		var kind := int(candidate.get("kind", Kind.FIELD))
		var distance := (position as Vector3).distance_to(aircraft)
		if kind < Kind.LANDING or kind > Kind.FIELD or (kind == Kind.FIELD and distance > FIELD_RADIUS_M):
			continue
		chosen.append({"kind": kind, "position": position, "stop": float(candidate.get("stop", FIELD_STOP_M)),
			"distance": distance, "order": index})
	chosen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.kind != b.kind:
			return a.kind < b.kind
		if a.distance != b.distance:
			return a.distance < b.distance
		return a.order < b.order)
	if chosen.size() > MAX_LIGHTS:
		chosen.resize(MAX_LIGHTS)
	return chosen


## The engine's light list: rendered position in xyz, stop distance in w.
static func pack(selected: Array) -> PackedVector4Array:
	var lights := PackedVector4Array()
	for entry: Dictionary in selected:
		var position: Vector3 = entry.position
		lights.append(Vector4(position.x, position.y, position.z, float(entry.stop)))
	return lights


## Stop distance of a lamp carried by the aircraft, from its position and beam axis in the model's frame and the
## aircraft's bind-time bounds. Inside the box the ray stops where the beam axis leaves the box (an omni light, with
## no axis, uses the nearest face), plus the margin; `scale` converts model units to metres.
static func carried_stop(local_position: Vector3, local_forward: Vector3, bounds: AABB, scale: float = 1.0) -> float:
	var exit := box_exit(local_position, local_forward, bounds)
	if exit < 0.0 or not is_finite(scale) or scale <= 0.0:
		return CARRIED_MIN_STOP_M
	return clampf(exit * scale + CARRIED_MARGIN_M, CARRIED_MIN_STOP_M, CARRIED_MAX_STOP_M)


## Distance from `point` to where it leaves `box` along `direction` (any length), or to the nearest face when
## `direction` is zero. -1 when the point is outside the box or the input is not finite.
static func box_exit(point: Vector3, direction: Vector3, box: AABB) -> float:
	if not point.is_finite() or not direction.is_finite() or not box.position.is_finite() or not box.size.is_finite():
		return -1.0
	var low := box.position
	var high := box.end
	for axis in 3:
		if point[axis] < low[axis] or point[axis] > high[axis]:
			return -1.0
	var nearest := INF
	var unit := direction.normalized()
	for axis in 3:
		if unit == Vector3.ZERO:
			nearest = minf(nearest, minf(point[axis] - low[axis], high[axis] - point[axis]))
		elif unit[axis] > 1e-9:
			nearest = minf(nearest, (high[axis] - point[axis]) / unit[axis])
		elif unit[axis] < -1e-9:
			nearest = minf(nearest, (low[axis] - point[axis]) / unit[axis])
	return nearest if is_finite(nearest) else -1.0


## A sun direction for a scene that traces only lamps: one that matches none of `avoid` (directions toward the
## directional lights in the world), so no directional light receives the traced sun term.
static func decoy_direction(avoid: Array) -> Vector3:
	for candidate: Vector3 in DECOY_DIRECTIONS:
		var unit := candidate.normalized()
		var clear := true
		for direction: Variant in avoid:
			if direction is Vector3 and (direction as Vector3).is_finite() and (direction as Vector3).length_squared() > 0.0 \
					and unit.dot((direction as Vector3).normalized()) > DECOY_MAX_COS:
				clear = false
				break
		if clear:
			return unit
	# The candidates are 37° apart, so each avoided direction excludes at most one of them.
	return DECOY_DIRECTIONS[DECOY_DIRECTIONS.size() - 1].normalized()
