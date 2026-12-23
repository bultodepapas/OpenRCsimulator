## LGT-04: stores night light brighter in the scene image, then takes the same factor out of the exposure.
## Forward+ and Mobile keep light in the image before exposure. A full-moon sky is only about five steps above zero
## there, so it breaks into bands; without a moon it falls below the first step. Compatibility applies exposure before
## storing and never uses this file.
##
## Every term must use one factor, or that term is wrong by the factor:
## - lamps, sun, moon and the EMISSION of shaded materials: the engine, through the world's camera attributes;
## - fill, haze, sky and exposure: `_push`, sent straight to the renderer so the Environment keeps its true values;
## - unshaded materials: engine_srgb.gdshaderinc, or `Exposure.stored` for a StandardMaterial3D;
## - a scene image read back by a shaded material: multiply by EXPOSURE in that shader.
## By day the factor is 1 and nothing is sent.
extends RefCounted

const Exposure := preload("res://render/world/exposure.gd")
const SKY_GAIN := &"stored_gain"
## Keep the present power of two while exposure stays within this ratio of the fixed Day.
const KEEP_BELOW := 1.7
const KEEP_ABOVE := 0.6
## Mobile multiplies emission by the factor as a 16-bit float, which ends at 65,504. One step more turns lit lenses black.
const MAX_GAIN := 32768.0

## Off only for a comparison capture (tests/capture_lighting.gd --stored=0). Set it before a world is built.
static var enabled := true
## A second Environment drawn with this world's camera attributes, such as a planar reflection.
static var _followers: Array[WeakRef] = []

var gain := 1.0
var _owner: WeakRef
var _attributes: CameraAttributesPractical


## The ray-tracing engine build reads lamp, sun and fill energy from the scene and adds its light to the stored image,
## so it does not know the factor. It keeps the engine's own levels, and with them the bands, until it does.
static func supported() -> bool:
	return enabled and RenderingServer.get_rendering_device() != null and not RenderingServer.has_method(&"openrc_rt_get_status")


static func follow(environment: Environment) -> void:
	_followers = _followers.filter(func(entry: WeakRef) -> bool: return entry.get_ref() != null)
	if environment != null:
		_followers.append(weakref(environment))


## The power of two that brings `exposure` back near the fixed Day. It has hysteresis, so adaptation cannot flicker.
static func gain_for(exposure: float, current: float) -> float:
	var ratio := exposure / (Exposure.DAY * current)
	if not is_finite(ratio) or ratio <= 0.0 or (ratio > KEEP_ABOVE and ratio < KEEP_BELOW):
		return current
	return clampf(pow(2.0, roundf(log(exposure / Exposure.DAY) / log(2.0))), 1.0, MAX_GAIN)


func attach(owner: WorldEnvironment) -> void:
	if not supported() or RenderingServer.frame_pre_draw.is_connected(_before_draw):
		return
	_owner = weakref(owner)
	RenderingServer.frame_pre_draw.connect(_before_draw)


func detach() -> void:
	if not RenderingServer.frame_pre_draw.is_connected(_before_draw):
		return
	RenderingServer.frame_pre_draw.disconnect(_before_draw)
	Exposure.stored = 1.0


## Runs just before each draw, so no frame can mix two factors.
func _before_draw() -> void:
	var owner := _owner.get_ref() as WorldEnvironment
	if owner == null or owner.environment == null:
		return
	var next := gain_for(owner.environment.tonemap_exposure, gain)
	var changed := next != gain
	if not changed and gain == 1.0:
		return
	gain = next
	Exposure.stored = gain
	if changed:
		if _attributes == null:
			_attributes = CameraAttributesPractical.new()
		_attributes.exposure_multiplier = gain
		owner.camera_attributes = _attributes if gain != 1.0 else null
	_push(owner.environment)
	for entry: WeakRef in _followers:
		var environment := entry.get_ref() as Environment
		if environment != null:
			_push(environment)


func _push(environment: Environment) -> void:
	var rid := environment.get_rid()
	var energy := environment.background_energy_multiplier
	var sky := environment.sky.sky_material as ShaderMaterial if environment.sky != null else null
	if environment.background_mode == Environment.BG_SKY and sky != null:
		# The engine applies the factor to sky light twice: when it stores the reflection map and when it reads it.
		# So the sky shader brightens the light, and this energy cancels one of the two.
		energy /= gain
		if float(sky.get_shader_parameter(SKY_GAIN) if sky.get_shader_parameter(SKY_GAIN) != null else 1.0) != gain:
			sky.set_shader_parameter(SKY_GAIN, gain)
	RenderingServer.environment_set_bg_energy(rid, energy, 1.0)
	RenderingServer.environment_set_ambient_light(rid, environment.ambient_light_color,
		environment.ambient_light_source as RenderingServer.EnvironmentAmbientSource, environment.ambient_light_energy * gain,
		environment.ambient_light_sky_contribution, environment.reflected_light_source as RenderingServer.EnvironmentReflectionSource)
	RenderingServer.environment_set_fog(rid, environment.fog_enabled, environment.fog_light_color,
		environment.fog_light_energy * gain, environment.fog_sun_scatter, environment.fog_density, environment.fog_height,
		environment.fog_height_density, environment.fog_aerial_perspective, environment.fog_sky_affect,
		environment.fog_mode as RenderingServer.EnvironmentFogMode)
	RenderingServer.environment_set_tonemap(rid, environment.tonemap_mode as RenderingServer.EnvironmentToneMapper,
		environment.tonemap_exposure / gain, environment.tonemap_agx_white \
		if environment.tonemap_mode == Environment.TONE_MAPPER_AGX else environment.tonemap_white)
