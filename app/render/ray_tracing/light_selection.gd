## VQ-RT-N1: which positional lights the integrated seam traces, and how far short of each light its shadow ray stops
## (docs/plans/optional-ray-tracing.md §6.4, docs/research/ray-tracing/VQ-RT-N1/README.md). VQ-RT-N2: the aircraft's
## lights are told apart by role (landing beam, navigation and strobe apertures, LED strip spill, lamp wash). Pure
## functions over plain data, so the policy is testable without a GPU; render/ray_tracing/controller.gd reads the nodes.
extends RefCounted

## E2a. The observer sees plain rows in discovery order before either sort.
## E2b can consume the same pure plan in a separate opt-in mode.
class SlotAudit:
	const PLAN := &"openrc_rt_plan_lights"
	var engine: Callable
	var comparisons := 0
	var errors := 0
	var selected := 0
	var use_native := false
	var batches := 0
	var fallbacks := 0

	## Probe tie order and both reservation policies before consuming the ABI.
	## A structurally valid response cannot prove its own ranking semantics.
	func activate() -> bool:
		use_native = false
		var pool: Array[Dictionary] = []
		for id in ["B", "A"]:
			pool.append({"kind": Kind.NAV, "id": id, "score": 1.0, "near_score": 1.0})
		if predict(pool, {}, 2, false) != PackedInt32Array([0, -1, 1, 0]) \
				or predict(pool, {"B": true}, 2, true) != PackedInt32Array([2, -1, 0, 1]):
			return false
		use_native = true
		return true

	func predict(pool: Array[Dictionary], previous: Dictionary, limit: int, managed: bool) -> PackedInt32Array:
		if not engine.is_valid():
			return PackedInt32Array()
		var rows := []
		for item in pool:
			rows.append([item.kind, str(item.id), float(item.score), float(item.near_score), previous.has(item.id)])
		var prediction: Variant = engine.call(PLAN, [rows, limit, managed])
		return prediction if prediction is PackedInt32Array else PackedInt32Array()

	func compare(plan: PackedInt32Array, order: Array, result: Dictionary) -> void:
		comparisons += 1
		selected += result.list.size()
		var divider := plan.find(-1)
		if divider <= 0 or plan[0] != result.reserved or plan.size() != 2 + result.ids.size() \
				or plan.size() - divider - 1 != result.list.size():
			errors += 1
			return
		for i: int in result.ids.size():
			var slot := i - (divider - 1)
			var index := plan[i + 1 if slot < 0 else i + 2]
			if index < 0 or index >= order.size() or order[index].id != result.ids[i] \
					or (slot >= 0 and order[index].order != result.list[slot].order):
				errors += 1
				return

	## The prefix holds prior IDs displaced by a strobe, followed by -1
	## and the selected row indices. Validate before marking any reservation.
	func consume(plan: PackedInt32Array, pool: Array[Dictionary], previous: Dictionary,
			limit: int, managed: bool, dropped: int) -> Dictionary:
		var count := mini(pool.size(), limit)
		var divider := plan.size() - count - 1
		if divider < 1 or plan[divider] != -1 or plan[0] < 0 or plan[0] > count \
				or divider - 1 > (0 if managed else mini(plan[0], limit >> 3)):
			return {}
		var seen := {}
		var ids: Array = []
		var list: Array[Dictionary] = []
		var strobes := 0
		for i in range(1, plan.size()):
			if i == divider:
				continue
			var index := plan[i]
			if index < 0 or index >= pool.size() or seen.has(index):
				return {}
			seen[index] = true
			var entry: Dictionary = pool[index]
			if i < divider:
				if not previous.has(entry.id):
					return {}
			else:
				if list.size() < plan[0] and entry.kind == Kind.STROBE:
					strobes += 1
				list.append(entry)
			ids.append(entry.id)
		if divider - 1 > strobes:
			return {}
		for i in plan[0]:
			list[i].reserved = true
		batches += 1
		selected += count
		return {"list": list, "ids": ids, "dropped": dropped + pool.size() - count, "reserved": plan[0]}

	func describe() -> Dictionary:
		if use_native:
			return {"batches": batches, "fallbacks": fallbacks, "selected": selected}
		return {"comparisons": comparisons, "errors": errors, "selected": selected}


