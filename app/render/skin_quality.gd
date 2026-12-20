## VQ-02: only paint builders and preview admission consume this preference.
extends RefCounted

const FOLLOW := "scene"
const TIERS := ["low", "medium", "high"]
const PREVIEWS := &"openrc_skin_previews"
const INSTALLED := &"installed_skin_quality"

static var mode := FOLLOW
static var revision := 0
static var _applied := ""


## Calibration supplies its unadjusted scene level here. Calling level() from
## that decision would ask Automatic to evaluate its own recommendation.
static func resolve(choice: String, scene_level: String) -> String:
	if choice in TIERS:
		return choice
	return scene_level if scene_level in TIERS else "high"


static func level() -> String:
	if mode in TIERS:
		return mode
	# SceneDetail preloads calibration, which uses the pure resolver above.
	return resolve(FOLLOW, load("res://render/scene_detail.gd").level())


static func fine_trim(aircraft_fine: bool) -> bool:
	return aircraft_fine if mode == FOLLOW else mode != "low"


## Explicit choices pin Mega Stick trim, even at the current scene tier.
static func signature() -> String:
	return mode + "/" + level()


## Staged world construction can yield between installing the model and
## starting calibration. A resize in that gap can change Automatic.
static func record_installation(flight: Node) -> void:
	flight.set_meta(INSTALLED, signature())


static func matches_installation(flight: Node) -> bool:
	return flight.get_meta(INSTALLED, "") == signature()


static func apply(tree: SceneTree) -> bool:
	var current := signature()
	if _applied == current:
		return false
	_applied = current
	revision += 1
	tree.call_group(PREVIEWS, "refresh_skin_quality")
	return true
