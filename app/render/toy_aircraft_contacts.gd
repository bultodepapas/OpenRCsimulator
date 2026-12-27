## Local display contact only. Traffic never receives the result. The caller samples once
## at launch and once per active frame, then shares the interval across all toy sweeps.
extends RefCounted

const Frames := preload("res://render/frames.gd")
const Replica := preload("res://render/multiplayer/replica.gd")
const Stik := preload("res://aircraft/ugly_stik_geometry.gd").DATA
const STIK_ID := "jensen-das-ugly-stik-60"
const CLEAR := {fraction = 1.0}
const MAX_INTERVAL_S := 0.2
const MAX_TRAVEL_M_S := 100.0

# Coarse visual estimates in each model's own +X right, +Y up, -Z nose frame (metres).
# Stik stations, wing section including dihedral and tail from ugly_stik_geometry.gd.
# Extra extents from extra_300_electric.json's hull, chord and electric model datum.
# Leave the open space between the wing and the tail empty.
const PARTS := {
	STIK_ID: [
		AABB(Vector3(-0.053, -0.053, -0.43), Vector3(0.106, 0.1, 1.22)),
		AABB(Vector3(-Stik.wing.span * 0.5, 0.029, Stik.wing.leading_z),
			Vector3(Stik.wing.span, 0.083, Stik.wing.chord)),
		AABB(Vector3(-Stik.tail.span * 0.5, -0.05, 0.66), Vector3(Stik.tail.span, 0.01, 0.18)),
		AABB(Vector3(-0.005, -0.05, 0.73), Vector3(0.01, 0.228, 0.17)),
	],
	"extra-300-electric": [
		AABB(Vector3(-0.052, -0.038, -0.177), Vector3(0.104, 0.12, 0.83)),
		AABB(Vector3(-0.515, -0.014, 0), Vector3(1.03, 0.028, 0.185)),
		AABB(Vector3(-0.212, 0.056, 0.52), Vector3(0.424, 0.012, 0.13)),
		AABB(Vector3(-0.006, 0.024, 0.56), Vector3(0.012, 0.19, 0.13)),
	],
}


class Track:
	var proxy: Dictionary
	var parts: Array
	var epoch: int
	var previous: Transform3D
	var current: Transform3D
	var continuous := false


var _tracks: Dictionary[int, Track] = {}
var _next: Dictionary[int, Track] = {}
var _start_s := -1.0
var _end_s := -1.0


func empty_field() -> bool:
	return _tracks.is_empty()


func clear() -> void:
	_tracks.clear()
	_next.clear()
	_start_s = -1.0
	_end_s = -1.0


func sample(flight: Node, time_s: float) -> void:
	if not is_instance_valid(flight) or not is_finite(time_s) or time_s < 0.0:
		clear()
		return
	if time_s == _end_s:
		return
	if time_s < _end_s or time_s - _end_s > MAX_INTERVAL_S:
		clear()
	_start_s = _end_s
	_end_s = time_s
	var player: Variant = flight.get("_airplane")
	var carrier: Node3D = player.get("root") if player is Dictionary else null
	var manager := flight.get("companions") as Node
	if is_instance_valid(manager) and not manager.is_queued_for_deletion():
		for agent: Node3D in manager.agents:
			if not is_instance_valid(agent) or agent.is_queued_for_deletion() or not agent.failure.is_empty() \
					or not is_instance_valid(agent.session) or not agent.session.crash.is_empty() \
					or agent.view.get("aircraft_id") != STIK_ID:
				continue
			var model := agent.view.get("root") as Node3D
			if not _eligible(model, carrier):
				continue
			# Manager._process draws after Main. Reading last frame's mesh would move
			# the crossing by as much as a wingspan at low presentation rates.
			var state: PackedFloat64Array = agent.session.sim.state
			var cg := Frames.cg_in_model_frame(agent.session.aircraft.model.cg_le,
				Stik.wing.leading_z, Stik.equipment.shaft_y)
			var pose := Frames.root_transform(Frames.quat_to_render(state.slice(6, 10)),
				Frames.ned_to_render([state[0], state[1], state[2]]), cg)
			_record(model, STIK_ID, agent.global_transform * pose, "companion", agent.slot_id,
				agent.session.get_instance_id())
	# ClubFlight owns the delayed playback clock. Only its visible, live Replica children
	# have a usable pose. Never scan the scenery for arbitrary meshes named airplane.
	for i in flight.get_child_count():
		var plane := flight.get_child(i) as Replica
		if plane == null or plane.is_queued_for_deletion() or plane.stale or plane.display_usec < 0 \
				or plane.latest_status() != "active":
			continue
		var model := plane.view.get("root") as Node3D
		if _eligible(model, carrier):
			_record(model, plane.view.aircraft_id, model.global_transform, "replica", plane.get_instance_id(),
				plane.latest_epoch())
	# Swap reusable tables. Missing, removed and hidden models lose their history immediately.
	var old := _tracks
	_tracks = _next
	_next = old
	_next.clear()