## Patch 0002 compares the squared distance to this inclusive constant in the positional shader.
const MATCH_DISTANCE_SQUARED := 0.0004
## Roles, in list order. LANDING: landing beams. NAV/STROBE: the steady and flashing aperture lights at the lenses.
## STRIP: LED tape spill. WASH: the aircraft's single lamp wash. FIELD: the field's lamps.
enum Kind { LANDING, NAV, STROBE, STRIP, WASH, FIELD }
const KIND_NAMES: Array[String] = ["landing", "nav", "strobe", "strip", "wash", "field"]
## Field lamps farther from the aircraft are not listed for the aircraft's sake: its shadow from them is small and
## faint there. A lamp may still be listed for what the camera sees (VIEW_RADIUS_M).
const FIELD_RADIUS_M := 60.0
## VQ-RT-N2 (review of 2026-12-12): a field lamp within this distance of the camera is also listed while its light
## reaches the view, so the lamps of a building the pilot looks at are traced with the aircraft far away.
const VIEW_RADIUS_M := 120.0
## Nearest depth of the view volume used for that test, metres.
const VIEW_NEAR_M := 0.1
## The view volume is this much wider than the camera's, so a lamp about to enter the picture already scores.
const VIEW_MARGIN := 1.15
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
## Shelter work light (landscape_upgrade/club_fixtures.gd _work_light): the spot hangs 4 mm under its diffuser and
## shines down, so every lit receiver's ray arrives from below the fixture; the stop only keeps clear of the diffuser.
const WORK_LIGHT_STOP_M := 0.10
## Flagpole beacon (club_fixtures.gd _flag_beacon): the light is the centre of its lens (radius 0.046 m) above a holder
## whose far corner is 0.076 m away; the stop leaves both and keeps the bracket and the pole as occluders.
const BEACON_STOP_M := 0.08
## SC-FIREFLY-RT: a firefly's lantern is a bare 4 mm light with no housing; the stop only clears the insect itself.
const FIREFLY_STOP_M := 0.005
## LU-RT (runway_lamps.gd): a stake lamp's 50 mm lens, a REIL head's 80 mm lens, the beacon's 0.3 m lens.
const RUNWAY_LAMP_STOP_M := 0.04
const REIL_STOP_M := 0.06
const AERODROME_BEACON_STOP_M := 0.2
## Stops by fixture family (`field_family` in the controller); any other field lamp uses FIELD_STOP_M. The veranda
## Omnis hang 0.32 m in front of the pavilion wall and the campfire light above an untraced base: both keep 0.20 m.
const FIELD_FAMILY_STOPS := {"pilot_station": BARE_LAMP_STOP_M, "work_light": WORK_LIGHT_STOP_M,
	"flag_beacon": BEACON_STOP_M, "veranda": FIELD_STOP_M, "campfire": FIELD_STOP_M, "firefly": FIREFLY_STOP_M,
	"runway_lamp": RUNWAY_LAMP_STOP_M, "reil": REIL_STOP_M, "beacon": AERODROME_BEACON_STOP_M}
## VQ-RT-N2 aperture lights sit on the lens apex, pointing outward (lighting_vfx.gd _sample_aperture). A ray from the
## outward side misses the convex lens; a grazing one crosses up to about 1.4 apex heights of it.
const APERTURE_STOP_PER_OFFSET := 1.5
## Clears the float32 match of the light's position and the lens mesh around it.
const APERTURE_MARGIN_M := 0.005
const APERTURE_MIN_STOP_M := 0.01
## A wing skin 5 cm from a tip lamp still shadows the ground below it.
const APERTURE_MAX_STOP_M := 0.05
## VQ-RT-N2 strip spill floats half a tape width off the tape (lighting_vfx.gd _spill_mount): one tape width clears the
## tape and its channel on both sides of the light.
const STRIP_MARGIN_M := 0.005
const STRIP_MIN_STOP_M := 0.01
## Below a wing's thickness, so the far skin still shadows the ground from a tape on the near one.
const STRIP_MAX_STOP_M := 0.03
## lighting_vfx.gd's tape width when a strip carries no width.
const STRIP_DEFAULT_WIDTH_M := 0.015
## A sun direction within this cosine (about 2.6°) of a directional light could match it (the engine tests 0.99999).
const DECOY_MAX_COS := 0.999
## Directions toward the light from below the ground, which no sun, moon or lightning light uses.
const DECOY_DIRECTIONS: Array[Vector3] = [Vector3(0.0, -1.0, 0.0), Vector3(0.6, -0.8, 0.0), Vector3(-0.6, -0.8, 0.0)]


## Rays per light, from the sun's sample count: 4 at High (16), 2 at Medium (8), 1 otherwise.
static func light_samples(sun_samples: int) -> int:
	return 4 if sun_samples >= 16 else 2 if sun_samples >= 8 else 1


