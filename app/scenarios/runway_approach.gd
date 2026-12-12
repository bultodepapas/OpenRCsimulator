## Optional manual Stik practice start at the default field's east/west runway.
extends RefCounted

const Session := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const M := preload("res://physics/math3d.gd")
const Trim := preload("res://physics/trim.gd")

const SPEED_MPS := 12.0
const HEIGHT_M := 6.0
const BEFORE_THRESHOLD_M := 94.0


## Prepare only the air-relative pose. The caller's ordinary reset installs it and adds reset-time wind once.
## `trimmed` is the session's successful level trim at SPEED_MPS; empty return means success.
static func prepare(session: Node, position: PackedFloat64Array, trimmed: Dictionary, eastbound: bool) -> String:
	if not trimmed.get("ok", false) or trimmed.get("mode", "") != "level" \
			or float(trimmed.get("V", NAN)) != SPEED_MPS or position.size() != 3 \
			or not is_finite(position[0]) or not is_finite(position[1]) or not is_finite(position[2]):
		return "approach requires a valid level trim and position"
	var wind: PackedFloat64Array = session._initial_wind(position)
	var course: Dictionary = _course(wind, eastbound)
	if not course.ok:
		return course.error
	var beta: float = float(trimmed.beta)
	var alpha: float = float(trimmed.alpha)
	if not is_finite(alpha) or not is_finite(beta):
		return "approach trim contains a nonfinite angle"
	session.start.state = Trim.state_for(SPEED_MPS, alpha, 0.0, float(course.air_track) - beta, position, beta)
	return ""


## Select the 12 m/s level trim and placement without resetting or changing pilot input ownership.
## A failed request leaves the previous start and trim intact.
static func configure(session: Node, field: Dictionary, eastbound: bool) -> String:
	if not session.aircraft.get("ok", false) or not session.start.get("ok", false) \
			or session.aircraft.model.get("id", "") != Catalog.DEFAULT_ID \
			or session.start_choice != Session.START_AIRBORNE or not is_nan(session.trim_throttle) \
			or field.get("id", "") != "default" or session.ground_field_id != "default":
		return "approach requires the default Stik, default field and ordinary airborne trim"
	var runway: Dictionary = {}
	for surface: Dictionary in field.surfaces:
		if surface.id == field.runway and surface.type == "runway":
			runway = surface
			break
	if runway.is_empty():
		return "approach needs the default east/west runway"
	var direction: float = 1.0 if eastbound else -1.0
	var position: PackedFloat64Array = M.v3(float(runway.center_north),
		float(runway.center_east) - direction * (0.5 * float(runway.length_east_west) + BEFORE_THRESHOLD_M), -HEIGHT_M)
	var course: Dictionary = _course(session._initial_wind(position), eastbound)
	if not course.ok:
		return course.error
	var saved_start: Dictionary = session.start.duplicate(true)
	var saved_trims: Dictionary = session.trims.duplicate(true)
	var saved_density: float = session._trim_density
	var saved_charge: float = session._trim_charge
	session.set_start_altitude(HEIGHT_M)
	var error: String = ""
	if session.start.state[2] != -HEIGHT_M:
		error = "approach altitude could not be set"
	else:
		var trimmed: Dictionary = session.trim_at(SPEED_MPS)
		error = prepare(session, position, trimmed, eastbound) if trimmed.get("ok", false) \
			else "approach trim failed: " + str(trimmed.get("message", "unknown trim failure"))
	if not error.is_empty():
		session.start = saved_start
		session.trims = saved_trims
		session._trim_density = saved_density
		session._trim_charge = saved_charge
	return error


## A level air track must cancel northward wind and retain positive motion along the selected runway.
static func _course(wind: PackedFloat64Array, eastbound: bool) -> Dictionary:
	if wind.size() != 3 or not is_finite(wind[0]) or not is_finite(wind[1]) or not is_finite(wind[2]):
		return {ok = false, error = "approach wind is not finite"}
	var direction: float = 1.0 if eastbound else -1.0
	if absf(wind[0]) > SPEED_MPS:
		return {ok = false, error = "crosswind exceeds approach airspeed"}
	var forward: float = sqrt(SPEED_MPS * SPEED_MPS - wind[0] * wind[0]) + direction * wind[1]
	if forward <= 0.0:
		return {ok = false, error = "wind prevents forward runway motion"}
	return {ok = true, air_track = direction * PI / 2.0 + asin(direction * wind[0] / SPEED_MPS)}
