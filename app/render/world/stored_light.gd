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
const SkyLight := preload("res://render/world/sky_light.gd")
const SKY_GAIN := &"stored_gain"
## Keep the present power of two while exposure stays within this ratio of the fixed Day.
const KEEP_BELOW := 1.7
const KEEP_ABOVE := 0.6
const MAX_GAIN := 16384.0
## Mobile multiplies sky light by twice the factor and by its inverse as 16-bit floats. Those end at 65,504, and below
## 1 / 16,384 an Apple M1 reads zero: the night fill went black. This keeps both ends one step or more away.
const MAX_GAIN_MOBILE := 4096.0

## LGT-45: Compatibility keeps its reflection map in 10 bits from 0 to 1. This level leaves room for a sky twice as bright
## as white on the screen.
const MIRROR_GAIN := &"mirror_gain"
const MIRROR_ROOM := 0.5

## Off only for a comparison capture (tests/capture_lighting.gd --stored=0). Set it before a world is built.
static var enabled := true
## A second Environment drawn with this world's camera attributes, such as a planar reflection.
static var _followers: Array[WeakRef] = []

var gain := 1.0
var _owner: WeakRef
var _attributes: CameraAttributesPractical
var _workbench := false


## Keep the patched engine's other routes on their existing exposure path.
static func supported() -> bool:
	return enabled and RenderingServer.get_rendering_device() != null and not RenderingServer.has_method(&"openrc_rt_get_status")


static func follow(environment: Environment) -> void:
	_followers = _followers.filter(func(entry: WeakRef) -> bool: return entry.get_ref() != null)
	if environment != null:
		_followers.append(weakref(environment))


## The power of two that brings `exposure` back near the fixed Day. It has hysteresis, so adaptation cannot flicker.
static func gain_for(exposure: float, current: float, most := MAX_GAIN) -> float:
	var ratio := exposure / (Exposure.DAY * current)
	if not is_finite(ratio) or ratio <= 0.0 or (ratio > KEEP_ABOVE and ratio < KEEP_BELOW):
		return current
	return clampf(pow(2.0, roundf(log(exposure / Exposure.DAY) / log(2.0))), 1.0, most)


## Natural light mirrors the sky in metal and gloss on Compatibility too, which needs its own correction.
static func mirrors() -> bool:
	return SkyLight.enabled and RenderingServer.get_current_rendering_method() == "gl_compatibility" and DisplayServer.get_name() != "headless"


func attach(owner: WorldEnvironment) -> void:
	if mirrors() and not RenderingServer.frame_pre_draw.is_connected(_before_mirror):
		_owner = weakref(owner)
		RenderingServer.frame_pre_draw.connect(_before_mirror)
	if not supported() or RenderingServer.frame_pre_draw.is_connected(_before_draw):
		return
	_watch(owner)


## Integrated Full uses the renderer's light buffers for reflected hits (0010)
## and applies emissive_exposure_normalization to reflected lenses (0016).
func attach_workbench(owner: WorldEnvironment) -> bool:
	if not enabled or owner.camera_attributes != null or RenderingServer.frame_pre_draw.is_connected(_before_draw) \
			or not RenderingServer.has_method(&"instance_set_openrc_rt_caster_emission") \
			or RenderingServer.get_current_rendering_method() != "forward_plus":
		return false
	_watch(owner, true)
	return true


func _watch(owner: WorldEnvironment, workbench := false) -> void:
	_workbench = workbench
	_owner = weakref(owner)
	RenderingServer.frame_pre_draw.connect(_before_draw)
	if _workbench:
		# The controller already subscribed. Its first emission pass needs
		# the same gain that this camera will use on that draw.
		_before_draw()


func detach() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_before_mirror):
		RenderingServer.frame_pre_draw.disconnect(_before_mirror)
	if not RenderingServer.frame_pre_draw.is_connected(_before_draw):
		return
	RenderingServer.frame_pre_draw.disconnect(_before_draw)
	if _workbench:
		# Settings, isolated inspection and a late RT failure can all leave
		# this same Environment on screen after the controller retires.
		_before_draw(true)
		_workbench = false
	Exposure.stored = 1.0


## Runs just before each draw, so no frame can mix two factors.
func _before_draw(restore := false) -> void:
	var owner := _owner.get_ref() as WorldEnvironment
	if owner == null or owner.environment == null:
		return
	var method := RenderingServer.get_current_rendering_method()
	var next := 1.0 if restore else gain_for(owner.environment.tonemap_exposure, gain, MAX_GAIN_MOBILE if method == "mobile" else MAX_GAIN)
	var changed := next != gain
	if not changed and gain == 1.0:
		return
	gain = next
	Exposure.stored = gain
	if changed:
		_refresh_sky(owner.environment)
		if _attributes == null:
			_attributes = CameraAttributesPractical.new()
		_attributes.exposure_multiplier = gain
		owner.camera_attributes = _attributes if gain != 1.0 else null
	var twice := 1.0 if restore else sky_reads_twice(method, owner.get_viewport().use_hdr_2d, gain)
	_push(owner.environment, method, twice)
	for entry: WeakRef in _followers:
		var environment := entry.get_ref() as Environment
		if environment != null:
			_push(environment, method, twice)