const MANAGED_SPILL_RESERVATION := 3
## FW-95: a light outside the previous set must beat the weakest kept free-slot light by this fraction to replace it.
const HYSTERESIS := 0.25
## FW-95: distances below this are clamped, so a lamp at the pilot's feet has a large but finite score.
const MIN_DISTANCE_M := 0.5
## FW-95: the share of a spot light's score toward a point outside its cone (a flood aimed away still counts a little).
const CONE_FLOOR := 0.1


## Positional compatibility ABI predating renderer capacity reporting.
const LEGACY_POSITION_ABI_CAPACITY := 8


static func engine_limit(status: Dictionary, by_source := false) -> int:
	var value: Variant = status.get("max_light_sources" if by_source else "max_lights")
	if value is int and value > 0:
		return value
	return 0 if by_source else LEGACY_POSITION_ABI_CAPACITY


static func reserved_strobe(limit: int) -> int:
	return limit >> 3


static func reserved_carried(limit: int) -> int:
	return (limit * 3) >> 3


static func reserved_field(limit: int) -> int:
	return limit >> 2


## Reuse one scratch sample across a selection. Read each lamp once for all three scoring points.
class Photometry:
	var power: float
	var reach: float
	var axis: Vector3
	var cone: float

	func read(candidate: Dictionary) -> void:
		var color: Color = candidate.get("color", Color.WHITE)
		var luminance := 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
		power = maxf(float(candidate.get("energy", 1.0)), 0.0) * luminance
		reach = float(candidate.get("range", 0.0))
		axis = candidate.get("direction", Vector3.ZERO)
		cone = deg_to_rad(float(candidate.get("cone_deg", 0.0))) if axis.length_squared() > 1e-12 else 0.0
		if cone > 0.0:
			axis = axis.normalized()

	func at(toward: Vector3, distance: float) -> float:
		var score := power
		if reach > 0.0:
			if distance >= reach:
				return 0.0
			var window := 1.0 - distance / reach
			score *= window * window
		if cone > 0.0 and toward.length_squared() > 1e-8 and axis.angle_to(toward) > cone:
			score *= CONE_FLOOR
		var clamped := maxf(distance, MIN_DISTANCE_M)
		return score / (clamped * clamped)

	func in_view(toward: Vector3, camera_distance: float) -> float:
		var score := at(toward, toward.length())
		if reach > 0.0 and camera_distance > reach:
			var share := reach / camera_distance
			score *= share * share
		return score


## FW-95: contribution of one light at `point`: energy x luminance x cone x (1 / d^2) x (1 - d / range)^2, with d clamped
## to MIN_DISTANCE_M. The last factor is a simple range window (an inverse-square falloff that reaches zero at the
## range); a missing or non-positive range means unlimited. `direction` (beam axis, zero for omni) and `cone_deg`
## (half angle) give the spot cone: 1 toward a point inside it, CONE_FLOOR outside. 0 when the range does not reach.
static func contribution(candidate: Dictionary, point: Vector3) -> float:
	var lamp := Photometry.new()
	lamp.read(candidate)
	var toward := point - (candidate.position as Vector3)
	return lamp.at(toward, toward.length())


## VQ-RT-N2: the camera's view volume for `view_contribution`, from its rendered transform, vertical field of view in
## degrees and width / height. Empty for an input that is not a finite perspective view.
static func view_volume(camera: Transform3D, fov_y_deg: float, aspect: float, far_m: float = VIEW_RADIUS_M) -> Dictionary:
	if not camera.origin.is_finite() or not is_finite(fov_y_deg) or fov_y_deg <= 0.0 or fov_y_deg >= 179.0 \
			or not is_finite(aspect) or aspect <= 0.0 or not is_finite(far_m) or far_m <= VIEW_NEAR_M:
		return {}
	var basis := camera.basis.orthonormalized()
	var tan_y := tan(deg_to_rad(fov_y_deg) * 0.5) * VIEW_MARGIN
	return {"origin": camera.origin, "right": basis.x, "up": basis.y, "forward": -basis.z, "tan_x": tan_y * aspect,
		"tan_y": tan_y, "far": far_m}


