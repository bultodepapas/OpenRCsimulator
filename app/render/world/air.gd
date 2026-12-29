## LGT-32, LGT-33: the values for air.gdshaderinc and air_object.gdshaderinc. cloud_shade.gd sends them before each draw.
##
## Colour with distance: haze is air plus particles. Air (Rayleigh) takes blue light about 2.6 times as fast as red.
## Particles take it only a little faster, by Kruse's law. Green keeps the extinction that the sky card and the visibility
## set (Atmosphere.visual_beta), so distances fade as before and only the colour changes.
extends RefCounted

const Atmosphere := preload("res://render/atmosphere.gd")
const COLOUR := &"openrc_air_colour"
const MIST := &"openrc_air_mist"
## Read by our own haze shaders, so they are startup globals (project.godot). The others exist from cloud_shade_shaders.gd.
const SHARED := {COLOUR: Vector4(1.0, 1.0, 1.0, 0.0), MIST: Vector4.ZERO, &"openrc_air_glow2": Vector4.ZERO,
	&"openrc_air_glow2_at": Vector4(1.0, 0.0, 0.0, 1.0)}
const OBJECT := {&"openrc_air_haze": Vector4.ZERO, &"openrc_air_sun": Vector4(0.0, 1.0, 0.0, 8.0),
	&"openrc_air_beam": Vector4(0.0, 0.0, 0.0, 1.0), &"openrc_air_glow1": Vector4.ZERO,
	&"openrc_air_glow1_at": Vector4(1.0, 0.0, 0.0, 0.0)}
## Dominant wavelengths of the sRGB primaries, in micrometres.
const WAVELENGTHS := Vector3(0.612, 0.549, 0.465)

## Morning mist (estimates): thickness of the layer, its density at the ground (1/m), and the distance up to which it is
## thin (openrc_mist_through()).
const MIST_HEIGHT_M := 12.0
const MIST_DENSITY := 3.0e-3
const MIST_THIN_M := 400.0
## An aircraft at normal flying distance keeps this share of its contrast, whatever the hour, the card or the choice.
const CLEAR_SHARE := 0.9
const CLEAR_PATH_M := 100.0
## Settings -> Graphics -> Morning mist.
const MIST_CHOICES := {"off": 0.0, "light": 0.4, "full": 1.0}

static var mist_strength := 1.0
## Off only for a comparison (tests/capture_lighting.gd --air=0). Set it before a frame is drawn.
static var enabled := true


## Extinction of red, green and blue light against green, for haze with this extinction of green light (1/m).
static func colour(beta: float) -> Vector3:
	if beta <= 0.0:
		return Vector3.ONE
	var clean := Atmosphere.AUREOLE_RAYLEIGH_BETA
	var particles := maxf(beta - clean, 0.0)
	var visibility_km := Atmosphere.KOSCHMIEDER / beta / 1000.0
	var steepness := minf(1.3, 0.585 * pow(visibility_km, 1.0 / 3.0)) # Kruse (1962), in one piece
	var out := Vector3.ZERO
	for i in 3:
		var shorter := WAVELENGTHS.y / WAVELENGTHS[i]
		out[i] = clean * pow(shorter, 4.0) + particles * pow(shorter, steepness)
	return out / out.y


## How much mist the hour brings, 0 to 1. It gathers in the last hours of a night, lies thickest around sunrise, and the
## sun has cleared it when it stands 16 degrees high. `cover`: closed clouds keep the ground warm, so little forms.
static func morning(sun_azimuth_deg: float, sun_elevation_deg: float, cover := 0.0) -> float:
	var east := smoothstep(0.0, 0.5, sin(deg_to_rad(sun_azimuth_deg)))
	return east * (1.0 - smoothstep(4.0, 16.0, sun_elevation_deg)) * (1.0 - 0.75 * clampf(cover, 0.0, 1.0))


