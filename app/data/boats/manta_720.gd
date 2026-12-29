## RCB-06. Original Manta 720 estimates, SI unless marked. Geometry follows
## tools/boat/manta720.py. The model origin is a fixed datum, not the moving CG.
extends RefCounted

const ELECTRIC := "openrc-manta-720-electric"
const NITRO := "openrc-manta-720-nitro"
const SPRINT := "openrc-speedboat-460"
const FUEL_KG_ML := 0.00087
const PACK_AH := [5.0, 3.5]
const FILL := [1.0, 0.5, 0.25]
# Forward station, lateral offset, half width, bottom down and top down in mm.
const FLOATS := [
	[-270,128,31,42,-24], [-200,129,36,42,-30], [-70,131,43,42,-36],
	[75,134,45,42,-39], [178,137,43,41,-39], [265,141,36,35,-38],
	[341,145,26,19,-36], [410,147,13,-4,-33], [440,147,6,-18,-31], [450,147,2,-26,-30],
]


static func is_manta(id: String) -> bool:
	return id == ELECTRIC or id == NITRO


static func configuration(id: String, option := 0) -> Dictionary:
	var nitro := id == NITRO
	if not is_manta(id) or option < 0 or option >= (FILL.size() if nitro else PACK_AH.size()):
		return {}
	return {id = id, nitro = nitro, diameter = 0.044, option = option,
			capacity = 300.0 if nitro else PACK_AH[option], fill = FILL[option] if nitro else 1.0,
			dry_kg = 1.61 if nitro else 1.34, pack_kg = 0.0 if nitro else (0.46 if option == 0 else 0.33)}
