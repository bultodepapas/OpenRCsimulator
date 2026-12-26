extends RefCounted
## A receiver gyro for airplanes (AS3X style): rate damping between the sticks and the servos, as the airplane's own
## receiver does. It only adds to the commands the session samples each tick, so recorded inputs replay without it and
## the airframe physics never sees it. Stick priority: the damping fades out as its stick moves, so full stick still
## gives the full throw. It never levels the wings or holds an attitude.
##
## Gains are fractions of full throw per rad/s of body rate. ESTIMATED for flying feel: Spektrum publishes no AS3X gains
## for the Turbo Timber Evolution, and none were measured.
const GAINS := {
	"turbo-lumber-evolution": {roll = 0.08, pitch = 0.12, yaw = 0.8},
}
## The largest correction the gyro may add on each axis, as a fraction of full throw.
const AUTHORITY := 0.6
## A steady turn yaws and pitches for seconds; a swing reverses within one. Those two axes damp the rate minus its
## average over about this time, so the gyro stops swings without holding rudder or elevator against a turn.
const WASHOUT_S := 0.8

var _turn := Vector2.ZERO # slow average of the pitch and yaw rates, rad/s
var _tick := -1


## Body rates with the steady turn removed, advanced once per simulation tick. A restart, rewind or gap starts afresh.
func washed(tick: int, dt: float, p: float, q: float, r: float) -> PackedFloat64Array:
	if not is_finite(q) or not is_finite(r):
		return PackedFloat64Array([p, q, r])
	if tick != _tick:
		_turn = _turn + (Vector2(q, r) - _turn) * minf(dt / WASHOUT_S, 1.0) if tick == _tick + 1 and _tick >= 0 else Vector2.ZERO
		_tick = tick
	return PackedFloat64Array([p, q - _turn.x, r - _turn.y])


static func available(aircraft_id: String) -> bool:
	return GAINS.has(aircraft_id)


## Commands {roll, pitch, yaw, …} with damping from the body rates p, q, r (rad/s; right, nose up and nose right
## positive, like the commands). `sticks` are the pilot's own demands before trims, which set the stick priority.
static func damp(commands: Dictionary, sticks: Dictionary, p: float, q: float, r: float, gains: Dictionary) -> Dictionary:
	var out := commands.duplicate()
	var rates := {roll = p, pitch = q, yaw = r}
	for axis: String in rates:
		var rate: float = rates[axis]
		if not is_finite(rate):
			continue
		var fade := 1.0 - clampf(absf(float(sticks[axis])), 0.0, 1.0)
		out[axis] = clampf(float(out[axis]) - clampf(float(gains[axis]) * rate, -AUTHORITY, AUTHORITY) * fade, -1.0, 1.0)
	return out
