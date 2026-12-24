extends RefCounted
## Model manifests that were renewed without changing the aircraft.
##
## A saved build pins the exact manifest of its model. An overlay manifest also pins the scripts that verify it, so
## editing the verifier renews the manifest while the geometry, bindings and dependencies stay the same. It also pins
## the customization source, so a new smoke outlet does the same; the companion's own slots_sha256 answers for those
## slots. Each entry names one current manifest and the earlier ones it replaced for these two reasons only;
## test_workshop_model_lineage.gd rebuilds every predecessor from the current manifest. When a model really changes, delete its entry: builds pinned
## to the old model must then be refused.
const RENEWALS := {
	"moonrunner-x99": {
		"current": "ad7ec43fb587fda3ffdd1af1ebc3d6f4be203c46c9b18692f1aa5de799cd3eca",
		"predecessors": ["c10dd32e9127a198de015f3e30f50f1d5b112e73c144257449e5567c0a4981de",
			"15ac988ef031678012ddf69d27fb3482388a355693ce771adb4f5d0d30ede0d7"],
	},
	"stik-electric-6s": {
		"current": "35592d3ab692c0c7ea12012e8b37c37466ae01c224254dcfa39353f553d90005",
		"predecessors": ["40551c0087ece84262800d174d1a94e72de270b37ca0cbef18f665518548c00f",
			"1fe1f3e6d2e19f2a1e724f60134df7e4d48b3ba90bfe58acf90720396f4022db"],
	},
}


## True when `saved` pins the same physical model as `current`. The saved pins themselves are never rewritten.
static func same_model(family: String, saved: String, current: String) -> bool:
	if saved == current:
		return true
	var renewal: Dictionary = RENEWALS.get(family, {})
	return not renewal.is_empty() and renewal.current == current and saved in renewal.predecessors
