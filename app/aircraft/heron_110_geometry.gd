## Heron 110 shared hull measurements. Metres from the wing-root leading edge,
## forward/right/down. The Blender generator reads the same station table.
extends RefCounted

const FLOAT_TRACK := 0.600
const FLOAT_DECK := 0.414
const CHINE_RISE_PER_HALF_BEAM := 0.30
## [forward, half beam, keel down]. The two step sections share one station.
const FLOAT_SECTIONS := [
	[0.6407, 0.002, 0.420],
	[0.58, 0.025, 0.465],
	[0.46, 0.044, 0.497],
	[0.25, 0.055, 0.519],
	[0.0, 0.056, 0.529],
	[-0.1193, 0.056, 0.530],
	[-0.1193, 0.056, 0.510],
	[-0.40, 0.047, 0.497],
	[-0.70, 0.035, 0.468],
	[-0.8833, 0.024, 0.451],
]