## The point of `view` (view_volume) near `point`: the point itself when it is inside, otherwise the point at its own
## depth (clamped to the volume) moved onto the volume's side. Not the exact nearest point, but continuous in `point`
## and in the camera, and never farther than the exact one by more than the view's half angle allows.
static func nearest_in_view(view: Dictionary, point: Vector3) -> Vector3:
	var origin: Vector3 = view.origin
	var forward: Vector3 = view.forward
	var right: Vector3 = view.right
	var up: Vector3 = view.up
	var offset := point - origin
	var along := offset.dot(forward)
	var across := offset.dot(right)
	var above := offset.dot(up)
	var depth := clampf(along, VIEW_NEAR_M, float(view.far))
	var half_x := depth * float(view.tan_x)
	var half_y := depth * float(view.tan_y)
	if depth == along and absf(across) <= half_x and absf(above) <= half_y:
		return point # inside: exactly the point, so equal lamps in view score equally
	return origin + forward * depth + right * clampf(across, -half_x, half_x) + up * clampf(above, -half_y, half_y)


## VQ-RT-N2: what a lamp adds to the picture: its `contribution` at the point of the view volume near it, times the
## share of the picture its pool can fill, min(1, range / distance to the camera)^2 (1 without a range). A lamp inside
## the view therefore scores by energy and by how large its pool looks; one beside it falls off as its light has
## farther to reach the view, and one whose range ends short of the view scores 0. An empty `view` scores 0.
static func view_contribution(candidate: Dictionary, view: Dictionary) -> float:
	if view.is_empty():
		return 0.0
	var position: Vector3 = candidate.position
	var lamp := Photometry.new()
	lamp.read(candidate)
	return lamp.in_view(nearest_in_view(view, position) - position, position.distance_to(view.origin))


## Chooses up to `limit` of `candidates` ({kind, position, stop, active, optional energy, color (linear), range,
## direction, cone_deg, id}); see `select_ranked`. Returns {kind, position, stop, distance, score, reserved, id} entries.
static func select(candidates: Array, aircraft: Vector3, reference: Variant = null, previous: Array = [],
		limit: int = -1) -> Array[Dictionary]:
	var result := select_ranked(candidates, aircraft, reference, previous, limit)
	var list: Array[Dictionary] = []
	list.assign(result.list)
	return list


