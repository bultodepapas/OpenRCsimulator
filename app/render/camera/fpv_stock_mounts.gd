## CAM-FPV-02: nose mounts in the structural model frame (+X right, +Y up, -Z forward).
extends RefCounted

const BASIC_STIK := "jensen-das-ugly-stik-60"
const BASIC_STIK_MANIFEST := "3d092c44d587bc81c04c12d6a92cc5647ea4b2140c65eb41925bf89a316d38f9"
const STIK_HUB := Vector3(0.0, -0.005, -0.408276)
const X99_NOSE := Vector3(0.005990, 0.008751, -0.300727)
const LENS_AHEAD_M := 0.040
const GLOW_CONFIGURATIONS := ["stik-glow-61fx-2t", "stik-glow-55ax-2t", "stik-glow-fs64v-4t"]

## Closed, revision-bound companion to the stock model manifests. Stations are in metres;
## each is a fixed point in the model, even where it was measured from a spinning part.
const NOSES := {
	# GTP-04: foremost retained source vertex; experimental rig revision is pinned.
	"guaro3d-twin-porter": {sha = "7c6f0b9ce5d41661df28f8381fa0c1a65b1a63c0cca317e7b6873d30822d59cf",
		station = Vector3(-0.000618081, -0.096450620, -0.299048544)},
	# Both builders place the shaft at equipment.prop_z/shaft_y. The glow drive nut
	# projects 22 mm beyond the hub. The electric uses its own adapter and blade geometry.
	BASIC_STIK: {sha = BASIC_STIK_MANIFEST, station = STIK_HUB},
	"stik-electric-6s": {sha = "35592d3ab692c0c7ea12012e8b37c37466ae01c224254dcfa39353f553d90005", station = STIK_HUB},
	# Measured foremost spinner vertex of the owner's Extra 300 EP visual, in model coordinates.
	"extra-300-electric": {sha = "8ab44abe7f2a3b3ed4d05d04fd61753fc1ed4f76fc1e2b3b66a0203e84f4496f",
		station = Vector3(0.000000075, 0.034150, -0.176575273)},
	# Foremost spinner vertex measured from the Big Gasser's own imported visual.
	"big-gasser-123": {sha = "4abf75a995daffb0c9dc4ef4a13d0d8ebf7e5a344a30fb72a7d95bd31e3ce02f",
		station = Vector3(0.0003830773, 0.0895671508, -0.4530747968)},
	# MGS-14: foremost spinner point on the hub axis of the Mega Stick Low-tier visual (geometry.json).
	"mega-stick": {sha = "54fd71dbd92498f2fafbc7061e3fc596937f9760f3b22ba4bbda4431e85778ee",
		station = Vector3(0.0, -0.074160, -0.616660)},
	# MGS-16: the variants share the fuselage and engine; each nose comes from its own geometry.json landmark.
	"mega-stick-low-wing": {sha = "01672b28e88e7544756f86c87ede4fa0c1e64f432089862ab08e7d69508ae3e8",
		station = Vector3(0.000000, 0.042024, -0.645500)},
	"mega-stick-forward-sweep": {sha = "7a42e2799055b2f43ecb608aba8fdbeb8e515ceaa466585c8c8ea23fbf70d1af",
		station = Vector3(0.000000, 0.042024, -0.641034)},
	"mega-stick-aft-sweep": {sha = "1a4aa470df63d6d8791a112a9d05ce2467918836a06877e1958bc800167ba8b6",
		station = Vector3(0.000000, 0.042024, -0.645500)},
	"mega-stick-glider": {sha = "cb871945e4efcfddad3f0c36a4490a2ce95480bf8057ea72b51c680a1ba6697a",
		station = Vector3(0.000000, -0.074160, -0.616660)},
	"mega-stick-biplane": {sha = "d73dacbe133c7b399a00ecd9f85a464dfadae6c89b1d791d159dbdc61c29df88",
		station = Vector3(0.000000, 0.042024, -0.645500)},
	# Procedural spinner.tip_z, transformed about spinner.back_z by the builder's right/down thrust.
	"gp-extra-300s-60": {sha = "4fd28c2b144f36d2acad95edf173190f0075b1934d94791fc34e4c152fa397e7",
		station = Vector3(0.002548, -0.000637, -0.443653)},
	"p51d-mustang-120": {sha = "7918bc3df1ee8e68e189e0bcd4acb687a11659a826222fc820249212e95bc4b7",
		station = Vector3(0.0, -0.005188, -0.668521)},
	# Corsair shaft centre at the foremost propeller_rotor vertex station of its stock GLBs.
	"f4u-corsair-250": {sha = "a2ebb7c6fefe17edd28163231ba9dd9ce54af2ca93524913a629ff650a7e57f5",
		station = Vector3(0.0, 0.0, -0.587133)},
	# Measured structural probe_nose_tip and nose_spinner_tip, respectively.
	"sebart-avanti-s-a200-p100rx": {sha = "ecbfc351132d3578c0b9062537ddef55eaca6dee54ff391e812ebdd8f515eb62",
		station = Vector3(0.0, -0.015120, -0.938040)},
	"turbo-lumber-evolution": {sha = "71bd29bb46efebd1328e75f305fe650daa2d694945f9d8b0ae6594efb74dd884",
		station = Vector3(0.001116, -0.001117, -0.283461)},
	# The X99's nose_tip landmark is forward of its wing. The legacy visual has its own manifest.
	"moonrunner-x99": {sha = "ad7ec43fb587fda3ffdd1af1ebc3d6f4be203c46c9b18692f1aa5de799cd3eca", station = X99_NOSE},
	"skywalker-x8": {sha = "3bb2c9b4732dd562c241025d99e4a7b977dfeb96cc860a590c896544d533e36b", station = X99_NOSE},
}


## Called by the installation owner after visual admission, including the selected propeller.
static func front(airplane: Dictionary) -> Dictionary:
	var id := str(airplane.get("aircraft_id", ""))
	var family := BASIC_STIK if id in GLOW_CONFIGURATIONS else id
	var nose: Dictionary = NOSES.get(family, {})
	if nose.is_empty() or airplane.get("visual_family", "") != family or airplane.get("model_manifest_sha256", "") != nose.sha:
		return {}
	var origin: Vector3 = nose.station + Vector3.FORWARD * LENS_AHEAD_M
	return {id = "front", mount = Transform3D(Basis.IDENTITY, origin),
		hfov_deg = 90.0, near_m = 0.03, look_limits_deg = Vector2(12, 8), provenance = "derived"}
