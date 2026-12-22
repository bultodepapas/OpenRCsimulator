## E1b wheel contact. The damping coefficient joins its loaded value with
## zero slope at half the nominal static compression. Callers gate contact
## on positive compression and clip the total normal load against tension.
extends RefCounted

const ONSET_FRACTION := 0.5


static func coefficient(loaded: float, compression: float, onset: float) -> float:
	if compression >= onset:
		return loaded
	var x := compression / onset
	return loaded * x * (2.0 - x)
