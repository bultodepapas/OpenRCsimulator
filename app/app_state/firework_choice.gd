## Removable display toys. Each seat is the underside of the wing in model metres.
extends RefCounted

const LOADS := {"both": "2 bombs + 4 rockets", "bombs": "2 bombs", "rockets": "4 rockets"}
# F4U g2.2, sampled on wing_right_fixed at z = 0.20. Mirror for the left wing.
# One bomb and two rockets per wing, ordered in pairs for alternating releases.
const SEATS := {
	"f4u-corsair-250": [
		Vector3(0.72, -0.1786, 0.20),
		Vector3(0.90, -0.1437, 0.20),
		Vector3(1.08, -0.1089, 0.20),
	],
}


static func valid(id: Variant, choice: Variant) -> bool:
	return id is String and SEATS.has(id) and choice is String and LOADS.has(choice)