## Compatibility multiplies the reflection map by exposure when it draws the map and again when a surface reads it, so
## metal went black at night and dull at dusk. The sky shader takes the first one out and stores the sky at `level`.
## A read is also multiplied by the background energy, which therefore holds 1 / level. Background intensity multiplies
## only the sky itself, so it puts the visible sky back.
func _before_mirror() -> void:
	var owner := _owner.get_ref() as WorldEnvironment
	if owner == null or owner.environment == null or owner.environment.sky == null \
			or owner.environment.reflected_light_source != Environment.REFLECTION_SOURCE_SKY:
		return
	var sky := owner.environment.sky.sky_material as ShaderMaterial
	if sky == null:
		return
	gain = gain_for(owner.environment.tonemap_exposure, gain)
	var level := gain * MIRROR_ROOM
	if sky.get_shader_parameter(MIRROR_GAIN) != level:
		sky.set_shader_parameter(MIRROR_GAIN, level)
	RenderingServer.environment_set_bg_energy(owner.environment.get_rid(), owner.environment.background_energy_multiplier / level, level)


## Mobile keeps the sky's light map at half its value and doubles it again on reading. With camera attributes the engine
## (4.8-beta2, render_scene_data_rd.cpp) also undoes the half itself, unless the scene image has 10 bits. Ours has 16
## (viewport_color.gd), so sky light would come out twice as strong at every hour that uses the factor.
static func sky_reads_twice(method: String, float_image: bool, factor: float) -> float:
	return 2.0 if method == "mobile" and float_image and factor != 1.0 else 1.0


## Mobile keeps that map in 10 bits from 0 to 2. By day the fill is some 40 steps of it, but at night less than one, and
## the ground went black. The share of the fill to read from the map: the rest comes from the flat ambient colour, which
## holds the same light without its direction.
static func map_share(method: String, fill: float, factor: float) -> float:
	return smoothstep(8.0, 24.0, fill * factor * 1023.0 / 2.0) if method == "mobile" else 1.0


## The engine refreshes the sky's light map over several frames, and the roughest layer, which gives the fill, comes
## last. After a step of the factor the fill would blink to half or double until then. Setting the material anew makes
## the engine rebuild every layer in this frame.
static func _refresh_sky(environment: Environment) -> void:
	if environment.sky == null or environment.sky.sky_material == null or RenderingServer.get_rendering_device() == null:
		return
	if environment.ambient_light_source != Environment.AMBIENT_SOURCE_SKY \
			and environment.reflected_light_source != Environment.REFLECTION_SOURCE_SKY:
		return
	RenderingServer.sky_set_material(environment.sky.get_rid(), RID())
	RenderingServer.sky_set_material(environment.sky.get_rid(), environment.sky.sky_material.get_rid())


func _push(environment: Environment, method := "", twice := 1.0) -> void:
	var rid := environment.get_rid()
	var energy := environment.background_energy_multiplier
	var sky := environment.sky.sky_material as ShaderMaterial if environment.sky != null else null
	if environment.background_mode == Environment.BG_SKY and sky != null:
		# The engine applies the factor to sky light twice: when it stores the reflection map and when it reads it.
		# So the sky shader brightens the light, and this energy cancels one of the two.
		var sky_gain := gain * twice
		energy /= sky_gain
		if float(sky.get_shader_parameter(SKY_GAIN) if sky.get_shader_parameter(SKY_GAIN) != null else 1.0) != sky_gain:
			sky.set_shader_parameter(SKY_GAIN, sky_gain)
	RenderingServer.environment_set_bg_energy(rid, energy, 1.0)
	var fill := environment.ambient_light_color.srgb_to_linear().get_luminance() * environment.ambient_light_energy
	RenderingServer.environment_set_ambient_light(rid, environment.ambient_light_color,
		environment.ambient_light_source as RenderingServer.EnvironmentAmbientSource, environment.ambient_light_energy * gain,
		environment.ambient_light_sky_contribution * map_share(method, fill, gain), environment.reflected_light_source as RenderingServer.EnvironmentReflectionSource)
	RenderingServer.environment_set_fog(rid, environment.fog_enabled, environment.fog_light_color,
		environment.fog_light_energy * gain, environment.fog_sun_scatter, environment.fog_density, environment.fog_height,
		environment.fog_height_density, environment.fog_aerial_perspective, environment.fog_sky_affect,
		environment.fog_mode as RenderingServer.EnvironmentFogMode)
	RenderingServer.environment_set_tonemap(rid, environment.tonemap_mode as RenderingServer.EnvironmentToneMapper,
		environment.tonemap_exposure / gain, environment.tonemap_agx_white \
		if environment.tonemap_mode == Environment.TONE_MAPPER_AGX else environment.tonemap_white)