## VQ-RT-N2 selection (FW-95 scoring). Active lights only: a dark strobe or wash costs no slot. A field lamp must be
## within FIELD_RADIUS_M of the aircraft or of `reference` (the observer; the aircraft when null), or, with a `view`
## (view_volume), within VIEW_RADIUS_M of the camera. Score = max of `contribution` at the reference and at the
## aircraft and, for a field lamp, `view_contribution`; 0 means out of reach and the light is dropped. Rank = score,
## x (1 + HYSTERESIS) for an id in `previous`; ties break on id, then input order. Policy, in slot order:
## 1. every landing light; 2. up to `reserved_strobe` lit strobes, 3. up to `reserved_carried` steady aircraft lights
## (NAV/STRIP/WASH), each by rank and never into the `reserved_field` slots held back for field lamps; 4. those field
## lamps, the ones that light the aircraft or the observer's place first (`_reserve_field`); 5. the rest by rank over
## every role, up to the supplied engine capacity. A pulse therefore takes a
## free slot, not a steady light's reserved one; the free-slot lights it displaces keep their hysteresis (`ids`) so they
## return after the pulse. Returns {list, ids, dropped, reserved}; `ids` is the next call's `previous`. An absent id is
## the input index. Managed reserves landing lights and up to three aircraft spills, then ranks every remaining role.
static func select_ranked(candidates: Array, aircraft: Vector3, reference: Variant = null, previous: Array = [],
		limit: int = -1, managed := false, view: Dictionary = {}, all_active := false, audit: SlotAudit = null) -> Dictionary:
	var pool: Array[Dictionary] = []
	if candidates.is_empty() and audit == null:
		return {"list": pool, "ids": [], "dropped": 0, "reserved": 0}
	var most := candidates.size() if limit < 0 else limit
	var previous_ids := {}
	for id: Variant in previous:
		previous_ids[id] = true
	var observer: Vector3 = reference if reference is Vector3 and (reference as Vector3).is_finite() else aircraft
	var seen := not view.is_empty()
	# The view can be several draws older than the observer.
	var view_origin: Vector3 = view.origin if seen else observer
	var same_view := view_origin == observer
	var same_observer := observer == aircraft
	var lamp := Photometry.new() if not candidates.is_empty() else null
	var dropped := 0
	var fields := 0
	for index in candidates.size():
		var candidate: Dictionary = candidates[index]
		var point: Variant = candidate.get("position")
		if not bool(candidate.get("active", false)) or not (point is Vector3) or not (point as Vector3).is_finite():
			continue
		var kind := int(candidate.get("kind", Kind.FIELD))
		if kind < Kind.LANDING or kind > Kind.FIELD:
			continue
		var position: Vector3 = point
		var to_aircraft := aircraft - position
		var to_observer := observer - position
		var distance := to_aircraft.length()
		var observer_distance := distance if same_observer else to_observer.length()
		var score_view := seen and kind == Kind.FIELD
		var view_distance := position.distance_to(view_origin) if score_view and not same_view else observer_distance
		if not all_active and kind == Kind.FIELD and distance > FIELD_RADIUS_M and observer_distance > FIELD_RADIUS_M \
				and not (score_view and view_distance <= VIEW_RADIUS_M):
			continue
		lamp.read(candidate)
		var near := lamp.at(to_aircraft, distance)
		if not same_observer:
			near = maxf(lamp.at(to_observer, observer_distance), near)
		var in_view := lamp.in_view(nearest_in_view(view, position) - position, view_distance) if score_view else 0.0
		var score := maxf(near, in_view)
		if not is_finite(score) or (score <= 0.0 and not all_active):
			dropped += 1
			continue
		var id: Variant = candidate.get("id", index)
		if kind == Kind.FIELD:
			fields += 1
		pool.append({"kind": kind, "position": position, "stop": float(candidate.get("stop", FIELD_STOP_M)),
			"distance": distance, "score": score, "near_score": near, "view_score": in_view, "reserved": false, "id": id,
			"order": index, "base_id": candidate.get("base_id", 0),
			"fixture_id": candidate.get("fixture_id", id), "binding_revision": candidate.get("binding_revision", 0),
			"rank": score * (1.0 + HYSTERESIS if previous_ids.has(id) else 1.0)})
	# Keep empty batches visible to the native planner and its audit.
	if pool.is_empty() and audit == null:
		return {"list": pool, "ids": [], "dropped": dropped, "reserved": 0}
	var by_rank := func(a: Dictionary, b: Dictionary) -> bool:
		if a.rank != b.rank:
			return a.rank > b.rank
		if str(a.id) != str(b.id):
			return str(a.id) < str(b.id)
		return a.order < b.order
	var plan: PackedInt32Array
	var order: Array
	if audit != null:
		plan = audit.predict(pool, previous_ids, most, managed)
		if audit.use_native:
			var native_slots := audit.consume(plan, pool, previous_ids, most, managed, dropped)
			if not native_slots.is_empty():
				return native_slots
			audit.fallbacks += 1
		else:
			order = pool.duplicate()
	pool.sort_custom(by_rank)
	var list: Array[Dictionary] = []
	var strobes := 0
	var field_floor := 0 if managed else mini(reserved_field(most), fields)
	# With the night kit dark, every eligible light belongs to the field.
	if fields < pool.size():
		_reserve(pool, list, [Kind.LANDING], most)
		field_floor = mini(field_floor, most - list.size())
		if not managed:
			var before_strobes := list.size()
			_reserve(pool, list, [Kind.STROBE],
				mini(reserved_strobe(most), most - field_floor - list.size()))
			strobes = list.size() - before_strobes
		var slots := MANAGED_SPILL_RESERVATION if managed else reserved_carried(most)
		_reserve(pool, list, [Kind.NAV, Kind.STRIP, Kind.WASH], mini(slots, most - field_floor - list.size()))
	if field_floor > 0:
		_reserve_field(pool, list, field_floor, previous_ids)
	var reserved := list.size()
	var ids: Array = []
	var overflow := 0
	for entry in pool: # already in rank order
		if entry.reserved:
			continue
		if list.size() < most:
			list.append(entry)
			continue
		dropped += 1
		# The first `strobes` lights left out would have had the slots the lit strobes took.
		if overflow < strobes and previous_ids.has(entry.id):
			ids.append(entry.id)
		overflow += 1
	for entry in list:
		ids.append(entry.id)
	var result := {"list": list, "ids": ids, "dropped": dropped, "reserved": reserved}
	if audit != null and not audit.use_native:
		audit.compare(plan, order, result)
	return result


