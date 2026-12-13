extends RefCounted
## Presentation settings shared by live lighting owners. Zero selects the installed Legacy route.
const SceneDetail := preload("res://render/scene_detail.gd")
const AutoGraphics := preload("res://render/auto_graphics_policy.gd")

const MOBILE_WORLD_CAP := 256 # Pinned RenderForwardMobile::get_max_elements().
const TRIAL_CAPS := {
	"gl_compatibility": [2, 4, 6, 8],
	"mobile": [2, 6, 10, 16],
	"forward_plus": [4, 8, 16, 32],
}

static var level := 0
static var revision := 0
static var inherited_aircraft_quality := false


static func resolve(request: String) -> int:
	if request in ["1", "2", "3", "4", "5"]:
		return request.to_int()
	var recommendation := SceneDetail.automatic()
	var adapter := RenderingServer.get_video_adapter_name() if SceneDetail.adapter_override.is_empty() else SceneDetail.adapter_override[0]
	var gpu := SceneDetail.GpuCapability.lookup(adapter)
	if AutoGraphics.needs_fallback(gpu) or AutoGraphics.is_lightweight(gpu):
		return 1
	match str(recommendation.get("level", "low")):
		"medium": return 2
		"high": return 3
		"extreme": return 4
	return 1


static func forced_level(args: PackedStringArray) -> int:
	if args.has("--managed-scene-lights"):
		for arg in args:
			if arg.begins_with("--scene-lights=") and arg.trim_prefix("--scene-lights=") in ["1", "2", "3", "4", "5"]:
				return arg.trim_prefix("--scene-lights=").to_int()
	return 0


static func effective_level(request: String, args: PackedStringArray = OS.get_cmdline_user_args()) -> int:
	if not args.has("--managed-scene-lights"):
		return request.to_int() if request in ["1", "2", "3", "4", "5"] else 0
	var forced := forced_level(args)
	return forced if forced > 0 else resolve(request)


static func apply(config: Dictionary) -> void:
	var selected := effective_level(str(config.get("scene_lights", "auto")))
	var inherited := str(config.get("aircraft_lighting_quality_source", "legacy")) == "inherited"
	if selected != level or inherited != inherited_aircraft_quality:
		level = selected
		inherited_aircraft_quality = inherited
		revision += 1


static func admits_detail(minimum: int) -> bool:
	return level == 0 or level >= minimum


static func aircraft_spill_limit(quality: String) -> int:
	if level < 2 or (quality == "low" and not inherited_aircraft_quality):
		return 0
	if level < 4: return 2
	if not inherited_aircraft_quality and quality == "standard": return 3
	return 4


static func aircraft_strobe_allowed(quality: String) -> bool:
	return level >= 4 and (quality != "low" or inherited_aircraft_quality)


static func field_limits(occupied: Vector2i) -> Dictionary:
	var method := RenderingServer.get_current_rendering_method()
	var caps: Array = TRIAL_CAPS.get(method, TRIAL_CAPS.gl_compatibility)
	var cap := MOBILE_WORLD_CAP
	var paired := 0 if method == "forward_plus" else 8
	if method == "forward_plus":
		cap = int(ProjectSettings.get_setting_with_override("rendering/limits/cluster_builder/max_clustered_elements"))
	elif method == "gl_compatibility":
		paired = int(ProjectSettings.get_setting_with_override("rendering/limits/opengl/max_lights_per_object"))
		cap = int(ProjectSettings.get_setting_with_override("rendering/limits/opengl/max_renderable_lights"))
	if level < 5:
		cap = mini(cap, int(caps[maxi(0, level - 1)]))
	return {"limits": {"world/spot": cap, "world/omni": cap}, "paired": paired, "level": level,
		"fixed": {"world/spot": occupied.x, "world/omni": occupied.y}}



## Field owners reuse native nodes as the nearest stake changes. RT hysteresis must follow
## the current face and distinguish a replacement at the same physical node.
static func bind_fixture(light: Light3D, fixture_id: String) -> void:
	if str(light.get_meta("scene_light_fixture_id", "")) == fixture_id:
		return
	light.set_meta("scene_light_fixture_id", fixture_id)
	light.set_meta("scene_light_binding_revision", int(light.get_meta("scene_light_binding_revision", 0)) + 1)
