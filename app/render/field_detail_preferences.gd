extends RefCounted
## Visual settings for the field. Membership is assigned by the render builders.

const Air := preload("res://render/world/air.gd")
const NightEyes := preload("res://render/world/night_eyes.gd")
const RcGroundMaterial := preload("res://render/rc_ground_material.gd")
const FLIGHT_TRACKS := &"openrc_flight_tracks"
const GROUND_CONSUMERS := &"openrc_ground_consumers"
const GRASS_LAYERS := &"openrc_runway_grass_layers"
const GRASS_HOSTS := &"openrc_runway_grass_hosts"
const TREES := &"openrc_visual_trees"
const GROUND_SIMPLE := &"openrc_ground_simple"
const GROUND_ULTRA := &"openrc_ground_ultra"
const CLOUD_PHASE := &"openrc_cloud_phase"
## Vectors of the light that every lit surface shader of ours names, with their neutral values.
const LIGHT_VECTORS := {&"openrc_blend_fill": Vector4.ZERO, &"openrc_blend_sun": Vector4.ZERO, &"openrc_air_colour": Vector4(1.0, 1.0, 1.0, 0.0),
	&"openrc_air_mist": Vector4.ZERO, &"openrc_air_glow2": Vector4.ZERO, &"openrc_air_glow2_at": Vector4(1.0, 0.0, 0.0, 1.0)}

static var mountain_rainbow := true
static var grass_level := "off"
static var interactive_grass: bool:
	get: return grass_level != "off"
static var vehicle_dirt := "off"
static var _parked_enabled := true
static var _parked_detail := "auto"
static var _balloon_model := "auto"
static var _tree_detail := "full"
static var _ground_detail := "full"
static var _ground_registered := false


## Every material including grass_surface.gdshaderinc needs both ground globals at compile time, and one including
## cloud_sunlight.gdshaderinc needs the cloud phase. Every lit surface of ours needs those of sun_blend and air.gdshaderinc.
## The exported headless field pack check can start without them. On real renderers
## only the editor can list globals, so use the project's startup declarations.
static func ensure_ground_global() -> void:
	if _ground_registered:
		return
	for param: StringName in [GROUND_SIMPLE, GROUND_ULTRA, CLOUD_PHASE] + LIGHT_VECTORS.keys():
		var present := RenderingServer.global_shader_parameter_get_list().has(param) if DisplayServer.get_name() == "headless" \
			else ProjectSettings.has_setting("shader_globals/%s" % param)
		if not present:
			if param == CLOUD_PHASE:
				RenderingServer.global_shader_parameter_add(param, RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
			elif LIGHT_VECTORS.has(param):
				RenderingServer.global_shader_parameter_add(param, RenderingServer.GLOBAL_VAR_TYPE_VEC4, LIGHT_VECTORS[param])
			else:
				RenderingServer.global_shader_parameter_add(param, RenderingServer.GLOBAL_VAR_TYPE_BOOL, false)
	_ground_registered = true


static func apply(tree: SceneTree, config: Dictionary) -> void:
	vehicle_dirt = str(config.get("vehicle_dirt", "off"))
	mountain_rainbow = bool(config.get("mountain_rainbow", true))
	Air.mist_strength = Air.MIST_CHOICES.get(config.get("morning_mist", "full"), 1.0) # LGT-33: the next frame shows it
	NightEyes.choose(NightEyes.CHOICES.get(config.get("night_vision", "full"), 1.0)) # LGT-35
	_parked_enabled = bool(config.get("parked_enabled", true))
	_parked_detail = str(config.get("parked_detail", "auto"))
	_balloon_model = str(config.get("balloon_model", "auto"))
	var detail := str(config.get("tree_detail", "full"))
	var ground: String = config.get("ground_detail", "full")
	var previous_ground := _ground_detail
	_ground_detail = ground # Visibility callbacks must see the final ground tier.
	var requested: Variant = config.get("interactive_grass", "off")
	var level: String = requested if ground == "ultra" and requested in ["low", "medium", "high"] else "off"
	if level != grass_level:
		var was_enabled := interactive_grass
		grass_level = level
		if was_enabled != interactive_grass:
			tree.call_group(GRASS_HOSTS, &"refresh_runway_grass")
		else:
			tree.call_group(GRASS_LAYERS, &"set_grass_level", level)
	var tree_changed := detail != _tree_detail
	if tree_changed:
		_tree_detail = detail
		for node: Node3D in tree.get_nodes_in_group(TREES):
			_apply_tree(node)
	if ground == previous_ground:
		if tree_changed and ground != "simple":
			tree.call_group(GROUND_CONSUMERS, &"refresh")
		return
	var was_simple := previous_ground == "simple"
	ensure_ground_global()
	RenderingServer.global_shader_parameter_set(GROUND_ULTRA, ground == "ultra")
	tree.call_group(GROUND_CONSUMERS, &"refresh")
	if was_simple != (ground == "simple"):
		RenderingServer.global_shader_parameter_set(GROUND_SIMPLE, ground == "simple")
		for surface: MeshInstance3D in tree.get_nodes_in_group(FLIGHT_TRACKS):
			_apply_flight_track(surface)


static func ground_detail() -> String:
	return _ground_detail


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


## Resolve once when the Club field is built, using its installed scenery tier.
static func balloon_model(scenery_quality: String) -> String:
	if _balloon_model == "auto":
		match scenery_quality:
			"high": return "detailed"
			"balanced": return "classic"
			_: return "off"
	return _balloon_model if _balloon_model in ["classic", "detailed"] else "off"


static func detailed_trees() -> bool:
	return _tree_detail == "full"


static func tree_half_angle(scene_angle: float) -> float:
	return scene_angle if detailed_trees() else 0.0


## The track owns a private material. Home may leave the tree while a flight changes detail.
static func register_flight_track(surface: MeshInstance3D) -> void:
	surface.add_to_group(FLIGHT_TRACKS)
	surface.tree_entered.connect(_apply_flight_track.bind(surface))
	_apply_flight_track(surface)


static func _apply_flight_track(surface: MeshInstance3D) -> void:
	var material := surface.material_override as ShaderMaterial
	if _ground_detail == "simple":
		material.set_shader_parameter("rc_surface_enabled", false)
		for parameter: String in RcGroundMaterial.TEXTURES:
			material.set_shader_parameter(parameter, null)
	elif material.get_shader_parameter("rc_surface_enabled") != true:
		RcGroundMaterial.configure(material)


static func register_tree(node: Node3D) -> void:
	node.add_to_group(TREES)
	# Home can be detached while a flight changes the tree setting.
	node.tree_entered.connect(_apply_tree.bind(node))
	if node is GeometryInstance3D:
		node.set_meta(&"openrc_tree_lod_bias", node.lod_bias)
	_apply_tree(node)


static func _apply_tree(node: Node3D) -> void:
	node.visible = _tree_detail != "off"
	if node is GeometryInstance3D:
		var original := float(node.get_meta(&"openrc_tree_lod_bias"))
		node.lod_bias = original * 0.5 if _tree_detail == "simple" else original