## The field lamps' reserved slots: first the lamps that light the aircraft or the observer's place (`near_score`,
## the FW-95 score, with the same hysteresis and tie rules), then any field lamp by rank. A lamp listed only for the
## view therefore competes for the free slots and cannot take the aircraft's lamps out of the list.
static func _reserve_field(pool: Array[Dictionary], list: Array[Dictionary], count: int, previous: Dictionary) -> void:
	var near: Array[Dictionary] = []
	var needs_sort := false
	for entry in pool:
		if int(entry.kind) == Kind.FIELD and float(entry.near_score) > 0.0:
			near.append(entry)
			# The pool is already ranked unless the view boosted a nearby lamp.
			if entry.score > entry.near_score:
				needs_sort = true
	if needs_sort:
		near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var rank_a := float(a.near_score) * (1.0 + HYSTERESIS if previous.has(a.id) else 1.0)
			var rank_b := float(b.near_score) * (1.0 + HYSTERESIS if previous.has(b.id) else 1.0)
			if rank_a != rank_b:
				return rank_a > rank_b
			if str(a.id) != str(b.id):
				return str(a.id) < str(b.id)
			return a.order < b.order)
	var taken := 0
	for entry in near:
		if taken >= count:
			break
		entry.reserved = true
		list.append(entry)
		taken += 1
	_reserve(pool, list, [Kind.FIELD], count - taken)


## Mark this draw's ranked rows in place. Each pass can stop when its slots are full.
static func _reserve(pool: Array[Dictionary], list: Array[Dictionary], kinds: Array, count: int) -> void:
	for entry in pool:
		if count <= 0:
			break
		if entry.kind in kinds and not entry.reserved:
			entry.reserved = true
			list.append(entry)
			count -= 1


## VQ-RT-N2: stop of a navigation or strobe aperture light from its height above the lamp's seat (`offset_m`, metres).
static func aperture_stop(offset_m: float) -> float:
	var offset := offset_m if is_finite(offset_m) and offset_m > 0.0 else 0.0
	return clampf(offset * APERTURE_STOP_PER_OFFSET + APERTURE_MARGIN_M, APERTURE_MIN_STOP_M, APERTURE_MAX_STOP_M)


## VQ-RT-N2: stop of an LED strip's spill light from the tape width (metres); a missing width uses the lighting default.
static func strip_stop(width_m: float) -> float:
	var width := width_m if is_finite(width_m) and width_m > 0.0 else STRIP_DEFAULT_WIDTH_M
	return clampf(width + STRIP_MARGIN_M, STRIP_MIN_STOP_M, STRIP_MAX_STOP_M)


## Stop distance of a field lamp from its fixture family (its `role` meta, or the family the controller reads from
## the fixture's name): FIELD_FAMILY_STOPS, and FIELD_STOP_M for a housed flood or an unknown lamp.
static func field_stop(family: String) -> float:
	return float(FIELD_FAMILY_STOPS.get(family, FIELD_STOP_M))


## The fixture family of a field lamp: its `role` meta when the lighting code set one (field_lights.gd), otherwise
## from the node names the fixture builders use (club_fixtures.gd WorkLight/WorkLight2 and FlagBeacon,
## airfield_lighting.gd VerandaPool_<side>, campfire.gd WarmFireLight). Empty when unknown.
static func field_family(role: String, node_name: String) -> String:
	if role != "":
		return role
	if node_name.begins_with("WorkLight"):
		return "work_light"
	if node_name == "FlagBeacon":
		return "flag_beacon"
	if node_name.begins_with("VerandaPool"):
		return "veranda"
	if node_name == "WarmFireLight":
		return "campfire"
	return ""


## VQ-RTL-N1 trial. Keep full disc sampling close to the aircraft or pilot and on landing beams.
static func aperture_samples(lamp: Dictionary, observer: Variant) -> int:
	if lamp.radius_m <= 0.0 and not lamp.has("strip_half_axis"):
		return 1
	if lamp.kind == Kind.LANDING or lamp.distance <= 12.0:
		return 4
	return 4 if observer is Vector3 and observer.distance_to(lamp.position) <= 12.0 else 1


## Optional N1 disc trial. Five rays in the transition band evaluate the
## existing four-ray and one-ray estimators at the same receiver.
const DISC_TRANSITION_TOKEN := 0x4e3100


static func disc_transition(lamp: Dictionary, observer: Variant) -> int:
	if lamp.radius_m < 0.00001 or lamp.has("strip_half_axis") or lamp.kind == Kind.LANDING:
		return 0
	var distance: float = lamp.distance
	if observer is Vector3:
		distance = minf(distance, observer.distance_to(lamp.position))
	if not is_finite(distance) or distance <= 11.0 or distance >= 13.0:
		return 0
	var step := roundi((distance - 11.0) * 4.0)
	return step if step > 0 and step < 8 else 0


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