## The layer for openrc_mist_to_point(), held to CLEAR_SHARE together with the haze.
static func mist(level: float, beta: float) -> Vector4:
	var thin := MIST_DENSITY * MIST_THIN_M
	var spare := -log(CLEAR_SHARE) - beta * colour(beta).z * CLEAR_PATH_M # optical depth left for the mist
	if level <= 0.0 or spare <= 0.0:
		return Vector4.ZERO
	var most := (spare + sqrt(spare * spare + 4.0 * spare * thin)) / 2.0 / CLEAR_PATH_M
	return Vector4(minf(MIST_DENSITY * level, most), 1.0 / MIST_HEIGHT_M, 0.0, thin)


## Everything the shaders need for the air of this world, as its sky draws it.
static func values_of(environment: Environment) -> Dictionary:
	var out := {}
	out.merge(SHARED)
	out.merge(OBJECT)
	if environment == null or not environment.fog_enabled:
		return out
	var beta := environment.fog_density
	var sky := environment.sky.sky_material as ShaderMaterial if environment.sky != null else null
	if enabled:
		var ratio := colour(beta)
		out[COLOUR] = Vector4(ratio.x, ratio.y, ratio.z, 0.0)
		var now := Atmosphere.state # empty on fixed Day
		if not now.is_empty() and mist_strength > 0.0:
			var azimuth: float = now.sun_azimuth_deg
			var elevation: float = now.sun_elevation_deg
			# Between clock steps the sky keeps the interpolated solar disc.
			# sun_dir can follow the moon. Keep the exact angles at the step.
			var disc: Variant = sky.get_shader_parameter(&"disc_dir") if sky != null else null
			if disc is Vector3 and disc != now.get("sun_dir") and disc != Vector3.ZERO:
				azimuth = rad_to_deg(atan2(disc.x, -disc.z))
				elevation = rad_to_deg(asin(clampf(disc.y, -1.0, 1.0)))
			out[MIST] = mist(mist_strength * morning(azimuth, elevation, Atmosphere._deck_cover()), beta)
	var fog := environment.fog_light_color.srgb_to_linear() * environment.fog_light_energy
	out[&"openrc_air_haze"] = Vector4(fog.r, fog.g, fog.b, beta)
	if sky == null or sky.get_shader_parameter(&"haze_lin") == null:
		return out
	var haze: Vector3 = sky.get_shader_parameter(&"haze_lin")
	var sun: Vector3 = sky.get_shader_parameter(&"sun_dir")
	var beam: Vector3 = (sky.get_shader_parameter(&"sun_lin") as Vector3) * float(sky.get_shader_parameter(&"sun_scatter"))
	var glow: Vector3 = sky.get_shader_parameter(&"lobe_lin")
	var toward: Vector3 = sky.get_shader_parameter(&"lobe_dir")
	out[&"openrc_air_haze"] = Vector4(haze.x, haze.y, haze.z, beta)
	out[&"openrc_air_sun"] = Vector4(sun.x, sun.y, sun.z, sky.get_shader_parameter(&"lobe_k"))
	out[&"openrc_air_beam"] = Vector4(beam.x, beam.y, beam.z, sky.get_shader_parameter(&"lobe_height"))
	out[&"openrc_air_glow1"] = Vector4(glow.x, glow.y, glow.z, 0.0)
	out[&"openrc_air_glow1_at"] = Vector4(toward.x, toward.y, toward.z, 0.0)
	var second: Variant = sky.get_shader_parameter(&"lobe2_lin")
	if second is Vector3 and second != Vector3.ZERO:
		var at: Vector3 = sky.get_shader_parameter(&"lobe2_dir")
		out[&"openrc_air_glow2"] = Vector4(second.x, second.y, second.z, sky.get_shader_parameter(&"lobe2_k"))
		out[&"openrc_air_glow2_at"] = Vector4(at.x, at.y, at.z, sky.get_shader_parameter(&"lobe2_height"))
	return out
