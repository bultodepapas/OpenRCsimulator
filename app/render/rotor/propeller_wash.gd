## Ultra fixed-wing surface response. Use the same accepted slipstream as
## exhaust smoke, even on electric aircraft and when smoke is turned off.
extends RefCounted

const SmokeWash := preload("res://render/smoke/smoke_wash.gd")
const SurfaceWash := preload("res://render/rotor/surface_wash.gd")

var footprint := Vector4.ZERO
var axis := Vector2.ZERO
var _session_id := 0
var _generation := -1
var _tick := -1
var _rpm := 0.0
var _speed := 0.0


func update(session: Node, shaft: Transform3D) -> void:
	var hub := shaft.origin
	footprint = Vector4.ZERO
	axis = Vector2.ZERO
	if not session.crash.is_empty() or not session.sim.fault_reason.is_empty() \
			or not session.propulsion_source_running() or not hub.is_finite():
		return
	var prop: Dictionary = session.aircraft.model.propulsion
	if not prop.has("slipstream") or session.sim.aux.is_empty():
		return
	var radius := 0.5 * float(prop.diameter)
	var rpm := float(session.sim.aux[0])
	if radius <= 0.0 or not is_finite(radius) or rpm <= 0.0 or not is_finite(rpm):
		return
	var time_s: float = session.sim.time()
	var height := hub.y - SurfaceWash.surface_height(session.environment, hub.x, hub.z, time_s)
	if not is_finite(height) or height < 0.0 or height >= 4.0 * radius:
		return
	# The track can require the reference evaluation. Reuse its speed on
	# a held endpoint while projecting each interpolated shaft separately.
	if session.sim.tick != _tick or session.statistics_generation != _generation \
			or session.get_instance_id() != _session_id or rpm != _rpm:
		_speed = SmokeWash.speed(session, prop, session.sim.state, rpm, time_s)
		_tick = session.sim.tick
		_generation = session.statistics_generation
		_session_id = session.get_instance_id()
		_rpm = rpm
	# The imported propeller turns around local +Z, pointing aft.
	project(hub, radius, height, shaft.basis.z.normalized() * clampf(_speed, 0.0, SmokeWash.MAX_WASH_MPS))


## A widening jet just grazes the ground behind a parked aircraft. Attenuate
## uphill jets and steep attitudes. These visual estimates never drive loads.
func project(hub: Vector3, radius: float, height: float, jet: Vector3) -> void:
	footprint = Vector4.ZERO
	axis = Vector2.ZERO
	var aft := Vector2(jet.x, jet.z)
	var speed := aft.length()
	if not jet.is_finite() or speed <= 1.0 or radius <= 0.0 or height < 0.0:
		return
	var clearance := height / radius + 3.0 * maxf(jet.y, 0.0) / speed
	var strength := smoothstep(1.0, 9.0, speed) * (1.0 - smoothstep(1.25, 4.0, clearance))
	strength *= 1.0 - smoothstep(0.3, 0.85, absf(jet.y) / speed)
	if strength > 0.0:
		axis = aft / speed
		footprint = Vector4(hub.x, hub.z, radius, strength)
