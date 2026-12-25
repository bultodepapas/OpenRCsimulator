## LGT-27: the values for sun_blend.gdshaderinc, which corrects how Compatibility adds a shadowed sun to the sky's light.
extends RefCounted

const FILL := &"openrc_blend_fill"
const SUN := &"openrc_blend_sun"
const OFF := {FILL: Vector4.ZERO, SUN: Vector4.ZERO}
const Atmosphere := preload("res://render/atmosphere.gd")
const SkyLight := preload("res://render/world/sky_light.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")

## Off only for a comparison. Set it before a frame is drawn.
static var enabled := true


## {} when the engine already adds the light correctly: on High and Mobile, and for a sun without engine shadows.
static func values_of(environment: Environment, sun: DirectionalLight3D) -> Dictionary:
	if not enabled or not SkyLight.enabled or environment == null or sun == null or not sun.shadow_enabled \
			or RenderingServer.get_current_rendering_method() != "gl_compatibility" \
			or environment.tonemap_mode != Environment.TONE_MAPPER_ACES or environment.ambient_light_source != Environment.AMBIENT_SOURCE_COLOR:
		return {}
	var exposure := environment.tonemap_exposure
	var fill := environment.ambient_light_color.srgb_to_linear() * (environment.ambient_light_energy * exposure)
	var toward := sun.global_basis.z.normalized()
	# The world already lowers the sun by one fixed factor for the same fault. Surfaces without this correction keep it.
	var fixed := 1.0 / Atmosphere.shadow_blend()
	return {FILL: Vector4(fill.r, fill.g, fill.b, exposure * fixed), SUN: Vector4(toward.x, toward.y, toward.z, fixed)}
