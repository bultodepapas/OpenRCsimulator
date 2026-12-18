## CAM-FPV-02: nose mounts in the structural model frame (+X right, +Y up, -Z forward).
extends RefCounted

const BASIC_STIK := "jensen-das-ugly-stik-60"
const BASIC_STIK_MANIFEST := "7c43527a3e8b763723b2cce6c307a60c25f09d0867218b4cef5516fec31b8420"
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
	"stik-electric-6s": {sha = "1fe1f3e6d2e19f2a1e724f60134df7e4d48b3ba90bfe58acf90720396f4022db", station = STIK_HUB},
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
	"mega-stick-low-wing": {sha = "2489380b7ad5cd34101cf32e9a63144a577d6f868394177fea47e471fbaa6d8f",
		station = Vector3(0.000000, 0.042024, -0.645500)},
	"mega-stick-forward-sweep": {sha = "dee2de230a0115610f2beeca10eca29f589478682cb1e826995b5f9315eb216e",
		station = Vector3(0.000000, 0.042024, -0.641034)},
	"mega-stick-aft-sweep": {sha = "4fce18449535c24b039fc912d9e0d5806dce18cf178574684a736d97eda6a090",
		station = Vector3(0.000000, 0.042024, -0.645500)},
	"mega-stick-glider": {sha = "cb871945e4efcfddad3f0c36a4490a2ce95480bf8057ea72b51c680a1ba6697a",
		station = Vector3(0.000000, -0.074160, -0.616660)},
	"mega-stick-biplane": {sha = "522b256ab8ba74f5141c743384612e6ce743e9bfdee6fd3ac5d1789240943c10",
		station = Vector3(0.000000, 0.042024, -0.645500)},
	# Procedural spinner.tip_z, transformed about spinner.back_z by the builder's right/down thrust.
	"gp-extra-300s-60": {sha = "8f7a03ebf636bfa28204bf2118fcfdefa91a03e7620b1c53c1e037714eedeba8",
		station = Vector3(0.002548, -0.000637, -0.443653)},
	"p51d-mustang-120": {sha = "6665f7160b277923d48c16ae345ae269fd5a5b9ad9f8c4a68a034cce367fce83",
		station = Vector3(0.0, -0.005188, -0.668521)},
	# Corsair shaft centre at the foremost propeller_rotor vertex station of its stock GLBs.
	"f4u-corsair-250": {sha = "37456deee3c57870fed47ea623701e35aebc4ee0f38ac6fe6cc03519429c3fa0",
		station = Vector3(0.0, 0.0, -0.587133)},
	# Measured structural probe_nose_tip and nose_spinner_tip, respectively.
	"sebart-avanti-s-a200-p100rx": {sha = "b2196e4dfe6b5f7077e3ee5bdab6a435331cb68ea11f78cb69f46263bb10a82c",
		station = Vector3(0.0, -0.015120, -0.938040)},
	"turbo-lumber-evolution": {sha = "446d9d66373519a5a79e46fb1d799c3373ae7da1d5d0ddb9647cdfac2bfc46c8",
		station = Vector3(0.001116, -0.001117, -0.283461)},
	# The X99's nose_tip landmark is forward of its wing. The legacy visual has its own manifest.
	"moonrunner-x99": {sha = "15ac988ef031678012ddf69d27fb3482388a355693ce771adb4f5d0d30ede0d7", station = X99_NOSE},
	"skywalker-x8": {sha = "f735c4192228e5863323d7fa72a1d888c1ee98a4a36c4ffc40cff84d19cc7ae1", station = X99_NOSE},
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
