## Eastbound Club practice start, stock Ugly Stik, calm air, 240 Hz.
## The V1 recorder applies these post-trim commands only on the source flight.
extends RefCounted

const TICKS := 3360
const FLARE_TICK := 2440
const MILESTONES := {"approach": 1440, "bank": 1920, "low": 2400, "flare": 2640, "roll": 2880}


## One-based tick of the endpoint being requested. Channel order matches sim.inputs.
static func inputs(tick: int) -> PackedFloat64Array:
	if tick < FLARE_TICK:
		# Small S-turn across the threshold, then wings level for the low pass.
		var aileron := 0.0
		if tick > 1550 and tick <= 2090:
			aileron = 0.64 if tick > 1730 and tick <= 1910 else -0.32
		return PackedFloat64Array([0.0227 + aileron, 0.24, 0.02 + 0.22 * aileron, 0.13])

	# Close the throttle, ease back, then relax the elevator through touchdown.
	var elevator := 0.31 if tick < 2580 else (0.25 if tick < 2790 else 0.10)
	return PackedFloat64Array([0.0, elevator, 0.0, 0.0])
