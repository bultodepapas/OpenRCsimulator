## Observe the accepted endpoint with the installed gear law. These are instantaneous forces, not tick impulses.
extends RefCounted

const Session := preload("res://sim/flight_session.gd")
const Ground := preload("res://physics/ground_contact.gd")
const Wheels := preload("res://physics/ground_wheels.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")


## `wheel` is in the installed contact order. Force and velocity components are signed along the heading and its
## right-hand side. Legacy gear has no rim speed, longitudinal slip, rolling/slip force split, or wheel spin.
## An anchor's stored position may be stale while sliding. On profiled gear, the stuck force law additionally
## requires abs(longitudinal_slip_mps) < Wheels.STICK_SPEED; the anchor flag alone does not establish its use.
static func sample(session: Node, wheel: int) -> Dictionary:
	var state: PackedFloat64Array = session.sim.state
	var aux: PackedFloat64Array = session.sim.aux
	var gear: Dictionary = session.current_landing_gear(aux)
	var contact: Dictionary = gear.contacts[wheel]
	var wheel_count: int = session.wheel_count()
	var anchor_count: int = session.anchor_count()
	var anchors: PackedFloat64Array = aux.slice(Session.AUX_ANCHORS,
		Session.AUX_ANCHORS + anchor_count * Ground.ANCHOR_STRIDE)
	var steer: float = aux[Session.AUX_SERVO + 2]
	var brake_index: int = session.wheel_brake_input_index()
	var brake: float = session.sim.inputs[brake_index] if brake_index >= 0 else 0.0
	var surfaces: PackedFloat64Array = session.ground_surfaces
	# The legacy flat path uses surface friction but no microrelief unless lake or track is installed.
	var frame_surfaces: PackedFloat64Array = surfaces
	if wheel_count == 0 and session._lake.is_empty() and session._rc_track.is_empty():
		frame_surfaces = PackedFloat64Array()
	var frame: Dictionary = Wheels.frame(state, contact, steer, frame_surfaces, PackedFloat64Array(), false,
		session._lake, session._rc_track)
	if not frame.valid_heading:
		return {ok = false, reason = "wheel heading is undefined"}
	var anchor_at: int = wheel * Ground.ANCHOR_STRIDE
	var has_anchor: bool = anchor_count > 0
	var stuck: bool = has_anchor and anchors[anchor_at + 2] == 1.0
	var result: Dictionary = {
		ok = true, law = "wheel_spin" if wheel_count > 0 else "legacy", contact_name = str(contact.name),
		normal_load_n = 0.0, wheel_long_speed_mps = float(frame.long_speed),
		wheel_side_speed_mps = float(frame.side_speed), compression_m = float(frame.compression),
		longitudinal_force_n = 0.0, lateral_force_n = 0.0,
		anchor_state = ("stuck" if stuck else "sliding") if has_anchor else "disabled",
		anchor_stuck = stuck if has_anchor else null,
		anchor_north_east_m = [anchors[anchor_at], anchors[anchor_at + 1]] if has_anchor else [],
		wheel_rim_speed_mps = null, wheel_spin_radps = null, longitudinal_slip_mps = null,
		rolling_force_n = null, slip_force_n = null,
	}
	if wheel_count > 0:
		var first: int = session.wheel_index()
		var speeds: PackedFloat64Array = session.sim.continuous.slice(first, first + wheel_count)
		var evaluation: Dictionary = Ground.evaluate(state, gear, steer, surfaces, anchors, speeds, brake, true,
			session._lake, session._rc_track)
		if wheel >= evaluation.wheels.size():
			return {ok = false, reason = "no wheel diagnostic at this endpoint"}
		var row: Dictionary = evaluation.wheels[wheel]
		result.normal_load_n = row.normal_load
		result.longitudinal_force_n = row.longitudinal_force
		result.lateral_force_n = row.lateral_force
		result.wheel_rim_speed_mps = row.rim_speed
		result.wheel_spin_radps = float(row.rim_speed) / float(contact.wheel_radius)
		result.longitudinal_slip_mps = row.longitudinal_slip
		result.rolling_force_n = row.rolling_force
		result.slip_force_n = row.slip_force
	else:
		# Ground.loads reads the real legacy law; isolating the contact makes its force observable.
		var one_gear: Dictionary = gear.duplicate()
		one_gear.contacts = [contact]
		var one_anchor: PackedFloat64Array = anchors.slice(anchor_at, anchor_at + Ground.ANCHOR_STRIDE) if has_anchor else PackedFloat64Array()
		var loads: PackedFloat64Array = Ground.loads(state, one_gear, steer, surfaces, one_anchor,
			PackedFloat64Array(), brake, session._lake, session._rc_track)
		if loads.size() not in [0, 6]:
			return {ok = false, reason = "legacy contact evaluation failed"}
		if loads.size() == 6:
			var force: PackedFloat64Array = M.q_rotate(state.slice(RB.ATT, RB.ATT + 4), loads.slice(0, 3))
			result.normal_load_n = maxf(0.0, M.dot(force, frame.normal))
			result.longitudinal_force_n = M.dot(force, frame.heading)
			result.lateral_force_n = M.dot(force, frame.side)
	result.touching = float(result.normal_load_n) > 0.0
	var coefficients := Wheels.coefficients(gear, contact, surfaces, frame.position, session._rc_track,
		frame.get("track_coverage", 0.0))
	result.traction_limit_n = coefficients[0] * float(result.normal_load_n)
	return result
