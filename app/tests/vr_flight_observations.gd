## X-PERC-9.2. Only the scripted probe evaluates simulated head movement.
extends "../app_state/vr_flight_timing.gd"

var _initial_forward := Vector3.ZERO
var _away_forward := Vector3.ZERO
var reacquired := false


static func pose_matches(step: String, local: Transform3D) -> bool:
	if not local.is_finite():
		return false
	var direction := -local.basis.z
	match step:
		"lean":
			return local.origin.x >= 0.12 and local.origin.x <= 0.32 \
				and absf(local.origin.y) < 0.10 and absf(local.origin.z) < 0.10
		"away":
			return direction.dot(Vector3.FORWARD) <= cos(deg_to_rad(100.0))
		"return":
			return local.origin.length() < 0.10 and direction.dot(Vector3.FORWARD) > cos(deg_to_rad(12.0))
		"centered":
			# RESET_BUT_KEEP_TILT preserves pitch and roll. Only test heading.
			direction.y = 0.0
			return local.origin.length() < 0.05 and direction.normalized().dot(Vector3.FORWARD) > cos(deg_to_rad(5.0))
	return false


func sample(camera: Camera3D, target: Vector3) -> void:
	observe_target(-camera.global_basis.z, (target - camera.global_position).normalized())
	sample_frame()


func observe_target(forward: Vector3, direction: Vector3) -> void:
	var dot := forward.dot(direction)
	if _initial_forward.is_zero_approx():
		if dot > 0.95:
			_initial_forward = forward
		return
	# The aircraft must still be in front of the original view when the
	# pilot turns away. A fly-by followed by one turn is insufficient.
	if _away_forward.is_zero_approx() and dot < 0.0 and _initial_forward.dot(direction) > 0.0 \
			and _initial_forward.dot(forward) < cos(deg_to_rad(30.0)):
		_away_forward = forward
	if not _away_forward.is_zero_approx() and dot > 0.95 and _away_forward.dot(forward) < cos(deg_to_rad(30.0)):
		reacquired = true


func finish(session: Node) -> Dictionary:
	return super.finish(session).merged({
		aircraft_out_of_view = not _away_forward.is_zero_approx(), aircraft_reacquired = reacquired,
	})
