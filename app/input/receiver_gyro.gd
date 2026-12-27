extends RefCounted
## A receiver gyro for airplanes (AS3X style): rate damping between the sticks and the servos, as the airplane's own
## receiver does. It only adds to the commands the session samples each tick, so recorded inputs replay without it and
## the airframe physics never sees it. Stick priority: the damping fades out as its stick moves, so full stick still
## gives the full throw. It never levels the wings or holds an attitude.
##
## Gains are fractions of full throw per rad/s of body rate. Their proportions are the AR637T receiver's published
## default rate gains, roll 40 %, pitch 50 % and yaw 60 % (Spektrum AS3X+ setup guide). The scale is ESTIMATED: no
## source gives the throw per rad/s or the gains set in the Turbo Timber Evolution, and none were measured. Yaw is not
## raised to hide the tail swing after a roll, because nobody has compared that swing with the real airplane.
const GAINS := {
	"turbo-lumber-evolution": {roll = 0.16, pitch = 0.2, yaw = 0.24},
}
## The largest correction the gyro may add on each axis, as a fraction of full throw.
const AUTHORITY := 0.6
## A steady turn yaws and pitches for seconds; a swing reverses within one. Those two axes damp the rate minus its
## average over about this time, so the gyro stops swings without holding rudder or elevator against a turn.
const WASHOUT_S := 0.8

# Slow averages of the pitch and yaw rates, rad/s. Plain floats: a Vector2 would round this history to 32 bits.
var _turn_q := 0.0
var _turn_r := 0.0
var _tick := -1


## Body rates with the steady turn removed, advanced once per simulation tick. A restart, rewind or gap starts afresh.
func washed(tick: int, dt: float, p: float, q: float, r: float) -> PackedFloat64Array:
	if not is_finite(q) or not is_finite(r):
		return PackedFloat64Array([p, q, r])
	if tick != _tick:
		if tick == _tick + 1 and _tick >= 0:
			var share := minf(dt / WASHOUT_S, 1.0)
			_turn_q += (q - _turn_q) * share
			_turn_r += (r - _turn_r) * share
		else:
			_turn_q = 0.0
			_turn_r = 0.0
		_tick = tick
	return PackedFloat64Array([p, q - _turn_q, r - _turn_r])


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
