## CAM-FPV-02: nose mounts in the structural model frame (+X right, +Y up, -Z forward).
extends RefCounted

const BASIC_STIK := "jensen-das-ugly-stik-60"
const BASIC_STIK_MANIFEST := "ce632064820a6418ee69cd1f8c1e8f1b40a575f5602ce7d3f36a0cc641f96267"
const STIK_HUB := Vector3(0.0, -0.005, -0.408276)
const X99_NOSE := Vector3(0.005990, 0.008751, -0.300727)
const LENS_AHEAD_M := 0.040
const GLOW_CONFIGURATIONS := ["stik-glow-61fx-2t", "stik-glow-55ax-2t", "stik-glow-fs64v-4t"]

## Closed, revision-bound companion to the stock model manifests. Stations are in metres;
## each is a fixed point in the model, even where it was measured from a spinning part.
const NOSES := {
	# GTP-04: foremost retained source vertex; experimental rig revision is pinned.
	"guaro3d-twin-porter": {sha = "55f8ecd96230f5576415a1a80b6c1fe5f1d20b3294b0c7fa7ef96a5df100151f",
		station = Vector3(-0.000618081, -0.096450620, -0.299048544)},
	# Both builders place the shaft at equipment.prop_z/shaft_y. The glow drive nut
	# projects 22 mm beyond the hub. The electric uses its own adapter and blade geometry.
	BASIC_STIK: {sha = BASIC_STIK_MANIFEST, station = STIK_HUB},
	"stik-electric-6s": {sha = "0e6cfa83cfae0f490a85af367d2d98e72280ae8ad7abac9e31c4ffeac64a6a2a", station = STIK_HUB},
	# The Impulso XL origin is the spinner tip on the thrust axis.
	"impulso-xl": {sha = "760c73b431cad50bbad36600ab1b5d12bae579f65aaccb25df947d33f4037199", station = Vector3.ZERO},
	# Measured foremost spinner vertex of the owner's Extra 300 EP visual, in model coordinates.
	"extra-300-electric": {sha = "8ab44abe7f2a3b3ed4d05d04fd61753fc1ed4f76fc1e2b3b66a0203e84f4496f",
		station = Vector3(0.000000075, 0.034150, -0.176575273)},
	# Foremost spinner vertex measured from the Big Gasser's own imported visual.
	"big-gasser-123": {sha = "ca8ebf6474d84eeb2aba1bb068a278c60bd6657bb275f6632b5135b7884fa045",
		station = Vector3(0.0003830773, 0.0895671508, -0.4530747968)},
	# MGS-14: foremost spinner point on the hub axis of the Mega Stick Low-tier visual (geometry.json).
	"mega-stick": {sha = "b5bb91b74ce636e8986ede9fabcd9b38d697a18ecac6b128f5ef44303f9fba90",
		station = Vector3(0.0, -0.074160, -0.616660)},
	# MGS-16: the variants share the fuselage and engine; each nose comes from its own geometry.json landmark.
	"mega-stick-low-wing": {sha = "f2978649e0afd013189cb928c8d8579f91de657942e9a7b44d7948f1443a444f",
		station = Vector3(0.000000, 0.042024, -0.645500)},
	"mega-stick-forward-sweep": {sha = "f01e23ede383d9c2ee7987c2129299633bc816a656255c761170779b6b948718",
		station = Vector3(0.000000, 0.042024, -0.641034)},
	"mega-stick-aft-sweep": {sha = "d1bffa0a3a2fdcb37350cf88db5b5f03121a1b04f131ae5bf8457a26bcb3a51e",
		station = Vector3(0.000000, 0.042024, -0.645500)},
	"mega-stick-glider": {sha = "1bcf8d0c32c61185c3fd3a14a868cb1762b22d187cbd4498ab9bca30d1c95524",
		station = Vector3(0.000000, -0.074160, -0.616660)},
	"mega-stick-biplane": {sha = "299c123dad54b831d810e7b5179d26d21bd71633b557848ee3976f45f72eac76",
		station = Vector3(0.000000, 0.042024, -0.645500)},
	# Procedural spinner.tip_z, transformed about spinner.back_z by the builder's right/down thrust.
	"gp-extra-300s-60": {sha = "8f7a03ebf636bfa28204bf2118fcfdefa91a03e7620b1c53c1e037714eedeba8",
		station = Vector3(0.002548, -0.000637, -0.443653)},
	"p51d-mustang-120": {sha = "e45b2d92ccedbbdd8ca50c71741ff03f1ee37e89d8d5e10179bc0c24cf8b830e",
		station = Vector3(0.0, -0.005188, -0.668521)},
	# Corsair shaft centre at the foremost propeller_rotor vertex station of its stock GLBs.
	"f4u-corsair-250": {sha = "22da1949ed87fdc32907f426e7aea2512b823814f94e5124fb47e6f7759c06ab",
		station = Vector3(0.0, 0.0, -0.587133)},
	# A-10 R3 nose_tip at the centre of the decorative muzzle rim.
	"a10-thunderbolt": {sha = "e5c9f93ad9aa31e077110bb97cbf96bb6f0017df2f88232e33cb454bb6c8eadd",
		station = Vector3(-0.013020408, -0.042612245, -1.077142857)},
	# Measured structural probe_nose_tip and nose_spinner_tip, respectively.
	"sebart-avanti-s-a200-p100rx": {sha = "b2196e4dfe6b5f7077e3ee5bdab6a435331cb68ea11f78cb69f46263bb10a82c",
		station = Vector3(0.0, -0.015120, -0.938040)},
	"turbo-lumber-evolution": {sha = "446d9d66373519a5a79e46fb1d799c3373ae7da1d5d0ddb9647cdfac2bfc46c8",
		station = Vector3(0.001116, -0.001117, -0.283461)},
	# The X99's nose_tip landmark is forward of its wing. The legacy visual has its own manifest.
	"moonrunner-x99": {sha = "ad7ec43fb587fda3ffdd1af1ebc3d6f4be203c46c9b18692f1aa5de799cd3eca", station = X99_NOSE},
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
