extends RefCounted
## Visual settings for the field. Membership is assigned by the render builders.

const TREES := &"openrc_visual_trees"
const GROUND_SIMPLE := &"openrc_ground_simple"

static var mountain_rainbow := true
static var _parked_enabled := true
static var _parked_detail := "auto"
static var _balloon_model := "auto"
static var _tree_detail := "full"
static var _ground_simple := false
static var _ground_registered := false


## The ground shaders' global (every material including grass_surface.gdshaderinc reads it). A real renderer loads
## the project's shader_globals at startup, and only the editor may list them (outside it the list is an engine error).
## The headless dummy renderer of the exported build's field pack check did not have it, and those materials failed to
## compile. Register it in code when it is missing, before such a material compiles, as atmosphere.gd registers
## cloud_drift_offset.
static func ensure_ground_global() -> void:
	if _ground_registered:
		return
	var present: bool
	if DisplayServer.get_name() == "headless":
		present = RenderingServer.global_shader_parameter_get_list().has(GROUND_SIMPLE)
	else:
		present = ProjectSettings.has_setting("shader_globals/%s" % GROUND_SIMPLE)
	if not present:
		RenderingServer.global_shader_parameter_add(GROUND_SIMPLE, RenderingServer.GLOBAL_VAR_TYPE_BOOL, _ground_simple)
	_ground_registered = true


static func apply(tree: SceneTree, config: Dictionary) -> void:
	mountain_rainbow = bool(config.get("mountain_rainbow", true))
	_parked_enabled = bool(config.get("parked_enabled", true))
	_parked_detail = str(config.get("parked_detail", "auto"))
	_balloon_model = str(config.get("balloon_model", "auto"))
	var detail := str(config.get("tree_detail", "full"))
	if detail != _tree_detail:
		_tree_detail = detail
		for node: Node3D in tree.get_nodes_in_group(TREES):
			_apply_tree(node)
	var simple: bool = config.get("ground_detail", "full") == "simple"
	if simple != _ground_simple:
		_ground_simple = simple
		ensure_ground_global()
		RenderingServer.global_shader_parameter_set(GROUND_SIMPLE, simple)


## Field membership is frozen by the caller when it prepares the next session.
static func parked_enabled() -> bool:
	return _parked_enabled


static func parked_detail(scenery_quality: String) -> String:
	if _parked_detail != "auto":
		return _parked_detail
	match scenery_quality:
		"low": return "lightweight"
		"high", "extreme": return "detailed"
		_: return "standard"


static func balloon_requested() -> bool:
	return _balloon_model in ["auto", "classic", "detailed"]


## Resolve once when the Club field is built, using its installed scenery tier.
static func balloon_model(scenery_quality: String) -> String:
	if _balloon_model == "auto":
		match scenery_quality:
			"high": return "detailed"
			"balanced": return "classic"
			_: return "off"
	return _balloon_model if _balloon_model in ["classic", "detailed"] else "off"


static func tree_half_angle(scene_angle: float) -> float:
	return scene_angle if _tree_detail == "full" else 0.0


static func register_tree(node: Node3D) -> void:
	node.add_to_group(TREES)
	if node is GeometryInstance3D:
		node.set_meta(&"openrc_tree_lod_bias", node.lod_bias)
	_apply_tree(node)


static func _apply_tree(node: Node3D) -> void:
	node.visible = _tree_detail != "off"
	if node is GeometryInstance3D:
		var original := float(node.get_meta(&"openrc_tree_lod_bias"))
		node.lod_bias = original * 0.5 if _tree_detail == "simple" else original
