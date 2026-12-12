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
## FW-93: the pilot-station lamp has no housing and sits just above a slatted barrier, so a 0.20 m stop would cut into it.
const BARE_LAMP_STOP_M := 0.05
## A sun direction within this cosine (about 2.6°) of a directional light could match it (the engine tests 0.99999).
const DECOY_MAX_COS := 0.999
## Directions toward the light from below the ground, which no sun, moon or lightning light uses.
const DECOY_DIRECTIONS: Array[Vector3] = [Vector3(0.0, -1.0, 0.0), Vector3(0.6, -0.8, 0.0), Vector3(-0.6, -0.8, 0.0)]


## Rays per light, from the sun's sample count: 4 at High (16), 2 at Medium (8), 1 otherwise.
static func light_samples(sun_samples: int) -> int:
	return 4 if sun_samples >= 16 else 2 if sun_samples >= 8 else 1


## FW-95: the slots kept for the aircraft's own spill/wash lights (the landing lights are always all kept).
const RESERVED_SPILL := 3
## FW-95: a light outside the previous set must beat the weakest kept free-slot light by this fraction to replace it.
const HYSTERESIS := 0.25
## FW-95: distances below this are clamped, so a lamp at the pilot's feet has a large but finite score.
const MIN_DISTANCE_M := 0.5
## FW-95: the share of a spot light's score toward a point outside its cone (a flood aimed away still counts a little).
const CONE_FLOOR := 0.1


## FW-95: contribution of one light at `point`: energy x luminance x cone x (1 / d^2) x (1 - d / range)^2, with d clamped
## to MIN_DISTANCE_M. The last factor is a simple range window (an inverse-square falloff that reaches zero at the
## range); a missing or non-positive range means unlimited. `direction` (beam axis, zero for omni) and `cone_deg`
## (half angle) give the spot cone: 1 toward a point inside it, CONE_FLOOR outside. 0 when the range does not reach.
static func contribution(candidate: Dictionary, point: Vector3) -> float:
	var position: Vector3 = candidate.position
	var distance := position.distance_to(point)
	var reach := float(candidate.get("range", 0.0))
	if reach > 0.0 and distance >= reach:
		return 0.0
	var color: Color = candidate.get("color", Color.WHITE)
	var luminance := 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
	var score := maxf(float(candidate.get("energy", 1.0)), 0.0) * luminance
	if reach > 0.0:
		var window := 1.0 - distance / reach
		score *= window * window
	var axis: Vector3 = candidate.get("direction", Vector3.ZERO)
	var cone := float(candidate.get("cone_deg", 0.0))
	var toward := point - position
	if axis.length_squared() > 1e-12 and cone > 0.0 and toward.length_squared() > 1e-8:
		if axis.normalized().angle_to(toward) > deg_to_rad(cone):
			score *= CONE_FLOOR
	var clamped := maxf(distance, MIN_DISTANCE_M)
	return score / (clamped * clamped)


## Chooses up to MAX_LIGHTS of `candidates` ({kind, position, stop, active, optional energy, color (linear), range,
## direction, cone_deg, id}); see `select_ranked`. Returns {kind, position, stop, distance, score, reserved, id} entries.
static func select(candidates: Array, aircraft: Vector3, reference: Variant = null, previous: Array = []) -> Array[Dictionary]:
	var result := select_ranked(candidates, aircraft, reference, previous)
	var list: Array[Dictionary] = []
	list.assign(result.list)
	return list


## FW-95 selection. Active lights only; a field lamp must be within FIELD_RADIUS_M of the aircraft or of `reference`
## (the observer; the aircraft when null). Score = max of `contribution` at the reference and at the aircraft; 0 means
## out of reach and the light is dropped. Reserved slots: every landing light, then up to RESERVED_SPILL spill lights
## (best score first). The rest go by descending score over all remaining lights, whatever their class; a light in
## `previous` (the ids returned last time) ranks with its score x (1 + HYSTERESIS). Ties break on id, then input order.
## Returns {list, ids, dropped}; `ids` is the next call's `previous`. An absent id is the candidate's input index.
static func select_ranked(candidates: Array, aircraft: Vector3, reference: Variant = null, previous: Array = []) -> Dictionary:
	var observer: Vector3 = reference if reference is Vector3 and (reference as Vector3).is_finite() else aircraft
	var pool: Array[Dictionary] = []
	var dropped := 0
	for index in candidates.size():
		var candidate: Dictionary = candidates[index]
		var position: Variant = candidate.get("position")
		if not bool(candidate.get("active", false)) or not (position is Vector3) or not (position as Vector3).is_finite():
			continue
		var kind := int(candidate.get("kind", Kind.FIELD))
		var distance := (position as Vector3).distance_to(aircraft)
		if kind < Kind.LANDING or kind > Kind.FIELD or (kind == Kind.FIELD and distance > FIELD_RADIUS_M
				and (position as Vector3).distance_to(observer) > FIELD_RADIUS_M):
			continue
		var score := maxf(contribution(candidate, observer), contribution(candidate, aircraft))
		if not (score > 0.0) or not is_finite(score):
			dropped += 1
			continue
		var id: Variant = candidate.get("id", index)
		pool.append({"kind": kind, "position": position, "stop": float(candidate.get("stop", FIELD_STOP_M)),
			"distance": distance, "score": score, "reserved": false, "id": id, "order": index,
			"rank": score * (1.0 + HYSTERESIS if previous.has(id) else 1.0)})
	var by_rank := func(a: Dictionary, b: Dictionary) -> bool:
		if a.rank != b.rank:
			return a.rank > b.rank
		if str(a.id) != str(b.id):
			return str(a.id) < str(b.id)
		return a.order < b.order
	pool.sort_custom(by_rank)
	var list: Array[Dictionary] = []
	var rest: Array[Dictionary] = []
	var spill := 0
	for entry in pool:
		if entry.kind == Kind.LANDING and list.size() < MAX_LIGHTS:
			entry.reserved = true
			list.append(entry)
		else:
			rest.append(entry)
	var landing_count := list.size()
	var remaining: Array[Dictionary] = []
	for entry in rest:
		if entry.kind == Kind.SPILL and spill < RESERVED_SPILL and list.size() < MAX_LIGHTS:
			entry.reserved = true
			spill += 1
			list.append(entry)
		else:
			remaining.append(entry)
	# The reserved spill lights follow the landing lights; the free slots go by rank (already sorted).
	for entry in remaining:
		if list.size() >= MAX_LIGHTS:
			dropped += 1
		else:
			list.append(entry)
	var ids: Array = []
	for entry in list:
		ids.append(entry.id)
	return {"list": list, "ids": ids, "dropped": dropped, "reserved": landing_count + spill}


## Stop distance of a field lamp from its `role` meta: the bare pilot-station lamp stops closer than a housed flood.
static func field_stop(role: String) -> float:
	return BARE_LAMP_STOP_M if role == "pilot_station" else FIELD_STOP_M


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