static func _eligible(model: Node3D, carrier: Node3D) -> bool:
	return is_instance_valid(model) and model != carrier and not model.is_queued_for_deletion() \
		and model.is_visible_in_tree()


func _record(model: Node3D, aircraft: String, pose: Transform3D, source: String, id: int, epoch: int) -> void:
	if not PARTS.has(aircraft) or not pose.is_finite() or absf(pose.basis.determinant() - 1.0) > 0.001:
		return
	var key := model.get_instance_id()
	var track := _tracks.get(key) as Track
	if track == null:
		track = Track.new()
		track.parts = PARTS[aircraft]
		track.proxy = {kind = "moving_aircraft", id = "%s-%d" % [source, id]}
	else:
		track.previous = track.current
		var limit := MAX_TRAVEL_M_S * (_end_s - _start_s)
		track.continuous = epoch == track.epoch and pose.origin.distance_squared_to(track.previous.origin) <= limit * limit
	track.epoch = epoch
	track.current = pose
	_next[key] = track


## Absolute times select the matching part of the aircraft's motion for each toy chord.
func sweep(from: Vector3, to: Vector3, radius: float, start_s: float, end_s: float) -> Dictionary:
	if _tracks.is_empty() or _start_s < 0.0 or start_s < _start_s - 1e-8 or end_s > _end_s + 1e-8 \
			or end_s <= start_s or radius < 0.0:
		return CLEAR
	var u := clampf(inverse_lerp(_start_s, _end_s, start_s), 0.0, 1.0)
	var v := clampf(inverse_lerp(_start_s, _end_s, end_s), 0.0, 1.0)
	var best := CLEAR
	for key: int in _tracks:
		var track := _tracks[key]
		if not track.continuous:
			continue
		var a := from - track.previous.origin.lerp(track.current.origin, u)
		var b := to - track.previous.origin.lerp(track.current.origin, v)
		# Every model-space box fits inside one metre. Include the grown corners.
		var bound := 1.0 + radius * sqrt(3.0)
		if Geometry3D.get_closest_point_to_segment(Vector3.ZERO, a, b).length_squared() > bound * bound:
			continue
		var fraction := _contact(track, a, b, u, v, radius)
		if fraction < best.fraction:
			best = {fraction = fraction, proxy = track.proxy}
	return best


static func _contact(track: Track, a: Vector3, b: Vector3, u: float, v: float, radius: float) -> float:
	var first := track.previous.basis.get_rotation_quaternion()
	var last := track.current.basis.get_rotation_quaternion()
	# Split near-field turns before approximating the relative motion by local chords.
	var steps := maxi(1, ceili(first.angle_to(last) * (v - u) / deg_to_rad(4.0)))
	var start := a * Basis(first.slerp(last, u))
	for i in steps:
		var t := float(i + 1) / steps
		var finish := a.lerp(b, t) * Basis(first.slerp(last, lerpf(u, v, t)))
		var length := start.distance_to(finish)
		var best := INF
		for part: AABB in track.parts:
			var box := part.grow(radius)
			if box.has_point(start):
				return float(i) / steps
			if length > 0.0:
				var point: Variant = box.intersects_segment(start, finish)
				if point != null:
					best = minf(best, start.distance_to(point) / length)
		if best < INF:
			return (i + best) / steps
		start = finish
	return INF
